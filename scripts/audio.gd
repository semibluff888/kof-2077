extends Node
const Buses = preload("res://scripts/audio_buses.gd")
const Bank = preload("res://scripts/audio/sfx_bank.gd")
const Resolver = preload("res://scripts/audio/combat_sfx.gd")
const Pool = preload("res://scripts/audio/sfx_pool.gd")
const VoiceLines = preload("res://scripts/audio/voice_lines.gd")
## A skipped line (the opening's or the round winner's) fades out this fast.
const VOICE_SKIP_FADE := 0.12
const CUE_DB := -5.0
const HISTORY := 64
const UI_FOCUS_YIELD_MS := 40
var bank: RefCounted
var resolver: RefCounted
var pools: Dictionary = {}
var rng := RandomNumberGenerator.new()
## The battle camera (presentation/duel_camera.gd); used only to pan cues.
var camera: RefCounted
var muted := false
var volume: float = 1.0
var paused := false
## Every voice of every pool, and how many cues have started (kept for tests and tools).
var voices: Array = []
var cursor := 0
var last_voice: Node
## The most recent played cues: {kind, file, volume_db, pitch, pan, pool, event}.
var history: Array[Dictionary] = []
var streams: Dictionary:
	get = _get_streams
var _streams_cache: Dictionary = {}
var _last_ui_ms: int = -1000

func _ready() -> void:
	Buses.ensure()
	bank = Bank.new()
	resolver = Resolver.new(bank)
	rng.seed = 0x5EED
	var specs: Dictionary = bank.mix_value("pools", {})
	for id: String in specs:
		var spec: Dictionary = specs[id]
		var pool := Pool.new()
		pool.name = "Pool_" + id
		add_child(pool)
		pool.setup(id, int(spec.get("voices", 8)), bool(spec.get("positional", false)), StringName(spec.get("bus", Buses.SFX)))
		pools[id] = pool
		voices.append_array(pool.voices)

## Reseeds the cosmetic RNG per match (same pairing, same variation sequence) and loads the
## sounds the two characters can make, so the first exchange never waits on disk.
func begin_match(characters: Array, mode: String = "") -> void:
	resolver.mode = mode
	rng.seed = hash("sfx:" + ",".join(characters))
	bank.reset_bags()
	bank.preload_cues(_match_cues(characters))

## The files begin_match() loads, for background warming on the stage screen.
func match_asset_paths(characters: Array) -> PackedStringArray:
	var paths := PackedStringArray()
	for cue_id: String in _match_cues(characters):
		var actual: String = bank.resolve(cue_id)
		if not actual.is_empty():
			for path: String in bank.file_paths(actual):
				paths.append(path)
	return paths

## Every cue a match between these characters can play.
func _match_cues(characters: Array) -> Array:
	var ids: Array = []
	for cue_id: String in bank.cues:
		if cue_id.get_slice(".", 0) in ["ui", "whoosh", "cloth", "impact", "guard", "clash", "throw", "move", "announce", "accent", "flash", "awaken", "fall"]:
			ids.append(cue_id)
	for id in characters:
		var cfg: Dictionary = bank.character(str(id))
		for element in cfg.get("awakened_elements", []) + [cfg.get("element", "")]:
			for part in ["cast", "hit", "end"]:
				ids.append("element.%s.%s" % [element, part])
		for line: String in VoiceLines.CLIPS:
			ids.append("voice.%s.%s" % [id, line])
	return ids

## The fighters' voice lines as the combat model plans the rounds with them
## (DuelCombat.voice_lines); `visuals` maps character ids to their CharacterVisual.
func voice_timings(visuals: Dictionary, characters: Array) -> Dictionary:
	return VoiceLines.timings(bank, visuals, characters)

func reseed(value: int) -> void:
	rng.seed = value
	bank.reset_bags()

## Resolves one tick of combat events into playable cue dictionaries without playing them.
## Each has kind (cue id), gain (linear, relative to CUE_DB), volume_db, pitch, pan, pool,
## priority, file, stream, layer and event.
func cues(events: Array, combat: RefCounted) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen := {}
	for request: Dictionary in resolver.resolve(events, combat):
		var key := "%s:%d" % [request.kind, request.slot]
		if seen.has(key):
			continue
		seen[key] = true
		var prepared := _prepare(request.kind, float(request.gain_db), float(request.get("x", NAN)), float(request.get("pitch", 1.0)), str(request.get("key", "")))
		if prepared.is_empty():
			continue
		prepared.layer = request.layer
		prepared.event = request.event
		result.append(prepared)
	return result

func consume(events: Array, combat: RefCounted) -> void:
	if events.any(func(event: Dictionary) -> bool: return event.get("type", "") == "round_end" and not event.get("knockout", false)):
		reset_audio(float(bank.mix_value("reset_fade", 0.06)) * 3.0)
	if events.any(func(event: Dictionary) -> bool: return event.get("type", "") == "voice_skip") and pools.has("voice"):
		pools.voice.fade_all(VOICE_SKIP_FADE)
	for prepared in cues(events, combat):
		_start(prepared)

func fade_lines() -> void:
	if pools.has("voice"):
		pools.voice.fade_all(VOICE_SKIP_FADE)

## Plays a cue by bank id (or an old kind name such as "ui_move"); `gain` is linear.
func play(kind: String, gain: float = 1.0) -> void:
	var cue_id: String = bank.aliases.get(kind, kind)
	if cue_id.begins_with("ui."):
		ui(cue_id, linear_to_db(maxf(gain, 0.00001)))
	else:
		cue(cue_id, linear_to_db(maxf(gain, 0.00001)))

