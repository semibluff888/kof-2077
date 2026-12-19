extends RefCounted
## One public feed per relay, ticked while a page that shows it is up (the lobby, 在线对战's way in;
## main.CHAT_SCREENS). Going from one to the other and building a page again keep the feed and the
## draft; a room and any other screen cancel both requests and drop the text.
signal changed
signal posted(text: String, reason: String)

const Client = preload("res://scripts/net/lobby_client.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
const POLL_MS := 1500.0
const BACKOFF_MS := 15000.0

var server := ""
var state := "offline"
var rows: Array[Dictionary] = []
var generation := 0
var blocked := {}
## What the player has typed and not sent: the pages that show the feed share it.
var draft := ""
var _blocks := ConfigFile.new()
var _path := ""
var _after := 0
var _next := 0.0
var _read: Client
var _write: Client
var _pending := ""

func enter(address: String, profile_path: String) -> void:
	var path := profile_path + ".chat" if not profile_path.is_empty() else ""
	if not address.is_empty() and address == server and path == _path:
		# The other page that shows it: the feed goes on (a server that did not answer is asked again).
		if state == "unavailable":
			_next = 0.0
		return
	leave()
	server = address
	state = "offline" if address.is_empty() else "loading"
	if _path != path:
		_path = path
		_blocks.clear()
		if not path.is_empty() and FileAccess.file_exists(path):
			_blocks.load(path)
	var saved: Variant = _blocks.get_value("blocked", address.sha256_text(), {})
	blocked = saved if saved is Dictionary else {}

func leave() -> void:
	if _read != null:
		_read.close()
	if _write != null:
		_write.close()
	_read = null
	_write = null
	_pending = ""
	draft = ""
	server = ""
	state = "offline"
	_next = 0.0
	_after = 0
	generation = 0
	rows.clear()

func block(player: int, nickname: String) -> Error:
	if nickname.is_empty():
		blocked.erase(player)
	else:
		blocked[player] = nickname
	_blocks.set_value("blocked", server.sha256_text(), blocked)
	changed.emit()
	return OK if _path.is_empty() else _blocks.save(_path)

func sending() -> bool:
	return _write != null

func send(profile: RefCounted, text: String, now: float) -> void:
	if sending() or state != "ready":
		return
	_pending = text
	_write = Client.new(server)
	_write.timeout_ms = 3500.0
	_write.chat_send(profile, generation, text, now)

func tick(now: float) -> void:
	if server.is_empty():
		return
	if _write != null:
		_write.tick(now)
		if not _write.busy():
			var reason := _write.error
			var value := _pending
			_write = null
			_pending = ""
			# Even if the ACK was lost, check whether the message arrived. A read
			# already in flight may predate the write, so schedule another one.
			_next = 0.0
			posted.emit(value, reason)
	if _read == null and now >= _next:
		_read = Client.new(server)
		_read.timeout_ms = 3500.0
		_read.chat_get(generation, _after, now)
		_next = now + POLL_MS
	if _read == null:
		return
	_read.tick(now)
	if _read.busy():
		return
	var reply := _read
	_read = null
	if reply.phase != "done":
		_next = now + BACKOFF_MS
		state = "unavailable"
		changed.emit()
		return
	var update := state != "ready" or reply.chat_generation != generation or not reply.chat_rows.is_empty()
	state = "ready"
	if reply.chat_generation != generation:
		generation = reply.chat_generation
		rows.clear()
	_after = reply.chat_after
	rows.append_array(reply.chat_rows)
	while rows.size() > Packets.CHAT_HISTORY:
		rows.pop_front()
	if update:
		changed.emit()
