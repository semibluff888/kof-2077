extends Node

const Combat = preload("res://scripts/combat.gd")
const AI = preload("res://scripts/ai_controller.gd")
const DetMath = preload("res://scripts/det_math.gd")
const Fingerprint = preload("res://scripts/net/fingerprint.gd")
const TICK_LIMIT := 40000
## A checkpoint (the tick's checksum, as online play sends it) every this many ticks.
const CHECKPOINT := 600
const LINES := {
	"tanjiro": {"intro": {"anim": 120, "at": 9, "ticks": 70}, "win": {"anim": 105, "at": 18, "ticks": 100}},
	"zenitsu": {"intro": {"anim": 120, "at": 69, "ticks": 50}, "win": {"anim": 105, "at": 48, "ticks": 170}},
	"nezuko": {"intro": {"anim": 120, "at": 18, "ticks": 100}, "win": {"anim": 105, "at": 27, "ticks": 100}},
	"akaza": {"intro": {"anim": 120, "at": 14, "ticks": 110}, "win": {"anim": 105, "at": 18, "ticks": 200}},
	"inosuke": {"intro": {"anim": 120, "at": 20, "ticks": 90}, "win": {"anim": 105, "at": 30, "ticks": 120}},
	"yor": {"intro": {"anim": 120, "at": 12, "ticks": 80}, "win": {"anim": 105, "at": 24, "ticks": 110}},
	"lucy": {"intro": {"anim": 120, "at": 16, "ticks": 90}, "win": {"anim": 105, "at": 20, "ticks": 140}},
	"claude": {"intro": {"anim": 120, "at": 16, "ticks": 90}, "win": {"anim": 105, "at": 20, "ticks": 140}},
}
const MATCHES := [
	{"label": "solo time-up", "teams": [["lucy"], ["akaza"]], "seeds": [701, 801], "first_round": 600},
	{"label": "solo lines", "teams": [["yor"], ["inosuke"]], "seeds": [702, 802], "lines": true},
	{"label": "team lines", "teams": [["tanjiro", "zenitsu", "nezuko"], ["akaza", "inosuke", "yor"]], "seeds": [709, 809], "lines": true},
	{"label": "team", "teams": [["lucy", "yor", "akaza"], ["zenitsu", "tanjiro", "nezuko"]], "seeds": [713, 913]},
	{"label": "pages", "teams": [["claude"], ["claude"]], "seeds": [719, 919]},
	{"label": "team head starts", "teams": [["inosuke", "lucy", "tanjiro"], ["yor", "akaza", "zenitsu"]], "seeds": [717, 917],
		"boosts": [{"meter": 200, "awaken": "start"}, {"meter_infinite": true, "awaken": "infinite"}]}]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var report := run()
	var out := "user://det-digest.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--det-digest-out="):
			out = argument.trim_prefix("--det-digest-out=")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	var valid := file != null
	for label: String in report.matches:
		if report.matches[label].phase != "match_end":
			push_error("Determinism match timed out: " + label)
			valid = false
	if file == null:
		push_error("Cannot write determinism report: " + out)
	print("DET FINGERPRINT: ", report.fingerprint)
	print("DET DIGEST ", JSON.stringify(report))
	print("DET DIGEST HASH: ", report.hash)
	# Leave as the net bench does: stop the audio and free the game first, so nothing is reported
	# leaked at exit.
	var tree := get_tree()
	var game := get_parent()
	game.sound.reset_audio()
	game.remove_child(self)
	tree.root.add_child(self)
	game.queue_free()
	var leave_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < leave_at:
		await tree.process_frame
	tree.quit(0 if valid else 1)

## The whole report; its "hash" covers the data fingerprint and every match.
static func run() -> Dictionary:
	var report := {"version": Fingerprint.version(), "engine": Engine.get_version_info().string,
		"os": OS.get_name(), "arch": Engine.get_architecture_name(), "build": "debug" if OS.is_debug_build() else "release",
		"fingerprint": Fingerprint.compute(), "engine_fuses": engine_probe(), "matches": {}}
	var whole := HashingContext.new()
	whole.start(HashingContext.HASH_SHA256)
	whole.update(str(report.fingerprint).to_utf8_buffer())
	for setup: Dictionary in MATCHES:
		var played := play(setup)
		report.matches[setup.label] = played
		whole.update(("%s %s" % [setup.label, played.hash]).to_utf8_buffer())
	report["hash"] = whole.finish().hex_encode().substr(0, 16)
	return report

