extends RefCounted

const Combat = preload("res://scripts/combat.gd")
const Codec = preload("res://scripts/net/input_codec.gd")
const OnlineSession = preload("res://scripts/net/online_session.gd")
const RollbackSession = preload("res://scripts/net/rollback_session.gd")
const MAX_LINES := 40

static func run(paths: PackedStringArray) -> int:
	if paths.is_empty() or paths.size() > 2:
		printerr("usage: --script res://tools/net_replay.gd -- <report.json> [<other.json>]")
		return 2
	var reports: Array[Dictionary] = []
	var exact := true
	var catalog = preload("res://scripts/presentation/visual_catalog.gd").new(false)
	for path in paths:
		var report := load_report(path)
		if report.is_empty() or not OnlineSession.valid_config(report.config, catalog):
			printerr("NET REPLAY: cannot read ", path)
			return 2
		reports.append(report)
		var result := replay(report)
		exact = exact and result.first_wrong < 0 and result.compared > 0
		if report.has("trace"):
			var trace: Dictionary = report.trace
			var stats: Dictionary = trace.stats
			print("  %s %s %s %s / %s: %.2f%% within 1 estimated frame (%d samples), first >1: %d, rollbacks %d, longest %d, stalls %d, holds %d" % [
				trace.os, trace.arch, trace.route, trace.pair, trace.reason, trace.within_one_pct, trace.measured, trace.first_skew,
				stats.rollbacks, stats.longest, stats.stalls, stats.holds])
		if report.has("winner") and not result.verdict_ok:
			printerr("NET REPLAY: final result differs")
			exact = false
		print("NET REPLAY %s: P%d, %d frames, %d checksums compared, %s" % [path.get_file(), int(report.slot) + 1, result.frames,
			result.compared, "all match" if result.first_wrong < 0 else "first differs at frame %d" % result.first_wrong])
		if result.first_wrong >= 0 and not result.state.is_empty() and not report.state.is_empty():
			print("  this machine's replay against the report at frame %d:" % int(report.frame))
			for line in diff(result.state, report.state):
				print("    ", line)
	if reports.size() == 2:
		var problem := pairing_error(reports[0], reports[1])
		if not problem.is_empty():
			printerr("NET REPLAY: ", problem)
			return 2
		var mismatch := first_input_difference(reports[0].inputs, reports[1].inputs)
		if mismatch >= 0:
			printerr("NET REPLAY: confirmed inputs first differ at frame ", mismatch)
			exact = false
		var a: Dictionary = reports[0].checksums
		var b: Dictionary = reports[1].checksums
		var frames: Array = a.keys().filter(func(at: Variant) -> bool: return b.has(at))
		frames.sort()
		var first := -1
		for at: int in frames:
			if a[at] != b[at]:
				first = at
				break
		if first >= 0:
			print("NET REPLAY: the two sides first differ at checkpoint ", first)
		else:
			print("NET REPLAY: %d shared checksums agree" % frames.size())
		exact = exact and not frames.is_empty() and first < 0
		if not reports[0].state.is_empty() and not reports[1].state.is_empty() and int(reports[0].frame) == int(reports[1].frame):
			print("  fields that differ at frame %d (P%d / P%d):" % [int(reports[0].frame), int(reports[0].slot) + 1, int(reports[1].slot) + 1])
			for line in diff(reports[0].state, reports[1].state):
				print("    ", line)
	return 0 if exact else 1

static func pairing_error(a: Dictionary, b: Dictionary) -> String:
	if a.slot == b.slot or a.get("trace", {}).get("pair") != b.get("trace", {}).get("pair"):
		return "select P1 and P2 reports of the same match"
	for field in ["version", "fingerprint", "match", "config", "protocol", "model", "delay", "winner", "wins"]:
		if a.get(field) != b.get(field):
			return "reports differ in " + field
	return ""

## A faster client can have a longer confirmed tail. Compare the shared prefix.
static func first_input_difference(a: Array, b: Array) -> int:
	for i in range(mini(a[0].size(), b[0].size())):
		if a[0][i] != b[0][i] or a[1][i] != b[1][i]:
			return i
	return -1

## A report as written (JSON.from_native), with its checksum frames as ints; {} if unreadable.
static func load_report(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		return {}
	return normalize(JSON.to_native(parsed))

static func normalize(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("config") is Dictionary or not value.get("inputs") is Array:
		return {}
	var report: Dictionary = value
	if report.inputs.size() != 2 or not report.inputs[0] is PackedByteArray or not report.inputs[1] is PackedByteArray:
		return {}
	if report.inputs[0].size() != report.inputs[1].size() or not report.get("state") is Dictionary or not report.get("frame") is int:
		return {}
	if not report.get("slot") in [0, 1] or not report.get("checksums") is Dictionary:
		return {}
	for field in ["checksums", "peer_checksums"]:
		var sums := {}
		for at: Variant in report.get(field, {}):
			sums[int(at)] = int(report[field][at])
		report[field] = sums
	return report

## The report's match played again: {"frames", "compared", "first_wrong" (-1: none), "state"
## (the replay's state by name at the report's desync frame, if it got there)}.
static func replay(report: Dictionary) -> Dictionary:
	var model := Combat.new()
	OnlineSession.configure_model(model, report.config)
	var inputs: Array = report.inputs
	var count := mini(inputs[0].size(), inputs[1].size())
	var result := {"frames": count, "compared": 0, "first_wrong": -1, "state": {}}
	for at in range(count + 1):
		if report.checksums.has(at) or at == int(report.frame):
			var saved := model.save_state()
			if report.checksums.has(at):
				result.compared += 1
				if hash(var_to_bytes(saved)) != int(report.checksums[at]) and result.first_wrong < 0:
					result.first_wrong = at
			if at == int(report.frame):
				# Compare the displayed checkpoint at the report's precision. Godot's
				# native JSON conversion rounds fractional positions. The checksum
				# above still uses the original bytes, including every float bit.
				var named := RollbackSession.named_save(saved)
				result.state = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(named))))
		if at == count:
			break
		model.step([Codec.decode(inputs[0][at]), Codec.decode(inputs[1][at])])
	result.verdict_ok = model.phase == "match_end" and model.match_winner == report.get("winner") and model.wins == report.get("wins")
	return result

## Where two values differ, as "path: a | b" lines (at most MAX_LINES).
static func diff(a: Variant, b: Variant, path: String = "", lines: Array[String] = []) -> Array[String]:
	if lines.size() >= MAX_LINES:
		return lines
	if a is Dictionary and b is Dictionary:
		var keys: Array = a.keys()
		for key: Variant in b:
			if not key in keys:
				keys.append(key)
		for key: Variant in keys:
			diff(a.get(key), b.get(key), "%s.%s" % [path, key] if not path.is_empty() else str(key), lines)
	elif a is Array and b is Array and a.size() == b.size():
		for i in range(a.size()):
			diff(a[i], b[i], "%s[%d]" % [path, i], lines)
	elif typeof(a) != typeof(b) or a != b:
		lines.append("%s: %s | %s" % [path, var_to_str(a), var_to_str(b)])
	return lines
