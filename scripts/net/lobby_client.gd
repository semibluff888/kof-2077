extends RefCounted

## The request is over: `ok`, or `reason` says why not ("server" no answer or no address,
## "server_version", "bad_name", "too_many", "socket"; a sign-up also "tls", a certificate or
## hostname that does not hold, and "profile_storage", the profile not saved).
signal finished(ok: bool, reason: String)

const Packets = preload("res://scripts/net/relay_protocol.gd")
const Address = preload("res://scripts/net/address.gd")
const UdpLink = preload("res://scripts/net/udp_link.gd")
const Enrollment = preload("res://scripts/net/player_enrollment.gd")
const Fingerprint = preload("res://scripts/net/fingerprint.gd")
const PORT := 27070
const ASK_EVERY_MS := 400.0
const TIMEOUT_MS := 5000.0
const RETRY_PORT_MS := 1600.0
## The most rooms a listing reads (five pages).
const MAX_ROOMS := 100

## How long a request may go unanswered (tests shorten it).
var timeout_ms := TIMEOUT_MS
## The server as given ("host:port", or a name), and its address once known.
var server := ""
var server_host := ""
var server_port := 0
## "idle", "resolving", "asking" (UDP) or "enrolling" (TLS), then "done" or "failed".
var phase := "idle"
var error := ""
## "sync", "list", "stats", "activity", "ladder", "chat_get" or "chat_send".
var request := ""
var profile: RefCounted
var link: UdpLink = null
var _enrollment: Enrollment
## The key the sign-up on its way carries, and whether it offers it as an old one to exchange: both
## read as it goes, since another copy of the game may save a new key into the profile meanwhile.
var _sent_key := PackedByteArray()
var _legacy_offer := false
## One name per sync, including retries. An edit made meanwhile belongs to the next sync.
var _sync_nickname := ""
var cookie := PackedByteArray()
var nonce := 0
## sync(): whether the request is a sign-up (no number yet, or one the server did not know).
var signing_up := false
## sync(): whether the profile's key was one the server will never take again (exchanged on another
## machine with this profile, or by someone else who had it), so it signed up as a new player.
var started_over := false
## list_rooms(), count() and activity(): asking as nobody in particular, and whether that is because the server
## did not know the profile's number.
var anonymous := false
var unknown := false
## This game's tag (Fingerprint.tag()).
var tag := PackedByteArray()
## list_rooms(): the rooms read so far ({code, id, name, room, stage, locked, playing, other, rules, rtt}), how many
## the list has, and where the next page starts.
var rooms: Array = []
var total := 0
var offset := 0
## Packets.LIST_STAGES while the server may know it (each listing asks anew: the server may have been
## updated), 0 once it turns out not to.
var _stages := 0
## count(): {online, waiting, playing}, and the session mark it is asked with (main.session_mark).
## activity(): {searching, battling} in players.
var stats: Dictionary = {}
var session := PackedByteArray()
## The least round trip to the server its answers took (ms, -1 none timed), and when the request on
## its way went (-1: none on its way; -2: sent again before an answer, which is then not timed).
var rtt_ms := -1.0
var _timed_ms := -1.0
var _sent_ms := -1.0e12
var _started_ms := 0.0
var _port_retried := false
var _name := ""
var _resolving := -1
var _types: Array = []
var rng := RandomNumberGenerator.new()

func _init(address: String) -> void:
	server = address
	rng.randomize()
	cookie.resize(Packets.KEY)
	tag = Fingerprint.tag()

func busy() -> bool:
	return phase in ["resolving", "asking", "enrolling"]

## Starts bringing the server in line with `with_profile` (it gets the number and the nickname as
## the server keeps it); `finished` tells how it went.
func sync(with_profile: RefCounted, now: float) -> void:
	profile = with_profile
	profile.ensure_key()
	profile.use_saved_upgrade()
	_sync_nickname = profile.nickname
	signing_up = profile.id <= 0 or profile.legacy_key
	started_over = false
	_begin("sync", now)

## Starts reading the room list, saying who asks with `with_profile` (null: nobody in particular).
func list_rooms(with_profile: RefCounted, now: float) -> void:
	profile = with_profile
	rooms.clear()
	total = 0
	offset = 0
	_begin("list", now)

## Starts asking for the games online and the rooms; the asking game counts online itself (by its
## number, else by `with_session`, its session mark).
func count(with_profile: RefCounted, now: float, with_session := PackedByteArray()) -> void:
	profile = with_profile
	session = with_session
	stats = {}
	_begin("stats", now)

