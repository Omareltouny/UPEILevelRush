import json
import os
import sqlite3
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


init_db()


class PublishLevelRequest(BaseModel):
    title: str = Field(min_length=1, max_length=48)
    author: str = Field(min_length=1, max_length=32)
    theme: int = Field(default=0, ge=0, le=2)
    coin_count: int = Field(default=0, ge=0, le=3)
    data: dict[str, Any]


class SubmitScoreRequest(BaseModel):
    player: str = Field(min_length=1, max_length=32)
    raw_time: float = Field(ge=0.0)
    coins: int = Field(ge=0, le=3)
    total_coins: int = Field(ge=0, le=3)
    net_time: float = Field(ge=0.0)


@app.get("/health")
def health():
    return {"ok": True, "storage": "postgres" if USE_PG else "sqlite"}


@app.get("/levels")
def list_levels():
    with get_db() as conn:
        rows = _exec(
            conn,
            """
            SELECT l.id, l.title, l.author, l.theme, l.coin_count, l.plays, l.created_at,
                   (SELECT s.net_time FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_net_time,
                   (SELECT s.player FROM scores s WHERE s.level_id = l.id ORDER BY s.net_time ASC, s.raw_time ASC LIMIT 1) AS best_player
            FROM levels l
            ORDER BY l.id DESC
            LIMIT 100
            """,
        ).fetchall()
        return {"levels": [dict(r) for r in rows]}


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
            "data": json.loads(row["data_json"]),
        }


@app.post("/levels")
def publish_level(req: PublishLevelRequest):
    now = datetime.now(timezone.utc).isoformat()
    with get_db() as conn:
        if USE_PG:
            row = _exec(
                conn,
                """
                INSERT INTO levels (title, author, theme, coin_count, plays, data_json, created_at)
                VALUES (?, ?, ?, ?, 0, ?, ?)
                RETURNING id
                """,
                (req.title.strip(), req.author.strip(), req.theme, req.coin_count, json.dumps(req.data), now),
            ).fetchone()
            new_id = row["id"]
        else:
            cur = _exec(
                conn,
                """
                INSERT INTO levels (title, author, theme, coin_count, plays, data_json, created_at)
                VALUES (?, ?, ?, ?, 0, ?, ?)
                """,
                (req.title.strip(), req.author.strip(), req.theme, req.coin_count, json.dumps(req.data), now),
            )
            new_id = cur.lastrowid
        return {
            "id": new_id,
            "title": req.title.strip(),
            "author": req.author.strip(),
            "theme": req.theme,
            "coin_count": req.coin_count,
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
        exists = _exec(conn, "SELECT 1 FROM levels WHERE id = ?", (level_id,)).fetchone()
        if exists is None:
            raise HTTPException(status_code=404, detail="Level not found")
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


@app.get("/display", response_class=HTMLResponse)
def projector_display():
    return """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>Level Rush — Live Workshop Leaderboard</title>
<style>
  body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #10172a; color: #f8fafc; padding: 28px; }
  h1 { margin: 0 0 6px; font-size: 34px; color: #ffec27; }
  .sub { color: #94a3b8; margin-bottom: 24px; font-size: 16px; }
  .grid { display: grid; grid-template-columns: 1.2fr 1fr; gap: 24px; }
  .card { background: #1e293b; border: 2px solid #334155; border-radius: 12px; padding: 20px; }
  h2 { margin: 0 0 14px; font-size: 22px; color: #29adff; }
  table { width: 100%; border-collapse: collapse; font-size: 18px; }
  th, td { text-align: left; padding: 10px 8px; border-bottom: 1px solid #334155; }
  th { color: #94a3b8; font-size: 14px; text-transform: uppercase; }
  tr.top1 td { color: #ffec27; font-weight: 700; }
  tr.top2 td { color: #e2e8f0; font-weight: 600; }
  tr.top3 td { color: #ffa300; font-weight: 600; }
  @media (max-width: 900px) { .grid { grid-template-columns: 1fr; } }
</style>
</head>
<body>
  <h1>LEVEL RUSH — LIVE TEAM SCOREBOARD</h1>
  <div class="sub">Auto-updates every 3 seconds • Play on your phone at <span id="playUrl"></span></div>
  <div class="grid">
    <div class="card">
      <h2>Team Standings</h2>
      <table>
        <thead><tr><th>#</th><th>Team</th><th>Cleared</th><th>Coins</th><th>Net Time</th><th>Published</th></tr></thead>
        <tbody id="teams"></tbody>
      </table>
    </div>
    <div class="card">
      <h2>Level Records</h2>
      <table>
        <thead><tr><th>Level</th><th>Creator</th><th>Best Net</th><th>Holder</th></tr></thead>
        <tbody id="levels"></tbody>
      </table>
    </div>
  </div>
<script>
document.getElementById("playUrl").textContent = window.location.origin;
function fmt(sec) {
  if (sec === null || sec === undefined) return "—";
  const cs = Math.floor(sec * 100);
  const m = String(Math.floor(cs / 6000)).padStart(2, "0");
  const s = String(Math.floor((cs / 100) % 60)).padStart(2, "0");
  const c = String(cs % 100).padStart(2, "0");
  return `${m}:${s}.${c}`;
}
async function refresh() {
  try {
    const res = await fetch("/leaderboard/teams");
    const data = await res.json();
    const tb = document.getElementById("teams");
    tb.innerHTML = (data.teams || []).map((t, i) => {
      const cls = i === 0 ? "top1" : i === 1 ? "top2" : i === 2 ? "top3" : "";
      return `<tr class="${cls}"><td>#${i+1}</td><td>${t.team}</td><td>${t.cleared}</td><td>${t.coins}</td><td>${t.cleared ? fmt(t.total_net) : "—"}</td><td>${t.published}</td></tr>`;
    }).join("") || '<tr><td colspan="6">Waiting for teams...</td></tr>';
    const lb = document.getElementById("levels");
    lb.innerHTML = (data.levels || []).map(l =>
      `<tr><td>${l.title}</td><td>${l.author}</td><td>${fmt(l.best_net_time)}</td><td>${l.best_player || "—"}</td></tr>`
    ).join("") || '<tr><td colspan="4">No levels published yet</td></tr>';
  } catch (e) {}
}
refresh();
setInterval(refresh, 3000);
</script>
</body>
</html>"""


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
