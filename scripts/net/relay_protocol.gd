extends RefCounted

const Protocol = preload("res://scripts/net/protocol.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
const MAGIC := [0x4B, 0x52]
const VERSION := 5
const HEADER := 4
## Cookies, room secrets and pair tokens.
const KEY := 8
const MAX_CANDIDATES := 8
## A player's key, its MAC's bytes, and a nickname's most characters and most bytes (UTF-8).
const USER_KEY := 32
const MAC := 16
const NAME_CHARS := 12
const NAME_BYTES := 48
## A game's tag, its session mark (STATS: random bytes made each time it starts, by which the
## server counts a game with no number online), a room password's fewest and most digits, and the
## most rooms one LISTED carries.
const TAG := 8
const SESSION := 8
const PASSWORD_MIN := 4
const PASSWORD_MAX := 8
const LIST_PAGE := 20
## The most round trip a keepalive says (ms; 0 is not known).
const RTT_MOST := 5000
## Client to server.
const REGISTER := 1
const KEEPALIVE := 3
const JOIN := 5
const LEAVE := 8
const QUIT := 12
const SIGNUP := 13
const NAME := 15
const LIST := 17
const STATS := 19
## Server to client.
const REGISTERED := 2
const STATUS := 4
const PEER := 6
const ERROR := 7
const COOKIE := 9
const SIGNED_UP := 14
const NAMED := 16
const LISTED := 18
const COUNTED := 20
## Random matches: QUEUE, ANSWER and QUEUE_LEAVE go to the server, the rest come from it.
const QUEUE := 21
const QUEUED := 22
const MATCH := 23
const ANSWER := 24
const MATCHED := 25
const MATCH_OFF := 26
const QUEUE_LEAVE := 27
const ACTIVITY := 28
const ACTIVE := 29
## LobbyClient generates 31-bit nonces. Old relays echo this bit with the original short reply.
const ACTIVITY_WAITING := 0x80000000
const ROUTED := 30
const ROUTE_COOKIE := 31
const GUEST_KEEP := 32
const ROUTE_ID := 16
## Optional room names (room_name.gd): the host names its room once it has a code, and a LIST whose
## nonce has the bit LIST_NAMES (LobbyClient's are 31-bit) is sent the names too. Older servers
## ignore both.
const ROOM_NAME := 44
const ROOM_NAMED := 45
const LIST_NAMES := 0x80000000
const ROOM_STAGE := 48
const ROOM_STAGED := 49
const LIST_STAGES := 0x8000
const STAGE_BYTES := 40
const BOT_REQUEST := 46
const BOT_REPLY := 47
enum { BOT_JOIN, BOT_START, BOT_KEEP, BOT_FINISH, BOT_LEAVE }
const BOT_ROOM := 16
const BOT_HELD := 32
const BOT_CLOSING := 1
const BOT_DISABLED := 2
const BOT_STARTED := 4
## 33..39 belong to TLS. Public chat is independent of game tags and matchmaking.
enum { CHAT_GET = 40, CHAT_PAGE, CHAT_SEND, CHAT_ACK }
const CHAT_STATUS := ["", "chat_invalid", "chat_fast", "chat_repeat", "chat_reset"]
const CHAT_HISTORY := 30
const CHAT_CHARS := 60
const CHAT_BYTES := 240

static func chat_get(cookie: PackedByteArray, nonce: int, generation: int, after: int) -> PackedByteArray:
	var bytes := _head(CHAT_GET)
	bytes.append_array(cookie)
	_u32(bytes, nonce)
	_u32(bytes, generation)
	_u32(bytes, after)
	return bytes

static func chat_send(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, generation: int, text: String) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	_u32(rest, generation)
	rest.append_array(text.to_utf8_buffer())
	return signed(CHAT_SEND, cookie, id, key, rest)

static func _chat_page(packet: PackedByteArray) -> Dictionary:
	if packet.size() < 20 or packet.size() > Protocol.MAX_PACKET or packet.decode_u32(8) == 0:
		return {}
	var last := packet.decode_u32(16)
	var entries: Array[Dictionary] = []
	var at := 20
	while at < packet.size():
		if at + 14 > packet.size() or entries.size() >= CHAT_HISTORY:
			return {}
		var seq := packet.decode_u32(at)
		var player := packet.decode_u32(at + 4)
		var stamp := packet.decode_u32(at + 8)
		var n := int(packet[at + 12])
		var m := int(packet[at + 13])
		at += 14
		if seq == 0 or seq > last or player == 0 or (not entries.is_empty() and seq != entries[-1].seq + 1):
			return {}
		if n == 0 or n > NAME_BYTES or m == 0 or m > CHAT_BYTES or at + n + m > packet.size():
			return {}
		var nick := packet.slice(at, at + n)
		var raw := packet.slice(at + n, at + n + m)
		if not Protocol._utf8(nick) or not Protocol._utf8(raw):
			return {}
		var nickname := nick.get_string_from_utf8()
		var text := raw.get_string_from_utf8()
		if nickname.length() > NAME_CHARS or text.length() > CHAT_CHARS or text.strip_edges().is_empty():
			return {}
		for c in nickname + text:
			if c.unicode_at(0) < 32 or c.unicode_at(0) in [127, 0x2028, 0x2029]:
				return {}
		entries.append({"seq": seq, "id": player, "time": stamp, "name": nickname, "text": text})
		at += n + m
	return {"kind": CHAT_PAGE, "nonce": packet.decode_u32(4), "generation": packet.decode_u32(8),
		"after": packet.decode_u32(12), "last": last, "entries": entries}

static func route_probe() -> PackedByteArray:
	var probe := _head(REGISTER)
	probe.resize(HEADER + KEY)
	probe.append_array("RTE1".to_ascii_buffer())
	return probe

static func routed(cookie: PackedByteArray, id: int, key: PackedByteArray, operation: PackedByteArray,
		generation: int, request: PackedByteArray, addresses: Array = []) -> PackedByteArray:
	var rest := operation.duplicate()
	_u32(rest, generation)
	var candidates := PackedByteArray()
	if generation > 0 and request[3] in [KEEPALIVE, ANSWER, GUEST_KEEP]:
		put_candidates(candidates, addresses)
	rest.append(candidates.size())
	rest.append_array(candidates)
	rest.append_array(request)
	return signed(ROUTED, cookie, id, key, rest)

## Only inside ROUTED. The paired guest can refresh its own endpoint without
## replaying a JOIN or acquiring a different seat.
static func guest_keep(cookie: PackedByteArray, code: int, token: PackedByteArray) -> PackedByteArray:
	var bytes := _head(GUEST_KEEP)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(token)
	return bytes
## MATCH_OFF's reasons: a player declined, the time to answer ran out, a player left the queue (or
## this game is no longer in it), the server could not make the room.
const OFF_REASONS := {1: "declined", 2: "timeout", 3: "left", 4: "busy"}
## Between the two players (hole punching).
const PROBE := 10
const PROBE_ACK := 11
## ERROR's reasons, as the session closes with them: no such room, full, the server busy, another
## version; a nickname the server does not take, a number and key it does not know, too many tries;
## a locked room asked for without its password or with a wrong one, a room of another game.
const REASONS := {1: "no_room", 2: "full", 3: "busy", 4: "server_version", 5: "bad_name", 6: "bad_auth", 7: "too_many",
	8: "need_password", 9: "wrong_password", 10: "other_game", 11: "match_suspended"}
const OTHER_VERSION := 4
## A listed room's flags: locked, playing (a guest is in), of another game, with a name of its own,
## with the stage its host set.
const LOCKED := 1
const PLAYING := 2
const OTHER := 4
const NAMED_ROOM := 8
const STAGED := 64

static func is_relay(packet: PackedByteArray) -> bool:
	return packet.size() >= HEADER and packet[0] == MAGIC[0] and packet[1] == MAGIC[1]

static func _head(kind: int) -> PackedByteArray:
	return PackedByteArray([MAGIC[0], MAGIC[1], VERSION, kind])

static func _u32(bytes: PackedByteArray, value: int) -> void:
	var at := bytes.size()
	bytes.resize(at + 4)
	bytes.encode_u32(at, value & 0xFFFFFFFF)

## A request that says who asks: the header, the cookie, the player's number, the MAC under its key
## over all but the MAC itself (zeros for number 0, or without a key), then `rest`.
static func signed(kind: int, cookie: PackedByteArray, id: int, key: PackedByteArray, rest: PackedByteArray) -> PackedByteArray:
	var bytes := _head(kind)
	bytes.append_array(cookie)
	_u32(bytes, id if key.size() == USER_KEY else 0)
	if id > 0 and key.size() == USER_KEY:
		var whole := bytes.duplicate()
		whole.append_array(rest)
		bytes.append_array(mac_of(key, whole))
	else:
		var none := PackedByteArray()
		none.resize(MAC)
		bytes.append_array(none)
	bytes.append_array(rest)
	return bytes

## Host: asks for a room, saying who it is (`id` 0: nobody in particular, a room the list does not
## show), its game's tag, the room's rules byte and password ("" open to anyone), and its addresses
## as [host, port] pairs (the server adds the one it sees).
static func register(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, tag: PackedByteArray, rules: int,
		password: String, candidates: Array) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.append_array(tag)
	rest.append(rules)
	put_password(rest, password)
	put_candidates(rest, candidates)
	return signed(REGISTER, cookie, id, key, rest)

## Host: the room is still here, whether it takes a guest, its round trip to the server (ms,
## negative not known), and its rules and password now.
static func keepalive(cookie: PackedByteArray, code: int, secret: PackedByteArray, open: bool, rules: int = 0,
		password: String = "", rtt_ms: float = -1.0) -> PackedByteArray:
	var bytes := _head(KEEPALIVE)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(secret)
	bytes.append(1 if open else 0)
	var rtt := 0 if rtt_ms < 0.0 else clampi(roundi(rtt_ms), 1, RTT_MOST)
	bytes.append(rtt & 0xFF)
	bytes.append(rtt >> 8)
	bytes.append(rules)
	put_password(bytes, password)
	return bytes

## Host: the room's name.
static func room_name(cookie: PackedByteArray, code: int, secret: PackedByteArray, title: String) -> PackedByteArray:
	var bytes := _head(ROOM_NAME)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(secret)
	var raw := title.to_utf8_buffer()
	bytes.append(raw.size())
	bytes.append_array(raw)
	return bytes

## Host: the stage its room's rules set (its id).
static func room_stage(cookie: PackedByteArray, code: int, secret: PackedByteArray, stage: String) -> PackedByteArray:
	var bytes := _head(ROOM_STAGE)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(secret)
	var raw := stage.to_ascii_buffer()
	bytes.append(raw.size())
	bytes.append_array(raw)
	return bytes

## Guest: asks for the room with this code, saying who it is, with its game's tag and the password
## it was given ("" for none).
static func join(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, code: int, tag: PackedByteArray,
		password: String, candidates: Array) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	_u32(rest, code)
	rest.append_array(tag)
	put_password(rest, password)
	put_candidates(rest, candidates)
	return signed(JOIN, cookie, id, key, rest)

static func bot_request(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int,
		op: int, token: PackedByteArray) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.append(op)
	rest.append_array(token)
	return signed(BOT_REQUEST, cookie, id, key, rest)

## A page of the room list from `offset` (with LIST_STAGES, the rooms' stages too), as this game (its
## tag) sees it.
static func list_request(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, offset: int,
		tag: PackedByteArray) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.resize(rest.size() + 2)
	rest.encode_u16(4, clampi(offset, 0, 0xFFFF))
	rest.append_array(tag)
	return signed(LIST, cookie, id, key, rest)

## The games online and the rooms, as this game (its tag) sees them; asked with its session mark
## (SESSION bytes; none leaves it out), the game itself counts online.
static func stats_request(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, tag: PackedByteArray,
		session := PackedByteArray()) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.append_array(tag)
	if session.size() == SESSION:
		rest.append_array(session)
	return signed(STATS, cookie, id, key, rest)

## The other players available for a match and the players in connected rooms. No check-in.
static func activity_request(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int,
		tag: PackedByteArray) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.append_array(tag)
	return signed(ACTIVITY, cookie, id, key, rest)

## Random matches: asks to be matched as this player (the server takes players only: the other is
## told who it meets), with this game's tag (only the same game is paired) and its addresses, which
## the room made for a match passes on; sent again every second, it keeps the place.
static func queue(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, tag: PackedByteArray,
		candidates: Array, rtt_ms: float = -1.0, avatar: int = 0) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	rest.append_array(tag)
	put_candidates(rest, candidates)
	var rtt := 0 if rtt_ms < 0.0 else clampi(roundi(rtt_ms), 1, RTT_MOST)
	rest.append(rtt & 0xFF)
	rest.append(rtt >> 8)
	if avatar > 0 and avatar <= 255:
		rest.append(avatar)
	return signed(QUEUE, cookie, id, key, rest)

## The answer to the invitation `invite` of the queueing with this nonce.
static func answer(cookie: PackedByteArray, nonce: int, invite: int, accept: bool) -> PackedByteArray:
	var bytes := _head(ANSWER)
	bytes.append_array(cookie)
	_u32(bytes, nonce)
	_u32(bytes, invite)
	bytes.append(1 if accept else 0)
	return bytes

## Leaves the queue (an invitation this game is in falls through).
static func queue_leave(cookie: PackedByteArray, nonce: int) -> PackedByteArray:
	var bytes := _head(QUEUE_LEAVE)
	bytes.append_array(cookie)
	_u32(bytes, nonce)
	return bytes

## A password field: its digit count, then the digits (one that is not 4 to 8 ASCII digits goes as
## none: password_digits() makes them).
static func put_password(bytes: PackedByteArray, text: String) -> void:
	var digits := password_digits(text)
	bytes.append(digits.length())
	bytes.append_array(digits.to_ascii_buffer())

## A room password as typed: 4 to 8 digits (full-width ones too, spaces and dashes between them
## dropped), as plain ASCII digits; "" when it is not one.
static func password_digits(text: String) -> String:
	var digits := ""
	for character in text.strip_edges():
		var point := character.unicode_at(0)
		if point >= 0xFF10 and point <= 0xFF19:
			digits += char(point - 0xFF10 + 48)
		elif point >= 48 and point <= 57:
			digits += character
		elif not character in [" ", "-", "　", "－"]:
			return ""
	return digits if digits.length() >= PASSWORD_MIN and digits.length() <= PASSWORD_MAX else ""

## A room's rules ({match_format, stage_pick, online_delay}, OnlineSession.valid_rules()) as the
## byte the server keeps: bit 0 one on one, bit 1 a stage the host set (ROOM_STAGE says
## which), bits 2 to 4 the input delay plus one (0: 自动).
static func rules_byte(rules: Dictionary) -> int:
	var delay := clampi(int(rules.get("online_delay", -1)), -1, 4)
	return (1 if rules.get("match_format") == "solo" else 0) | (2 if rules.get("stage_pick", "random") != "random" else 0) | ((delay + 1) << 2)

## The rules a listed room's byte says; a stage the host set is "manual" here (the entry's `stage`
## says which).
static func rules_of(value: int) -> Dictionary:
	return {"match_format": "solo" if value & 1 else "team", "stage_pick": "manual" if value & 2 else "random",
		"online_delay": clampi((value >> 2) - 1, -1, 4)}

## Host: closes the room.
static func leave(cookie: PackedByteArray, code: int, secret: PackedByteArray) -> PackedByteArray:
	var bytes := _head(LEAVE)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(secret)
	return bytes

## Guest: gives the room up (it left, or never got in), so the next guest need not wait.
static func quit(cookie: PackedByteArray, code: int, token: PackedByteArray) -> PackedByteArray:
	var bytes := _head(QUIT)
	bytes.append_array(cookie)
	_u32(bytes, code)
	bytes.append_array(token)
	return bytes

## A player gives its nickname (a new one, or the same to check in; "" asks for the one kept), its
## number and the MAC under its key saying who it is; the server answers NAMED.
static func name_request(cookie: PackedByteArray, id: int, key: PackedByteArray, nonce: int, nickname: String) -> PackedByteArray:
	var rest := PackedByteArray()
	_u32(rest, nonce)
	_name(rest, nickname)
	return signed(NAME, cookie, id, key, rest)

## The MAC of a request that says who asks: HMAC-SHA256 under the player's key, cut to MAC bytes.
static func mac_of(key: PackedByteArray, message: PackedByteArray) -> PackedByteArray:
	var context := HMACContext.new()
	context.start(HashingContext.HASH_SHA256, key)
	context.update(message)
	return context.finish().slice(0, MAC)

## A nickname field: its byte count, then its UTF-8 (one too long goes empty: the caller checks).
static func _name(bytes: PackedByteArray, nickname: String) -> void:
	var raw := nickname.to_utf8_buffer()
	if raw.size() > NAME_BYTES:
		raw = PackedByteArray()
	bytes.append(raw.size())
	bytes.append_array(raw)

## A probe (PROBE or PROBE_ACK) to the other player: the pair token and who sends it (0 the host,
## 1 the guest).
static func probe(kind: int, token: PackedByteArray, side: int) -> PackedByteArray:
	var bytes := _head(kind)
	bytes.append_array(token)
	bytes.append(side)
	return bytes

## [host, port] pairs, each address in get_packet_ip()'s notation, as a candidate list (those that
## are not addresses are left out, at most MAX_CANDIDATES).
static func put_candidates(bytes: PackedByteArray, candidates: Array) -> void:
	var items: Array[PackedByteArray] = []
	for entry: Array in candidates:
		var address := ip_bytes(str(entry[0]))
		var port := int(entry[1])
		if address.is_empty() or port <= 0 or port > 65535 or items.size() >= MAX_CANDIDATES:
			continue
		var item := PackedByteArray([4 if address.size() == 4 else 6, 0, 0])
		item.encode_u16(1, port)
		item.append_array(address)
		items.append(item)
	bytes.append(items.size())
	for item in items:
		bytes.append_array(item)

## The candidate list at `at` as [host, port] pairs, if it fills the packet to its end; else null.
static func read_candidates(packet: PackedByteArray, at: int) -> Variant:
	if at >= packet.size():
		return null
	var count := int(packet[at])
	at += 1
	if count > MAX_CANDIDATES:
		return null
	var found: Array = []
	for n in range(count):
		if at + 3 > packet.size():
			return null
		var family := int(packet[at])
		var size := 4 if family == 4 else 16 if family == 6 else 0
		var port := packet.decode_u16(at + 1)
		if size == 0 or port == 0 or at + 3 + size > packet.size():
			return null
		found.append([ip_text(packet.slice(at + 3, at + 3 + size)), port])
		at += 3 + size
	return found if at == packet.size() else null

## A server's or a player's packet as {"kind", fields}; {} if it is not one, or malformed.
static func read(packet: PackedByteArray) -> Dictionary:
	if not is_relay(packet):
		return {}
	var kind := int(packet[3])
	var size := packet.size()
	if packet[2] != VERSION:
		if kind == ERROR and size == HEADER + 5 and packet.decode_u32(4) == 0 and packet[8] == OTHER_VERSION:
			return {"kind": kind, "nonce": 0, "reason": OTHER_VERSION}
		return {}
	match kind:
		BOT_REPLY:
			if size == 10 + KEY and packet[8] < 8 and packet[9] <= 60:
				return {"kind": kind, "nonce": packet.decode_u32(4), "flags": int(packet[8]),
					"seconds": int(packet[9]), "token": packet.slice(10)}
		CHAT_PAGE:
			return _chat_page(packet)
		CHAT_ACK:
			if size == 13 and packet[12] < CHAT_STATUS.size() and (packet[12] == 0) == (packet.decode_u32(8) > 0):
				return {"kind": kind, "nonce": packet.decode_u32(4), "seq": packet.decode_u32(8),
					"error": CHAT_STATUS[packet[12]]}
		COOKIE, ROUTE_COOKIE:
			if size == HEADER + KEY:
				return {"kind": kind, "cookie": packet.slice(HEADER)}
		REGISTERED:
			if size == HEADER + 8 + KEY:
				return {"kind": kind, "nonce": packet.decode_u32(4), "code": packet.decode_u32(8), "secret": packet.slice(12)}
		STATUS:
			if size == HEADER + 5:
				return {"kind": kind, "code": packet.decode_u32(4), "alive": packet[8] != 0}
		ERROR:
			if size == HEADER + 5:
				return {"kind": kind, "nonce": packet.decode_u32(4), "reason": int(packet[8])}
		PEER:
			if size > HEADER + 8 + KEY:
				var candidates: Variant = read_candidates(packet, HEADER + 8 + KEY)
				if candidates != null:
					return {"kind": kind, "nonce": packet.decode_u32(4), "code": packet.decode_u32(8),
						"token": packet.slice(12, 12 + KEY), "candidates": candidates}
		PROBE, PROBE_ACK:
			if size == HEADER + KEY + 1 and packet[HEADER + KEY] <= 1:
				return {"kind": kind, "token": packet.slice(HEADER, HEADER + KEY), "side": int(packet[HEADER + KEY])}
		SIGNED_UP, NAMED:
			# The nonce, the player's number and its nickname as the server keeps it.
			if size > HEADER + 9:
				var count := int(packet[HEADER + 8])
				var raw := packet.slice(HEADER + 9)
				if count > 0 and count <= NAME_BYTES and raw.size() == count and Protocol._utf8(raw):
					return {"kind": kind, "nonce": packet.decode_u32(4), "id": packet.decode_u32(8), "name": raw.get_string_from_utf8()}
		ROOM_NAMED:
			# The room's code and its name as the server keeps it ("" when it took none).
			if size > HEADER + 4 and size == HEADER + 5 + packet[HEADER + 4]:
				return {"kind": kind, "code": packet.decode_u32(4)}
		ROOM_STAGED:
			# The room's code and the stage the server keeps ("" when it took none).
			if size > HEADER + 4 and size == HEADER + 5 + packet[HEADER + 4]:
				var kept := packet.slice(HEADER + 5)
				if Protocol._utf8(kept):
					return {"kind": kind, "code": packet.decode_u32(4), "stage": kept.get_string_from_utf8()}
		LISTED:
			return _read_listed(packet)
		COUNTED:
			# The nonce, the players online, the rooms of this game waiting, the rooms playing.
			if size == HEADER + 16:
				return {"kind": kind, "nonce": packet.decode_u32(4), "online": packet.decode_u32(8), "waiting": packet.decode_u32(12),
					"playing": packet.decode_u32(16)}
		ACTIVE:
			if size == HEADER + 12 or size == HEADER + 16:
				var counts := {"kind": kind, "nonce": packet.decode_u32(4), "searching": packet.decode_u32(8),
					"battling": packet.decode_u32(12)}
				if size == HEADER + 16:
					if (int(counts.nonce) & ACTIVITY_WAITING) == 0:
						return {}
					counts.waiting = packet.decode_u32(16)
				return counts
		QUEUED:
			if size == HEADER + 4:
				return {"kind": kind, "nonce": packet.decode_u32(4)}
		MATCH:
			# The nonce, the invitation, the other player's number, the seconds to answer, its nickname,
			# then (to a game that sent its own) the other player's round trip to the server (0 not known).
			if size > HEADER + 14:
				var length := int(packet[HEADER + 13])
				var raw := packet.slice(HEADER + 14)
				var rtt := 0
				var avatar := int(raw[-1]) if raw.size() == length + 3 else 0
				if raw.size() == length + 2 or raw.size() == length + 3:
					rtt = mini(raw.decode_u16(length), RTT_MOST)
					raw = raw.slice(0, length)
				if length <= NAME_BYTES and raw.size() == length and Protocol._utf8(raw):
					return {"kind": kind, "nonce": packet.decode_u32(4), "match": packet.decode_u32(8), "id": packet.decode_u32(12),
						"seconds": int(packet[HEADER + 12]), "name": raw.get_string_from_utf8(), "rtt": rtt, "avatar": avatar}
		MATCHED:
			# The nonce, the invitation, the side (0 hosts, 1 joins), the room's code and (the host's) secret.
			if size == HEADER + 13 + KEY and packet[HEADER + 8] <= 1:
				return {"kind": kind, "nonce": packet.decode_u32(4), "match": packet.decode_u32(8), "side": int(packet[HEADER + 8]),
					"code": packet.decode_u32(HEADER + 9), "secret": packet.slice(HEADER + 13)}
		MATCH_OFF:
			# The nonce, the invitation, why it fell through, whether this game waits again.
			if size == HEADER + 10 and packet[HEADER + 9] <= 1:
				return {"kind": kind, "nonce": packet.decode_u32(4), "match": packet.decode_u32(8),
					"reason": OFF_REASONS.get(int(packet[HEADER + 8]), "left"), "requeued": packet[HEADER + 9] == 1}
	return {}

## LISTED: the nonce, how many rooms the list has, where this page starts and how many it holds,
## then each room: its code, its host's number, its flags, its rules byte, its host's round trip to
## the server (u16 ms, 0 not known), its host's nickname and, flagged NAMED_ROOM, its own name and,
## flagged STAGED, the id of the stage its host set.
## Rooms are read as {code, id, name, room, stage, locked, playing, other, rules, rtt} (`room` ""
## without a name, `stage` "" when none is named; rtt in ms, -1 not known).
static func _read_listed(packet: PackedByteArray) -> Dictionary:
	var size := packet.size()
	if size < HEADER + 9:
		return {}
	var count := int(packet[HEADER + 8])
	if count > LIST_PAGE:
		return {}
	var at := HEADER + 9
	var rooms: Array = []
	for n in range(count):
		if at + 13 > size:
			return {}
		var flags := int(packet[at + 8])
		var rtt := packet.decode_u16(at + 10)
		var length := int(packet[at + 12])
		var raw := packet.slice(at + 13, at + 13 + length)
		if length == 0 or length > NAME_BYTES or raw.size() != length or not Protocol._utf8(raw) or packet[at + 9] >= 32 or rtt > RTT_MOST:
			return {}
		var title := PackedByteArray()
		if flags & NAMED_ROOM != 0:
			var start := at + 14 + length
			if start > size:
				return {}
			title = packet.slice(start, start + packet[start - 1])
			if title.is_empty() or title.size() != packet[start - 1] or title.size() > RoomName.BYTES or not Protocol._utf8(title):
				return {}
		var stage := ""
		var after := at + 13 + length + (0 if title.is_empty() else 1 + title.size())
		if flags & STAGED != 0:
			if after >= size:
				return {}
			var id := packet.slice(after + 1, after + 1 + packet[after])
			if id.size() != packet[after] or id.size() > STAGE_BYTES or not Protocol._utf8(id):
				return {}
			stage = id.get_string_from_utf8()
			if not stage.is_valid_ascii_identifier():
				return {}
			after += 1 + id.size()
		rooms.append({"code": packet.decode_u32(at), "id": packet.decode_u32(at + 4), "name": raw.get_string_from_utf8(),
			"room": title.get_string_from_utf8(), "stage": stage, "locked": flags & LOCKED != 0, "playing": flags & PLAYING != 0, "other": flags & OTHER != 0,
			"rules": rules_of(int(packet[at + 9])), "rtt": rtt if rtt > 0 else -1})
		if flags & BOT_ROOM:
			if rooms[-1].code != 0 or rooms[-1].id != 0:
				return {}
			rooms[-1].bot = true
			rooms[-1].held = flags & BOT_HELD != 0
		at = after
	if at != size:
		return {}
	return {"kind": LISTED, "nonce": packet.decode_u32(4), "total": packet.decode_u16(8), "offset": packet.decode_u16(10), "rooms": rooms}

## An address as its bytes: 4 for IPv4, 16 for IPv6 (as Godot writes it, or with "::" or a
## trailing IPv4); an IPv4-mapped IPv6 address gives its IPv4 bytes. Empty if it is neither.
static func ip_bytes(address: String) -> PackedByteArray:
	if not address.contains(":"):
		return _ipv4(address)
	var text := address
	var last := text.rfind(":")
	if text.substr(last + 1).contains("."):
		var tail := _ipv4(text.substr(last + 1))
		if tail.is_empty():
			return PackedByteArray()
		text = text.substr(0, last + 1) + "%x:%x" % [(tail[0] << 8) | tail[1], (tail[2] << 8) | tail[3]]
	var halves := text.split("::")
	if halves.size() > 2:
		return PackedByteArray()
	var head: Variant = _groups(halves[0])
	var rest: Variant = _groups(halves[1]) if halves.size() == 2 else []
	if head == null or rest == null:
		return PackedByteArray()
	var missing: int = 8 - head.size() - rest.size()
	if (halves.size() == 1 and missing != 0) or (halves.size() == 2 and missing < 1):
		return PackedByteArray()
	var groups: Array = head.duplicate()
	for n in range(missing):
		groups.append(0)
	groups.append_array(rest)
	var bytes := PackedByteArray()
	for group: int in groups:
		bytes.append(group >> 8)
		bytes.append(group & 0xFF)
	if _mapped(bytes):
		return bytes.slice(12)
	return bytes

## The bytes of an address in get_packet_ip()'s notation.
static func ip_text(bytes: PackedByteArray) -> String:
	if bytes.size() == 16 and _mapped(bytes):
		bytes = bytes.slice(12)
	if bytes.size() == 4:
		return "%d.%d.%d.%d" % [bytes[0], bytes[1], bytes[2], bytes[3]]
	if bytes.size() != 16:
		return ""
	var groups: PackedStringArray = []
	for n in range(8):
		groups.append("%x" % ((bytes[n * 2] << 8) | bytes[n * 2 + 1]))
	return ":".join(groups)

static func _mapped(bytes: PackedByteArray) -> bool:
	if bytes.size() != 16 or bytes[10] != 0xFF or bytes[11] != 0xFF:
		return false
	for n in range(10):
		if bytes[n] != 0:
			return false
	return true

static func _ipv4(text: String) -> PackedByteArray:
	var octets := text.split(".")
	var bytes := PackedByteArray()
	if octets.size() != 4:
		return bytes
	for octet in octets:
		if octet.is_empty() or octet.length() > 3 or not octet.is_valid_int() or not octet[0].is_valid_int() or octet.to_int() > 255:
			return PackedByteArray()
		bytes.append(octet.to_int())
	return bytes

static func _groups(text: String) -> Variant:
	var found: Array = []
	if text.is_empty():
		return found
	for part in text.split(":"):
		# is_valid_hex_number() takes a sign too.
		if part.is_empty() or part.length() > 4 or not part.is_valid_hex_number() or part[0] in ["+", "-"]:
			return null
		found.append(part.hex_to_int())
	return found