func activity(with_profile: RefCounted, now: float) -> void:
	profile = with_profile
	stats = {}
	_begin("activity", now)

## One cookie exchange for the whole backlog. A write keeps the same signed identity and
## request number across retries, even if the profile is being edited in the meantime.
var chat_generation := 0
var chat_after := 0
var chat_rows: Array[Dictionary] = []
var _chat_text := ""
var _chat_player := 0
var _chat_key := PackedByteArray()

func chat_get(generation: int, after: int, now: float) -> void:
	chat_generation = generation
	chat_after = after
	chat_rows.clear()
	_begin("chat_get", now)

func chat_send(player: RefCounted, generation: int, text: String, now: float) -> void:
	_chat_player = player.id
	_chat_key = player.key
	_chat_text = text
	chat_generation = generation
	_begin("chat_send", now)

## Private, authenticated ladder messages share enrollment's DNS and TLS framing.
var _rank_body := PackedByteArray()
var rank_reply := {}
var _heartbeat := false
var _reuse_until := 0.0

func ladder(body: PackedByteArray, now: float, heartbeat := false) -> void:
	_rank_body = body
	rank_reply = {}
	_heartbeat = heartbeat
	if _reuse_until > 0.0:
		var reuse := heartbeat and now < _reuse_until
		_reuse_until = 0.0
		if reuse:
			_started_ms = now
			phase = "ladder"
			_enrollment.prepare(body)
			return
		close()
	_begin("ladder", now)

func _new_nonce() -> int:
	if request in ["list", "stats"]:
		return (rng.randi() & 0x7FFFFFFE) | Packets.LIST_NAMES
	return (rng.randi() & 0x7FFFFFFF) | 1

func _begin(kind: String, now: float) -> void:
	_port_retried = false
	request = kind
	anonymous = profile == null or int(profile.id) <= 0 or profile.key.size() != Packets.USER_KEY
	unknown = false
	_stages = Packets.LIST_STAGES
	nonce = _new_nonce()
	_started_ms = now
	_sent_ms = -1.0e12
	error = ""
	var target := Address.parse(server, PORT)
	if target.is_empty():
		_finish(false, "server")
		return
	server_port = target.port
	_name = target.host
	if request != "ladder" and not (request == "sync" and signing_up):
		link = UdpLink.new()
		if link.open(0) < 0:
			_finish(false, "socket")
			return
	if str(target.host).is_valid_ip_address():
		_resolved(target.host)
		return
	_types = [IP.TYPE_IPV4, IP.TYPE_ANY]
	_resolve()

func _resolve() -> void:
	phase = "resolving"
	_resolving = IP.resolve_hostname_queue_item(_name, _types.pop_front())

func tick(now: float) -> void:
	if phase == "resolving":
		_poll_resolve(now)
	if phase == "ladder":
		if now - _started_ms > timeout_ms:
			_finish(false, "server")
			return
		var status := _enrollment.poll()
		if status == "":
			return
		var reply := _enrollment.reply
		if status == "done" and reply.slice(0, 4) == _rank_body.slice(0, 4):
			var data: Variant = JSON.parse_string(reply.slice(4).get_string_from_utf8())
			if data is Dictionary:
				rank_reply = data
				if _heartbeat and data.get("keep") == true:
					_reuse_until = now + 10000.0
				_finish(true, "")
				return
		_finish(false, "server")
		return
	if phase == "enrolling":
		_tick_enrollment(now)
		return
	if phase != "asking":
		return
	link.poll()
	link.take_strangers()
	for item: Array in link.take_relayed():
		_receive(item[0], str(item[1]), int(item[2]), now)
		if phase != "asking":
			return
	if now - _started_ms > timeout_ms:
		_finish(false, "server")
		return
	# A list or count can safely repeat with its original nonce and offset.
	# Keep the original deadline, and never replay a profile write here.
	if request in ["list", "stats", "activity", "chat_get", "chat_send"] and not _port_retried and now - _started_ms >= minf(RETRY_PORT_MS, timeout_ms * 0.55):
		_port_retried = true
		var fresh := UdpLink.new()
		if fresh.open() > 0:
			var old_port := link.local_port()
			link.close()
			link = fresh
			cookie.fill(0)
			_timed_ms = -1.0
			_sent_ms = -1.0e12
			print("ONLINE: %s UDP retry %d -> %d after %d ms" % [request, old_port, link.local_port(), roundi(now - _started_ms)])
	if now - _sent_ms >= ASK_EVERY_MS:
		_sent_ms = now
		link.send_to(_request(), server_host, server_port)
		_timed_ms = now if _timed_ms == -1.0 else -2.0

