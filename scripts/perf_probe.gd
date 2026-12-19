extends Node

const AI = preload("res://scripts/ai_controller.gd")
const Combat = preload("res://scripts/combat.gd")
const FIGHTERS: Array[String] = ["tanjiro", "akaza"]
const STAGE := "night_city"
const TEAMS := [["tanjiro", "zenitsu", "nezuko"], ["akaza", "inosuke", "yor"]]
const FIGHT_TICKS := 1200
const AWAKENED_TICKS := 540
const SETTLE_TICKS := 60
const SETTLE_LIMIT := 240
const RESULT_FRAMES := 120
const FRAME_LIMIT := 15000
## Rendered frames before the probe gives up whatever happened (a script error that stops the
## scenario must not leave the game running at an uncapped frame rate).
const WATCHDOG_FRAMES := 40000
const PIXEL_BYTES := {Image.FORMAT_L8: 1, Image.FORMAT_LA8: 2, Image.FORMAT_R8: 1, Image.FORMAT_RG8: 2,
	Image.FORMAT_RGB8: 3, Image.FORMAT_RGBA8: 4}

var game: Node
var options := {}
var left := AI.new(709)
var right := AI.new(809)
var step := "boot"
var ticks := 0
var recording := false
var frames: Array[Dictionary] = []
var failures: Array[String] = []
var report := {}
var _cinematic_setting := true
var _stage_setting := "random"
var _saw_cinematic := false
var _skip_frame := false
var _peak := {"video_mib": 0.0, "texture_mib": 0.0}
var _physics_at := 0
var _process_at := 0
var _draw_at := 0
var _last_end := 0
var _physics_steps := 0
var _deltas := Vector2(INF, -INF)
var _watchdog := 0
var _texture_paths: PackedStringArray = []

func _ready() -> void:
	game = get_parent()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--perf-") and "=" in arg:
			options[arg.get_slice("=", 0).trim_prefix("--perf-")] = arg.substr(arg.find("=") + 1)
	report.boot_ms = Time.get_ticks_msec()
	get_tree().physics_frame.connect(_on_physics)
	get_tree().process_frame.connect(_on_process)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if options.has("size"):
		var size: PackedStringArray = str(options.size).split("x")
		DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))
	# In memory only: the settings file is never saved by the probe.
	_cinematic_setting = game.settings.cinematic_enabled
	game.settings.cinematic_enabled = true
	# The probe fights on its own stage: the stage screen must not roll another (and start by itself).
	_stage_setting = game.settings.stage_pick
	game.settings.stage_pick = "manual"
	game.sound.set_levels(true, game.settings.volume)
	for n in range(30):
		await get_tree().process_frame
	report.memory = {"title": _memory()}
	report.textures = {"title": _textures()}
	game.mode = "cpu"
	game.characters.assign(FIGHTERS)
	if _team():
		game.format = "team"
		game.teams = TEAMS.duplicate(true)
	game.stage_id = STAGE
	game.command_source = _commands
	var load_kind: String = options.get("load", "cold")
	if load_kind == "warm":
		# The real path: the stage screen opens background loading after its page turn.
		recording = true
		var opened := Time.get_ticks_msec()
		game.show_stages()
		var delay := float(game.get_script().get_script_constant_map().get("WARM_DELAY", 0.6))
		await get_tree().create_timer(delay + 0.1).timeout
		while game.warmer.pending_count() > 0 or game.warmer.held_count() == 0:
			await get_tree().process_frame
		report.warm_ms = Time.get_ticks_msec() - opened
	var started := Time.get_ticks_usec()
	game.start_match()
	report.start_match_ms = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)
	report["load"] = load_kind
	report.memory.battle_start = _memory()
	report.textures.battle_start = _textures()
	# The frame that ran start_match() carries the load itself; it is reported above.
	_skip_frame = true
	recording = true
	step = "intro"
	var result_frames := 0
	while frames.size() < FRAME_LIMIT and step != "done":
		await get_tree().process_frame
		if game.screen == "result":
			if result_frames == 0:
				report.memory.result = _memory()
			result_frames += 1
			if result_frames >= RESULT_FRAMES:
				break
	if frames.size() >= FRAME_LIMIT:
		failures.append("timed out at step " + step)
	_finish()