## One match: its ticks, result, a SHA-256 of every tick's save and events, and checkpoints.
static func play(setup: Dictionary) -> Dictionary:
	var model := Combat.new()
	var boosts: Array = setup.get("boosts", [{}, {}])
	model.boosts.assign(boosts)
	model.voice_lines = LINES if setup.get("lines", false) else {}
	model.voice_skippers.assign([false, false])
	var teams: Array = setup.teams
	if teams[0].size() > 1:
		model.new_team_match(teams[0], teams[1])
	else:
		model.new_match(teams[0][0], teams[1][0])
	if int(setup.get("first_round", 0)) > 0:
		model.remaining = int(setup.first_round)
	var left := AI.new(setup.seeds[0])
	var right := AI.new(setup.seeds[1])
	for i in range(2):
		var ai: AI = [left, right][i]
		if not boosts[i].is_empty():
			ai.level = 3
			ai.endless_awakening = str(boosts[i].get("awaken", "")) == "infinite"
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var checkpoints: Array[String] = []
	var t := 0
	while model.phase != "match_end" and t < TICK_LIMIT:
		var a = model.fighters[0]
		var b = model.fighters[1]
		model.step([left.command(a.observable(), b.observable()), right.command(b.observable(), a.observable())])
		t += 1
		var saved := var_to_bytes(model.save_state())
		digest.update(saved)
		digest.update(var_to_bytes(model.events))
		if t % CHECKPOINT == 0:
			checkpoints.append("%d:%x" % [t, hash(saved)])
	return {"ticks": t, "phase": model.phase, "winner": model.match_winner, "wins": model.wins.duplicate(),
		"hash": digest.finish().hex_encode().substr(0, 16), "checkpoints": checkpoints}

## Of a fixed set of numbers, how many this engine's lerpf(), move_toward(), Vector2.lerp() and
## Vector2.length() give otherwise than each step rounded on its own (DetMath; the length as a
## Vector2 computes it, in single precision). All zero on a PC; a Mac whose engine fuses a
## multiply-add into one rounding shows some, which is why the model uses DetMath.
static func engine_probe() -> Dictionary:
	var differ := {"lerp": 0, "toward": 0, "lerp2": 0, "length": 0, "trials": 0}
	var numbers := probe_numbers()
	var weights: Array[float] = [0.0, 1.0, 0.25, 0.5, -0.5, 1.5, 1.0 / 3.0, 0.1, 0.9999999]
	for i in range(0, numbers.size(), 3):
		weights.append(fmod(absf(numbers[i]), 1.0))
	for i in range(numbers.size() - 2):
		var a := numbers[i]
		var b := numbers[i + 1]
		var t := weights[i % weights.size()]
		var step := numbers[i + 2] * 0.01
		differ.trials += 1
		if not same_bits(DetMath.mix(a, b, t), lerpf(a, b, t)): differ.lerp += 1
		if not same_bits(DetMath.toward(a, b, step), move_toward(a, b, step)): differ.toward += 1
		if not same_bits(DetMath.toward(a, a, step), move_toward(a, a, step)): differ.toward += 1
		var u := Vector2(a, b)
		var v := Vector2(numbers[i + 2], a * 0.75)
		var mine := DetMath.mix2(u, v, t)
		var engine := u.lerp(v, t)
		if not (same_bits(mine.x, engine.x) and same_bits(mine.y, engine.y)): differ.lerp2 += 1
		var length := DetMath.f32(sqrt(DetMath.f32(DetMath.f32(u.x * u.x) + DetMath.f32(u.y * u.y))))
		if not same_bits(length, u.length()): differ.length += 1
	return differ

## 3009 numbers from a fixed integer sequence: whole, fractional, tiny and huge, either sign.
static func probe_numbers() -> Array[float]:
	var state := 0x2545F491
	var numbers: Array[float] = [0.0, -0.0, 1.0, -1.0, 0.5, 18.0, 640.0, 1e-30, 1e30]
	for i in range(3000):
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF
		var raw := float(state) / 0x7FFFFFFF
		match i % 4:
			0: numbers.append(raw * 2000.0 - 1000.0)
			1: numbers.append(snappedf(raw * 64.0 - 32.0, 0.125))
			2: numbers.append((raw - 0.5) * 1e-6)
			3: numbers.append(float(state % 400) / 7.0)
	return numbers

## The same bits: equal, and of the same sign (0.0 and -0.0 differ).
static func same_bits(a: float, b: float) -> bool:
	return var_to_bytes(a) == var_to_bytes(b)