func _poll_resolve(now: float) -> void:
	var status := IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		if now - _started_ms > timeout_ms:
			_finish(false, "server")
		return
	var found := IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if not found.is_empty():
		_resolved(found)
	elif not _types.is_empty():
		_resolve()
	else:
		_finish(false, "server")

func _resolved(address: String) -> void:
	server_host = Packets.ip_text(Packets.ip_bytes(address))
	if request == "ladder":
		phase = "ladder"
		_enrollment = Enrollment.new()
		_enrollment.reply_limit = 8192
		if _enrollment.start(server_host, _name, server_port, _rank_body) != OK:
			_finish(false, "server")
	elif request == "sync" and signing_up:
		_begin_enrollment()
	else:
		phase = "asking"

func _begin_enrollment() -> void:
	close()
	phase = "enrolling"
	# An interrupted signup can be retried with the same credential after restarting the game.
	if profile.save_profile() != OK:
		_finish(false, "profile_storage")
		return
	_sent_ms = -1.0e12

func _tick_enrollment(now: float) -> void:
	if now - _started_ms > timeout_ms:
		_finish(false, "server")
		return
	if _enrollment == null:
		if now - _sent_ms < ASK_EVERY_MS:
			return
		_sent_ms = now
		_enrollment = Enrollment.new()
		_sent_key = profile.key
		_legacy_offer = profile.legacy_key
		var body := Enrollment.request(nonce, _sent_key, _sync_nickname, _legacy_offer)
		if _enrollment.start(server_host, _name, server_port, body) != OK:
			_enrollment.close()
			_enrollment = null
		return
	var status := _enrollment.poll()
	if status.is_empty():
		return
	var reply := _enrollment.reply
	_enrollment.close()
	_enrollment = null
	if profile.key != _sent_key:
		_again(now)
		_begin_enrollment()
		return
	if status == "server":
		return # Retry this TLS exchange until the deadline.
	if status != "done":
		_finish(false, status)
		return
	var data := Packets.read(reply)
	if data.get("kind") == Packets.ERROR:
		if int(data.nonce) == nonce or (int(data.nonce) == 0 and int(data.reason) == Packets.OTHER_VERSION):
			var reason: String = Packets.REASONS.get(int(data.reason), "server")
			if reason == "bad_auth" and not started_over:
				# The server will never take this key again: another copy of the game, or another
				# machine with this profile, exchanged it (or someone else who had it did). A key the
				# profile took meanwhile (a copy's, saved before this answer came) or one a copy saved
				# is used; else this machine starts over as a new player, once.
				if not (_legacy_offer and profile.use_saved_upgrade()):
					var fresh := Crypto.new().generate_random_bytes(Packets.USER_KEY)
					if profile.keep_replacement(fresh, 0) != OK:
						_finish(false, "profile_storage")
						return
					started_over = profile.key == fresh
				_again(now)
				_begin_enrollment()
			else:
				_finish(false, reason)
		return
	if _legacy_offer:
		data = Packets.read(reply.slice(0, maxi(0, reply.size() - Packets.USER_KEY)))
	if data.get("kind") != Packets.SIGNED_UP or int(data.nonce) != nonce:
		_finish(false, "server")
		return
	if _legacy_offer:
		if profile.keep_replacement(reply.slice(-Packets.USER_KEY), int(data.id)) != OK:
			_finish(false, "profile_storage")
			return
		_again(now)
		_begin_enrollment()
		return
	_synced(data)

func _synced(data: Dictionary) -> void:
	profile.id = int(data.id)
	if profile.nickname == _sync_nickname:
		profile.nickname = str(data.name)
	_finish(true, "")

## Who asks in a listing or a count: the profile's number and key, or nobody in particular.
func _id() -> int:
	return 0 if anonymous else int(profile.id)

func _key() -> PackedByteArray:
	return PackedByteArray() if anonymous else profile.key

