extends RefCounted

const Packets = preload("res://scripts/net/relay_protocol.gd")
const Address = preload("res://scripts/net/address.gd")
const UdpLink = preload("res://scripts/net/udp_link.gd")
const Fingerprint = preload("res://scripts/net/fingerprint.gd")
const SERVER := ""
const PORT := 27070
const REGISTER_EVERY_MS := 500.0
const ASK_EVERY_MS := 250.0
## A host's keepalives: while its room waits for a guest, and while one is in.
const OPEN_EVERY_MS := 1000.0
const BUSY_EVERY_MS := 5000.0
## A signed pair can refresh both ends of an existing mapping. Keep the
## spare path warm, and retry a lost binding write on the SAME port first.
const STANDBY_MS := 1000.0
const BIND_RETRY_MS := 350.0
## No word from the server this long: a guest gives up; a host's code shows as unreachable.
const SERVER_TIMEOUT_MS := 5000.0
## A host whose server does not answer asks again this often.
const OFFLINE_EVERY_MS := 3000.0
const PUNCH_MS := 1000.0
const PROBE_EVERY_MS := 100.0
## A guest probing repeats its join this often, so a host whose PEER was lost hears of it again.
const NUDGE_EVERY_MS := 500.0
## The most of this machine's addresses to list (the server puts the one it sees in front).
const LISTED := Packets.MAX_CANDIDATES - 1
const NAME_EVERY_MS := 1000.0
const NAME_TRIES := 6
## A host whose player's number is on its way waits this long for it before registering as nobody.
const IDENTITY_WAIT_MS := 3000.0
## Random matches: the queue's keepalive, an accept's repeat, and how long the server may be silent
## before matching stops.
const QUEUE_EVERY_MS := 1000.0
const ANSWER_EVERY_MS := 400.0
const QUEUE_TIMEOUT_MS := 20000.0
const LOOKUP_TIMEOUT_MS := 15000.0
const RECOVER_MS := 2200.0
const PROBE_LIFETIME_MS := 1200.0

