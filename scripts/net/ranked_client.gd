extends RefCounted

## The match whose word it is goes along (a job of _jobs: `room`, `begun`, ...).
signal resolved(result: Dictionary, game: Dictionary)
## The server has a 无尽试炼 score now: what ask_trials() was given.
signal trial_taken(score: Dictionary)

const Lobby = preload("res://scripts/net/lobby_client.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
enum { PROFILE_GET = 33, MATCH_BEGIN, MATCH_HEARTBEAT, MATCH_FINISH, MATCH_LEAVE, MATCH_STATUS, LEADERBOARD_GET, TRIAL }
const BOARDS := ["rating", "wins", "games", "rate", "streak"]
const BOARD_SIZE := 10
const TRIALS := {"team": 1, "solo": 2}
const REQUEST_MS := 3500
## One in-flight registration and one final report, plus a small frame margin.
const EXIT_GRACE_MS := REQUEST_MS * 2 + 500
enum { QUIT_MATCH, LOST_PEER, DESYNC }
## A player without a counted match yet (未定级), where its points would stand (ratings_of()).
const UNRANKED := -1
## How often a room's standing is asked for again when the server does not answer, and how far apart.
const LOOK_TRIES := 3
const LOOK_MS := 1500.0
## The two in a match reach the select screen a moment apart, and the server says their points once
## both are in: whoever came first asks again after WAITING_MS until then, for its first
## WAITING_TRIES requests, and every 5 s from there.
const WAITING_MS := 1500.0
const WAITING_TRIES := 8
const EMPTY := {"games": 0, "wins": 0, "losses": 0, "quits": 0, "drops": 0, "rating": 1000, "peak": 1000, "recent": []}

var stats := EMPTY.duplicate(true)
var state := "未注册"
## Only the open leaderboard owns this snapshot. Never write it to the private profile cache.
var boards := {}
var board_state := "idle"
## 无尽试炼's boards as the server last told them, {"team": {"rows", "mine"}, "solo": ...}, and how they
## stand: "idle", "waiting" (the player signs in first), "loading", "ready" or "failed". They stay up
## to date with the scores sent, so a page closing does not drop them.
var trials := {}
var trial_state := "idle"
## The game's own ladder: what the server tells of an older one is not kept.
var trial_revision := 0
var _trial_jobs: Array[Dictionary] = []
## Nonempty while a match may count. A room's standing is only a preview.
## BEGIN confirms it (begun) or resolves it as unranked, clearing active.
var active := {}
var last_game := {}
var standing := {}
var _look := {}
var _server := ""
var _player := 0
var _profile: RefCounted
var _key := PackedByteArray()
var _cache := ""
var _refresh := false
var _suspension_notice := Callable()
var _jobs: Array[Dictionary] = []
var _connection: Lobby
var _heartbeat: Lobby
var _job := {}
var _kind := 0
var _deadline := 0.0

func bind(profile: RefCounted, server: String) -> void:
	_profile = profile
	if _player == profile.id and _key == profile.key and server == _server:
		return
	close()
	_player = profile.id
	_key = profile.key
	_server = server
	active = {}
	last_game = {}
	standing = {}
	_look = {}
	_jobs.clear()
	trials = {}
	trial_state = "idle"
	stats = EMPTY.duplicate(true)
	_cache = ""
	state = "未注册"
	if _player <= 0 or _key.size() != Packets.USER_KEY or profile.legacy_key:
		return
	state = "同步失败"
	if not profile.path.is_empty():
		var stamp := ("%s/%d/%s" % [server, _player, _key.hex_encode()]).sha256_text()
		_cache = profile.path + ".rank-" + stamp.left(20)
		if FileAccess.file_exists(_cache):
			var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_cache))
			if _valid(saved):
				stats = saved
				state = "离线缓存"

func refresh(on_suspension := Callable()) -> void:
	if _player > 0 and not _server.is_empty() and state != "未注册":
		if on_suspension.is_valid():
			_suspension_notice = on_suspension
		_refresh = true
		state = "正在同步…"

func refresh_boards() -> void:
	board_state = "loading" if state != "未注册" and not _server.is_empty() else "failed"