func ui(cue_id: String, gain_db: float = 0.0) -> void:
	if muted:
		return
	var now := Time.get_ticks_msec()
	if cue_id == "ui.focus" and now - _last_ui_ms < UI_FOCUS_YIELD_MS:
		return
	_last_ui_ms = now
	var prepared := _prepare(cue_id, gain_db, NAN, 1.0)
	if not prepared.is_empty():
		_start(prepared)

## Any other cue, e.g. a cinematic tail; `x` is a world x for panning (NAN = centre).
func cue(cue_id: String, gain_db: float = 0.0, x: float = NAN) -> void:
	if muted or paused:
		return
	var prepared := _prepare(cue_id, gain_db, x, 1.0)
	if not prepared.is_empty():
		_start(prepared)

func _prepare(cue_id: String, gain_db: float, x: float, pitch: float, key: String = "") -> Dictionary:
	if not bank.cues.has(cue_id):
		return {}
	var pick: Dictionary = bank.pick(cue_id, rng, key)
	if pick.is_empty():
		return {}
	var pool_id: String = bank.field(cue_id, "pool", "combat")
	var pool: Node = pools.get(pool_id)
	var jitter := float(bank.field(cue_id, "jitter_db", 0.0))
	var cents := float(bank.field(cue_id, "pitch_cents", 0.0))
	var volume_db := _file_db(cue_id, str(pick.cue)) + gain_db + rng.randf_range(-jitter, jitter)
	pitch *= pow(2.0, rng.randf_range(-cents, cents) / 1200.0)
	if pool != null and pool.positional:
		volume_db += float(bank.mix_value("positional_comp_db", 6.02))
	return {"kind": cue_id, "gain": db_to_linear(volume_db - CUE_DB), "volume_db": volume_db, "pitch": pitch,
		"pan": _pan(x), "pool": pool_id, "priority": int(bank.field(cue_id, "priority", 50)), "file": pick.file,
		"stream": pick.stream, "layer": cue_id.get_slice(".", 0), "event": "",
		"max_instances": int(bank.field(cue_id, "max_instances", 0)), "cooldown_ms": int(bank.field(cue_id, "cooldown_ms", 0))}

func _start(prepared: Dictionary) -> void:
	if muted:
		return
	var pool: Node = pools.get(prepared.pool)
	if pool == null:
		return
	if paused and prepared.pool != "ui":
		return
	var request := prepared.duplicate()
	request.cue = prepared.kind
	var voice: Node = pool.play(prepared.stream, request)
	if voice == null:
		return
	cursor += 1
	last_voice = voice
	history.append({"kind": prepared.kind, "file": prepared.file, "volume_db": prepared.volume_db, "pitch": prepared.pitch,
		"pan": prepared.pan, "pool": prepared.pool, "event": prepared.event})
	if history.size() > HISTORY:
		history.pop_front()

func _pan(x: float) -> float:
	if is_nan(x):
		return 0.0
	var screen_x := 640.0 + (x - 480.0) * 3.0
	if camera != null:
		screen_x = camera.point(Vector2(x, 0)).x - camera.shake.x
	return clampf((screen_x - 640.0) / 640.0, -1.0, 1.0) * float(bank.mix_value("pan_width", 0.35))

func _file_db(cue_id: String, actual: String) -> float:
	return float(bank.mix_value("file_gain_db", -8.0)) + float(bank.field(cue_id, "volume_db", 0.0)) + float(bank.field(actual, "level_db", 0.0))

## Expected final volume for a cue at linear gain `gain`, without jitter (tests and tools).
func expected_volume_db(cue_id: String, gain: float = 1.0) -> float:
	var actual: String = bank.resolve(cue_id)
	var base := _file_db(cue_id, actual if not actual.is_empty() else cue_id)
	var pool: Node = pools.get(str(bank.field(cue_id, "pool", "combat")))
	if pool != null and pool.positional:
		base += float(bank.mix_value("positional_comp_db", 6.02))
	return base + linear_to_db(maxf(gain, 0.00001))

func set_paused(value: bool) -> void:
	paused = value
	for id: String in pools:
		if id != "ui":
			pools[id].set_paused(value)

## Clears battle sounds (screen changes, rounds, cinematics). Menu sounds keep playing.
func reset_audio(fade: float = -1.0) -> void:
	var seconds := float(bank.mix_value("reset_fade", 0.06)) if fade < 0 else fade
	for id: String in pools:
		if id == "ui":
			continue
		pools[id].set_paused(false)
		pools[id].fade_all(seconds)
	paused = false

## A cinematic super starts: battle sounds fade out quickly instead of cutting.
func enter_cinematic() -> void:
	reset_audio(float(bank.mix_value("cinematic_fade", 0.08)))

## Mirrors the master settings: muting also cuts cues already sounding (menus included).
## The level itself is applied on the Master bus.
func set_levels(silent: bool, level: float) -> void:
	muted = silent
	volume = clampf(level, 0, 1)
	if muted:
		for id: String in pools:
			pools[id].stop_all()

func toggle() -> void:
	set_levels(not muted, volume)

func _get_streams() -> Dictionary:
	if _streams_cache.is_empty() and bank != null:
		for cue_id: String in bank.cues:
			var actual: String = bank.resolve(cue_id)
			if actual.is_empty():
				continue
			var stream: AudioStream = bank.stream(bank.file_paths(actual)[0])
			if stream is AudioStreamWAV:
				_streams_cache[cue_id] = stream
	return _streams_cache