var link: RefCounted
var role := ""
## Host: "resolving", "registering", "ready" (it has its code), "offline" (the server does not
## answer; it keeps asking), "failed" (the server's address is not one). Guest: "resolving",
## "asking", "punching", "direct", "relayed", "failed" (`error`: "server", "no_room", "full",
## "busy", "server_version", "need_password", "wrong_password", "other_game" or "too_many").
## Queue: "resolving", "queueing", "invited", "off" (out of the queue: `error` "declined",
## "timeout", "left" or "busy"), "failed" ("server", "server_version", "bad_auth", "busy").
var phase := "idle"
var error := ""
## The server as given ("host:port", or a name), and its address once known.
var server := ""
var server_host := ""
var server_port := 0
var code := -1
var secret := PackedByteArray()
var cookie := PackedByteArray()
var nonce := 0
## The pairing's token, and the other player's addresses the probes go to ([host, port]).
var token := PackedByteArray()
var targets: Array = []
## The guest's way to the host: one of the host's addresses, or the server's.
var path_host := ""
var path_port := 0
## Host: whether the room takes a guest (its session waits for one).
var open := true
## Who asks (the player's profile: `id`, `key`; null asks as nobody in particular), whether the
## server refused it (then nobody in particular from here on), what to call then (main brings the
## profile in line again), and while a host's number is still on its way (a Callable returning
## true), how long it may wait for it.
var identity: RefCounted = null
var anonymous := false
var on_bad_auth := Callable()
var identity_pending := Callable()
## An anonymous REGISTER may have reached the server before the player's number arrived.
## Repeat it signed, with the same nonce, without interrupting keepalives or an active guest.
var _unlisted := false
var _owner_sent_ms := -1.0
## This game's tag (Fingerprint.tag()); a host's rules byte (Packets.rules_byte()); the room's
## password ("" open to anyone), the host's, or the one a guest was given.
var tag := PackedByteArray()
var rules := 0
var password := ""
## Host: the room's name, set before register() ("": it has none of its own, room_name.gd).
## It is sent as the room gets its code, with no bearing on the room itself.
var title := ""
var _titles_left := 0
var _titled_ms := -1.0e12
## Host: the id of the stage the room's rules set ("": rolled), set by set_room(). Sent as the name
## is, and again whenever it changes.
var stage := ""
var _stages_left := 0
var _staged_ms := -1.0e12
var _started_ms := 0.0
## How long the probes may look for a way through (tests set 0: the relay at once).
var punch_ms := PUNCH_MS
## This machine's addresses as listed to the server, and whether it can reach IPv6 ones.
var listed: Array = []
var ipv6 := false
var _punch_from_ms := -1.0
var _punch_until_ms := -1.0
var _heard_ms := 0.0
var _sent_ms := -1.0e12
var _probed_ms := -1.0e12
var _nudged_ms := -1.0e12
var _name := ""
var _resolving := -1
var _resolve_types: Array = []
var rng := RandomNumberGenerator.new()
var on_note := Callable()
## Whether the server has answered this client at all yet, and the probes' senders already noted.
var _answered := false
## One operation per queue / room attempt. An upgraded relay can move it
## without confusing two clients that share a player profile.
var recovering := false
var battle_stalled := false
var retry_battle_path := false
var maintain_pair := false
var _binding_ms := -1.0
var _binding_acks := 0
var _binding_writes := 0
var _port_cookies := 0
var _standby_changes := 0
var _status_misses := 0
var port_changes := 0
var port_probes := 0
var business_replies := 0
var _operation := PackedByteArray()
var _generation := 0
var _cookie_ready := false
var _routed := false
var _written := false
var _candidate: UdpLink
var _candidate_ms := 0.0
var _next_attempt_ms := 0.0
var _attempts := 0
var _probes_from := {}
## The round trip to the server (ms, -1 not known yet), smoothed as the session's own round trip,
## and when the request on its way went (-1: none on its way; -2: sent again before an answer, so
## the answer is not timed).
var server_rtt_ms := -1.0
var _timed_ms := -1.0
## Random matches: matched into a room (it is not registered anew); the invitation (its number, the
## other player's number and nickname, the seconds it gives to answer, the other player's round trip
## to the server: ms, 0 not known, brought up to date as the invitation is repeated) and whether we
## accepted it;
## how the last invitation fell through (MATCH_OFF's reason) and whether we wait again; whether the
## server has taken the queueing yet.
var matched := false
var invite := 0
var opponent_id := 0
var opponent_name := ""
var opponent_avatar := 0
var invite_seconds := 0
var opponent_rtt_ms := 0
var accepted := false
var off_reason := ""
var requeued := false
var _queued := false
var _queue_attempts := 0
var _invited_ms := 0.0
## Invitation numbers are random. An old MATCH can arrive even after its MATCH_OFF.
var _ended_invites := {}

func _init(with_link: RefCounted, address: String) -> void:
	link = with_link
	server = address
	if ProjectSettings.get_setting("application/config/net_diagnostics", false) and OS.get_cmdline_user_args().has("--force-relay"):
		punch_ms = 0.0
	rng.randomize()
	cookie.resize(Packets.KEY)
	tag = Fingerprint.tag()

## Host: registers its room (the code comes back in REGISTERED).
func register(now: float) -> void:
	role = "host"
	_start(now)

## Guest: asks for the room with this code.
func join(room: int, now: float) -> void:
	role = "guest"
	code = room
	_start(now)

## Random matches: asks to be matched (QUEUED; MATCH once the server pairs us).
func queue(now: float) -> void:
	role = "queue"
	matched = false
	invite = 0
	_ended_invites.clear()
	accepted = false
	_queued = false
	_queue_attempts = 0
	_start(now)

func _start(now: float) -> void:
	_operation = Crypto.new().generate_random_bytes(Packets.ROUTE_ID)
	nonce = (rng.randi() & 0x7FFFFFFF) | 1
	_heard_ms = now
	_started_ms = now
	_sent_ms = -1.0e12
	_refresh_addresses()
	_note("local candidates: %s, IPv6 %s" % [Address.masked_list(listed), "yes" if ipv6 else "no"])
	var target := Address.parse(server, PORT)
	if target.is_empty():
		_fail("server")
		return
	server_port = target.port
	if str(target.host).is_valid_ip_address():
		server_host = Packets.ip_text(Packets.ip_bytes(target.host))
		_begin()
		return
	# Prefer IPv4 on networks with partial IPv6 connectivity.
	_name = target.host
	_resolve_types = [IP.TYPE_IPV4, IP.TYPE_ANY]
	_resolve()

func _resolve() -> void:
	phase = "resolving"
	_resolving = IP.resolve_hostname_queue_item(_name, _resolve_types.pop_front())