func ask_trials(revision: int, format: String = "", score: Dictionary = {}) -> void:
	if state == "未注册" or _server.is_empty():
		trial_state = "failed"
		return
	var job := {"invite": revision, "format": format}
	if not score.is_empty():
		job.merge({"nonce": TRIALS[format], "game": int(score.stages), "seq": int(score.retries), "value": int(score.ticks)})
	# The same question twice is one.
	if not _trial_jobs.has(job) and not (_connection != null and _kind == TRIAL and _job == job):
		_trial_jobs.append(job)
	trial_state = "loading"

static func valid_trials(data: Dictionary) -> bool:
	for key: String in TRIALS:
		var board: Variant = data.get(key)
		if not board is Dictionary or not board.get("rows") is Array or board.rows.size() > BOARD_SIZE:
			return false
		for row: Variant in board.rows:
			if not row is Dictionary or not row.get("name") is String or row.name.is_empty() or row.name.length() > Packets.NAME_CHARS \
					or not _whole(row.get("id"), 1) or not _valid_trial(row):
				return false
		if not board.has("mine") or (board.mine != null and not (board.mine is Dictionary and _whole(board.mine.get("place"), 1) and _valid_trial(board.mine))):
			return false
	return true

static func _valid_trial(row: Dictionary) -> bool:
	return _whole(row.get("stages"), 1) and _whole(row.get("retries"), 0) and _whole(row.get("ticks"), 1)

static func _whole(value: Variant, least: int) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(value) and value >= least and int(value) == value

func clear_boards() -> void:
	if _connection != null and _kind == LEADERBOARD_GET:
		_connection.close()
		_connection = null
	boards = {}
	board_state = "idle"

static func valid_boards(data: Dictionary) -> bool:
	for key: String in BOARDS:
		var rows: Variant = data.get(key)
		if not rows is Array or rows.size() > BOARD_SIZE:
			return false
		var metric := "streak" if key == "streak" else "wins"
		for row: Variant in rows:
			if not row is Dictionary or not row.get("name") is String or row.name.is_empty() or row.name.length() > Packets.NAME_CHARS:
				return false
			for field in ["id", "rating", "games", metric]:
				var value: Variant = row.get(field)
				if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or value < 0 or not is_finite(value) or int(value) != value:
					return false
			if row.id == 0 or row.games == 0 or row[metric] > row.games:
				return false
	return true

static func ratings_of(data: Dictionary) -> Array:
	var told: Variant = data.get("ratings")
	if not told is Array or told.size() != 2:
		return []
	var ratings := []
	for value: Variant in told:
		if value == null:
			ratings.append(UNRANKED)
		elif typeof(value) in [TYPE_FLOAT, TYPE_INT] and value >= 0 and value <= 99999:
			ratings.append(int(value))
		else:
			return []
	return ratings

