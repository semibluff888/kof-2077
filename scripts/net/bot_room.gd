extends "res://scripts/net/lobby_client.gd"
## A single signed seat on the relay. No peer, rollback, ranked ticket or AI account.
## Reuse the UDP port and cookie so leaving can be sent immediately, even on quit.
const TITLE := "Bot自助房"
const HOST := "AlphaGo"
const UNRANKED := "与 AI 对战不计天梯分"
const KEEP_MS := 5000
const LOST_MS := 30000

var rules := {"match_format": "team", "level": 2, "cpu_pick": "random", "stage_pick": "random"}
var token := PackedByteArray()
var op := -1
var state := "joining"
var closing := 0
var offline := false
var again := false
var _expires := 0.0
var _last_seen := 0.0
var _next_keep := 0.0
var _reply := {}

func join_room(player: RefCounted, now: float) -> void:
	profile = player
	token.resize(Packets.KEY)
	token.fill(0)
	state = "joining"
	again = false
	op = Packets.BOT_JOIN
	_reply.clear()
	cookie.fill(0)
	_begin("bot", now)

func begin_fight(now: float) -> void:
	if state == "held":
		state = "starting"
		_send_action(Packets.BOT_START, now)

func complete(now: float) -> void:
	if state != "playing":
		return
	state = "result"
	if not offline:
		_send_action(Packets.BOT_FINISH, now)

func seconds_left(now: float) -> int:
	return maxi(0, ceili((_expires - now) / 1000.0))

func _send_action(action: int, now: float) -> void:
	op = action
	_reply.clear()
	nonce = _new_nonce()
	phase = "asking"
	_started_ms = now
	_sent_ms = -1.0e12
	error = ""
	tick(now)

func _request() -> PackedByteArray:
	return Packets.bot_request(cookie, profile.id, profile.key, nonce, op, token)

func _receive(packet: PackedByteArray, host: String, port: int, now: float) -> void:
	if host != server_host or port != server_port:
		return
	var data := Packets.read(packet)
	if data.get("kind") != Packets.BOT_REPLY:
		super._receive(packet, host, port, now)
	elif data.nonce == nonce and (op == Packets.BOT_JOIN or data.token == token):
		_reply = data
		phase = "done"

func _finish(ok: bool, reason: String) -> void:
	# Keep the socket open on a missed heartbeat. poll_room handles retries and teardown.
	error = reason
	phase = "done" if ok else "failed"

func poll_room(now: float) -> String:
	if offline:
		return ""
	if state == "held" and now >= _expires:
		return "expired"
	if op < 0:
		if state in ["held", "playing"] and now >= _next_keep:
			_send_action(Packets.BOT_KEEP, now)
		return ""
	tick(now)
	if busy():
		return ""
	var action := op
	op = -1
	if phase != "done":
		if action == Packets.BOT_KEEP and error in ["server", "too_many"] and now - _last_seen < LOST_MS:
			_next_keep = now + 500
			return ""
		if state in ["playing", "result"]:
			offline = true
			close()
			return "offline"
		return "failed"
	_last_seen = now
	_next_keep = now + KEEP_MS
	closing = int(_reply.flags) & (Packets.BOT_CLOSING | Packets.BOT_DISABLED)
	match action:
		Packets.BOT_JOIN:
			token = _reply.token
			state = "held"
			_expires = now + _reply.seconds * 1000.0
			return "joined"
		Packets.BOT_START:
			state = "playing"
			return "started"
		Packets.BOT_KEEP:
			if state == "held":
				_expires = minf(_expires, now + _reply.seconds * 1000.0)
		Packets.BOT_FINISH:
			again = closing == 0
			close()
			return "finished"
	return ""

func leave_room() -> void:
	if link != null and not server_host.is_empty() and not offline:
		var leave := Packets.bot_request(cookie, profile.id, profile.key, nonce, Packets.BOT_LEAVE, token)
		link.send_to(leave, server_host, server_port)
	close()