## Both players' commands for one combat step (main.command_source), and the scenario.
func _commands(model: RefCounted) -> Array:
	var a = model.fighters[0]
	var b = model.fighters[1]
	var neutral: Array = [Combat.neutral(), Combat.neutral()]
	if model.phase != "fight":
		return _ai(a, b)
	ticks += 1
	match step:
		"intro":
			_next("fight")
		"fight":
			_keep_going(a, b)
			if ticks >= FIGHT_TICKS:
				_next("super_settle")
		"super_settle":
			_keep_going(a, b)
			if ticks >= SETTLE_LIMIT or (ticks >= SETTLE_TICKS and _idle(a, b)):
				b.hp = 1000
				_launch_super(model, a, b)
				_next("super")
			return neutral
		"super":
			# The video blocks combat steps; they resume for the in-engine tail and after it.
			# Without the videos (out of the game for now) the super plays in the battle.
			if game.view.cinematic.available_moves().is_empty():
				if a.move == null:
					_next("awaken_settle")
				elif ticks > 600:
					failures.append("the super did not finish")
					_next("awaken_settle")
			elif _saw_cinematic and not game.view.cinematic.active:
				_next("awaken_settle")
			elif not _saw_cinematic and ticks > 300:
				failures.append("the super did not start its video")
				_next("awaken_settle")
			return neutral
		"awaken_settle":
			_keep_going(a, b)
			if ticks >= SETTLE_LIMIT or (ticks >= SETTLE_TICKS and _idle(a, b)):
				a.meter = 300
				_next("awaken")
				return [{"x": 0, "y": 0, "buttons": 6}, Combat.neutral()]
			return neutral
		"awaken":
			# The recognizer joins presses for a short chord window; the AI must not add to it.
			if ticks < 8:
				return neutral
			if a.awakening_ticks <= 0 and a.awakening_startup <= 0:
				failures.append("the awakening did not start")
			report.memory.awakened = _memory()
			report.textures.awakened = _textures()
			_next("awakened")
		"awakened":
			_keep_going(a, b)
			if ticks >= AWAKENED_TICKS:
				_next("finale_settle")
		"finale_settle":
			_keep_going(a, b)
			if ticks >= SETTLE_LIMIT or (ticks >= SETTLE_TICKS and _idle(a, b)):
				# Match point, and no video this time, so the knockout plays the finale curtain.
				game.settings.cinematic_enabled = false
				if model.format == "team":
					model.eliminated[1] = model.teams[1].size() - 1
				else:
					model.wins[0] = 1
				b.hp = 1
				_launch_super(model, a, b)
				_next("finale")
			return neutral
		"finale":
			if ticks > 600 and not model.finale:
				failures.append("the finale did not start")
				_next("done")
			return neutral
	return _ai(a, b)

func _ai(a, b) -> Array:
	return [left.command(a.observable(), b.observable()), right.command(b.observable(), a.observable())]

func _next(next_step: String) -> void:
	step = next_step
	ticks = 0

## No knockout, time-out, super or awakening of the AIs' own before the scripted ones.
func _keep_going(a, b) -> void:
	for fighter in [a, b]:
		fighter.hp = maxi(fighter.hp, 600)
		fighter.meter = mini(fighter.meter, 99)

func _idle(a, b) -> bool:
	for fighter in [a, b]:
		if fighter.move != null or not fighter.grounded or fighter.stun > 0 or fighter.state == "knockdown":
			return false
	return true