func _poll_resolve(now: float) -> void:
	var status := IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var found := IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if not found.is_empty():
		server_host = found
		_heard_ms = now
		_note("server resolved: %s" % Address.masked(found))
		_begin()
	elif not _resolve_types.is_empty():
		_resolve()
	elif role != "host":
		_note("server does not resolve")
		_fail("server")
	else:
		# A host keeps trying (its room is still open to addresses typed in).
		_note("server does not resolve, retrying")
		phase = "offline"
		_resolve_types = [IP.TYPE_IPV4, IP.TYPE_ANY]
		_sent_ms = now

func _begin() -> void:
	phase = "registering" if role == "host" else ("queueing" if role == "queue" else "asking")
	_sent_ms = -1.0e12

func _refresh_addresses() -> void:
	var port: int = link.local_port() if link.has_method("local_port") else 0
	listed.clear()
	for address in Address.candidates(LISTED):
		listed.append([address, port])
	ipv6 = Address.local_addresses().any(func(entry: Dictionary) -> bool: return entry.kind == "ipv6")

## The interface may have changed even if the OS kept the same UDP port.
## Refresh only the local list. Never repeat JOIN or reset the pairing.
func battle_candidates() -> Array:
	if not link is UdpLink:
		return listed
	# A battle refresh must not touch the list used for room keepalives.
	var entries: Array = []
	var bound: int = link.local_port()
	for address in Address.candidates(LISTED):
		entries.append([address, bound])
	return entries

func _close_candidate() -> void:
	if _candidate != null:
		_candidate.close()
		_candidate = null

func _progress(now: float) -> void:
	business_replies += 1
	if retry_battle_path:
		# STATUS means the relay can hear us. Only an opponent's packet
		# proves the game path works, so do not cancel the independent probe.
		_heard_ms = now
		return
	if recovering:
		_note("%s recovered after %d ms, generation %d" % [role, roundi(now - _heard_ms), _generation])
	_close_candidate()
	_heard_ms = now
	recovering = false
	_attempts = 0
	_next_attempt_ms = 0.0

## Both server support and a signed player identity are required.
func can_migrate() -> bool:
	return _routed

func diagnostics(now: float) -> Dictionary:
	return {"phase": phase, "paired": not token.is_empty(), "can_migrate": _routed,
		"server_quiet_ms": roundi(now - _heard_ms), "server_replies": business_replies,
		"port_cookies": _port_cookies, "standby_changes": _standby_changes,
		"binding_writes": _binding_writes, "binding_acks": _binding_acks, "missing_room": _status_misses,
		"binding_wait_ms": roundi(now - _binding_ms) if _binding_ms >= 0.0 else -1,
		"port_probes": port_probes, "port_changes": port_changes, "generation": _generation}

func _standby() -> bool:
	return maintain_pair and not battle_stalled and not is_server(link.peer_host, link.peer_port)

func _keep_interval() -> float:
	if maintain_pair and (battle_stalled or _binding_ms >= 0.0):
		return BIND_RETRY_MS
	return STANDBY_MS if _standby() else BUSY_EVERY_MS

