# Level Rush — Agent Handoff

## 1. Project Overview
**Level Rush** is a Godot 4.6.3 (`GL Compatibility`, pure GDScript, procedural `_draw()` visuals — zero external art/audio assets) 2D platformer + level editor built for **university workshop competitions**.

- **Core Workshop Loop (No Login Required):**
  1. Students open the live web URL on their phones (or run the Windows `.exe`), build a 3-screen level, beat it once to verify it's possible, and click **Publish** with a Level Title and Team Name.
  2. Teams **Browse** and play rival teams' published levels. Clearing a level submits `Raw Time`, `Coins (0–3)`, and `Net Time` (`Time - 3.0s * Coins`, kept internal — **never** display the formula in UI) to the level's **Leaderboard**.
  3. A separate projector/TV screen opens `/display` on the server, showing an auto-refreshing (every 3s) **Live Team Scoreboard** and **Level Records**.

- **Hosting & Repo:**
  - Local path: `C:\Users\omare\Desktop\GameWS\LevelRush_Demo`
  - GitHub remote: `https://github.com/Omareltouny/UPEILevelRush.git` (branch `main`)
  - Live Render URL: `https://upeilevelrush.onrender.com` (`Dockerfile`, free tier)
  - Persistent DB: **Neon Postgres** via `DATABASE_URL` env var on Render (falls back to local SQLite `server/server.db` when `DATABASE_URL` is unset).
  - Note: Always commit `export/web/` via `git push` (not GitHub web upload) because `export/web/index.wasm` is ~37.7 MB (above GitHub's 25 MB browser upload limit).

---

## 2. Tech & Build Commands
- **Godot Executable:** `C:\Users\omare\Desktop\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe`
- **Headless Verify:**
  ```powershell
  & "C:\Users\omare\Desktop\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe" --headless --path "C:\Users\omare\Desktop\GameWS\LevelRush_Demo" --quit
  ```
- **Re-export Web & Windows:**
  ```powershell
  & "C:\Users\omare\Desktop\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe" --headless --path "C:\Users\omare\Desktop\GameWS\LevelRush_Demo" --export-release "Web" "export/web/index.html"
  & "C:\Users\omare\Desktop\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe" --headless --path "C:\Users\omare\Desktop\GameWS\LevelRush_Demo" --export-release "Windows Desktop" "export/windows/LevelRush_Demo.exe"
  ```
  *(If you add a new `class_name`, run `--headless --editor --quit` once first to refresh `.godot/global_script_class_cache.cfg`.)*
- **Run Server Locally:**
  ```powershell
  cd C:\Users\omare\Desktop\GameWS\LevelRush_Demo\server
  pip install -r requirements.txt
  python server.py
  ```

---

## 3. Architecture & File Map
- **`project.godot`**: `1280×720` base, `stretch/mode="canvas_items"`, `stretch/aspect="expand"`, `gl_compatibility`.
- **`main.tscn`**: Root `Main` (`scripts/game.gd`), `Level` (`scripts/level.gd`, `position = Vector2(0, 92)`), `UI` (`scripts/ui.gd`), `Camera2D`.
- **`scripts/level.gd` (`class_name Level`)**:
  - `120 × 20` grid (`TILE_SIZE = 32`, `WORLD_WIDTH = 3840`, `WORLD_HEIGHT = 640` — 3 screens wide with subtle dividers at tiles 40 and 80).
  - `enum Tile`: `EMPTY`, `GROUND`, `SPIKES`, `SPRING`, `FLAG`, `START`, `CRUMBLE`, `MOVER`, `ICE`, `SWITCH`, `GATE`, `COIN` (max `3` per level), `WALKER`, `FLYER`.
  - `enum LevelTheme`: `MEADOW`, `ICE_CAVE`, `FACTORY` (avoid naming an enum `Theme` — shadows Godot's native `Theme`).
  - Inner physics classes: `CrumblePlatform`, `MovingPlatform` (`AnimatableBody2D`), `SwitchTile`, `GateTile`, `CoinTile`, `WalkerEnemy` (rides movers, speeds up on ice, stompable), `FlyerEnemy`.
  - `push_undo()` / `undo()` (max 30 snapshots), `serialize_to_dict()` / `load_from_dict()`.
- **`scripts/player.gd` (`class_name Player`)**:
  - `CharacterBody2D` (`24×28`), `GRAVITY = 1800`, `RUN_SPEED = 260`, `ACCEL = 2600`, `FRICTION = 2800`, `ICE_ACCEL = 450`, `ICE_FRICTION = 180`, `COYOTE_TIME = 0.08`, `JUMP_BUFFER_TIME = 0.10`, `SPRING_TILES = 7.0`.
  - Supports keyboard + `touch_left` / `touch_right` / `touch_jump`, `die()`, and `bounce_stomp()`.
- **`scripts/ui.gd` (`class_name GameUI`)**:
  - Dynamic `get_tree().root.content_scale_factor` (`~2.67` portrait, `1.65` phone landscape, `1.0` desktop) + `_set_mobile_layout(mobile)`.
  - Mobile layout: 4-button top bar (`PLAY`, `Tool:Paint/Erase/Pan`, `Undo`, `Menu`) + bottom swipeable tile palette (`MOUSE_FILTER_PASS` + `SCROLL_MODE_SHOW_NEVER`) + `Workshop Menu` popup with top-right `X`.
  - Play mode touch pads: `Control`-based `_pad_left`, `_pad_right`, `_pad_jump`, `_pad_retry` handled in `_input()` via `InputEventScreenTouch` / `InputEventScreenDrag` (+18 px hitboxes, 28 px edge margins).
  - `FlagIndicator` pins a green arrow to the screen edge when the Flag is off-screen.
- **`scripts/game.gd`**:
  - Mode switching, Cinema Intro pan (`0.5s` hold on Flag + `1.4s` pan to Start, skippable), dynamic Play camera (`1.35×` zoom, `1.55×` on win, `4.5` lerp), Editor camera (`Zoom: 1x/1.5x/2x`, 2D pan, `push_undo`), `is_verified_clear` beat-to-publish gate, `user://progress.json`, `user://achievements.json`.
- **`scripts/online_client.gd` (`class_name OnlineClient`)**:
  - Uses `window.location.origin` on Web, `server_url.txt` next to `.exe` on Desktop, or `http://127.0.0.1:8000` fallback.
- **`server/server.py`**:
  - FastAPI + `psycopg` (Postgres) / `sqlite3` fallback.
  - Routes: `GET /health`, `GET /levels`, `GET /levels/{id}`, `POST /levels`, `GET /levels/{id}/scores`, `POST /levels/{id}/scores`, `GET /leaderboard/teams`, `GET /display`, and `StaticFiles` at `/` serving `export/web/`.

---

## 4. User Preferences & Constraints
- **Competition focus, NOT casual retention:** Stars (`★☆☆`) were explicitly rejected and removed. Keep scoring purely competitive (`Time`, `Coins 0/3`, `Net Time`, `Leaderboard`, `Achievements`).
- **Do NOT display the score equation** in the UI (`Net Time` is computed silently).
- **No login** for students/teams.
- **No coins > 3** and **no checkpoints**.
- **Design/confirm before big multi-file changes** if the user asks to plan first.

---

## 5. Known Issues & Next Improvements
1. **Verify latest mobile build on iPhone Safari (`upeilevelrush.onrender.com`):**
   - Confirm touch-drag scrolling works smoothly on the bottom palette and `Workshop Menu` (if `ScrollContainer` still resists finger drag on Web, add explicit vertical drag-scroll handling in `_input()` or `scroll_vertical` delta).
2. ~~Top-right `X` on `_load_popup`, `_browse_popup`, `_board_popup`~~ **DONE (2026-12-10):** `_add_close_header()` in `ui.gd` wraps each title in a header row with an `X`; bottom `Close` buttons removed.
3. ~~Mobile landscape edit space~~ **DONE:** in phone landscape `_set_mobile_layout()` slims the top bar to `48 px` (buttons `38 px`) and the bottom palette to `48 px` (tiles `36 px`); portrait unchanged (`56`/`74`). `get_top_bar_height()` now returns `_mobile_bar_h`; new `get_bottom_bar_height()`.
4. ~~Two-finger pan / pinch zoom~~ **DONE:** `game.gd::_input()` tracks `InputEventScreenTouch/Drag`. A second finger cancels (undoes) the one-finger paint stroke, then the midpoint pans and the pinch zooms about the fingers (`EDIT_ZOOM_MIN 0.6` – `EDIT_ZOOM_MAX 2.5`). Emulated mouse events are ignored while `_multi_touch` is true. Verified with a headless touch-injection test; still needs a real-phone check.
5. **Workshop Session Reset / Room Codes (Optional):**
   - Add an optional `session_code` filter or admin clear endpoint on `server/server.py` so different classes/workshops can keep separate scoreboards on `/display`.
6. **Windows `.exe` Sync:**
   - `export/windows/LevelRush_Demo.exe` was exported prior to the very last mobile `ui.gd`/`level.gd`/`game.gd` polish commit; re-export Windows Desktop if distributing a fresh `.exe`.
7. **Source not in git:** `git ls-files` shows only `Dockerfile`, `render.yaml`, `server/` and `export/web/` — `scripts/`, `main.tscn`, `project.godot`, `export_presets.cfg` are untracked. Commit them (and add `.godot/` + `server/__pycache__/` to `.gitignore`) so the source is backed up.
8. `_backup_pre_claude/` (has `.gdignore`) holds the pre-2026-12-10 scripts; delete once the changes are confirmed.

## 6. White screen on iPhone (solved 2026-12-10)
- Cause: the phone kept a cached `index.html` whose `GODOT_CONFIG.fileSizes` named the *old* `index.pck` size while the server sent the new pck → white screen on the plain URL only (any `?query` URL fetched a fresh page and worked).
- Fix: `server.py` middleware `no_stale_game_files` sends `Cache-Control: no-cache` on every response (browsers revalidate; unchanged files return 304).
- Juice (`scripts/juice.gd`, no class_name, created by `game.gd` via preload) is on everywhere. Troubleshooting switches: `?off=music,sfx,fx,bar`.
- The earlier popup X / landscape slim bars / pinch-zoom are still behind `?on=x,landscape,pinch` (`GameUI.feature_on`). They were probably never broken (same cache issue) and can be turned on by default.

## 7. Workshop sessions + teaching mode (added 2026-12-10)
- **Session codes:** `levels.session_code` (auto-migrated on SQLite/Postgres). Teams join once in-game (Menu > Team & Session, or desktop Team button); saved in `user://team.json`. Publish is locked to the team name; Browse lists only the session; clearing a rival level auto-submits the score under the team name.
- **Ranking:** `GET /sessions/{code}/standings` = sum of a team's best net time on every *rival* level of the session; an unbeaten rival level counts `max(60 s, slowest clear + 10 s)`; lowest total wins. Projector: `/display?session=CODE` (asks for a code if missing; names are HTML-escaped). Page lives in `server/display.html`.
- **Teaching (Mario 4-step / Kishotenketsu):** `scripts/lessons.gd` builds two example levels (Springs, Enemies) in 4 zones of 30 tiles with captions; Menu > Example Level. Menu > 4-Step Guide toggles the zone overlay for any level; in play a banner announces each step. Both examples verified beatable by a bot at the default 3-tile jump.
- Menu button is now visible on desktop too (lessons/guide live there).

## 8. Design budget (added 2026-12-10)
- Every level has `Level.BUDGET = 100` points; costs in `Level.TILE_COST` (Spikes 2, Spring 4, Crumble 2, Mover 6, Ice 1, Switch 4, Gate 2, Walker 7, Flyer 15; Ground/Flag/Start/Coin free, coins still max 3). `place_tile` refuses tiles the budget can't cover (`budget_exceeded`), swaps to cheaper tiles are always allowed, Undo/erase refund. Palette shows costs + "Budget N left"; unaffordable tiles fade. Publishing an over-budget level is blocked (client side only; server does not check).
- Example levels fit the budget: Springs 50, Enemies 94, Final Test 78. The built-in demo level uses 87.
- Menu > New Empty Level: floor + Start + Flag, 0 points used (Undo restores the previous level).

## 9. Live competition board (added 2026-12-11, faculty request)
- One level per team per session: publishing again replaces the team's level; once another team has a score on it, it is locked (HTTP 409, message shown in-game).
- `POST /sessions/{code}/activity` {team, level_id, event: start|ping|death|clear|quit}: the game reports runs on RIVAL levels (start on PLAY, death, clear, quit on leaving play, ping every 8 s). Kept in memory (`_LIVE`), so a server restart only clears the "Now Playing" panel.
- `/sessions/{code}/standings` now also returns `live` (now playing, falls, timer) and `feed` (recent clears, `record` = new best on that level).
- `/display?session=CODE`: refreshes every 1.2 s; ranking rows slide on rank changes with ▲/▼ and flash when a team improves; Now Playing panel; Latest Clears feed; NEW RECORD / NEW LEADER pop-ups; "Reveal winner" button (or press W) → 3-2-1 countdown + top-3 podium with confetti (Esc closes).
- Rehearsed with the real server + game: 4 teams, republish/lock, live panel, penalties, final ranking all correct.

## 10. Dec 13 Updates (`97ff677`..`315d956`)
- **Multiple Auto-Numbered Levels per Team (`d7970ae`):** Teams can now publish multiple levels in the same session (`_make_auto_level_name(team)` in `game.gd`) instead of replacing/locking after 1 level (`server.py`).
- **Rondo Mode (`315d956`):** Sequential gauntlet (`_rondo_queue`) in `game.gd` that fetches all rival levels in the active session and automatically advances through them one by one on clear (`Rondo 1/N`, `Next in Rondo`, `Rondo complete!`).
- **Own-Level Board & Leaderboard Fixes (`97ff677`, `315d956`):** Fixed leaderboard popup and added ability to view the leaderboard (`Board`) for your own published level too.
- **UI & Projector Polish (`97ff677`, `315d956`):** Added drag-and-drop editing, session dropdown, team filter, mobile UI improvements, and prominent **Reveal Winner** + **Session Code** display on `server/display.html`.
- **Windows `.exe` Synced:** Re-exported `export/windows/LevelRush_Demo.exe` to match the Dec 13 Web build.