func _launch_super(model: RefCounted, a, b) -> void:
	a.x = 480.0
	b.x = 515.0
	a.facing = 1
	b.facing = -1
	for fighter in [a, b]:
		fighter.previous_x = fighter.x
		fighter.input.last_facing = fighter.facing
		fighter.vx = 0.0
		fighter.vy = 0.0
	a.meter = 300
	model._begin_move(a, model.definition(a).motions["super"])

func _phase() -> String:
	if game.screen != "battle":
		return str(game.screen)
	var model: RefCounted = game.combat
	var cinema: Node = game.view.cinematic
	if model.finale:
		return "finale"
	if cinema.active:
		return "video" if cinema.phase == "video" else "video_" + str(cinema.phase)
	if model.super_freeze > 0:
		return "super_freeze"
	if model.phase == "fight":
		return "fight_awakened" if model.fighters[0].awakening_ticks > 0 else "fight"
	return str(model.phase)

func _on_physics() -> void:
	if _physics_steps == 0:
		_physics_at = Time.get_ticks_usec()
	_physics_steps += 1

func _on_process() -> void:
	_process_at = Time.get_ticks_usec()
	if recording:
		var delta := get_process_delta_time()
		_deltas = Vector2(minf(_deltas.x, delta), maxf(_deltas.y, delta))

func _on_pre_draw() -> void:
	_draw_at = Time.get_ticks_usec()