func _valid(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(EMPTY.keys()) or not data.recent is Array or data.recent.size() > 10:
		return false
	for field in EMPTY:
		if field != "recent" and (typeof(data[field]) not in [TYPE_FLOAT, TYPE_INT] or data[field] < 0):
			return false
	for item: Variant in data.recent:
		if not item is Dictionary or not item.has_all(["ended", "reason", "won", "before", "after", "peer", "name"]):
			return false
	return true

## What names this session's two to the server: the invitation and the queue's nonce of a ladder
## match, the halves of the pair token in a room; {} when the server did not pair two of its players.
func ticket(session: Node) -> Dictionary:
	if session == null or session.relay == null or _player <= 0:
		return {}
	var link: RefCounted = session.relay
	if session.kind == "random":
		return {"invite": link.invite, "nonce": link.nonce} if link.matched and link.invite > 0 else {}
	if session.state != "joined" or not session.room_paired or session.peer_id <= 0 or session.peer_id == _player:
		return {}
	return {"invite": link.token.decode_u32(0), "nonce": link.token.decode_u32(4)}

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and a.get("invite") == b.get("invite") and a.get("nonce") == b.get("nonce")

func enter(session: Node) -> void:
	var with := ticket(session)
	if not active.is_empty() or with.is_empty():
		return
	var room: bool = session.kind != "random"
	var ordinal := 1
	if room:
		ordinal = session.match_id
	elif _same(with, last_game):
		ordinal = int(last_game.game) + 1
	active = {"invite": with.invite, "nonce": with.nonce, "game": ordinal, "seq": 0, "room": room,
		"begun": false, "report": 0, "value": 0, "sent": false, "due": 0.0, "result": {}}
	last_game = active
	if room:
		# It is asked for again once this match is settled.
		standing = {}
		_look = {}
	_jobs.append(active)
	tick()

## Asks how a room's two stand, for `standing`.
func look(session: Node) -> void:
	var with := ticket(session)
	if with.is_empty() or session.kind == "random":
		standing = {}
		_look = {}
		return
	if not _same(with, standing):
		standing = {}
	_look = {"invite": with.invite, "nonce": with.nonce, "tries": 0, "due": 0.0}

## How many of a room's coming matches count today (0 also while not known).
func left(session: Node) -> int:
	return int(standing.get("left", 0)) if _same(ticket(session), standing) else 0

## The last match entered, when it is the one this session plays or just played and the server may
## have a word on it; {} otherwise.
func game_of(session: Node) -> Dictionary:
	if not _same(ticket(session), last_game) or (last_game.get("room", false) and last_game.game != session.match_id):
		return {}
	return last_game

static func unheard(game: Dictionary) -> bool:
	return game.get("room", false) and not game.begun and game.get("result", {}).get("state") in ["void", "unknown"]

func finish(winner: int) -> void:
	_end(MATCH_FINISH, winner)

func leave(reason: int) -> void:
	_end(MATCH_LEAVE, reason)

func _end(kind: int, value: int) -> void:
	if active.is_empty():
		return
	active.report = kind
	active.value = value
	active.due = 0.0
	active.until = Time.get_ticks_msec() + 70000
	active = {}
	_close_heartbeat()
	# Never cancel a BEGIN or an earlier final report. A status poll can
	# be repeated and a profile refresh should include the new result.
	if _connection != null and _kind in [MATCH_HEARTBEAT, MATCH_STATUS, PROFILE_GET, LEADERBOARD_GET, TRIAL]:
		if _kind == PROFILE_GET:
			_refresh = true
		elif _job.has("tries"):
			_job.due = 0.0
		elif _kind == TRIAL:
			_trial_jobs.push_front(_job)
		_connection.close()
		_connection = null
		_job = {}
	tick()

func _close_heartbeat() -> void:
	if _heartbeat != null:
		_heartbeat.close()
		_heartbeat = null

func close() -> void:
	_close_heartbeat()
	clear_boards()
	if _connection != null:
		_connection.close()
		_connection = null
	_refresh = false
	_suspension_notice = Callable()
	_job = {}
	_trial_jobs.clear()
	if trial_state == "loading":
		trial_state = "failed"

func reporting() -> bool:
	for item in _jobs:
		if item.report != 0 and not item.sent:
			return true
	return false

func tick() -> void:
	var now := float(Time.get_ticks_msec())
	if _connection != null:
		_connection.tick(now)
		if _connection.phase not in ["done", "failed"]:
			return
		var data := _connection.rank_reply
		if _kind == MATCH_HEARTBEAT and data.get("keep") == true:
			_heartbeat = _connection
		_connection = null
		_receive(data, now)
		_job = {}
	var selected := {}
	for item in _jobs.duplicate():
		if item.report != 0 and now > item.until:
			_resolve(item, {"state": "unknown"})
		elif now >= item.due:
			if item.report != 0 and not item.sent:
				selected = item
				break
			if selected.is_empty() or (selected.sent and not item.sent):
				selected = item
	if not selected.is_empty():
		var kind := MATCH_HEARTBEAT
		if not selected.begun:
			kind = MATCH_BEGIN
		elif selected.report != 0:
			kind = MATCH_STATUS if selected.sent else int(selected.report)
		selected.seq += 1
		_send(kind, selected, now)
		return
	if not _look.is_empty() and now >= _look.due:
		_look.tries += 1
		_look.due = now + REQUEST_MS + LOOK_MS
		_send(MATCH_STATUS, _look, now)
		return
	if _refresh:
		_refresh = false
		_send(PROFILE_GET, {"value": _profile.avatar_code(), "notice": _suspension_notice}, now)
		_suspension_notice = Callable()
	elif board_state == "loading":
		_send(LEADERBOARD_GET, {}, now)
	elif not _trial_jobs.is_empty():
		_send(TRIAL, _trial_jobs.pop_front(), now)

func _send(kind: int, item: Dictionary, now: float) -> void:
	_kind = kind
	_job = item
	var body := Packets._head(kind)
	Packets._u32(body, _player)
	for field in ["invite", "nonce", "game", "seq"]:
		Packets._u32(body, int(item.get(field, 0)))
	# An old relay ignores the heartbeat value and sends no keep flag.
	var heartbeat := kind == MATCH_HEARTBEAT
	Packets._u32(body, 1 if heartbeat else int(item.get("value", 0)))
	body.append_array(Packets.mac_of(_key, body))
	if heartbeat and _heartbeat != null:
		_connection = _heartbeat
		_heartbeat = null
	else:
		_connection = Lobby.new(_server)
	_connection.timeout_ms = REQUEST_MS
	_deadline = now + 5000.0
	_connection.ladder(body, now, heartbeat)

func _receive(data: Dictionary, now: float) -> void:
	if _kind == LEADERBOARD_GET:
		boards = data if valid_boards(data) else {}
		board_state = "failed" if boards.is_empty() else "ready"
		return
	if _kind == TRIAL:
		if not valid_trials(data):
			# Nothing is lost: what was not taken stays marked so in the records.
			_trial_jobs.clear()
			trial_state = "failed"
			return
		if _job.invite == trial_revision:
			trials = data
		if _trial_jobs.is_empty():
			trial_state = "ready"
		if _job.has("game"):
			trial_taken.emit({"format": _job.format, "stages": _job.game, "retries": _job.seq, "ticks": _job.value})
		return
	if _kind == PROFILE_GET:
		if not _valid(data):
			state = "离线缓存" if not _cache.is_empty() and FileAccess.file_exists(_cache) else "同步失败"
			return
		# A live suspension belongs only to the request made after a rejected
		# queue attempt. Never restore a remaining duration from disk.
		var remaining: Variant = data.get("escape_seconds", 0)
		data.erase("escape_seconds")
		var notice: Callable = _job.get("notice", Callable())
		if notice.is_valid() and typeof(remaining) in [TYPE_FLOAT, TYPE_INT] and remaining >= 1 and remaining <= 86400:
			notice.call(int(remaining))
		stats = data
		state = "已同步"
		if not _cache.is_empty():
			var file := FileAccess.open(_cache, FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(data))
		return
	if _job.has("tries"):
		_looked(data, now)
		return
	match data.get("state", ""):
		"settled", "void", "unranked":
			_resolve(_job, data)
		"active", "pending", "waiting":
			_job.begun = true
			var ratings := ratings_of(data)
			if not ratings.is_empty():
				_job.ratings = ratings
			if _kind in [MATCH_LEAVE, MATCH_FINISH]:
				_job.sent = true
			if _job.report != 0:
				_job.due = now + 2000.0 if _job.sent else 0.0
			elif data.state == "waiting" and _job.seq <= WAITING_TRIES:
				_job.due = now + WAITING_MS
			else:
				_job.due = _deadline
		"missing":
			_job.begun = false
			_job.due = now + 1000.0
		_:
			_job.due = now + 1500.0

func _looked(data: Dictionary, now: float) -> void:
	if not is_same(_job, _look):
		return
	if data.is_empty() and _look.tries < LOOK_TRIES:
		_look.due = now + LOOK_MS
		return
	_look = {}
	standing = {}
	if data.get("state") == "room" and _whole(data.get("left"), 0) and data.get("reason") is String:
		standing = {"invite": _job.invite, "nonce": _job.nonce, "left": int(data.left), "reason": data.reason, "ratings": ratings_of(data)}

func _resolve(item: Dictionary, result: Dictionary) -> void:
	_jobs.erase(item)
	item.result = result
	if is_same(active, item):
		_close_heartbeat()
		active = {}
	refresh()
	resolved.emit(result, item)
