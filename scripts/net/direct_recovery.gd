extends RefCounted
## Direct discovery only while the room or match is frozen. The relay may
## pass just a few datagrams, so hints never wait behind ordered controls.
## No probe, hint or trial INPUT can advance the simulation or its timeout.
const Protocol = preload("res://scripts/net/protocol.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
const DirectReturn = preload("res://scripts/net/direct_return.gd")
const START_MS := 1200.0
const PROBE_MS := 200.0
const MAX_PROBES := 6
const FRESH_MS := 650.0
const REFRESH_MS := 1500.0
const HINT_MS := 600.0
const GUARD_MS := 1100.0

var room: Node
var _crypto := Crypto.new()
var _rotation := 0
var _original: Array
var _hints := []
var _observed := []
var _revision := 0
var _received := 0
var _hint := PackedByteArray()
var _refresh_at := 0.0
var _hint_at := 0.0
var _probe_at := 0.0
var _start := 0.0
var _outgoing: Array = []
var _incoming := {}
var _target := []
var _verified := -1.0e12
var _sample := -1.0
var _activated := -1.0

func _init(session: Node, previous: Array) -> void:
	room = session
	_original = previous
	for entry: Array in room.relay.targets:
		if not _original.has(entry) and not room.relay.is_server(entry[0], entry[1]):
			_original.append(entry)
	_start = room.now() + START_MS
	room._sync_stats.merge({"direct_probes": 0, "direct_replies": 0, "direct_copies": 0,
		"direct_hints": 0, "direct_attempts": 0, "direct_fallbacks": 0})

func rebound() -> void:
	_outgoing.clear()
	_incoming.clear()
	_target = []
	_verified = -1.0e12
	_probe_at = 0.0
	_refresh_at = 0.0
	_hint_at = 0.0
	_activated = -1.0

func fell_back(time: float) -> void:
	if _activated < 0.0:
		return
	room._sync_stats.direct_fallbacks += 1
	rebound()
	_start = time + GUARD_MS

func _announce(time: float) -> void:
	if not room.link.has_method("local_port"):
		return
	var port: int = room.link.local_port()
	if port <= 0:
		return
	if time >= _refresh_at:
		_refresh_at = time + REFRESH_MS
		var hints := PackedByteArray([0, 0])
		hints.encode_u16(0, port)
		Packets.put_candidates(hints, room.relay.battle_candidates())
		_revision += 1
		_hint = DirectReturn.hint_packet(room, Protocol.SYNC_CANDIDATES, _revision, hints)
	if time >= _hint_at and not _hint.is_empty():
		_hint_at = time + HINT_MS
		room.link.send_to(_hint, room.relay.server_host, room.relay.server_port)

func _send(kind: int, nonce: PackedByteArray, target: Array) -> void:
	var packet := Protocol.direct_probe(kind, room.token, room.local_slot, room.route_match(), room.route_round(), nonce)
	packet.append_array(Packets.mac_of(room.relay.token, packet))
	room.link.send_to(packet, target[0], target[1])

func tick(time: float) -> void:
	if time < _start or time < _probe_at:
		return
	_probe_at = time + PROBE_MS
	_outgoing = _outgoing.filter(func(p): return time - p[2] <= FRESH_MS)
	for key in _incoming.keys():
		if time - _incoming[key][1] > FRESH_MS:
			_incoming.erase(key)
	var guarding := _activated >= 0.0 and time - _activated <= GUARD_MS
	if not guarding:
		_announce(time)
	var targets := [_target] if guarding else [_original[0]]
	if not guarding:
		for entry: Array in _observed + _hints + _original:
			if not targets.has(entry):
				targets.append(entry)
		# Keep the previous route and recently observed endpoints hot,
		# rotating the remainder for hosts with several interfaces.
		if targets.size() > MAX_PROBES:
			var rest := targets.slice(3)
			targets.resize(3)
			for i in range(MAX_PROBES - 3):
				targets.append(rest[_rotation % rest.size()])
				_rotation += 1
	for entry: Array in targets:
		var nonce := _crypto.generate_random_bytes(8)
		_outgoing.append([entry, nonce, time])
		_send(Protocol.SYNC_CHALLENGE, nonce, entry)
		room._sync_stats.direct_probes += 1
	if room.room_frozen() and ready(time):
		# There are no battle INPUTs yet. Echo the peer's challenge in a
		# distinct signed packet, only after our own challenge succeeded.
		_send(Protocol.ROOM_PROOF, _incoming[_target][0], _target)

func packet(bytes: PackedByteArray, kind: int, address: String, number: int, time: float) -> void:
	if kind == Protocol.SYNC_CANDIDATES:
		if not room.relay.is_server(address, number):
			return
		var targets := DirectReturn.read_hints(room, bytes, kind, _received, _original[0][0])
		if not targets.is_empty():
			_received = bytes.decode_u32(Protocol.HEADER + 9)
			_hints = targets
			room._sync_stats.direct_hints += 1
		return
	var end := Protocol.PROBE_END
	if number <= 0 or address.is_empty() or room.relay.is_server(address, number) \
			or bytes.size() != end + Packets.MAC or bytes[Protocol.HEADER] != 1 - room.local_slot \
			or bytes.decode_u32(Protocol.HEADER + 1) != room.route_match() or bytes.decode_u32(Protocol.HEADER + 5) != room.route_round() \
			or bytes.slice(end) != Packets.mac_of(room.relay.token, bytes.slice(0, end)):
		return
	var nonce := bytes.slice(end - 8, end)
	var source := [address, number]
	if kind == Protocol.ROOM_PROOF:
		# Our local port may have moved even if the peer kept its address.
		# Re-selecting the endpoint releases the old direct socket once.
		if room.room_frozen() and accepts(address, number, nonce, time) \
				and (not room._sync_stats.has("direct_ms") or room.link.peer_host != address or room.link.peer_port != number):
			_send(Protocol.ROOM_PROOF, _incoming[_target][0], _target)
			room._activate_direct(address, number, time)
		return
	if kind == Protocol.SYNC_CHALLENGE:
		if not _incoming.has(source) and _incoming.size() >= 2 * Packets.MAX_CANDIDATES + 4:
			return
		_incoming[source] = [nonce, time]
		_send(Protocol.SYNC_REPLY, nonce, source)
		if not _original.has(source) and not _observed.has(source):
			_observed.push_front(source)
			_observed.resize(mini(2, _observed.size()))
		return
	for probe: Array in _outgoing:
		if probe[0] != source or probe[1] != nonce or time - probe[2] > FRESH_MS:
			continue
		if source != _target and ready(time):
			return
		if not _incoming.has(source) and time - _verified <= FRESH_MS and source != _target:
			return
		_target = source
		_verified = time
		_sample = time - probe[2]
		room._sync_stats.direct_replies += 1
		return

func ready(time: float) -> bool:
	return time - _verified <= FRESH_MS and _incoming.has(_target) and time - _incoming[_target][1] <= FRESH_MS

## Reuse exactly the sampled input. A separate sender flag and signed
## challenge keep the copy out of normal input processing and relay proofs.
func send_copy(packet: PackedByteArray, time: float) -> void:
	if not ready(time):
		return
	var trial := packet.duplicate()
	var at := Protocol.input_end(trial)
	trial[at] |= Protocol.SYNC_COPY
	var echo: PackedByteArray = _incoming[_target][0]
	for i in range(8):
		trial[at + 5 + i] = echo[i]
	trial.append_array(Packets.mac_of(room.relay.token, trial))
	room.link.send_to(trial, _target[0], _target[1])
	room._sync_stats.direct_copies += 1

## The caller has checked the INPUT signature, match and round. Require
## an echo of our own challenge from this exact endpoint as well.
func accepts(address: String, number: int, echo: PackedByteArray, time: float) -> bool:
	if (_activated >= 0.0 and time - _activated <= GUARD_MS) or not ready(time) or _target != [address, number]:
		return false
	return _outgoing.any(func(p): return p[0] == _target and p[1] == echo and time - p[2] <= FRESH_MS)

func activated(time: float) -> float:
	_activated = time
	room._sync_stats.direct_attempts += 1
	room._sync_stats.direct_ms = roundi(time - room._sync_since)
	room._sync_stats.direct_family = "ipv6" if _target[0].contains(":") else "ipv4"
	return _sample
