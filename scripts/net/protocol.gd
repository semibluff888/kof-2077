extends RefCounted

const VERSION := 1
const MAGIC := [0x4B, 0x37]
const HEADER := 8
const MAX_PACKET := 1200
const INPUT := 1
const PING := 2
const PONG := 3
const DATA := 4
## The handshake, outside the reliable channel (the guest repeats its hello until answered).
const HELLO := 5
const WELCOME := 6
const REJECT := 7
## Session termination, independent of control fragments still waiting for a retry.
const LEAVE := 8
## Optional, negotiated by hello/welcome. Routed through the existing pair.
const PATH_CHALLENGE := 9
const PATH_REPLY := 10
## Authenticated probes sent only to a direct candidate during a relayed battle.
const DIRECT_CHALLENGE := 11
const DIRECT_REPLY := 12
const PROBE_END := HEADER + 1 + 4 + 4 + 8
## Domain separator for the authenticated candidate list inside reliable DATA.
const DIRECT_CANDIDATES := 13
## Distinct MAC domains for direct discovery during a frozen match.
const SYNC_CANDIDATES := 14
const SYNC_CHALLENGE := 15
const SYNC_REPLY := 16
## Signed, input-free proofs for either online mode before frame zero.
const ROOM_PROOF := 17
const ROOM_TRIAL := 18
## Mark a signed recovery INPUT copy as direct-path evidence only.
const SYNC_COPY := 2
## Optional trailer on recovery INPUTs: side, round, echoed relay challenge,
## one reliable body and a pair MAC. Ordinary INPUT decoding stays strict.
const RECOVERY_PREFIX := 1 + 4 + 8
## Optional u16 sequence and u16 echo within this recovery round.
const INPUT_PROOF := 4
## The host listens on PORT, or the next free one of the PORT_TRIES after it.
const PORT := 27077
const PORT_TRIES := 10
## The most input bytes one INPUT packet carries.
const MAX_INPUTS := 64
const INPUT_FIXED := HEADER + 25

static func _header(kind: int, token: int) -> PackedByteArray:
	var bytes := PackedByteArray([MAGIC[0], MAGIC[1], VERSION, kind, 0, 0, 0, 0])
	bytes.encode_u32(4, token & 0xFFFFFFFF)
	return bytes

## {"kind", "token"} for a packet of this protocol, {} for anything else.
static func header(packet: PackedByteArray) -> Dictionary:
	if packet.size() < HEADER or packet.size() > MAX_PACKET or packet[0] != MAGIC[0] or packet[1] != MAGIC[1] or packet[2] != VERSION:
		return {}
	return {"kind": int(packet[3]), "token": packet.decode_u32(4)}

## Our input bytes from frame `start`, what we have of the peer's (`ack`, -1: nothing), our
## frame and lead for the time sync, and our latest checksum (`sum_frame` -1: none).
static func input_packet(token: int, match_id: int, ack: int, frame: int, lead: float, sum_frame: int, sum: int, start: int, inputs: PackedByteArray) -> PackedByteArray:
	var bytes := _header(INPUT, token)
	var count := mini(inputs.size(), MAX_INPUTS)
	bytes.resize(INPUT_FIXED + count)
	bytes.encode_u16(8, match_id & 0xFFFF)
	bytes.encode_s32(10, ack)
	bytes.encode_s32(14, frame)
	bytes.encode_s16(18, clampi(roundi(lead * 100.0), -32768, 32767))
	bytes.encode_s32(20, sum_frame)
	bytes.encode_u32(24, sum & 0xFFFFFFFF)
	bytes.encode_s32(28, start)
	bytes[32] = count
	for i in range(count):
		bytes[INPUT_FIXED + i] = inputs[i]
	return bytes

static func read_input(packet: PackedByteArray) -> Dictionary:
	if packet.size() != input_end(packet):
		return {}
	var start := packet.decode_s32(28)
	if start < 0:
		return {}
	return {"match": packet.decode_u16(8), "ack": packet.decode_s32(10), "frame": packet.decode_s32(14),
		"lead": packet.decode_s16(18) / 100.0, "sum_frame": packet.decode_s32(20), "sum": packet.decode_u32(24),
		"start": start, "inputs": packet.slice(INPUT_FIXED)}

static func input_end(packet: PackedByteArray) -> int:
	if packet.size() < INPUT_FIXED or packet[32] > MAX_INPUTS:
		return -1
	return INPUT_FIXED + packet[32]

