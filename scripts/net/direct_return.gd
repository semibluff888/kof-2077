extends RefCounted
## One paired OnlineSession, after its first direct -> relay recovery. Owns
## neither a socket nor a simulation. All time is the session's poll clock.
const Protocol = preload("res://scripts/net/protocol.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
const Codec = preload("res://scripts/net/input_codec.gd")
const Address = preload("res://scripts/net/address.gd")
const PROBE_MS := 500.0
const BACKOFF_MS := 2000.0
const REFRESH_MS := 5000.0
const EXPIRY_MS := 250.0
const WINDOW := 10
const SAVING_MS := 20.0
const SAVING_SHARE := 0.25
const TAIL_MARGIN_MS := 10.0
const TEST_MS := 500.0
const GAP_MS := 100.0
const GUARD_MS := 1000.0
const TIMEOUT_MS := 3000.0
const RETRY_MS := 15000.0
const RELAPSE_MS := 30000.0

var room: Node
var host := ""
var port := 0
var cooldown := 0.0
var _targets: Array = []
var _original: Array = []
var _fresh: Array = []
var _peer_ipv6: Array = []
var _sent_candidates := PackedByteArray()
var _sent_version := 0
var _received_version := 0
var _refresh_at := -1.0
var _index := 0
var _nonce := PackedByteArray()
var _sent := -1.0e12
var _incoming := -1.0e12
var _missed := 0
var _direct: Array[float] = []
var _relay: Array[float] = []
var _last_stamp := -1
var _last_sample := -1.0e12
var _quality := {}
var _event := {}
var _started := 0.0

var phase := ""
var attempt := 0
var _since := 0.0
var _peer_ready := false
var _applied_seq := 0
var _guard_since := 0.0
var _first_input := -1.0
var _last_input := -1.0
var _newest := -1
var _trial_seq := 0
var _trial_at := 0.0
var _settled_until := -1.0
var returned := false

func _init(owner: Node) -> void:
	room = owner

func _frame() -> int:
	return room.rollback.frame if room.rollback != null else -1

## Keep the last working direct address first, followed by any authenticated
## hints learned while the paired relay was still carrying the fight.
func recovery_targets() -> Array:
	var targets := _original.slice(0, 1)
	for entry: Array in _targets:
		if not targets.has(entry):
			targets.append(entry)
	return targets

func fell_back(address: String, number: int) -> void:
	host = address
	port = number
	_targets = [[host, port]]
	for target: Array in room.relay.targets:
		if not room.relay.is_server(target[0], target[1]) and not _targets.has(target):
			_targets.append(target)
	_index = 0
	_original = _targets.duplicate()
	if returned:
		cooldown = room.now() + RELAPSE_MS
		returned = false
	_settled_until = -1.0
	if room.trace != null:
		room.trace.path_changes.append({"from": "direct", "to": "relay", "outcome": "recovery",
			"frame": _frame(), "round": room.route_round(), "cooldown_ms": roundi(maxf(0.0, cooldown - room.now()))})

func _watch(time: float) -> void:
	_started = time
	_event = {"from": "relay", "frame": _frame(), "round": room.route_round(),
		"probes": 0, "replies": 0, "input_packets": 0, "attempt": 0,
		"incoming": 0, "expired": 0, "extra_probes": 0, "refreshes": 0}
	if room.trace != null:
		room.trace.path_changes.append(_event)
	room.note("checking direct path in background, match %d round %d" % [room.match_id, room._sync_round])

## The original PEER endpoints can both be gone after a migration. Exchange
## only interface candidates and the current bound port over the existing
## pair. These hints never set the peer or count as successful probes.
func _share_candidates() -> void:
	if not room.recovery_v2 or not room.link.has_method("local_port"):
		return
	var bound: int = room.link.local_port()
	if bound <= 0:
		return
	var hints := PackedByteArray([0, 0])
	hints.encode_u16(0, bound)
	var listed: Array = room.relay.battle_candidates()
	_event.refreshes += 1
	_event.local_ipv6 = listed.filter(func(e: Array): return e[0].contains(":")).size()
	Packets.put_candidates(hints, listed)
	if hints == _sent_candidates:
		return
	_sent_candidates = hints
	_sent_version += 1
	var packet := hint_packet(room, Protocol.DIRECT_CANDIDATES, _sent_version, hints)
	_event.candidates_sent = _sent_version
	room.send_message({"t": "direct_candidates", "packet": packet})

static func hint_packet(session: Node, kind: int, revision: int, hints: PackedByteArray) -> PackedByteArray:
	var packet := Protocol._header(kind, session.token)
	packet.resize(Protocol.HEADER + 13)
	packet[Protocol.HEADER] = session.local_slot
	packet.encode_u32(Protocol.HEADER + 1, session.route_match())
	packet.encode_u32(Protocol.HEADER + 5, session.route_round())
	packet.encode_u32(Protocol.HEADER + 9, revision)
	packet.append_array(hints)
	packet.append_array(Packets.mac_of(session.relay.token, packet))
	return packet

func accept_candidates(data: Dictionary) -> void:
	if room.path() != "relay" or _original.is_empty() or not data.get("packet") is PackedByteArray:
		return
	var packet: PackedByteArray = data.packet
	var targets := read_hints(room, packet, Protocol.DIRECT_CANDIDATES, _received_version, _original[0][0])
	if not targets.is_empty():
		_received_version = packet.decode_u32(Protocol.HEADER + 9)
		_fresh = targets
		_peer_ipv6 = targets.filter(func(e: Array): return e[0].contains(":")).slice(0, 2)

static func read_hints(session: Node, packet: PackedByteArray, kind: int, revision: int, previous: String) -> Array:
	var at := Protocol.HEADER
	var end := packet.size() - Packets.MAC
	if end < at + 16 or end > at + 16 + Packets.MAX_CANDIDATES * 19 \
			or packet.slice(0, at) != Protocol._header(kind, session.token) \
			or packet[at] != 1 - session.local_slot or packet.decode_u32(at + 1) != session.route_match() \
			or packet.decode_u32(at + 5) != session.route_round() or packet.decode_u32(at + 9) <= revision \
			or packet.slice(end) != Packets.mac_of(session.relay.token, packet.slice(0, end)):
		return []
	var bound := packet.decode_u16(at + 13)
	var addresses: Variant = Packets.read_candidates(packet.slice(0, end), at + 15)
	if bound == 0 or addresses == null:
		return []
	var targets: Array = []
	for entry: Array in addresses:
		if entry[1] != bound or Address.kind_of(entry[0]).is_empty() or session.relay.is_server(entry[0], bound):
			continue
		# Keep the peer's IPv6 hint even if our interface is still coming
		# back. Its address may stay unchanged and never be sent again.
		if not targets.has(entry):
			targets.append(entry)
	targets.sort_custom(func(a: Array, b: Array) -> bool:
		return _rank(a[0], previous) < _rank(b[0], previous))
	var same := [previous, bound]
	if not targets.has(same) and not session.relay.is_server(previous, bound):
		if Address.kind_of(previous).is_empty():
			targets.push_front(same)
		else:
			targets.append(same)
	return targets

static func _rank(address: String, previous: String) -> int:
	return 0 if address == previous else (1 if address.contains(":") else 2)

func _refresh_candidates(time: float) -> void:
	# A hotspot may assign IPv6 a little after connectivity returns.
	if _refresh_at > 0.0 and time >= _refresh_at:
		_refresh_at = time + REFRESH_MS
		if _direct.is_empty() or time - _incoming > PROBE_MS + EXPIRY_MS:
			_share_candidates()
	if _fresh.is_empty():
		return
	_event.candidates_received = _received_version
	_event.fresh_count = _fresh.size()
	_event.peer_ipv6 = _peer_ipv6.size()
	_targets = _fresh
	_fresh = []
	for entry: Array in _original:
		if not _targets.has(entry):
			_targets.append(entry)
	var next: Array = _targets[0]
	var changed := not candidate(next[0], next[1])
	_event.updated_target = changed
	room.note("direct candidates revision %d, count %d, IPv6 %d, new target %s" % [
		_received_version, _event.fresh_count, _event.peer_ipv6, str(changed)])
	if not phase.is_empty() or not _direct.is_empty():
		return
	_index = 0
	if changed:
		_select(next[0], next[1])
	if changed or _missed > 0:
		_sent = time - PROBE_MS
		_missed = 0

func _finish(reason: String, time: float) -> void:
	if not _event.is_empty():
		_end_probes()
		_event.family = "ipv6" if host.contains(":") else "ipv4"
		var completed: int = _event.probes - _event.get("pending", 0)
		if _event.attempt == 0:
			if _event.replies == 0:
				_event.blocked = "no_reply"
			elif _direct.size() < WINDOW or _relay.size() < WINDOW:
				_event.blocked = "samples"
			elif not _quality.get("better", false):
				_event.blocked = "rtt"
			else:
				_event.blocked = "waiting_for_peer"
		_event.merge({"to": room.path(), "outcome": reason, "end_frame": _frame(),
			"duration_ms": roundi(time - _started), "cooldown_ms": roundi(maxf(0.0, cooldown - time)),
			"success_pct": snappedf(100.0 * _event.replies / maxi(1, completed), 0.1)})
		if not phase.is_empty():
			_event.switch_ms = roundi(time - _since)
		room.note("direct return #%d %s on %s, probes %d/%d, inputs %d, %d ms, cooldown %d ms" % [
			_event.attempt, reason, room.path(), _event.replies, _event.probes, _event.input_packets,
			_event.duration_ms, _event.cooldown_ms])
	_event = {}
	phase = ""
	_nonce.clear()
	_sent = -1.0e12
	_incoming = -1.0e12
	_missed = 0
	_direct.clear()
	_relay.clear()
	_last_stamp = -1
	_quality = {}

func stop(reason: String) -> void:
	_fresh.clear()
	_peer_ipv6.clear()
	_sent_candidates.clear()
	_refresh_at = -1.0
	# The result still sends the last inputs. A guard ending a few ticks
	# later on the other side may still need to cancel.
	if reason != "result":
		_settled_until = -1.0
	if not phase.is_empty():
		_cancel(reason)
	else:
		_finish(reason, room.now())

func _end_probes() -> void:
	if not _nonce.is_empty():
		if room.now() - _sent <= EXPIRY_MS:
			_event.pending = 1
		_nonce.clear()

func _send_probe(kind: int, challenge: PackedByteArray, address: String, number: int) -> void:
	var packet := Protocol.direct_probe(kind, room.token, room.local_slot, room.route_match(), room.route_round(), challenge)
	packet.append_array(Packets.mac_of(room.relay.token, packet))
	room.link.send_to(packet, address, number)

func probe_packet(packet: PackedByteArray, kind: int, address: String, number: int, time: float) -> void:
	var end := Protocol.PROBE_END
	if _event.is_empty() or room.relay.is_server(address, number) \
			or packet.size() != end + Packets.MAC or packet[Protocol.HEADER] != 1 - room.local_slot \
			or packet.decode_u32(Protocol.HEADER + 1) != room.route_match() or packet.decode_u32(Protocol.HEADER + 5) != room.route_round() \
			or packet.slice(end) != Packets.mac_of(room.relay.token, packet.slice(0, end)):
		return
	if kind == Protocol.ROOM_TRIAL:
		if room.preparing() and dual() and candidate(address, number) and packet.decode_u32(end - 8) == attempt:
			var seq := packet.decode_u32(end - 4)
			if seq > _newest:
				_progress(seq, time)
		return
	if room.path() != "relay":
		return
	var challenge := packet.slice(end - 8, end)
	if kind == Protocol.DIRECT_CHALLENGE:
		_event.incoming += 1
		_send_probe(Protocol.DIRECT_REPLY, challenge, address, number)
		if not candidate(address, number):
			_event.other_sources = int(_event.get("other_sources", 0)) + 1
			# Two interfaces can both answer echoes while each side sends
			# its own traffic on a different one. Follow the host if our
			# candidate no longer gets its challenges. A host can also
			# learn a moved guest once its own destination is unreachable.
			if not phase.is_empty() or time - _incoming <= PROBE_MS + EXPIRY_MS:
				return
			if room.is_host() and (not _direct.is_empty() or _missed == 0):
				return
			_select(address, number)
			_sent = time - PROBE_MS
			_missed = 0
		_incoming = time
		return
	if not candidate(address, number) or challenge != _nonce or time - _sent > EXPIRY_MS:
		return
	_nonce.clear()
	_missed = 0
	_event.replies += 1
	_direct.append(time - _sent)
	if _direct.size() > WINDOW:
		_direct.pop_front()
	_measure()

## Only ordinary, current primary-path opponent PONGs count as the baseline.
func pong(stamp: int, sample: float, time: float) -> void:
	if _event.is_empty() or room.path() != "relay" or stamp == _last_stamp \
			or stamp != (int(room.last_ping_ms) & 0xffffffff) or time - sample < _started:
		return
	if _last_stamp >= 0 and ((stamp - _last_stamp) & 0xffffffff) > PROBE_MS + EXPIRY_MS:
		_relay.clear()
	_last_stamp = stamp
	_last_sample = time
	_relay.append(sample)
	if _relay.size() > WINDOW:
		_relay.pop_front()
	_measure()

func _measure() -> void:
	if _relay.size() < WINDOW or _direct.size() < WINDOW:
		_quality = {}
		return
	var via := _relay.duplicate()
	var straight := _direct.duplicate()
	via.sort()
	straight.sort()
	var mid := floori(WINDOW * 0.5)
	var base: float = (via[mid - 1] + via[mid]) * 0.5
	var median: float = (straight[mid - 1] + straight[mid]) * 0.5
	var tail: float = straight[ceili(WINDOW * 0.9) - 1]
	_quality = {"relay_ms": roundi(base), "direct_ms": roundi(median), "p90_ms": roundi(tail),
		"better": base - median >= maxf(SAVING_MS, base * SAVING_SHARE) and tail <= base - TAIL_MARGIN_MS}
	_event.local = _quality

func _stable(time: float) -> bool:
	return _quality.get("better", false) and time - _last_sample <= PROBE_MS + EXPIRY_MS \
		and time - _incoming <= PROBE_MS + EXPIRY_MS \
		and time - _sent <= PROBE_MS + EXPIRY_MS and (_nonce.is_empty() or time - _sent <= EXPIRY_MS)

func _select(address: String, number: int) -> void:
	host = address
	port = number
	_incoming = -1.0e12
	_nonce.clear()
	_direct.clear()
	_quality = {}
	_event.candidate_changes = int(_event.get("candidate_changes", 0)) + 1

func _probe(time: float) -> void:
	if not _nonce.is_empty() and time - _sent > EXPIRY_MS:
		_nonce.clear()
		_event.expired += 1
		_missed += 1
		_direct.clear()
		_quality = {}
		# The other side may still be resuming when the first probe leaves.
		if phase.is_empty() and _missed >= 2 and _targets.size() > 1:
			_index = (_index + 1) % _targets.size()
			_select(_targets[_index][0], _targets[_index][1])
	if time - _sent < (BACKOFF_MS if _missed >= 3 else PROBE_MS):
		return
	if time - _sent > PROBE_MS + EXPIRY_MS:
		_direct.clear()
		_quality = {}
	_sent = time
	_event.probes += 1
	_nonce = Crypto.new().generate_random_bytes(8)
	_send_probe(Protocol.DIRECT_CHALLENGE, _nonce, host, port)
	# Behind endpoint-dependent filters both players may need to send to
	# each other at the same time. Open the other advertised IPv6 paths
	# while searching. A separate nonce keeps their echoes out of RTT.
	if phase.is_empty() and _direct.is_empty():
		for endpoint: Array in _peer_ipv6:
			if not candidate(endpoint[0], endpoint[1]):
				_send_probe(Protocol.DIRECT_CHALLENGE, Crypto.new().generate_random_bytes(8), endpoint[0], endpoint[1])
				_event.extra_probes += 1

func candidate(address: String, number: int) -> bool:
	return number == port and address == host

func dual() -> bool:
	return phase in ["offer", "ready", "commit", "applied", "guard"]

func send_copy(packet: PackedByteArray) -> void:
	if packet[3] == Protocol.DATA and phase in ["offer", "ready"]:
		return
	if room.path() == "relay":
		room.link.send_to(packet, host, port)
	else:
		room.link.send_to(packet, room.relay.server_host, room.relay.server_port)

## A cancellation can cross the end of the other side's guard. Keep the
## paired relay eligible for ordered controls briefly, never pings or inputs.
func accepts_secondary(kind: int, address: String, number: int) -> bool:
	var via_server: bool = room.relay.is_server(address, number)
	if not dual():
		return via_server and kind == Protocol.DATA and room.now() <= _settled_until
	if not via_server and not candidate(address, number):
		return false
	if kind == Protocol.DATA and phase == "offer":
		return false
	return kind in [Protocol.INPUT, Protocol.DATA, Protocol.LEAVE]

## A duplicate via the relay may have arrived first. Track this path's actual
## input frontier independently of rollback's cumulative ack and remote frame.
func input(data: Dictionary, time: float) -> void:
	if data.is_empty() or data.match != (room.match_id & 0xffff) or data.inputs.is_empty():
		return
	var newest: int = data.start + data.inputs.size() - 1
	if newest <= _newest or newest >= data.frame + room.rollback.delay:
		return
	for byte in data.inputs:
		if not Codec.valid(byte):
			return
	_progress(newest, time)

func _progress(newest: int, time: float) -> void:
	if _last_input >= 0.0 and time - _last_input > GAP_MS:
		_cancel("input_gap")
		return
	_newest = newest
	if _first_input < 0.0:
		_first_input = time
	_last_input = time
	_event.input_packets += 1
	_event.input_frame = _newest

func _control(op: String) -> void:
	var data := {"t": "direct_return", "op": op, "match": room.route_match(), "round": room.route_round(), "id": attempt}
	if op in ["offer", "ready"]:
		data.quality = _quality
	room.send_message(data)

func _start(time: float) -> void:
	_since = time
	_peer_ready = false
	_first_input = -1.0
	_last_input = -1.0
	_newest = room.rollback.remote_confirmed if room.rollback != null else -1
	_trial_at = time
	_trial_seq = 0
	_event.attempt = attempt
	_event.switch_frame = _frame()
	room.note("direct return #%d trial at frame %d" % [attempt, _frame()])

func control(data: Dictionary, time: float) -> void:
	if data.get("match") != room.route_match() or data.get("round") != room.route_round() or not data.get("id") is int \
			or room.syncing or room.room_frozen() or (not room.playing and (not room.preparing() or room.rollback != null)):
		return
	var op: String = str(data.get("op"))
	if op == "offer" and not room.is_host() and data.id > attempt and phase.is_empty() and not _event.is_empty():
		attempt = data.id
		_start(time)
		phase = "pending"
	elif data.id != attempt:
		return
	elif op == "cancel" and (not phase.is_empty() or time <= _settled_until):
		_cancel("peer_cancel", false)
		return
	elif op == "ready" and room.is_host() and phase == "offer":
		_peer_ready = true
	elif op == "commit" and not room.is_host() and phase == "ready":
		if not _stable(time) or time - _last_input > GAP_MS or time - _since >= TIMEOUT_MS:
			_cancel("stale_commit")
		elif _activate(time):
			phase = "applied"
			_applied_seq = room.channel.next_seq
			_control("applied")
		return
	elif op == "applied" and room.is_host() and phase == "commit":
		if time - _last_input > GAP_MS or time - _since >= TIMEOUT_MS:
			_cancel("stale_applied")
		elif _activate(time):
			_guard(time)
		return
	else:
		return
	# Only log the three known numbers from the other side.
	var stats: Variant = data.get("quality")
	if stats is Dictionary and stats.get("relay_ms") is int and stats.get("direct_ms") is int and stats.get("p90_ms") is int:
		_event.peer = {"relay_ms": stats.relay_ms, "direct_ms": stats.direct_ms, "p90_ms": stats.p90_ms}

func _activate(time: float) -> bool:
	if not room.link.set_peer(host, port):
		_cancel("set_peer")
		return false
	_end_probes()
	room.relay.use_direct(host, port)
	room.path_changed("direct", _event.local.direct_ms)
	_event.applied_frame = _frame()
	_event.applied_ms = roundi(time - _since)
	return true

func _guard(time: float) -> void:
	phase = "guard"
	_guard_since = time

func _cancel(reason: String, notify := true) -> void:
	var time: float = room.now()
	if notify:
		_control("cancel")
	if room.path() == "direct":
		if _event.is_empty():
			_watch(time)
			_event.from = "direct"
			_event.attempt = attempt
		if room.link.set_peer(room.relay.server_host, room.relay.server_port):
			room.relay.fall_back()
			room.path_changed("relay", _event.get("local", {}).get("relay_ms", -1))
	_settled_until = -1.0
	cooldown = time + RETRY_MS
	returned = false
	_finish(reason, time)

func tick(time: float) -> void:
	# Between matches there is no input stream. Verify the candidate under
	# the same trial and guard with signed, monotonically numbered samples.
	# They are never delivered to the reliable channel or the peer clock.
	if room.preparing() and dual() and time >= _trial_at:
		_trial_at = time + GAP_MS / 3.0
		_trial_seq += 1
		var sample := PackedByteArray()
		sample.resize(8)
		sample.encode_u32(0, attempt)
		sample.encode_u32(4, _trial_seq)
		_send_probe(Protocol.ROOM_TRIAL, sample, host, port)
	if phase.is_empty():
		if room.path() != "relay" or time < cooldown:
			return
		if _event.is_empty():
			_watch(time)
			_share_candidates()
			_refresh_at = time + BACKOFF_MS
		_refresh_candidates(time)
	if not phase.is_empty() and phase not in ["guard", "applied"] and time - _since >= TIMEOUT_MS:
		_cancel("timeout")
		return
	if dual() and _last_input >= 0.0 and time - _last_input > GAP_MS:
		_cancel("input_gap")
		return
	if phase == "applied":
		if not room.channel.outgoing.has(_applied_seq):
			_guard(time)
		elif time - _since >= TIMEOUT_MS:
			_cancel("applied_timeout")
		return
	if phase == "guard":
		if time - _guard_since >= GUARD_MS:
			_settled_until = time + TIMEOUT_MS
			returned = true
			_finish("direct", time)
		return
	if phase != "commit":
		_probe(time)
		if not _stable(time):
			if dual():
				_cancel("quality")
			return
	if phase.is_empty() and room.is_host():
		attempt += 1
		_start(time)
		phase = "offer"
		_note_quality()
		_control("offer")
	elif phase == "pending":
		phase = "offer"
		_note_quality()
	if phase == "offer" and _first_input >= 0.0 and _last_input - _first_input >= TEST_MS:
		if not room.is_host():
			phase = "ready"
			_control("ready")
		elif _peer_ready:
			_end_probes()
			phase = "commit"
			_control("commit")

func _note_quality() -> void:
	room.note("direct return #%d RTT relay %d ms direct %d ms p90 %d ms" % [
		attempt, _quality.relay_ms, _quality.direct_ms, _quality.p90_ms])
