extends RefCounted
## Preview diagnostics. Sample on physics ticks, including ticks waiting for input.
const STRIDE := 6
const WARMUP := 120
var pair: String
var route: String
var samples: Array[Dictionary] = []
var recoveries: Array[Dictionary] = []
var path_changes: Array[Dictionary] = []
var tick := 0
var start_ms := -1.0
var last_ping := -1.0
var jitter := 0.0
var within := 0
var measured := 0
var first_skew := -1

func _init(nonce: int, token: int, match_id: int, path: String) -> void:
	pair = ("%d/%d/%d" % [nonce, token, match_id]).sha256_text().left(16)
	route = path

func ping(ms: float) -> void:
	if last_ping >= 0.0:
		jitter += (absf(ms - last_ping) - jitter) / 8.0
	last_ping = ms

func switched(path: String) -> void:
	route += " -> " + path
	last_ping = -1.0
	jitter = 0.0

func sample(rollback: RefCounted, now: float, rtt_ms: float) -> void:
	if start_ms < 0.0:
		start_ms = now
	tick += 1
	if (tick - 1) % STRIDE != 0:
		return
	var row: Dictionary = rollback.stats()
	row.ms = roundi(now - start_ms)
	row.fps = Engine.get_frames_per_second()
	row.rtt_ms = snappedf(rtt_ms, 0.1)
	row.jitter_ms = snappedf(jitter, 0.1)
	row.peer_frame = rollback.remote_frame
	# Two-way lead estimate. An empty window after a stall is not evidence of zero skew.
	row.valid = rollback.leads.size() > 0
	samples.append(row)
	if row.frame < WARMUP or not row.valid:
		return
	measured += 1
	if absf(row.lead) <= 1.0:
		within += 1
	elif first_skew < 0:
		first_skew = row.frame

func summary(rollback: RefCounted, reason: String) -> Dictionary:
	return {"pair": pair, "os": OS.get_name(), "arch": Engine.get_architecture_name(),
		"route": route, "reason": reason, "samples": samples, "recoveries": recoveries,
		"path_changes": path_changes, "stats": rollback.stats(),
		"first_skew": first_skew, "measured": measured,
		"within_one_pct": snappedf(100.0 * within / measured, 0.01) if measured else -1.0}