static func add_recovery(packet: PackedByteArray, side: int, recovery: int, echo: PackedByteArray, body: PackedByteArray) -> void:
	var at := packet.size()
	packet.resize(at + RECOVERY_PREFIX)
	packet[at] = side
	packet.encode_u32(at + 1, recovery)
	for i in range(8):
		packet[at + 5 + i] = echo[i] if echo.size() == 8 else 0
	packet.append_array(body)

static func leave_packet(token: int) -> PackedByteArray:
	return _header(LEAVE, token)

## Signed by the session using the pair key. The key itself must never
## go to a candidate, which may no longer belong to the opponent.
static func direct_probe(kind: int, token: int, side: int, match_id: int, recovery: int, challenge: PackedByteArray) -> PackedByteArray:
	var packet := _header(kind, token)
	packet.resize(PROBE_END - 8)
	packet[HEADER] = side
	packet.encode_u32(HEADER + 1, match_id)
	packet.encode_u32(HEADER + 5, recovery)
	packet.append_array(challenge)
	return packet

static func ping_packet(kind: int, token: int, stamp: int) -> PackedByteArray:
	var bytes := _header(kind, token)
	bytes.resize(HEADER + 4)
	bytes.encode_u32(HEADER, stamp & 0xFFFFFFFF)
	return bytes

static func read_stamp(packet: PackedByteArray) -> int:
	return packet.decode_u32(HEADER) if packet.size() == HEADER + 4 else -1

## A DATA packet: the reliable channel's cumulative ack and its segments, already encoded.
static func data_packet(token: int, body: PackedByteArray) -> PackedByteArray:
	var bytes := _header(DATA, token)
	bytes.append_array(body)
	return bytes

## A handshake packet: one control message after the header.
static func message_packet(kind: int, token: int, message: Dictionary) -> PackedByteArray:
	var bytes := _header(kind, token)
	bytes.append_array(encode_message(message))
	return bytes

static func read_message_packet(packet: PackedByteArray) -> Dictionary:
	return decode_message(packet.slice(HEADER)) if packet.size() > HEADER else {}

## Control message values: a type byte, then the value. Ints and floats take 8 bytes, strings
## (UTF-8) and byte arrays a u32 length, arrays a u32 count of values, dictionaries a u32 count
## of key-value pairs (keys strings or ints). At most MAX_DEPTH containers deep.
const T_NIL := 0
const T_FALSE := 1
const T_TRUE := 2
const T_INT := 3
const T_FLOAT := 4
const T_STRING := 5
const T_ARRAY := 6
const T_DICTIONARY := 7
const T_BYTES := 8
const MAX_DEPTH := 8

## A control message as bytes; a message is a Dictionary with a String "t".
static func encode_message(message: Dictionary) -> PackedByteArray:
	return encode_value(message)

static func encode_value(value: Variant) -> PackedByteArray:
	var out := PackedByteArray()
	_put(out, value, 0)
	return out

static func _put(out: PackedByteArray, value: Variant, depth: int) -> void:
	var at := out.size()
	match typeof(value):
		TYPE_NIL:
			out.append(T_NIL)
		TYPE_BOOL:
			out.append(T_TRUE if value else T_FALSE)
		TYPE_INT:
			out.resize(at + 9)
			out[at] = T_INT
			out.encode_s64(at + 1, value)
		TYPE_FLOAT:
			out.resize(at + 9)
			out[at] = T_FLOAT
			out.encode_double(at + 1, value)
		TYPE_STRING, TYPE_STRING_NAME:
			_put_sized(out, T_STRING, String(value).to_utf8_buffer())
		TYPE_PACKED_BYTE_ARRAY:
			_put_sized(out, T_BYTES, value)
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY:
			if depth >= MAX_DEPTH:
				push_error("Protocol: a control message nests deeper than %d" % MAX_DEPTH)
				out.append(T_NIL)
				return
			_put_sized(out, T_ARRAY, PackedByteArray(), value.size())
			for item: Variant in value:
				_put(out, item, depth + 1)
		TYPE_DICTIONARY:
			if depth >= MAX_DEPTH:
				push_error("Protocol: a control message nests deeper than %d" % MAX_DEPTH)
				out.append(T_NIL)
				return
			_put_sized(out, T_DICTIONARY, PackedByteArray(), value.size())
			for key: Variant in value:
				_put(out, key, depth + 1)
				_put(out, value[key], depth + 1)
		_:
			push_error("Protocol: a control message holds only plain values, not %s" % type_string(typeof(value)))
			out.append(T_NIL)