func _recover(now: float) -> void:
	if server_host.is_empty() or not link is UdpLink or not error.is_empty():
		_close_candidate()
		return
	var active: bool = link.has_peer() and (battle_stalled or _standby()) and _routed and not token.is_empty()
	if not active and (link.has_peer() or phase not in ["queueing", "invited", "registering", "ready", "offline", "asking"]):
		_close_candidate()
		return
	# A few missed updates on the current port are cheaper than moving.
	# Neither a cookie nor STATUS is evidence of two-way game traffic.
	var retry_peer := active and retry_battle_path
	var silence := RECOVER_MS
	if active:
		silence += STANDBY_MS if maintain_pair else BUSY_EVERY_MS
	if (not retry_peer and now - _heard_ms < silence) or _awaiting_identity(now):
		_close_candidate()
		return
	if not recovering:
		recovering = true
		_note("%s waiting for %s on UDP port %d" % [role, "opponent" if retry_peer else "server", link.local_port()])
	if _written and not _routed:
		return
	if _candidate == null:
		if now < _next_attempt_ms:
			return
		_attempts += 1
		_next_attempt_ms = now + minf(6000.0, 1800.0 * _attempts) + rng.randf_range(0.0, 200.0)
		_candidate = UdpLink.new()
		if _candidate.open() < 0:
			_close_candidate()
			return
		_candidate_ms = now
		port_probes += 1
		_candidate.send_to(Packets.route_probe(), server_host, server_port)
		return
	_candidate.poll()
	for item: Array in _candidate.take_relayed():
		if not is_server(item[1], item[2]):
			continue
		var reply := Packets.read(item[0])
		if reply.get("kind") not in [Packets.COOKIE, Packets.ROUTE_COOKIE]:
			continue
		if _written and reply.kind != Packets.ROUTE_COOKIE:
			continue
		_port_cookies += 1
		var previous: int = link.local_port()
		var direct := active and not is_server(link.peer_host, link.peer_port)
		if link.adopt(_candidate, active, direct):
			_generation += 1
			port_changes += 1
			if active and maintain_pair:
				_binding_ms = now
				if not battle_stalled:
					_standby_changes += 1
				# Give the signed request and its retries a full response
				# window. A cookie proves only that this socket can reach KR.
				_next_attempt_ms = maxf(_next_attempt_ms, now + RECOVER_MS)
				_note("%s %s port cookie, awaiting paired STATUS, generation %d" % [
					role, "recovery" if battle_stalled else "standby", _generation])
			_refresh_addresses()
			_set_cookie(reply)
			_timed_ms = -1.0
			server_rtt_ms = -1.0
			if not active or not maintain_pair:
				_note("%s UDP port %d -> %d, generation %d" % [role, previous, link.local_port(), _generation])
		_close_candidate()
		return
	if now - _candidate_ms >= PROBE_LIFETIME_MS:
		_close_candidate()

func _set_cookie(data: Dictionary) -> void:
	cookie = data.cookie
	_cookie_ready = true
	if not _written:
		_routed = data.kind == Packets.ROUTE_COOKIE and _user_id() > 0 and _user_key().size() == Packets.USER_KEY
	elif _routed and data.kind == Packets.COOKIE:
		# The NAT can move the public address without changing the local port.
		_generation += 1
	_sent_ms = -1.0e12
	_nudged_ms = -1.0e12

func _wire(packet: PackedByteArray) -> PackedByteArray:
	if not _cookie_ready:
		return Packets.route_probe()
	_written = true
	if _routed:
		return Packets.routed(cookie, _user_id(), _user_key(), _operation, _generation, packet, listed)
	return packet

## Every tick of the session: the packets set aside for us ([packet, host, port]), then what is due.
func tick(now: float, packets: Array) -> void:
	if not maintain_pair:
		_binding_ms = -1.0
	if _resolving >= 0:
		_poll_resolve(now)
	for item: Array in packets:
		_receive(item[0], str(item[1]), int(item[2]), now)
	_recover(now)
	match phase:
		"registering":
			if _awaiting_identity(now):
				# The room waits for its host's number, so the list can show it; the server's
				# silence does not count meanwhile.
				_heard_ms = now
				return
			if now - _sent_ms >= REGISTER_EVERY_MS:
				_ask(_register_packet(), now)
			if now - _heard_ms > SERVER_TIMEOUT_MS:
				_note("no answer from the server for %d s (%s)" % [roundi(SERVER_TIMEOUT_MS / 1000.0), "it has answered before" if _answered else "never answered"])
				phase = "offline"
				error = ""
		"offline":
			if now - _sent_ms >= (_keep_interval() if maintain_pair else OFFLINE_EVERY_MS):
				if not _resolve_types.is_empty() and server_host.is_empty():
					_resolve()
				else:
					_ask(_keepalive_packet() if code >= 0 else _register_packet(), now)
		"ready":
			var every := OPEN_EVERY_MS if open else _keep_interval()
			if _unlisted and _user_id() > 0 and (_owner_sent_ms < 0.0 or now - _owner_sent_ms >= REGISTER_EVERY_MS):
				# This retry runs alongside keepalives. Do not reset the keepalive timer.
				link.send_to(_wire(_register_packet()), server_host, server_port)
				_owner_sent_ms = now
			if _titles_left > 0 and now - _titled_ms >= NAME_EVERY_MS:
				_titles_left -= 1
				_titled_ms = now
				link.send_to(Packets.room_name(cookie, code, secret, title), server_host, server_port)
			if _stages_left > 0 and now - _staged_ms >= NAME_EVERY_MS:
				_stages_left -= 1
				_staged_ms = now
				link.send_to(Packets.room_stage(cookie, code, secret, stage), server_host, server_port)
			if now - _sent_ms >= every:
				_ask(_keepalive_packet(), now)
			if now - _heard_ms > SERVER_TIMEOUT_MS + every:
				_note("the server went quiet for %d s" % roundi((SERVER_TIMEOUT_MS + every) / 1000.0))
				phase = "offline"
				error = ""
			_probe(now)
		"asking":
			if now - _sent_ms >= ASK_EVERY_MS:
				_ask(_join_packet(), now)
			if now - _heard_ms > LOOKUP_TIMEOUT_MS:
				_note("room lookup timed out after %d ms" % roundi(now - _heard_ms))
				_fail("server")
		"punching":
			_probe(now)
			if now - _nudged_ms >= NUDGE_EVERY_MS:
				_nudged_ms = now
				_ask(_join_packet(), now)
			if now - _punch_from_ms >= punch_ms:
				_note("no probe answered in %.1f s: through the server" % (punch_ms / 1000.0))
				_use_relay()
		"direct", "relayed":
			if _routed and role == "guest" and not token.is_empty() and now - _sent_ms >= _keep_interval():
				_ask(Packets.guest_keep(cookie, code, token), now)
		"queueing":
			if now - _sent_ms >= (QUEUE_EVERY_MS if _queued else ASK_EVERY_MS):
				_ask(_queue_packet(), now)
			_queue_silence(now)
		"invited":
			# An accept goes again until the server says how the invitation ended; before the
			# player answers, the queue's keepalive (the server answers it with the invitation, or
			# with how it fell through).
			if accepted:
				if now - _sent_ms >= ANSWER_EVERY_MS:
					_ask(Packets.answer(cookie, nonce, invite, true), now)
			elif now - _sent_ms >= QUEUE_EVERY_MS:
				_ask(_queue_packet(), now)
			_queue_silence(now)

