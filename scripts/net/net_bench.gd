extends Node

const Combat = preload("res://scripts/combat.gd")
const AI = preload("res://scripts/ai_controller.gd")
const MAX_ROLLBACK := 8
const TICK_LIMIT := 20000
const MATCHES := [
	{"label": "solo", "teams": [["tanjiro"], ["akaza"]], "seeds": [709, 809]},
	{"label": "team", "teams": [["tanjiro", "zenitsu", "nezuko"], ["akaza", "inosuke", "yor"]], "seeds": [711, 811]}]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var report := {"build": "debug" if OS.is_debug_build() else "release", "rollback": MAX_ROLLBACK,
		"engine": Engine.get_version_info().string, "matches": {}}
	var samples := {"step": [], "save": [], "load": [], "checksum": [], "rollback": []}
	var ticks := 0
	for setup: Dictionary in MATCHES:
		var played := _match(setup, samples)
		report.matches[setup.label] = played
		ticks += played
	for key: String in samples:
		report[key + "_us"] = stats(samples[key])
	report["ticks"] = ticks
	report["save_bytes"] = _save_size()
	var out := "user://perf/net-bench.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--net-bench-out="):
			out = argument.trim_prefix("--net-bench-out=")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("NET BENCH ", JSON.stringify(report))
	# Leave as the performance probe does: stop the audio and free the game first, so nothing is
	# reported leaked at exit.
	var tree := get_tree()
	var game := get_parent()
	game.sound.reset_audio()
	game.remove_child(self)
	tree.root.add_child(self)
	game.queue_free()
	var leave_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < leave_at:
		await tree.process_frame
	tree.quit(0)

## One match; every tick is timed, then rolled back MAX_ROLLBACK ticks and played again.
func _match(setup: Dictionary, samples: Dictionary) -> int:
	var model := Combat.new()
	var teams: Array = setup.teams
	if teams[0].size() > 1:
		model.new_team_match(teams[0], teams[1])
	else:
		model.new_match(teams[0][0], teams[1][0])
	var left := AI.new(setup.seeds[0])
	var right := AI.new(setup.seeds[1])
	var saves := {0: model.save_state()}
	var inputs := {}
	var t := 0
	while model.phase != "match_end" and t < TICK_LIMIT:
		var a = model.fighters[0]
		var b = model.fighters[1]
		var commands := [left.command(a.observable(), b.observable()), right.command(b.observable(), a.observable())]
		inputs[t] = commands
		var start := Time.get_ticks_usec()
		model.step(commands)
		var stepped := Time.get_ticks_usec()
		var saved := model.save_state()
		var done := Time.get_ticks_usec()
		hash(var_to_bytes(saved))
		var hashed := Time.get_ticks_usec()
		samples.step.append(stepped - start)
		samples.save.append(done - stepped)
		samples.checksum.append(hashed - done)
		t += 1
		saves[t] = saved
		saves.erase(t - MAX_ROLLBACK - 1)
		inputs.erase(t - MAX_ROLLBACK - 1)
		if t < MAX_ROLLBACK:
			continue
		var from := Time.get_ticks_usec()
		model.load_state(saves[t - MAX_ROLLBACK])
		samples.load.append(Time.get_ticks_usec() - from)
		for u in range(t - MAX_ROLLBACK, t):
			model.step(inputs[u])
			saves[u + 1] = model.save_state()
		samples.rollback.append(Time.get_ticks_usec() - from)
	return t

func _save_size() -> int:
	var model := Combat.new()
	model.new_team_match(MATCHES[1].teams[0], MATCHES[1].teams[1])
	return var_to_bytes(model.save_state()).size()

static func stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0
	for value: int in sorted:
		total += value
	var at := func(share: float) -> int: return sorted[mini(sorted.size() - 1, int(share * sorted.size()))]
	return {"avg": snappedf(float(total) / sorted.size(), 0.1), "p50": at.call(0.5), "p95": at.call(0.95),
		"p99": at.call(0.99), "max": sorted[-1], "count": sorted.size()}