static func _put_sized(out: PackedByteArray, kind: int, payload: PackedByteArray, count: int = -1) -> void:
	var at := out.size()
	out.resize(at + 5)
	out[at] = kind
	out.encode_u32(at + 1, payload.size() if count < 0 else count)
	out.append_array(payload)

## A control message from bytes: {} unless they hold exactly one well-formed dictionary with a
## String "t". Prints nothing, whatever the bytes are.
static func decode_message(bytes: PackedByteArray) -> Dictionary:
	var cursor := [0, true]
	var value: Variant = _take(bytes, cursor, 0)
	if not cursor[1] or cursor[0] != bytes.size() or not value is Dictionary or not value.get("t") is String:
		return {}
	return value

## The value at cursor[0], moving it on; on anything malformed cursor[1] turns false.
static func _take(bytes: PackedByteArray, cursor: Array, depth: int) -> Variant:
	var at: int = cursor[0]
	if at >= bytes.size():
		cursor[1] = false
		return null
	var kind := bytes[at]
	cursor[0] = at + 1
	match kind:
		T_NIL:
			return null
		T_FALSE:
			return false
		T_TRUE:
			return true
		T_INT, T_FLOAT:
			if at + 9 > bytes.size():
				cursor[1] = false
				return null
			cursor[0] = at + 9
			if kind == T_INT:
				return bytes.decode_s64(at + 1)
			var number := bytes.decode_double(at + 1)
			if is_nan(number) or is_inf(number):
				cursor[1] = false
			return number
		T_STRING, T_BYTES:
			var size := _size(bytes, cursor, 1)
			if size < 0:
				return null
			var chunk := bytes.slice(cursor[0], cursor[0] + size)
			cursor[0] += size
			if kind == T_BYTES:
				return chunk
			if not _utf8(chunk):
				cursor[1] = false
				return null
			return chunk.get_string_from_utf8()
		T_ARRAY, T_DICTIONARY:
			if depth >= MAX_DEPTH:
				cursor[1] = false
				return null
			var count := _size(bytes, cursor, 1 if kind == T_ARRAY else 2)
			if count < 0:
				return null
			var items: Variant = [] if kind == T_ARRAY else {}
			for n in range(count):
				var key: Variant = _take(bytes, cursor, depth + 1)
				if not cursor[1]:
					return null
				if kind == T_ARRAY:
					items.append(key)
					continue
				if not (key is String or key is int):
					cursor[1] = false
					return null
				var item: Variant = _take(bytes, cursor, depth + 1)
				if not cursor[1]:
					return null
				items[key] = item
			return items
	cursor[1] = false
	return null

## A u32 length or count at the cursor that the rest of the bytes can hold (each unit taking at
## least `unit` bytes); -1, with the cursor marked bad, if not.
static func _size(bytes: PackedByteArray, cursor: Array, unit: int) -> int:
	var at: int = cursor[0]
	if at + 4 > bytes.size():
		cursor[1] = false
		return -1
	var size := bytes.decode_u32(at)
	cursor[0] = at + 4
	if size * unit > bytes.size() - cursor[0]:
		cursor[1] = false
		return -1
	return size

## Whether the bytes are well-formed UTF-8 with no NUL (so decoding them prints nothing).
static func _utf8(bytes: PackedByteArray) -> bool:
	var at := 0
	while at < bytes.size():
		var lead := bytes[at]
		if lead == 0:
			return false
		if lead < 0x80:
			at += 1
			continue
		var extra := 1 if (lead & 0xE0) == 0xC0 else 2 if (lead & 0xF0) == 0xE0 else 3 if (lead & 0xF8) == 0xF0 else -1
		if extra < 0 or at + extra >= bytes.size():
			return false
		var point := lead & (0x1F if extra == 1 else 0x0F if extra == 2 else 0x07)
		for k in range(1, extra + 1):
			var next := bytes[at + k]
			if (next & 0xC0) != 0x80:
				return false
			point = (point << 6) | (next & 0x3F)
		if point < [0, 0x80, 0x800, 0x10000][extra] or point > 0x10FFFF or (point >= 0xD800 and point <= 0xDFFF):
			return false
		at += extra + 1
	return true