func _request() -> PackedByteArray:
	match request:
		"chat_get":
			return Packets.chat_get(cookie, nonce, chat_generation, chat_after)
		"chat_send":
			return Packets.chat_send(cookie, _chat_player, _chat_key, nonce, chat_generation, _chat_text)
		"list":
			return Packets.list_request(cookie, _id(), _key(), nonce, offset | _stages, tag)
		"stats":
			return Packets.stats_request(cookie, _id(), _key(), nonce, tag, session)
		"activity":
			return Packets.activity_request(cookie, _id(), _key(), nonce, tag)
	if signing_up:
		return PackedByteArray()
	return Packets.name_request(cookie, profile.id, profile.key, nonce, _sync_nickname)

func _receive(packet: PackedByteArray, host: String, port: int, now: float) -> void:
	if host != server_host or port != server_port:
		return
	var data := Packets.read(packet)
	if data.is_empty():
		return
	if _timed_ms >= 0.0:
		rtt_ms = now - _timed_ms if rtt_ms < 0.0 else minf(rtt_ms, now - _timed_ms)
	_timed_ms = -1.0
	var kind: int = data.kind
	if kind == Packets.COOKIE:
		# The request goes again at once, with the cookie.
		cookie = data.cookie
		_sent_ms = -1.0e12
	elif kind == Packets.ERROR:
		# A server of another version cannot read our nonce: its answer has none.
		var other_version: bool = int(data.reason) == Packets.OTHER_VERSION and int(data.nonce) == 0
		if int(data.nonce) != nonce and not other_version:
			return
		var reason: String = Packets.REASONS.get(int(data.reason), "server")
		if reason == "bad_auth" and request == "sync" and not signing_up:
			# The server does not know this number with this key: sign up again (same key).
			signing_up = true
			_again(now)
			_begin_enrollment()
			return
		if reason == "bad_auth" and request in ["list", "stats", "activity"] and not anonymous:
			# Asked again as nobody in particular; main brings the profile in line.
			anonymous = true
			unknown = true
			_again(now)
			return
		_finish(false, reason)
	elif int(data.get("nonce", -1)) != nonce:
		return
	elif request == "chat_send" and kind == Packets.CHAT_ACK:
		_finish(data.error == "", data.error)
	elif request == "chat_get" and kind == Packets.CHAT_PAGE and data.after == chat_after:
		if data.generation != chat_generation:
			chat_generation = data.generation
			chat_after = 0
			chat_rows.clear()
		if data.last < chat_after or (data.entries.is_empty() and data.last != chat_after):
			return
		if not data.entries.is_empty():
			if data.entries[0].seq <= chat_after:
				return
			chat_after = data.entries[-1].seq
			chat_rows.append_array(data.entries)
		if chat_after == data.last or chat_rows.size() >= Packets.CHAT_HISTORY:
			_finish(true, "")
		else:
			_sent_ms = -1.0e12
	elif request == "sync" and not signing_up and kind == Packets.NAMED:
		_synced(data)
	elif request == "list" and kind == Packets.LISTED and _stages != 0 and int(data.offset) == (offset | _stages):
		# A server from before the stages: the same page again as it knows it, under the same nonce.
		_stages = 0
		_sent_ms = -1.0e12
	elif request == "list" and kind == Packets.LISTED and int(data.offset) == offset:
		rooms.append_array(data.rooms)
		total = int(data.total)
		offset += data.rooms.size()
		if data.rooms.is_empty() or offset >= total or rooms.size() >= MAX_ROOMS:
			_finish(true, "")
		else:
			# The next page at once, under the same nonce.
			_sent_ms = -1.0e12
	elif request == "stats" and kind == Packets.COUNTED:
		stats = {"online": int(data.online), "waiting": int(data.waiting), "playing": int(data.playing)}
		_finish(true, "")
	elif request == "activity" and kind == Packets.ACTIVE:
		stats = {"searching": int(data.searching), "battling": int(data.battling)}
		_finish(true, "")

## The request again from the start, under a new nonce.
func _again(now: float) -> void:
	nonce = _new_nonce()
	_started_ms = now
	_sent_ms = -1.0e12
	if request == "list":
		rooms.clear()
		total = 0
		offset = 0

func _finish(ok: bool, reason: String) -> void:
	phase = "done" if ok else "failed"
	error = reason
	if _reuse_until <= 0.0:
		close()
	finished.emit(ok, reason)

## Stops: a name still being looked up is dropped and the socket closes.
func close() -> void:
	_reuse_until = 0.0
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	if link != null:
		link.close()
		link = null
	if _enrollment != null:
		_enrollment.close()
		_enrollment = null
