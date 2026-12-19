extends RefCounted

const NetLink = preload("res://scripts/net/net_link.gd")

class End:
	extends NetLink
	var wire: RefCounted
	var index: int
	func _init(owner: RefCounted, at: int) -> void:
		wire = owner
		index = at
	func send(packet: PackedByteArray) -> void:
		wire.carry(index, packet)
	func poll() -> Array[PackedByteArray]:
		return wire.deliver(index)

var rng := RandomNumberGenerator.new()
var latency_ms := 0.0
var jitter_ms := 0.0
var loss := 0.0
var duplication := 0.0
var now_ms := 0.0
var clock: Callable
## Optional deterministic outage, e.g. only input packets in one direction.
var discard: Callable
## Packets on the way to each end: [arrival_ms, order, packet].
var queues: Array = [[], []]
var sent := 0
var lost := 0
var _order := 0

func _init(seed_value: int = 1, one_way_ms: float = 0.0, jitter: float = 0.0, loss_share: float = 0.0, duplicate_share: float = 0.0) -> void:
	rng.seed = seed_value
	latency_ms = one_way_ms
	jitter_ms = jitter
	loss = loss_share
	duplication = duplicate_share

## End 0 or 1: what one side sends and polls.
func end(index: int) -> NetLink:
	return End.new(self, index)

func _now() -> float:
	return float(clock.call()) if clock.is_valid() else now_ms

func carry(from: int, packet: PackedByteArray) -> void:
	sent += 1
	if (discard.is_valid() and discard.call(from, packet)) or (loss > 0.0 and rng.randf() < loss):
		lost += 1
		return
	var copies := 2 if duplication > 0.0 and rng.randf() < duplication else 1
	for n in range(copies):
		_order += 1
		queues[1 - from].append([_now() + latency_ms + rng.randf() * jitter_ms, _order, packet.duplicate()])

func deliver(to: int) -> Array[PackedByteArray]:
	var due: Array = []
	var waiting: Array = []
	var time := _now()
	for item: Array in queues[to]:
		if item[0] <= time:
			due.append(item)
		else:
			waiting.append(item)
	queues[to] = waiting
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var packets: Array[PackedByteArray] = []
	for item in due:
		packets.append(item[2])
	return packets