func _queue_silence(now: float) -> void:
	if now - _heard_ms > QUEUE_TIMEOUT_MS:
		_note("no answer from the server for %d s" % roundi(QUEUE_TIMEOUT_MS / 1000.0))
		_fail("server")

## Keep the last successful step for the match status notice, even after _fail().
func queue_failure_stage() -> String:
	if role.is_empty():
		return "identity"
	if server_host.is_empty():
		return "address"
	if not _answered:
		return "unanswered"
	if not _queued and invite == 0:
		return "joining"
	return "disconnected"

## Whether a host still waits for its player's number (at most IDENTITY_WAIT_MS from the start).
func _awaiting_identity(now: float) -> bool:
	if role != "host" or not identity_pending.is_valid() or now - _started_ms >= IDENTITY_WAIT_MS:
		return false
	return (identity == null or int(identity.id) <= 0) and bool(identity_pending.call())

## The number and key the requests say who asks with (0 and none: nobody in particular).
func _user_id() -> int:
	return int(identity.id) if identity != null and not anonymous else 0

func _user_key() -> PackedByteArray:
	return identity.key if identity != null and not anonymous else PackedByteArray()

func _register_packet() -> PackedByteArray:
	if _user_id() == 0:
		_unlisted = true
	return Packets.register(cookie, _user_id(), _user_key(), nonce, tag, rules, password, listed)

func _keepalive_packet() -> PackedByteArray:
	return Packets.keepalive(cookie, code, secret, open, rules, password, server_rtt_ms)

func _join_packet() -> PackedByteArray:
	return Packets.join(cookie, _user_id(), _user_key(), nonce, code, tag, password, listed)

func _queue_packet() -> PackedByteArray:
	# Older relays discard an unfamiliar tail. Retry the original format until queued.
	if _cookie_ready and not _queued:
		_queue_attempts += 1
	var avatar := int(identity.avatar_code()) if identity != null and _queue_attempts <= 3 else 0
	return Packets.queue(cookie, _user_id(), _user_key(), nonce, tag, listed, server_rtt_ms, avatar)

## Random matches: the player accepted the invitation; the server hears at once, and again until it
## says how the invitation ended.
func accept_match(now: float) -> void:
	if role != "queue" or phase != "invited" or accepted:
		return
	accepted = true
	_note("accepted match")
	_ask(Packets.answer(cookie, nonce, invite, true), now)

## Random matches: the player declined the invitation (or let its time run out): out of the queue at
## once, the answer sent three times as nothing waits for it.
func decline_match(why: String = "declined") -> void:
	if role != "queue" or phase != "invited":
		return
	_note("declined match (%s)" % why)
	if not server_host.is_empty():
		var packet := _wire(Packets.answer(cookie, nonce, invite, false))
		for n in range(3):
			link.send_to(packet, server_host, server_port)
	phase = "off"
	error = why
	accepted = false

