extends Node
## One voice pool (impact, combat, stinger, ui). Positional pools use AudioStreamPlayer2D
## voices placed on a virtual screen line so a cue's pan follows where it happens; the
## others are plain AudioStreamPlayer. Allocation: idle voice, else steal the lowest
## priority (oldest first) voice whose priority does not exceed the new cue's, else drop.
## Fades are manual per-frame ramps: the game pauses with a flag, not the SceneTree, so
## tweens would keep running under the pause menu.
var pool_name: String = ""
var positional: bool = false
var voices: Array = []
var meta: Array[Dictionary] = []
var paused: bool = false
var _order: int = 0
var _fades: Dictionary = {}
var _last_start: Dictionary = {}

func setup(id: String, count: int, is_positional: bool, bus: StringName) -> void:
	pool_name = id
	positional = is_positional
	for i in range(count):
		var voice: Node
		if positional:
			var player := AudioStreamPlayer2D.new()
			player.attenuation = 0.0
			player.max_distance = 1000000.0
			# 2.0 x the project's default 0.5 = unit strength (see place()).
			player.panning_strength = 2.0
			player.bus = bus
			voice = player
		else:
			var flat := AudioStreamPlayer.new()
			flat.bus = bus
			voice = flat
		voice.name = "%s_%d" % [id, i]
		add_child(voice)
		voices.append(voice)
		meta.append({})

## Starts a stream. `request` carries cue, priority, volume_db, pitch, pan (-1..1),
## max_instances and cooldown_ms. Returns the voice used, or null if dropped.
func play(stream: AudioStream, request: Dictionary) -> Node:
	if stream == null or voices.is_empty():
		return null
	var cue: String = request.get("cue", "")
	var now := Time.get_ticks_msec()
	var cooldown := int(request.get("cooldown_ms", 0))
	if cooldown > 0 and _last_start.has(cue) and now - int(_last_start[cue]) < cooldown:
		return null
	var priority := int(request.get("priority", 50))
	var index := _same_cue_victim(cue, int(request.get("max_instances", 0)))
	if index < 0:
		index = _free_voice()
	if index < 0:
		index = _steal(priority)
	if index < 0:
		return null
	var voice: Node = voices[index]
	_fades.erase(index)
	voice.stream = stream
	voice.volume_db = float(request.get("volume_db", 0.0))
	voice.pitch_scale = clampf(float(request.get("pitch", 1.0)), 0.25, 4.0)
	if positional:
		place(voice, float(request.get("pan", 0.0)))
	voice.stream_paused = false
	voice.play()
	_order += 1
	meta[index] = {"cue": cue, "priority": priority, "order": _order, "volume_db": voice.volume_db}
	_last_start[cue] = now
	if paused:
		voice.stream_paused = true
	return voice

## Godot's 2D panner is linear: with unit strength the right gain is 0.5 + x_rel / (2 * width).
## Placing the voice at pan * width from the listener (screen centre) gives L/R = (1 -+ pan) / 2.
func place(voice: Node, pan: float) -> void:
	var viewport := voice.get_viewport()
	var size := Vector2(1280, 720)
	if viewport != null:
		size = viewport.get_visible_rect().size
	voice.position = Vector2(size.x * 0.5 + clampf(pan, -1.0, 1.0) * size.x, size.y * 0.5)

func _same_cue_victim(cue: String, limit: int) -> int:
	if limit <= 0:
		return -1
	var count := 0
	var oldest := -1
	for i in range(voices.size()):
		if voices[i].playing and meta[i].get("cue", "") == cue:
			count += 1
			if oldest < 0 or int(meta[i].order) < int(meta[oldest].order):
				oldest = i
	return oldest if count >= limit else -1

func _free_voice() -> int:
	for i in range(voices.size()):
		if not voices[i].playing and not voices[i].stream_paused:
			return i
	for i in range(voices.size()):
		if not voices[i].playing:
			return i
	return -1

func _steal(priority: int) -> int:
	var best := -1
	for i in range(voices.size()):
		var p := int(meta[i].get("priority", 0))
		if p > priority:
			continue
		if best < 0 or p < int(meta[best].priority) or (p == int(meta[best].priority) and int(meta[i].order) < int(meta[best].order)):
			best = i
	return best

func active_count(cue: String = "") -> int:
	var count := 0
	for i in range(voices.size()):
		if voices[i].playing and (cue.is_empty() or meta[i].get("cue", "") == cue):
			count += 1
	return count

func set_paused(value: bool) -> void:
	paused = value
	for voice in voices:
		if voice.playing or voice.stream_paused:
			voice.stream_paused = value

## Fades every sounding voice to silence over `seconds` (0 stops at once).
func fade_all(seconds: float) -> void:
	for i in range(voices.size()):
		if not voices[i].playing:
			continue
		if seconds <= 0.0:
			voices[i].stop()
			voices[i].stream_paused = false
		else:
			_fades[i] = 60.0 / seconds

func stop_all() -> void:
	_fades.clear()
	for voice in voices:
		voice.stop()
		voice.stream_paused = false

func _process(delta: float) -> void:
	if _fades.is_empty() or paused:
		return
	for i: int in _fades.keys():
		var voice: Node = voices[i]
		voice.volume_db -= float(_fades[i]) * delta
		if voice.volume_db <= -60.0 or not voice.playing:
			voice.stop()
			voice.stream_paused = false
			_fades.erase(i)

func _exit_tree() -> void:
	for voice in voices:
		voice.stop()
		voice.stream = null