func _on_post_draw() -> void:
	var now := Time.get_ticks_usec()
	_watchdog += 1
	if _watchdog == WATCHDOG_FRAMES:
		push_error("PERF PROBE FAILED: no result after %d frames (step %s)" % [WATCHDOG_FRAMES, step])
		get_tree().quit(2)
	if recording and _last_end > 0 and not _skip_frame:
		frames.append({"phase": _phase(), "frame": (now - _last_end) / 1000.0,
			"logic": (_process_at - _physics_at) / 1000.0 if _physics_steps > 0 else 0.0,
			"process": (_draw_at - _process_at) / 1000.0, "render": (now - _draw_at) / 1000.0,
			"steps": _physics_steps,
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)})
		if step == "super" and game.view.cinematic.active:
			_saw_cinematic = true
		_peak.video_mib = maxf(_peak.video_mib, _mib(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		_peak.texture_mib = maxf(_peak.texture_mib, _mib(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))
	_skip_frame = false
	_last_end = now
	_physics_steps = 0

func _mib(info: int) -> float:
	return snappedf(RenderingServer.get_rendering_info(info) / 1048576.0, 0.1)

func _memory() -> Dictionary:
	return {"video_mib": _mib(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"texture_mib": _mib(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"static_mib": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}

## Imported textures loaded right now (in the resource cache), by folder; the rest of
## TEXTURE_MEM_USED is made at run time (video frames, viewports, glyph caches, generated
## images). Sizes follow Godot's own count: width x height x pixel size, plus a third (below).
func _textures() -> Dictionary:
	if _texture_paths.is_empty():
		_collect_texture_paths("res://art")
	var groups := {}
	var entries: Array[Dictionary] = []
	var counted := 0.0
	for path in _texture_paths:
		var texture := ResourceLoader.get_cached_ref(path) as Texture2D
		if texture == null:
			continue
		var mib := texture.get_width() * texture.get_height() * float(PIXEL_BYTES.get(texture.get_format(), 4)) / 1048576.0
		if texture.has_mipmaps() or texture.get_format() == Image.FORMAT_RGBA8:
			mib *= 4.0 / 3.0
		counted += mib
		var group := "/".join(path.trim_prefix("res://").split("/").slice(0, 3))
		groups[group] = groups.get(group, 0.0) + mib
		entries.append({"path": path, "mib": snappedf(mib, 0.1)})
	entries.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.mib > y.mib)
	var totals := {}
	for key: String in groups:
		totals[key] = snappedf(groups[key], 0.1)
	return {"loaded": entries.size(), "imported_mib": snappedf(counted, 0.1),
		"runtime_mib": snappedf(_mib(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) - counted, 0.1),
		"groups": totals, "largest": entries.slice(0, 15)}

func _collect_texture_paths(directory: String) -> void:
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".import") and file.get_basename().get_extension() in ["png", "jpg", "jpeg", "webp", "svg"]:
			_texture_paths.append(directory.path_join(file.get_basename()))
	for sub in DirAccess.get_directories_at(directory):
		_collect_texture_paths(directory.path_join(sub))

func _stats(values: Array) -> Dictionary:
	values.sort()
	var count := values.size()
	var total := 0.0
	for value: float in values:
		total += value
	return {"mean": snappedf(total / count, 0.01), "p50": snappedf(values[count / 2], 0.01),
		"p95": snappedf(values[mini(count - 1, int(count * 0.95))], 0.01),
		"p99": snappedf(values[mini(count - 1, int(count * 0.99))], 0.01), "max": snappedf(values[count - 1], 0.01)}

func _summarise(subset: Array) -> Dictionary:
	var out := {"frames": subset.size()}
	if subset.is_empty():
		return out
	for key in ["frame", "logic", "process", "render"]:
		out[key + "_ms"] = _stats(subset.map(func(f: Dictionary) -> float: return f[key]))
	var draws: Array = subset.map(func(f: Dictionary) -> float: return float(f.draws))
	out.draw_calls = {"mean": snappedf(draws.reduce(func(s: float, v: float) -> float: return s + v, 0.0) / draws.size(), 0.1), "max": draws.max()}
	return out

func _finish() -> void:
	recording = false
	game.command_source = Callable()
	game.settings.cinematic_enabled = _cinematic_setting
	game.settings.stage_pick = _stage_setting
	var size := DisplayServer.window_get_size()
	var label: String = options.get("label", "%s-%dx%d" % [report.get("load", "cold"), size.x, size.y])
	report.merge({"label": label, "date": Time.get_datetime_string_from_system(), "engine": Engine.get_version_info().string,
		# --fixed-fps is an engine option (not in the user arguments): every frame then lasts 1/60 s.
		"debug_build": OS.is_debug_build(), "fixed_fps": is_equal_approx(_deltas.x, 1.0 / 60.0) and is_equal_approx(_deltas.y, 1.0 / 60.0),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"adapter": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(), "threads": OS.get_processor_count(),
		"os": OS.get_name(), "window": [size.x, size.y], "fighters": game.lineup(), "format": "team" if _team() else "solo", "stage": STAGE, "peak": _peak, "failures": failures})
	var phases := {}
	for frame in frames:
		phases.get_or_add(frame.phase, [] as Array[Dictionary]).append(frame)
	report.phases = {}
	for phase: String in phases:
		report.phases[phase] = _summarise(phases[phase])
	report.battle = _summarise(frames.filter(func(f: Dictionary) -> bool: return f.phase not in ["stage", "result", "home"]))
	var slowest := frames.duplicate()
	slowest.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.frame > y.frame)
	report.slowest_frames = slowest.slice(0, 12)
	var out: String = options.get("out", "user://perf/%s.json" % label)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	var brief := {"label": label, "start_match_ms": report.start_match_ms, "peak_video_mib": _peak.video_mib, "failures": failures, "out": out}
	for phase: String in report.phases:
		brief[phase] = [report.phases[phase].frames, report.phases[phase].frame_ms.mean, report.phases[phase].frame_ms.p99]
	print("PERF PROBE ", JSON.stringify(brief))
	var tree := get_tree()
	game.sound.reset_audio()
	game.remove_child(self)
	tree.root.add_child(self)
	game.queue_free()
	# The music director stops its decks as it leaves the tree, and the audio thread drops the
	# stopped playbacks on a later mix: give it a moment of real time.
	var leave_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < leave_at:
		await tree.process_frame
	tree.quit(0 if failures.is_empty() else 1)

func _team() -> bool:
	return options.get("format", "solo") == "team"
