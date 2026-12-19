extends RefCounted

const Protocol = preload("res://scripts/net/protocol.gd")
const FRAGMENT := 1000
## seq u32, index u8, count u8, length u16.
const SEGMENT_HEAD := 8
## Fragments in flight at once.
const WINDOW := 64
const MIN_RETRY_MS := 120.0

var next_seq := 1
## Fragments sent and not acknowledged: seq -> {"index", "count", "payload", "sent_ms", "tries"}.
var outgoing: Dictionary = {}
## The last fragment received in order.
var received := 0
var early: Dictionary = {}
var parts: Array[PackedByteArray] = []
var inbox: Array[Dictionary] = []
var ack_due := false
var retry_ms := 250.0
var resent := 0

func send(message: Dictionary) -> void:
	var bytes := Protocol.encode_message(message)
	var count := maxi(1, ceili(bytes.size() / float(FRAGMENT)))
	assert(count <= 255, "a control message must fit 255 fragments")
	for i in range(count):
		outgoing[next_seq] = {"index": i, "count": count, "payload": bytes.slice(i * FRAGMENT, mini(bytes.size(), (i + 1) * FRAGMENT)),
			"sent_ms": -1.0e12, "tries": 0}
		next_seq += 1

## Retry time from the measured round trip.
func set_rtt(rtt_ms: float) -> void:
	retry_ms = maxf(MIN_RETRY_MS, rtt_ms * 1.5 + 40.0)

func idle() -> bool:
	return outgoing.is_empty()

func _ack_body() -> PackedByteArray:
	var body := PackedByteArray()
	body.resize(4)
	body.encode_u32(0, received)
	return body

func _append(body: PackedByteArray, seq: int, part: Dictionary) -> void:
	var payload: PackedByteArray = part.payload
	var at := body.size()
	body.resize(at + SEGMENT_HEAD)
	body.encode_u32(at, seq)
	body[at + 4] = int(part.index)
	body[at + 5] = int(part.count)
	body.encode_u16(at + 6, payload.size())
	body.append_array(payload)

## The oldest missing fragments, including any gap before the recovery
## offer. Copying must not postpone DATA retries or consume their ack.
func recovery_copy(budget: int) -> PackedByteArray:
	var body := _ack_body()
	var count := 0
	for seq: int in outgoing:
		var part: Dictionary = outgoing[seq]
		if count >= WINDOW or body.size() + SEGMENT_HEAD + part.payload.size() > budget:
			break
		_append(body, seq, part)
		count += 1
	return body

## The DATA bodies to send now: due fragments packed up to the packet size, or a bare ack.
func bodies(now_ms: float) -> Array[PackedByteArray]:
	var result: Array[PackedByteArray] = []
	var body := _ack_body()
	var carried := 0
	var looked := 0
	for seq: int in outgoing:
		looked += 1
		if looked > WINDOW:
			break
		var part: Dictionary = outgoing[seq]
		if now_ms - float(part.sent_ms) < retry_ms:
			continue
		var payload: PackedByteArray = part.payload
		if body.size() + SEGMENT_HEAD + payload.size() > Protocol.MAX_PACKET - Protocol.HEADER:
			result.append(body)
			body = _ack_body()
		_append(body, seq, part)
		carried += 1
		part.sent_ms = now_ms
		part.tries = int(part.tries) + 1
		if int(part.tries) > 1:
			resent += 1
	if carried > 0 or ack_due or body.size() > 4:
		result.append(body)
	ack_due = false
	return result

## A DATA body from the peer. Returns false if it is malformed (the rest is then dropped).
func receive(body: PackedByteArray) -> bool:
	if body.size() < 4:
		return false
	var ack := body.decode_u32(0)
	for seq: int in outgoing.keys():
		if seq <= ack:
			outgoing.erase(seq)
	var at := 4
	while at < body.size():
		if at + SEGMENT_HEAD > body.size():
			return false
		var seq := body.decode_u32(at)
		var index := int(body[at + 4])
		var count := int(body[at + 5])
		var length := body.decode_u16(at + 6)
		if count < 1 or index >= count or length > FRAGMENT or at + SEGMENT_HEAD + length > body.size() or seq == 0:
			return false
		var payload := body.slice(at + SEGMENT_HEAD, at + SEGMENT_HEAD + length)
		at += SEGMENT_HEAD + length
		ack_due = true
		if seq <= received or early.has(seq) or seq > received + WINDOW * 4:
			continue
		early[seq] = [index, count, payload]
	while early.has(received + 1):
		received += 1
		var part: Array = early[received]
		early.erase(received)
		if int(part[0]) == 0:
			parts.clear()
		if int(part[0]) != parts.size():
			parts.clear()
			continue
		parts.append(part[2])
		if int(part[0]) == int(part[1]) - 1:
			var whole := PackedByteArray()
			for piece in parts:
				whole.append_array(piece)
			parts.clear()
			var message := Protocol.decode_message(whole)
			if not message.is_empty():
				inbox.append(message)
	return true

func take() -> Array[Dictionary]:
	var messages := inbox
	inbox = []
	return messages
