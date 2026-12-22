extends Node
class_name OnlineClient

const DEFAULT_SERVER_URL := "http://127.0.0.1:8000"

signal levels_fetched(levels: Array)
signal sessions_fetched(sessions: Array)
signal team_validated(ok: bool, message: String)
signal level_loaded(level_info: Dictionary)
signal level_published(ok: bool, info: Dictionary)
signal scores_fetched(level_id: int, scores: Array)
signal score_submitted(level_id: int, scores: Array)
signal request_failed(message: String)

var server_url := DEFAULT_SERVER_URL


func _ready() -> void:
	if OS.has_feature("web"):
		var origin: Variant = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and not origin.is_empty() and not origin.begins_with("file:"):
			server_url = origin.trim_suffix("/")
	elif not OS.has_feature("editor"):
		var exe_cfg := OS.get_executable_path().get_base_dir().path_join("server_url.txt")
		if FileAccess.file_exists(exe_cfg):
			var ef := FileAccess.open(exe_cfg, FileAccess.READ)
			if ef != null:
				var url := ef.get_as_text().strip_edges()
				ef.close()
				if not url.is_empty():
					server_url = url.trim_suffix("/")
	if FileAccess.file_exists("user://server_url.txt"):
		var f := FileAccess.open("user://server_url.txt", FileAccess.READ)
		if f != null:
			var custom := f.get_as_text().strip_edges()
			f.close()
			if not custom.is_empty():
				server_url = custom.trim_suffix("/")


func fetch_sessions() -> void:
	_send_json_request(HTTPClient.METHOD_GET, "/sessions", {}, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			sessions_fetched.emit(data.get("sessions", []))
		else:
			sessions_fetched.emit([])
	)


func validate_team(team_name: String) -> void:
	_send_json_request(HTTPClient.METHOD_POST, "/validate_team", {"team": team_name}, func(ok: bool, data: Variant):
		if ok:
			team_validated.emit(true, "")
		else:
			var msg := "Please choose an appropriate team name."
			if data is Dictionary and data.has("detail"):
				msg = str(data.get("detail"))
			team_validated.emit(false, msg)
	)


var last_session_revealed := false


func fetch_levels(session_code: String = "") -> void:
	var path := "/levels" if session_code.is_empty() else "/levels?session=%s" % session_code.uri_encode()
	_send_json_request(HTTPClient.METHOD_GET, path, {}, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			last_session_revealed = bool(data.get("revealed", false))
			levels_fetched.emit(data.get("levels", []))
		else:
			request_failed.emit("Could not reach community server")
	)


func fetch_level(level_id: int) -> void:
	_send_json_request(HTTPClient.METHOD_GET, "/levels/%d" % level_id, {}, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			level_loaded.emit(data)
		else:
			request_failed.emit("Failed to load online level")
	)


func publish_level(title: String, author: String, theme: int, coin_count: int, level_data: Dictionary, session_code: String = "") -> void:
	var payload := {
		"title": title,
		"author": author,
		"theme": theme,
		"coin_count": coin_count,
		"session_code": session_code,
		"data": level_data,
	}
	_send_json_request(HTTPClient.METHOD_POST, "/levels", payload, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			level_published.emit(true, data)
		else:
			level_published.emit(false, data if data is Dictionary else {})
	)


func fetch_scores(level_id: int) -> void:
	_send_json_request(HTTPClient.METHOD_GET, "/levels/%d/scores" % level_id, {}, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			scores_fetched.emit(level_id, data.get("scores", []))
		else:
			request_failed.emit("Could not load leaderboard")
	)


func submit_score(level_id: int, player_name: String, raw_time: float, coins: int, total_coins: int, net_time: float) -> void:
	var payload := {
		"player": player_name,
		"raw_time": raw_time,
		"coins": coins,
		"total_coins": total_coins,
		"net_time": net_time,
	}
	_send_json_request(HTTPClient.METHOD_POST, "/levels/%d/scores" % level_id, payload, func(ok: bool, data: Variant):
		if ok and data is Dictionary:
			score_submitted.emit(level_id, data.get("scores", []))
		else:
			var msg := "Could not submit score"
			if data is Dictionary and data.has("detail"):
				msg = str(data.get("detail"))
			request_failed.emit(msg)
	)


# Live "now playing" updates for the projector. Fire and forget.
func send_activity(session_code: String, team: String, level_id: int, event: String) -> void:
	if session_code.is_empty() or team.is_empty() or level_id <= 0:
		return
	var payload := {"team": team, "level_id": level_id, "event": event}
	_send_json_request(HTTPClient.METHOD_POST, "/sessions/%s/activity" % session_code.uri_encode(), payload, func(_ok: bool, _data: Variant): pass)


func _send_json_request(method: HTTPClient.Method, path: String, payload: Dictionary, callback: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			# Pass the server's error message along (e.g. a locked level).
			var err_body: Variant = JSON.parse_string(body.get_string_from_utf8()) if body.size() > 0 else null
			callback.call(false, err_body)
			return
		var text := body.get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(text)
		callback.call(true, parsed)
	)
	var url := server_url + path
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := OK
	if method == HTTPClient.METHOD_GET:
		err = req.request(url, headers, HTTPClient.METHOD_GET)
	else:
		err = req.request(url, headers, method, JSON.stringify(payload))
	if err != OK:
		req.queue_free()
		callback.call(false, null)