## An invitation fell through (MATCH_OFF, or a QUEUED while invited): waiting again, or out.
func _off(reason: String, again: bool) -> void:
	off_reason = reason
	requeued = again
	accepted = false
	_note("match fell through (%s), %s" % [reason, "queueing again" if again else "out of the queue"])
	if again:
		phase = "queueing"
	else:
		phase = "off"
		error = reason

## Host: the room's rules (OnlineSession.valid_rules()) and password ("" open to anyone) as the list
## shows them; the server hears of a change at once.
func set_room(room: Dictionary, password_value: String) -> void:
	var picked: String = room.get("stage_pick", "random")
	if picked == "random":
		picked = ""
	if picked != stage:
		stage = picked
		_name_stage()
	var rules_value := Packets.rules_byte(room)
	var digits := Packets.password_digits(password_value)
	if rules_value == rules and digits == password:
		return
	rules = rules_value
	password = digits
	if phase == "ready":
		_sent_ms = -1.0e12

## The stage goes to the server from the next tick on, until it says it has this one.
func _name_stage() -> void:
	_stages_left = 0 if stage.is_empty() else NAME_TRIES
	_staged_ms = -1.0e12

func _ask(packet: PackedByteArray, now: float) -> void:
	_sent_ms = now
	if not server_host.is_empty():
		if _binding_ms >= 0.0 and packet[3] in [Packets.KEEPALIVE, Packets.GUEST_KEEP]:
			_binding_writes += 1
		link.send_to(_wire(packet), server_host, server_port)
		_timed_ms = now if _timed_ms == -1.0 else -2.0

## An answer from the server: the round trip of the request it answers, if that went once.
func _timed(now: float) -> void:
	if _timed_ms >= 0.0:
		var sample := now - _timed_ms
		server_rtt_ms = sample if server_rtt_ms < 0.0 else server_rtt_ms * 0.8 + sample * 0.2
	_timed_ms = -1.0

