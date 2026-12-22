import json
import os
import sqlite3
import threading
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from typing import Any

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.environ.get("DB_PATH", os.path.join(BASE_DIR, "server.db"))
DATABASE_URL = os.environ.get("DATABASE_URL", "").strip()
WEB_DIR = os.environ.get("WEB_DIR", os.path.abspath(os.path.join(BASE_DIR, "..", "export", "web")))

USE_PG = bool(DATABASE_URL)
if USE_PG:
    import psycopg
    from psycopg.rows import dict_row

app = FastAPI(title="Level Rush Workshop Server", version="2.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


# Game files must never be served from a stale browser cache: an old
# index.html paired with a new index.pck leaves phones on a white screen.
# "no-cache" still lets browsers keep the files, but they check with the
# server first (a quick 304 "not modified" when nothing changed).
@app.middleware("http")
async def no_stale_game_files(request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-cache"
    return response


def _ph(query: str) -> str:
    return query.replace("?", "%s") if USE_PG else query


@contextmanager
def get_db():
    if USE_PG:
        conn = psycopg.connect(DATABASE_URL, row_factory=dict_row)
        try:
            yield conn
            conn.commit()
        finally:
            conn.close()
    else:
        conn = sqlite3.connect(DB_PATH)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        finally:
            conn.close()


def _exec(conn, query: str, params: tuple = ()):
    return conn.execute(_ph(query), params)


def init_db() -> None:
    id_col = "SERIAL PRIMARY KEY" if USE_PG else "INTEGER PRIMARY KEY AUTOINCREMENT"
    with get_db() as conn:
        _exec(
            conn,
            f"""
            CREATE TABLE IF NOT EXISTS levels (
                id {id_col},
                title TEXT NOT NULL,
                author TEXT NOT NULL,
                theme INTEGER NOT NULL DEFAULT 0,
                coin_count INTEGER NOT NULL DEFAULT 0,
                plays INTEGER NOT NULL DEFAULT 0,
                data_json TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
            """,
        )
        _exec(
            conn,
            f"""
            CREATE TABLE IF NOT EXISTS scores (
                id {id_col},
                level_id INTEGER NOT NULL REFERENCES levels(id),
                player TEXT NOT NULL,
                raw_time REAL NOT NULL,
                coins INTEGER NOT NULL,
                total_coins INTEGER NOT NULL,
                net_time REAL NOT NULL,
                created_at TEXT NOT NULL
            )
            """,
        )
        _exec(
            conn,
            """
            CREATE TABLE IF NOT EXISTS sessions (
                code TEXT PRIMARY KEY,
                created_at TEXT NOT NULL
            )
            """,
        )


    _ensure_session_column()


def _ensure_session_column() -> None:
    """Add levels.session_code and sessions.revealed to existing databases without losing data."""
    with get_db() as conn:
        if USE_PG:
            _exec(conn, "ALTER TABLE levels ADD COLUMN IF NOT EXISTS session_code TEXT NOT NULL DEFAULT ''")
            _exec(conn, "ALTER TABLE sessions ADD COLUMN IF NOT EXISTS revealed INTEGER NOT NULL DEFAULT 0")
        else:
            cols = [r[1] for r in conn.execute("PRAGMA table_info(levels)").fetchall()]
            if "session_code" not in cols:
                conn.execute("ALTER TABLE levels ADD COLUMN session_code TEXT NOT NULL DEFAULT ''")
            scols = [r[1] for r in conn.execute("PRAGMA table_info(sessions)").fetchall()]
            if "revealed" not in scols:
                conn.execute("ALTER TABLE sessions ADD COLUMN revealed INTEGER NOT NULL DEFAULT 0")


def _is_session_revealed(conn, code: str) -> bool:
    c = _norm_code(code)
    if not c:
        return False
    row = _exec(conn, "SELECT revealed FROM sessions WHERE code = ?", (c,)).fetchone()
    return bool(row and int(row["revealed"] or 0) != 0)


def _team_key(name: Any) -> str:
    """Team names match regardless of case and extra spaces."""
    return " ".join(str(name or "").split()).lower()


def _norm_code(code: str) -> str:
    """Session codes are case-insensitive letters/digits, max 16."""
    return "".join(ch for ch in (code or "").upper() if ch.isalnum())[:16]


def _register_session(conn, code: str) -> None:
    if not code:
        return
    now = datetime.now(timezone.utc).isoformat()
    if USE_PG:
        _exec(
            conn,
            "INSERT INTO sessions (code, created_at) VALUES (?, ?) ON CONFLICT (code) DO NOTHING",
            (code, now),
        )
    else:
        _exec(
            conn,
            "INSERT OR IGNORE INTO sessions (code, created_at) VALUES (?, ?)",
            (code, now),
        )


_BAD_WORDS_EN_FRANCO = (
    "fuck", "fck", "fuk", "shit", "bitch", "btch", "asshole", "bastard",
    "dick", "cock", "pussy", "whore", "slut", "cunt", "nigger", "nigga",
    "faggot", "retard", "porn", "sex", "nazi", "hitler", "kill", "rape",
    "kosom", "kossom", "kosomak", "kosomk", "kossomak", "sharmoot", "sharmot",
    "shrmot", "shrmoot", "khawal", "5awal", "a7a", "a7eh", "metnak", "mtnak",
    "manyouk", "manyak", "manyaka", "zebb", "zebi", "zbi", "teez", "tiz",
    "3ars", "ars", "labwa", "wes5", "weskha", "ebnelkalb", "ibnelkalb",
    "ya5ty", "kalb", "7omar", "hmar", "kesem", "ksem", "zobr", "zobry",
    "nik", "nayek", "mnayek", "sharmouta", "gahba", "kahba", "qa7ba",
)
_BAD_WORDS_AR = (
    "كس", "كسم", "كسمك", "شرموط", "شرموطة", "خول", "متناك", "منيك",
    "منيوك", "زب", "زبي", "طيز", "عرص", "وسخ", "وسخة", "قحبة",
    "كلب", "حمار", "احا", "أحا", "يلعن", "ابن الكلب", "نيك", "لبوة",
)


def _norm_en_franco(s: str) -> str:
    trans = str.maketrans({"@": "a", "4": "a", "1": "i", "!": "i", "0": "o", "$": "s", "5": "s", "8": "b"})
    s = s.lower().translate(trans)
    return "".join(ch for ch in s if ch.isalnum())


def _norm_ar(s: str) -> str:
    # Strip Arabic diacritics and tatweel, normalize alef/taa marbuta/alef maksura
    out = []
    for ch in s:
        o = ord(ch)
        if 0x064B <= o <= 0x065F or o == 0x0640 or o == 0x0670:
            continue
        if ch in ("أ", "إ", "آ"):
            ch = "ا"
        elif ch == "ة":
            ch = "ه"
        elif ch == "ى":
            ch = "ي"
        if not ch.isspace():
            out.append(ch)
    return "".join(out)


def is_inappropriate_name(name: str) -> bool:
    raw = (name or "").strip()
    if not raw:
        return True
    ef = _norm_en_franco(raw)
    for w in _BAD_WORDS_EN_FRANCO:
        if w in ef:
            return True
    ar = _norm_ar(raw)
    for w in _BAD_WORDS_AR:
        if _norm_ar(w) in ar:
            return True
    return False


init_db()


class PublishLevelRequest(BaseModel):
    title: str = Field(min_length=1, max_length=48)
    author: str = Field(min_length=1, max_length=32)
    theme: int = Field(default=0, ge=0, le=2)
    coin_count: int = Field(default=0, ge=0, le=3)
    session_code: str = Field(default="", max_length=32)
    data: dict[str, Any]


class SubmitScoreRequest(BaseModel):
    player: str = Field(min_length=1, max_length=32)
    raw_time: float = Field(ge=0.0)
    coins: int = Field(ge=0, le=3)
    total_coins: int = Field(ge=0, le=3)
    net_time: float = Field(ge=0.0)


@app.get("/sessions")
def list_sessions():
    with get_db() as conn:
        rows = _exec(
            conn,
            "SELECT code, created_at FROM sessions ORDER BY created_at DESC",
        ).fetchall()
        seen: list[str] = []
        seen_set: set[str] = set()
        for r in rows:
            c = _norm_code(r["code"])
            if c and c not in seen_set:
                seen_set.add(c)
                seen.append(c)
        lvl_rows = _exec(
            conn,
            "SELECT DISTINCT session_code FROM levels WHERE session_code != '' ORDER BY session_code ASC",
        ).fetchall()
        for r in lvl_rows:
            c = _norm_code(r["session_code"])
            if c and c not in seen_set:
                seen_set.add(c)
                seen.append(c)
    return {"sessions": seen}


class ValidateTeamRequest(BaseModel):
    team: str = Field(min_length=1, max_length=32)


@app.post("/validate_team")
def validate_team(req: ValidateTeamRequest):
    team = req.team.strip()
    if is_inappropriate_name(team):
        raise HTTPException(status_code=400, detail="Please choose an appropriate team name.")
    return {"ok": True, "team": team}


@app.get("/health")
def health():
    return {"ok": True, "storage": "postgres" if USE_PG else "sqlite"}


_TILE_COST = {2: 2, 3: 4, 6: 2, 7: 6, 8: 1, 9: 4, 10: 2, 12: 7, 13: 15}


def _calc_budget(data_json: str) -> int:
    try:
        data = json.loads(data_json or "{}")
        total = 0
        for row in data.get("grid", []):
            for v in row:
                total += _TILE_COST.get(int(v), 0)
        return total
    except Exception:
        return 0


@app.get("/levels")
def list_levels(session: str = ""):
    code = _norm_code(session)
    where = "WHERE l.session_code = ?" if code else ""
    params: tuple = (code,) if code else ()
    with get_db() as conn:
        rows = _exec(
            conn,
            f"""
            SELECT l.id, l.title, l.author, l.theme, l.coin_count, l.plays, l.created_at, l.session_code, l.data_json,
                   (SELECT s.net_time FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_net_time,
                   (SELECT s.player FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_player
            FROM levels l
            {where}
            ORDER BY l.id DESC
            LIMIT 100
            """,
            params,
        ).fetchall()
        out = []
        for r in rows:
            d = dict(r)
            d["budget"] = _calc_budget(d.pop("data_json", "{}"))
            out.append(d)
        return {"levels": out, "revealed": _is_session_revealed(conn, code)}


@app.get("/levels/{level_id}")
def get_level(level_id: int):
    with get_db() as conn:
        row = _exec(conn, "SELECT * FROM levels WHERE id = ?", (level_id,)).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Level not found")
        _exec(conn, "UPDATE levels SET plays = plays + 1 WHERE id = ?", (level_id,))
        return {
            "id": row["id"],
            "title": row["title"],
            "author": row["author"],
            "theme": row["theme"],
            "coin_count": row["coin_count"],
            "plays": row["plays"] + 1,
            "session_code": row["session_code"],
            "data": json.loads(row["data_json"]),
        }


@app.post("/levels")
def publish_level(req: PublishLevelRequest):
    now = datetime.now(timezone.utc).isoformat()
    code = _norm_code(req.session_code)
    title = req.title.strip()
    author = req.author.strip()
    if is_inappropriate_name(author):
        raise HTTPException(status_code=400, detail="Please choose an appropriate team name.")
    with get_db() as conn:
        _register_session(conn, code)
        # Auto-number {team}_level001, {team}_level002, ... so teams can publish
        # multiple levels without overwriting or locking rivals' existing scores.
        existing_count = sum(
            1 for r in _exec(conn, "SELECT author FROM levels WHERE session_code = ?", (code,)).fetchall()
            if _team_key(r["author"]) == _team_key(author)
        )
        safe_team = "".join(ch if ch.isalnum() or ch == "_" else "_" for ch in author).strip("_") or "team"
        title = f"{safe_team}_level{existing_count + 1:03d}"
        if USE_PG:
            row = _exec(
                conn,
                """
                INSERT INTO levels (title, author, theme, coin_count, plays, data_json, created_at, session_code)
                VALUES (?, ?, ?, ?, 0, ?, ?, ?)
                RETURNING id
                """,
                (title, author, req.theme, req.coin_count, json.dumps(req.data), now, code),
            ).fetchone()
            new_id = row["id"]
        else:
            cur = _exec(
                conn,
                """
                INSERT INTO levels (title, author, theme, coin_count, plays, data_json, created_at, session_code)
                VALUES (?, ?, ?, ?, 0, ?, ?, ?)
                """,
                (title, author, req.theme, req.coin_count, json.dumps(req.data), now, code),
            )
            new_id = cur.lastrowid
        return {
            "id": new_id, "title": title, "author": author, "theme": req.theme,
            "coin_count": req.coin_count, "session_code": code, "replaced": False,
        }


def _top_scores(conn, level_id: int) -> list[dict[str, Any]]:
    rows = _exec(
        conn,
        """
        SELECT player, raw_time, coins, total_coins, net_time, created_at
        FROM scores
        WHERE level_id = ?
        ORDER BY net_time ASC, raw_time ASC
        LIMIT 10
        """,
        (level_id,),
    ).fetchall()
    return [dict(r) for r in rows]


@app.get("/levels/{level_id}/scores")
def get_scores(level_id: int):
    with get_db() as conn:
        exists = _exec(conn, "SELECT 1 FROM levels WHERE id = ?", (level_id,)).fetchone()
        if exists is None:
            raise HTTPException(status_code=404, detail="Level not found")
        return {"level_id": level_id, "scores": _top_scores(conn, level_id)}


@app.post("/levels/{level_id}/scores")
def submit_score(level_id: int, req: SubmitScoreRequest):
    now = datetime.now(timezone.utc).isoformat()
    with get_db() as conn:
        lv = _exec(conn, "SELECT session_code FROM levels WHERE id = ?", (level_id,)).fetchone()
        if lv is None:
            raise HTTPException(status_code=404, detail="Level not found")
        if _is_session_revealed(conn, lv["session_code"]):
            raise HTTPException(status_code=403, detail="Winner already revealed — scores are locked!")
        _exec(
            conn,
            """
            INSERT INTO scores (level_id, player, raw_time, coins, total_coins, net_time, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (level_id, req.player.strip(), req.raw_time, req.coins, req.total_coins, req.net_time, now),
        )
        return {"level_id": level_id, "scores": _top_scores(conn, level_id)}


@app.get("/leaderboard/teams")
def team_leaderboard():
    with get_db() as conn:
        scores_rows = _exec(
            conn,
            """
            SELECT s.level_id, s.player, s.raw_time, s.coins, s.net_time, l.title AS level_title
            FROM scores s
            JOIN levels l ON l.id = s.level_id
            """,
        ).fetchall()
        level_rows = _exec(
            conn,
            """
            SELECT l.id, l.title, l.author, l.plays,
                   (SELECT s.net_time FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_net_time,
                   (SELECT s.player FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_player
            FROM levels l
            ORDER BY l.id DESC
            LIMIT 20
            """,
        ).fetchall()

    # Best run per (team, level_id)
    best_per_team_level: dict[tuple[str, int], dict[str, Any]] = {}
    for r in scores_rows:
        team = str(r["player"]).strip()
        lid = int(r["level_id"])
        key = (team.lower(), lid)
        cur = best_per_team_level.get(key)
        if cur is None or float(r["net_time"]) < float(cur["net_time"]):
            best_per_team_level[key] = {
                "team": team,
                "level_id": lid,
                "net_time": float(r["net_time"]),
                "coins": int(r["coins"]),
            }

    teams: dict[str, dict[str, Any]] = {}
    for lvl in level_rows:
        author = str(lvl["author"]).strip()
        akey = author.lower()
        if akey not in teams:
            teams[akey] = {"team": author, "cleared": 0, "coins": 0, "total_net": 0.0, "published": 0}
        teams[akey]["published"] += 1

    for item in best_per_team_level.values():
        tkey = item["team"].lower()
        if tkey not in teams:
            teams[tkey] = {"team": item["team"], "cleared": 0, "coins": 0, "total_net": 0.0, "published": 0}
        teams[tkey]["cleared"] += 1
        teams[tkey]["coins"] += item["coins"]
        teams[tkey]["total_net"] += item["net_time"]

    ranked = sorted(
        teams.values(),
        key=lambda t: (-t["cleared"], -t["coins"], t["total_net"], -t["published"]),
    )
    return {"teams": ranked, "levels": [dict(r) for r in level_rows]}


# Live "now playing" activity for the projector. Kept in memory: it only
# matters while a session is running (a server restart just clears it).
LIVE_TTL_SEC = 25.0       # drop a player who has gone quiet
LIVE_CLEARED_SHOW_SEC = 6.0
_LIVE: dict[str, dict[str, dict[str, Any]]] = {}
_LIVE_LOCK = threading.Lock()


class ActivityRequest(BaseModel):
    team: str = Field(min_length=1, max_length=32)
    level_id: int
    event: str = Field(pattern="^(start|ping|death|clear|quit)$")


@app.post("/sessions/{code}/activity")
def post_activity(code: str, req: ActivityRequest):
    code = _norm_code(code)
    if not code:
        raise HTTPException(status_code=400, detail="Missing session code")
    k = _team_key(req.team)
    now = time.time()
    with _LIVE_LOCK:
        sess = _LIVE.setdefault(code, {})
        cur = sess.get(k)
        if req.event == "quit":
            sess.pop(k, None)
            return {"ok": True}
        if req.event == "start" or cur is None or cur["level_id"] != req.level_id:
            with get_db() as conn:
                lv = _exec(conn, "SELECT title, author FROM levels WHERE id = ?", (req.level_id,)).fetchone()
            if lv is None:
                raise HTTPException(status_code=404, detail="Level not found")
            cur = {
                "team": " ".join(req.team.split()), "level_id": req.level_id,
                "title": lv["title"], "author": lv["author"],
                "deaths": 0, "started": now, "last": now, "state": "playing",
            }
        if req.event == "death":
            cur["deaths"] += 1
        elif req.event == "clear":
            cur["state"] = "cleared"
        cur["last"] = now
        sess[k] = cur
    return {"ok": True}


def _live_players(code: str) -> list[dict[str, Any]]:
    now = time.time()
    out = []
    with _LIVE_LOCK:
        sess = _LIVE.get(code, {})
        for k in list(sess.keys()):
            p = sess[k]
            idle = now - p["last"]
            if idle > LIVE_TTL_SEC or (p["state"] == "cleared" and idle > LIVE_CLEARED_SHOW_SEC):
                del sess[k]
                continue
            out.append({
                "team": p["team"], "level_id": p["level_id"], "title": p["title"], "author": p["author"],
                "deaths": p["deaths"], "seconds": round(now - p["started"], 1), "state": p["state"],
            })
    out.sort(key=lambda p: -p["seconds"])
    return out


PENALTY_SEC = 60.0
PENALTY_MARGIN_SEC = 10.0


@app.get("/sessions/{code}/standings")
def session_standings(code: str):
    """Team ranking for one workshop session.

    Each team plays every rival team's level in the session. A team's score is
    the total of its best net time on each rival level. A rival level the team
    has not beaten counts as a penalty: 60 s, or 10 s slower than the slowest
    team that did beat it, whichever is more, so skipping never pays off.
    Lowest total wins.
    """
    code = _norm_code(code)
    with get_db() as conn:
        levels = _exec(
            conn,
            "SELECT id, title, author, plays FROM levels WHERE session_code = ? ORDER BY id ASC",
            (code,),
        ).fetchall() if code else []
        ids = [int(r["id"]) for r in levels]
        scores = []
        if ids:
            marks = ",".join("?" * len(ids))
            scores = _exec(
                conn,
                f"SELECT id, level_id, player, raw_time, coins, net_time, created_at FROM scores WHERE level_id IN ({marks}) ORDER BY id ASC",
                tuple(ids),
            ).fetchall()

    def key(name: str) -> str:
        return " ".join(str(name).split()).lower()

    names: dict[str, str] = {}
    for lv in levels:
        names.setdefault(key(lv["author"]), " ".join(str(lv["author"]).split()))
    best: dict[tuple[str, int], dict[str, Any]] = {}
    for sc in scores:
        k = key(sc["player"])
        if not k:
            continue
        names.setdefault(k, " ".join(str(sc["player"]).split()))
        bk = (k, int(sc["level_id"]))
        # Scores are ordered by id ASC; keep the last saved win per (team, level).
        best[bk] = {"net": float(sc["net_time"]), "coins": int(sc["coins"])}

    # Per-level penalty and records
    level_out = []
    penalty: dict[int, float] = {}
    for lv in levels:
        lid = int(lv["id"])
        author_k = key(lv["author"])
        clears = [(v["net"], k) for (k, l), v in best.items() if l == lid and k != author_k]
        slowest = max((n for n, _ in clears), default=0.0)
        penalty[lid] = max(PENALTY_SEC, slowest + PENALTY_MARGIN_SEC)
        fastest = min(clears, default=None)
        level_out.append({
            "id": lid,
            "title": lv["title"],
            "author": names.get(author_k, lv["author"]),
            "plays": lv["plays"],
            "best_net_time": fastest[0] if fastest else None,
            "best_team": names.get(fastest[1]) if fastest else None,
            "cleared_by": len(clears),
        })

    teams = []
    for k, display in names.items():
        total = 0.0
        cleared = 0
        coins = 0
        rivals = 0
        for lv in levels:
            lid = int(lv["id"])
            if key(lv["author"]) == k:
                continue
            rivals += 1
            b = best.get((k, lid))
            if b is not None:
                cleared += 1
                coins += b["coins"]
                total += min(b["net"], penalty[lid])
            else:
                total += penalty[lid]
        published = sum(1 for lv in levels if key(lv["author"]) == k)
        teams.append({
            "team": display,
            "total_time": round(total, 2),
            "cleared": cleared,
            "rivals": rivals,
            "coins": coins,
            "published": published,
        })
    teams.sort(key=lambda t: (t["total_time"], -t["cleared"], t["team"].lower()))
    for i, t in enumerate(teams):
        t["rank"] = i + 1

    # Recent clears on rival levels, newest first; "record" = new best on that level.
    level_by_id = {int(lv["id"]): lv for lv in levels}
    best_so_far: dict[int, float] = {}
    feed = []
    now_dt = datetime.now(timezone.utc)
    for sc in scores:
        lid = int(sc["level_id"])
        lv = level_by_id.get(lid)
        if lv is None or _team_key(sc["player"]) == key(lv["author"]):
            continue
        net = float(sc["net_time"])
        record = lid not in best_so_far or net < best_so_far[lid]
        if record:
            best_so_far[lid] = net
        try:
            ago = (now_dt - datetime.fromisoformat(str(sc["created_at"]))).total_seconds()
        except ValueError:
            ago = None
        feed.append({
            "id": int(sc["id"]), "team": names.get(_team_key(sc["player"]), sc["player"]),
            "level": lv["title"], "author": lv["author"], "net": net,
            "coins": int(sc["coins"]), "record": record, "ago": ago,
        })
    feed.reverse()
    return {
        "session": code, "penalty_sec": PENALTY_SEC, "teams": teams, "levels": level_out,
        "feed": feed[:12], "live": _live_players(code),
    }


@app.post("/sessions/{code}/reveal")
def reveal_session(code: str):
    c = _norm_code(code)
    if not c:
        raise HTTPException(status_code=400, detail="Missing session code")
    with get_db() as conn:
        _register_session(conn, c)
        _exec(conn, "UPDATE sessions SET revealed = 1 WHERE code = ?", (c,))
    return {"ok": True, "session_code": c, "revealed": True}


@app.get("/display", response_class=HTMLResponse)
def projector_display(session: str = ""):
    # Projector page: /display?session=CODE (asks for a code when missing).
    code = _norm_code(session)
    if code:
        with get_db() as conn:
            _register_session(conn, code)
    with open(os.path.join(BASE_DIR, "display.html"), encoding="utf-8") as f:
        return f.read()


# Serve gzip copies of the big game files (made by the Dockerfile at deploy
# time). index.wasm drops from ~37.7 MB to ~9.4 MB, so phones load ~4x faster.
_PRECOMPRESSED = (
    ("index.wasm", "application/wasm"),
    ("index.pck", "application/octet-stream"),
    ("index.js", "application/javascript"),
)


def _precompressed_route(filename: str, media_type: str):
    from fastapi import Request
    from fastapi.responses import FileResponse, Response

    async def handler(request: Request):
        raw = os.path.join(WEB_DIR, filename)
        gz = raw + ".gz"
        use_gz = os.path.exists(gz) and "gzip" in request.headers.get("accept-encoding", "")
        path = gz if use_gz else raw
        if not os.path.exists(path):
            raise HTTPException(status_code=404)
        st = os.stat(path)
        etag = '"%x-%x%s"' % (int(st.st_mtime), st.st_size, "-gz" if use_gz else "")
        headers = {"ETag": etag, "Vary": "Accept-Encoding"}
        if request.headers.get("if-none-match") == etag:
            return Response(status_code=304, headers=headers)
        if use_gz:
            headers["Content-Encoding"] = "gzip"
        return FileResponse(path, media_type=media_type, headers=headers)

    return handler


for _name, _type in _PRECOMPRESSED:
    app.add_api_route("/" + _name, _precompressed_route(_name, _type), methods=["GET", "HEAD"], include_in_schema=False)


if os.path.isdir(WEB_DIR):
    app.mount("/", StaticFiles(directory=WEB_DIR, html=True), name="web")


if __name__ == "__main__":
    import uvicorn

    port = int(os.environ.get("PORT", "8000"))
    uvicorn.run(app, host="0.0.0.0", port=port)