func _receive(packet: PackedByteArray, host: String, port: int, now: float) -> void:
	var data := Packets.read(packet)
	if data.is_empty():
		return
	var kind: int = data.kind
	if kind == Packets.PROBE or kind == Packets.PROBE_ACK:
		_probed(kind, data, host, port)
		return
	if not is_server(host, port):
		return
	# A host's PEER comes unasked (a guest is on its way), and so may the queue's word of an
	# invitation: they are not timed.
	var owner_reply := kind == Packets.REGISTERED and _owner_sent_ms >= 0.0
	if not owner_reply and (kind != Packets.PEER or role == "guest") \
			and kind not in [Packets.MATCH, Packets.MATCHED, Packets.MATCH_OFF, Packets.ROOM_NAMED, Packets.ROOM_STAGED]:
		_timed(now)
	if not _answered:
		_answered = true
		_note("the server answers")
	match kind:
		Packets.COOKIE, Packets.ROUTE_COOKIE:
			# The request it answers goes again at once, with the cookie.
			_set_cookie(data)
		Packets.REGISTERED:
			if role != "host" or int(data.nonce) != nonce:
				return
			_progress(now)
			if _owner_sent_ms >= 0.0 and int(data.code) == code and data.secret == secret:
				_unlisted = false
				_owner_sent_ms = -1.0
			elif phase in ["registering", "offline"]:
				code = int(data.code)
				secret = data.secret
				phase = "ready"
				error = ""
				_sent_ms = now
				_titles_left = 0 if title.is_empty() else NAME_TRIES
				_titled_ms = -1.0e12
				_name_stage()
				_note("room registered")
		Packets.ROOM_NAMED:
			if int(data.code) == code:
				_titles_left = 0
		Packets.ROOM_STAGED:
			if int(data.code) == code and data.stage == stage:
				_stages_left = 0
		Packets.STATUS:
			if maintain_pair and int(data.code) == code:
				if not data.alive:
					# Re-registering here would lose the paired key and
					# operation. A reopened room resumes normal registration.
					_status_misses += 1
					return
				if _binding_ms >= 0.0:
					_binding_acks += 1
					_note("%s paired STATUS after %d ms, generation %d" % [role, roundi(now - _binding_ms), _generation])
					_binding_ms = -1.0
			if role == "guest" and int(data.code) == code and data.alive and phase in ["direct", "relayed"]:
				_progress(now)
			if role == "host" and int(data.code) == code:
				_progress(now)
				if not data.alive and matched:
					# A random match's room was made for one guest: it is not registered anew.
					_note("the room is no longer registered")
					phase = "failed"
					error = "no_room"
				elif not data.alive:
					# The server lost the room (it restarted, or heard nothing for too long): a new one.
					_note("registering the room again")
					code = -1
					secret = PackedByteArray()
					_unlisted = false
					_owner_sent_ms = -1.0
					nonce = (rng.randi() & 0x7FFFFFFF) | 1
					_operation = Crypto.new().generate_random_bytes(Packets.ROUTE_ID)
					phase = "registering"
					_sent_ms = -1.0e12
				elif phase == "offline":
					_note("the server answers again")
					phase = "ready"
		Packets.PEER:
			if int(data.code) != code:
				return
			if role == "guest" and int(data.nonce) == nonce and phase in ["asking", "punching"] and data.token != token:
				_progress(now)
				token = data.token
				targets = _reachable(data.candidates)
				phase = "punching"
				_punch_from_ms = now
				_probed_ms = -1.0e12
				_nudged_ms = now
				_note("the host is at %s; probing %d of them" % [Address.masked_list(data.candidates), targets.size()])
			elif role == "host" and int(data.nonce) == 0 and open and data.token != token:
				token = data.token
				targets = _reachable(data.candidates)
				_punch_until_ms = now + punch_ms
				_probed_ms = -1.0e12
				_probes_from.clear()
				_note("a guest is coming from %s; probing %d of them" % [Address.masked_list(data.candidates), targets.size()])
		Packets.QUEUED:
			if role == "queue" and int(data.nonce) == nonce:
				_progress(now)
				if not _queued:
					_note("queue confirmed")
				_queued = true
				if phase == "invited" and not accepted and now - _invited_ms > QUEUE_EVERY_MS:
					# The invitation fell through and the word of it was lost: waiting again. (A
					# QUEUED that answers a keepalive sent before the invitation is not this.)
					_off("left", true)
		Packets.MATCH:
			var number := int(data.match)
			if role != "queue" or int(data.nonce) != nonce or number in _ended_invites:
				return
			if phase == "invited" and number == invite:
				_progress(now)
				# The invitation again (the answer to a keepalive): the other player's round trip as it
				# stands now.
				if int(data.rtt) > 0:
					opponent_rtt_ms = int(data.rtt)
			elif phase in ["queueing", "invited"] and number != invite and not accepted:
				_progress(now)
				# If an accept is outstanding, its retries get MATCHED or MATCH_OFF for
				# that exact invitation, even if the server has paired us again already.
				if invite != 0:
					_ended_invites[invite] = true
				_queued = true
				invite = number
				opponent_id = int(data.id)
				opponent_name = str(data.name)
				opponent_avatar = int(data.avatar)
				invite_seconds = int(data.seconds)
				opponent_rtt_ms = int(data.rtt)
				accepted = false
				phase = "invited"
				_invited_ms = now
				_note("match invitation received")
		Packets.MATCHED:
			if role == "queue" and int(data.nonce) == nonce and int(data.match) == invite and phase == "invited" and accepted:
				_progress(now)
				matched = true
				code = int(data.code)
				if int(data.side) == 0:
					role = "host"
					secret = data.secret
					phase = "ready"
					open = true
				else:
					role = "guest"
					phase = "asking"
				_sent_ms = -1.0e12
				_note("matched as %s" % role)
		Packets.MATCH_OFF:
			if role == "queue" and int(data.nonce) == nonce:
				_ended_invites[int(data.match)] = true
				if int(data.match) == invite and phase == "invited":
					_progress(now)
					_off(str(data.reason), bool(data.requeued))
		Packets.ERROR:
			# A server of another version cannot read our nonce: its answer has none.
			var other_version: bool = int(data.reason) == Packets.OTHER_VERSION and int(data.nonce) == 0
			if int(data.nonce) != nonce and not other_version:
				return
			var reason: String = Packets.REASONS.get(int(data.reason), "server")
			_note("the server says %s" % reason)
			if role == "queue":
				# The queue takes players only: a number the server does not know brings the profile
				# in line again (matchmaker.gd queues anew once it is).
				if phase in ["queueing", "invited"]:
					if reason == "bad_auth" and on_bad_auth.is_valid():
						on_bad_auth.call()
					_fail(reason)
				return
			if reason == "bad_auth" and not anonymous and (phase in ["registering", "asking", "offline"] or _owner_sent_ms >= 0.0):
				# The server does not know this player (it lost its players, or it is another
				# server): the room goes on as nobody in particular, and the profile is brought in
				# line again.
				anonymous = true
				_routed = false
				_owner_sent_ms = -1.0
				_sent_ms = -1.0e12
				if on_bad_auth.is_valid():
					on_bad_auth.call()
				return
			if role == "guest" and phase == "asking":
				_fail(reason)
			elif role == "host" and (phase == "registering" or other_version):
				phase = "offline"
				error = reason

## The other player's probe: answered (and its address probed too: it may be the one its NAT
## gives it for us); its answer to ours is the guest's way through.
func _probed(kind: int, data: Dictionary, host: String, port: int) -> void:
	if token.is_empty() or data.token != token or int(data.side) == side():
		return
	if kind == Packets.PROBE:
		link.send_to(Packets.probe(Packets.PROBE_ACK, token, side()), host, port)
		var known := targets.any(func(target: Array) -> bool: return target[0] == host and target[1] == port)
		if not known:
			targets.append([host, port])
		var sender := "%s:%d" % [host, port]
		if not _probes_from.has(sender):
			_probes_from[sender] = true
			_note("probe from %s%s" % [Address.masked(host, port), "" if known else " (an address of theirs nobody listed)"])
	elif role == "guest" and phase == "punching":
		path_host = host
		path_port = port
		phase = "direct"
		_note("direct: the host answered from %s" % Address.masked(host, port))

func _probe(now: float) -> void:
	if punch_ms <= 0.0 or token.is_empty() or targets.is_empty() or now - _probed_ms < PROBE_EVERY_MS:
		return
	if role == "host" and now > _punch_until_ms:
		return
	_probed_ms = now
	var packet := Packets.probe(Packets.PROBE, token, side())
	for target: Array in targets:
		link.send_to(packet, target[0], target[1])

## The other player's addresses this machine can send to (IPv6 ones only when it has IPv6), each once.
func _reachable(candidates: Array) -> Array:
	var found: Array = []
	for entry: Array in candidates:
		if entry[0].contains(":") and not ipv6:
			continue
		if not found.any(func(target: Array) -> bool: return target[0] == entry[0] and target[1] == entry[1]):
			found.append(entry)
	return found

func _use_relay() -> void:
	path_host = server_host
	path_port = server_port
	phase = "relayed"

func _fail(reason: String) -> void:
	_close_candidate()
	phase = "failed"
	error = reason
	_note("gave up (%s)" % reason)

func _note(text: String) -> void:
	if on_note.is_valid():
		on_note.call(text)

## 0 for the host, 1 for the guest (in the probes).
func side() -> int:
	return 0 if role == "host" else 1

## Guest: the way the probes found goes unanswered; the hello takes the relay instead.
func fall_back() -> void:
	if role == "guest" and phase == "direct":
		_note("the direct way went unanswered: through the server")
		_use_relay()

## Only called after the session verified live inputs on the candidate.
func use_direct(host: String, port: int) -> void:
	if role == "guest" and phase == "relayed":
		path_host = host
		path_port = port
		phase = "direct"

## Host: whether the room takes a guest; the server hears of a change at once, and a room that
## has its guest stops probing for it.
func set_open(value: bool) -> void:
	if value == open:
		return
	open = value
	if not value:
		_punch_until_ms = -1.0
	if phase == "ready":
		_sent_ms = -1.0e12

func is_server(host: String, port: int) -> bool:
	return port == server_port and host == server_host and not host.is_empty()

## Done with the room: a host closes it, a guest gives it up, a game in the queue leaves it (the
## packets sent three times, as nothing waits for an answer).
func leave() -> void:
	_close_candidate()
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	var packet := PackedByteArray()
	if role == "host" and code >= 0 and not secret.is_empty():
		packet = Packets.leave(cookie, code, secret)
	elif role == "guest" and not token.is_empty():
		packet = Packets.quit(cookie, code, token)
	elif role == "queue" and (phase in ["queueing", "invited"] or (phase == "failed" and error == "server")):
		packet = Packets.queue_leave(cookie, nonce)
	if not packet.is_empty() and not server_host.is_empty() and _cookie_ready:
		packet = _wire(packet)
		for n in range(3):
			link.send_to(packet, server_host, server_port)
	phase = "idle"
