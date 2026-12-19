extends Node2D
## Shows the video and the short in-engine landing of a cinematic super. The model owns
## the whole cinematic (its clock, damage, K.O. call, landing and hand-back, see
## DuelCombat._step_cinematic): this view follows combat.cinematic's phase and ticks and
## never advances them, so a slow or failed decoder cannot change the fight.
const KO_SECONDS := 0.8
const KO_TRANSITION := 0.12
const RoundBanner = preload("res://scripts/presentation/round_banner.gd")
const Flow = preload("res://scripts/round_flow.gd")
## A lethal video that wins the match closes on its last impact fading to white (the
## model's finale timing, round_flow.gd) instead of the K.O. freeze and its call; the frame
## drifts in a little as it whitens (without a frame, the landing on the map whitens).
const FINALE_SECONDS := Flow.FINALE / 60.0
const FINALE_PUSH := 0.035
const Buses = preload("res://scripts/audio_buses.gd")
const CATALOG := "res://resources/cinematics/catalog.json"
var app: Node
var world: Node2D
var profiles: Dictionary = {}
var rehearsal: bool = false
var streams: Dictionary = {}
var audio_streams: Dictionary = {}
var soundtrack: AudioStreamPlayer
var active: bool = false
var phase: String = ""
var profile: Dictionary = {}
var move_id: String = ""
var profile_id: String = ""
var actor_slot: int = 0
var elapsed: float = 0.0
var tail_time: float = 0.0
## The attacker has been handed back to its player while the victim finishes landing.
var released: bool = false
var movie: VideoStreamPlayer
var backdrop: ColorRect
var landed: bool = false
var residual_effect: Sprite2D
var ko_overlay: Node2D
var ko_banner: Control
var freeze_texture: ImageTexture
var ko_time: float = 0.0
var tail_prepared: bool = false
## Seconds into the fade to white of a lethal video that wins the match.
var finale_time: float = 0.0

func _ready() -> void:
	if FileAccess.file_exists(CATALOG):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if data is Dictionary:
			profiles = data.get("moves", {})
	# Effect textures use black-backed additive artwork. Keep this material off
	# the controller itself so the movie and its backdrop retain normal blending.
	residual_effect = Sprite2D.new()
	residual_effect.name = "RecoveryEffect"
	residual_effect.show_behind_parent = true
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	residual_effect.material = additive
	add_child(residual_effect)
	residual_effect.hide()
	# Soundtracks are effects in the mix: SFX bus, under the master volume and mute.
	soundtrack = AudioStreamPlayer.new()
	soundtrack.bus = Buses.SFX
	add_child(soundtrack)
	backdrop = ColorRect.new()
	backdrop.size = Vector2(1280, 720)
	backdrop.color = Color.BLACK
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	movie = VideoStreamPlayer.new()
	movie.name = "UltimateVideo"
	movie.expand = true
	movie.size = Vector2(1280, 720)
	movie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	movie.bus = Buses.SFX
	add_child(movie)
	backdrop.hide()
	movie.hide()
	ko_overlay = Node2D.new()
	ko_overlay.name = "KnockoutFreeze"
	add_child(ko_overlay)
	ko_overlay.draw.connect(_draw_ko_overlay)
	ko_banner = RoundBanner.new()
	ko_banner.title_font = world.catalog.title_font
	ko_banner.body_font = world.catalog.body_font
	ko_banner.display_font = world.catalog.display_font
	ko_banner.numeric_font = world.catalog.numeric_font
	ko_overlay.add_child(ko_banner)
	ko_overlay.hide()

func prepare(characters: Array) -> void:
	streams.clear()
	audio_streams.clear()
	for id: String in profiles:
		if id.get_slice("_", 0) not in characters:
			continue
		var path: String = profiles[id].video
		if ResourceLoader.exists(path):
			var stream := load(path) as VideoStream
			var audio_path: String = profiles[id].get("audio", "")
			var audio: AudioStream = load(audio_path) as AudioStream if ResourceLoader.exists(audio_path) else null
			if stream != null and audio != null:
				streams[id] = stream
				audio_streams[id] = audio
		if rehearsal and not streams.has(id):
			streams[id] = null
			audio_streams[id] = null

## Whether any of the catalog's videos is in the game.
func has_videos() -> bool:
	for id: String in profiles:
		if ResourceLoader.exists(str(profiles[id].get("video", ""))):
			return true
	return false

func blocks_combat() -> bool:
	return active and world.combat.cinematic_blocks_combat()

func is_video_visible() -> bool:
	return active and (phase in ["video", "ko_freeze"] or (phase == "finale" and freeze_texture != null))

## Whether a lethal video that wins the match is fading to white.
func finale_active() -> bool:
	return active and phase == "finale"

func finale_white() -> float:
	return Flow.finale_white(finale_time * 60.0) if finale_active() else 0.0

func hides_stage() -> bool:
	return is_video_visible() and not tail_prepared

## The moves that have a video (any catalog move in a rehearsal), each with the timing the
## model runs it on, in ticks (DuelCombat.cinematic_moves).
func available_moves() -> Dictionary:
	var available := {}
	for id: String in streams:
		var timing := _timing(profiles[id])
		var alternate: String = profiles[id].get("awakened_profile", "")
		if not alternate.is_empty():
			# A missing alternate must not substitute the wrong character form.
			if not streams.has(alternate):
				continue
			timing["awakened"] = _timing(profiles[alternate])
		available[id] = timing
	return available

func _timing(data: Dictionary) -> Dictionary:
	return {"ticks": roundi(float(data.get("duration", 1.0)) * 60.0),
		"tail": roundi(float(data.get("tail_seconds", 1.15)) * 60.0),
		"recovery": roundi(maxf(0.01, float(data.get("recovery_seconds", 0.65))) * 60.0),
		"height": float(data.get("attacker_height", 0.0)), "face_away": bool(data.get("face_away", false))}

func begin() -> void:
	var model: RefCounted = world.combat
	if active or model.cinematic.is_empty():
		return
	actor_slot = int(model.cinematic.attacker)
	move_id = str(model.cinematic.move)
	profile_id = move_id
	if model.cinematic.get("awakened", false):
		profile_id = profiles.get(move_id, {}).get("awakened_profile", move_id)
	profile = profiles.get(profile_id, {})
	active = true
	phase = "video"
	elapsed = 0
	tail_time = 0
	released = false
	landed = false
	tail_prepared = false
	ko_time = 0
	finale_time = 0
	_clear_ko_overlay()
	world.effects.reset_effects()
	world.super_view.reset_effects()
	for actor in world.fighters:
		actor.reset_pose()
	app.sound.enter_cinematic()
	movie.stream = streams.get(profile_id)
	soundtrack.stream = audio_streams.get(profile_id)
	soundtrack.stream_paused = false
	movie.paused = false
	backdrop.show()
	# A missing or failed video leaves the black backdrop up: the model runs the same
	# cinematic either way, so the match is never locked and never plays out differently.
	if movie.stream != null:
		movie.show()
		movie.play()
	if soundtrack.stream != null:
		soundtrack.play()
	world.hud.cinematic_mode = true
	app.gui.visible = false

func _process(delta: float) -> void:
	if not active or app == null:
		return
	var frozen: bool = app.paused or app.screen != "battle"
	movie.paused = frozen or phase != "video"
	soundtrack.stream_paused = frozen
	app.gui.visible = frozen or not is_video_visible()
	if frozen:
		return
	_follow()
	queue_redraw()

## Brings the presentation to the model's phase and clock.
func _follow() -> void:
	var model: RefCounted = world.combat
	if model.cinematic.is_empty():
		_complete()
		return
	var seconds := float(model.cinematic.get("ticks", 0)) / 60.0
	match str(model.cinematic.get("phase", "video")):
		"video":
			elapsed = seconds
			var frame_limit := float(profile.get("ko_frame_time", profile.get("duration", 1.0)))
			var position := movie.stream_position if movie.stream != null else 0.0
			if model.cinematic_is_lethal() and maxf(position, elapsed) >= frame_limit - 0.25 and position <= frame_limit:
				_cache_video_frame()
		"ko":
			if phase != "ko_freeze":
				_begin_ko()
			ko_time = minf(KO_SECONDS, seconds)
			if model.cinematic.tail and not tail_prepared:
				_prepare_tail()
			_update_ko_overlay(ko_time)
		"tail":
			if phase != "tail":
				_begin_tail()
			tail_time = seconds
			_update_tail()
		"finale":
			if phase != "finale":
				_begin_finale()
			finale_time = minf(FINALE_SECONDS, seconds)
			if tail_prepared:
				# No video frame to hold: the landing plays on under the white.
				tail_time = seconds
				_update_tail()
			ko_overlay.queue_redraw()

## The events of a model step taken while the cinematic held the fight (main.gd). The
## video is its own picture and sound: its hits reach only the HUD, the K.O. call only the
## announcer; the step that ends the cinematic hands the round back to the battle.
func consume(events: Array) -> void:
	var model: RefCounted = world.combat
	if model.cinematic.is_empty():
		if active:
			_complete()
		world.consume(events)
		app.sound.consume(events, model)
		return
	var calls := events.filter(func(event: Dictionary) -> bool: return event.type == "ko_announce")
	if not calls.is_empty():
		app.sound.consume(calls, model)
	world.hud.consume(events.filter(func(event: Dictionary) -> bool: return event.type != "ko_announce"))

func _cache_video_frame() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var texture := movie.get_video_texture()
	if texture == null:
		return
	var frame := texture.get_image()
	if frame == null or frame.is_empty():
		return
	if freeze_texture == null:
		freeze_texture = ImageTexture.create_from_image(frame)
	else:
		freeze_texture.update(frame)

## A lethal blow: the video's last frame (black without one) holds under the K.O. call.
func _begin_ko() -> void:
	phase = "ko_freeze"
	ko_time = 0
	movie.stop()
	soundtrack.stop()
	movie.hide()
	backdrop.hide()
	_update_ko_overlay(0.0)

## The match-winning blow of a video: its last impact (or the map, without one) holds and
## fades to white; the HUD stays hidden and the K.O. is never called.
func _begin_finale() -> void:
	phase = "finale"
	finale_time = 0.0
	movie.stop()
	soundtrack.stop()
	movie.hide()
	backdrop.hide()
	ko_banner.cue = {}
	if freeze_texture != null:
		ko_overlay.show()
		ko_overlay.modulate = Color.WHITE
	else:
		_prepare_tail()
		world.hud.cinematic_mode = false
	ko_overlay.queue_redraw()

## The map comes back: the model has set both fighters down for the landing.
func _prepare_tail() -> void:
	if tail_prepared:
		return
	tail_prepared = true
	tail_time = 0
	world.camera.reset(world.combat.fighters)
	_update_tail()
	world._process(0.0)

func _begin_tail() -> void:
	phase = "tail"
	movie.stop()
	soundtrack.stop()
	movie.hide()
	backdrop.hide()
	_clear_ko_overlay()
	world.hud.cinematic_mode = false
	app.gui.visible = true
	_prepare_tail()
	_tail_cue()

## The video hands back with the technique's element (tanjiro_super's "water" too).
func _tail_cue() -> void:
	var tails: Dictionary = app.sound.bank.data.get("cinematic_tails", {})
	var effect := str(profile.get("effect", "shockwave"))
	var element: String = tails.get(effect, effect)
	app.sound.cue("element.%s.hit" % element if app.sound.bank.has_sound("element.%s.hit" % element) else "element.%s.cast" % element, -2.5)

func _clear_ko_overlay() -> void:
	freeze_texture = null
	if ko_overlay != null:
		ko_overlay.hide()
		ko_overlay.modulate = Color.WHITE
		ko_overlay.queue_redraw()
		ko_banner.cue = {}

func _update_ko_overlay(age: float) -> void:
	ko_overlay.visible = age < KO_SECONDS
	ko_overlay.modulate.a = clampf((KO_SECONDS - age) / KO_TRANSITION, 0, 1)
	ko_banner.cue = {"text":"K.O.", "age":age * 60.0, "duration":KO_SECONDS * 60.0 + 8.0, "pop_ticks":9.6}
	ko_banner.queue_redraw()
	ko_overlay.queue_redraw()

func _draw_ko_overlay() -> void:
	if phase == "finale":
		if freeze_texture != null:
			var push := 1.0 + FINALE_PUSH * clampf(finale_time / FINALE_SECONDS, 0.0, 1.0)
			var size := Vector2(1294, 728) * push
			ko_overlay.draw_texture_rect(freeze_texture, Rect2(Vector2(640, 360) - size * 0.5, size), false)
		return
	var age := ko_time if phase == "ko_freeze" else tail_time
	if phase == "ko_freeze" and freeze_texture != null:
		var shake := Vector2(sin(age * 83), cos(age * 97)) * (4.0 * maxf(0, 1.0 - age / 0.16))
		ko_overlay.draw_texture_rect(freeze_texture, Rect2(Vector2(-7, -4) + shake, Vector2(1294, 728)), false)
		ko_overlay.draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.025, 0.04, 0.18))
	elif phase == "ko_freeze":
		# The decoder gave no last frame: the call holds on black.
		ko_overlay.draw_rect(Rect2(0, 0, 1280, 720), Color.BLACK)
	var flash := 0.5 * maxf(0, 1.0 - age / 0.08)
	if flash > 0:
		ko_overlay.draw_rect(Rect2(0, 0, 1280, 720), Color(1, 1, 1, flash))

func _update_tail() -> void:
	var model: RefCounted = world.combat
	var actor: RefCounted = model.fighters[actor_slot]
	var victim: RefCounted = model.fighters[1 - actor_slot]
	var recovery_seconds := maxf(0.01, float(profile.get("recovery_seconds", 0.65)))
	var progress := clampf(tail_time / recovery_seconds, 0, 1)
	var fall := clampf(tail_time / 0.32, 0, 1)
	if blocks_combat():
		var frames: Array = profile.get("recovery_frames", [0])
		world.fighters[actor_slot].cinematic_pose = {"clip":profile.get("recovery_clip", "idle"),
			"frame":frames[mini(frames.size() - 1, floori(progress * frames.size()))], "facing":actor.facing,
			"awakened":profile_id == "nezuko_max" or model.cinematic.get("awakened", false)}
	elif not released:
		# The model handed the attacker back to its player.
		released = true
		# Hand off without clearing the current texture or restarting other effects.
		world.fighters[actor_slot].cinematic_pose.clear()
		world.fighters[actor_slot].sync(0.0, true)
	world.fighters[1 - actor_slot].cinematic_pose = {"clip":"round_defeat", "frame":mini(11, 4 + floori(tail_time / 0.065)), "facing":victim.facing}
	_update_residual_effect()
	if fall >= 1.0 and not landed:
		landed = true
		var victim_x: float = model.fighters[1 - actor_slot].x
		app.sound.cue("fall.knockdown", -3.0, victim_x)
	if blocks_combat():
		world.camera.shake = Vector2(sin(tail_time * 83), cos(tail_time * 97)) * (3.0 * maxf(0, 1 - absf(tail_time - 0.32) / 0.15))

func _complete() -> void:
	residual_effect.hide()
	# Switch directly from the held recovery to the first victory drawing.
	if not released:
		world.fighters[actor_slot].cinematic_pose.clear()
		world.fighters[actor_slot].sync(0.0, true)
	world.fighters[1 - actor_slot].cinematic_pose.clear()
	_clear_ko_overlay()
	active = false
	phase = ""
	world.hud.cinematic_mode = false
	world.fighters[1 - actor_slot].sync(0.0, true)
	app.gui.visible = true
	queue_redraw()

func cancel() -> void:
	_clear_ko_overlay()
	tail_prepared = false
	ko_time = 0
	finale_time = 0
	if residual_effect != null:
		residual_effect.hide()
	active = false
	phase = ""
	if movie != null:
		movie.stop()
		soundtrack.stop()
		soundtrack.stream = null
		movie.stream = null
		movie.hide()
		backdrop.hide()
	for actor in world.fighters:
		actor.cinematic_pose.clear()
	world.hud.cinematic_mode = false
	world.combat.cinematic.clear()
	world.combat.cinematic_victory_form_slot = -1
	if app != null:
		app.gui.visible = true
	queue_redraw()

func _update_residual_effect() -> void:
	var kind: String = profile.get("effect", "shockwave")
	var texture_keys := {"water":"water-slash-spray", "flame":"sun-flame-arc", "blood":"blood-flame", "thunder":"thunder", "shockwave":"shockwave", "beast":"impact"}
	residual_effect.texture = world.effects.textures.get(texture_keys[kind])
	var fade := maxf(0, 1 - tail_time / float(profile.get("tail_seconds", 1.15)))
	residual_effect.visible = residual_effect.texture != null and fade >= 0.02
	if not residual_effect.visible:
		return
	var model: RefCounted = world.combat
	var victim: RefCounted = model.fighters[1 - actor_slot]
	var at: Vector2 = world.camera.point(Vector2(victim.x, model.FLOOR_Y))
	var extent := Vector2(360, 210) * (1.0 + tail_time * 0.25)
	residual_effect.scale = extent / residual_effect.texture.get_size()
	residual_effect.modulate = Color(1, 1, 1, fade * fade * 0.7)
	residual_effect.rotation = PI / 2 if kind == "thunder" else 0.0
	residual_effect.position = at - Vector2(0, extent.x * 0.45 if kind == "thunder" else extent.y * 0.38)

func _draw() -> void:
	if not active or not tail_prepared:
		return
	var model: RefCounted = world.combat
	var victim: RefCounted = model.fighters[1 - actor_slot]
	var at: Vector2 = world.camera.point(Vector2(victim.x, model.FLOOR_Y))
	var fade := maxf(0, 1 - tail_time / float(profile.get("tail_seconds", 1.15)))
	if fade < 0.02:
		return
	var kind: String = profile.get("effect", "shockwave")
	var colors := {"water":Color("72dfff"), "flame":Color("ff9c3e"), "thunder":Color("a6dcff"), "blood":Color("ff4e97"), "shockwave":Color("70dfff"), "beast":Color("5fd8ff")}
	var tint: Color = colors[kind]
	# Draw the residual element at the actual victim, never the prerecorded opponent.
	for n in range(22):
		var angle := n * 2.39996
		var age := tail_time + (n % 4) * 0.017
		var distance := 24 + age * (35 + n % 5 * 17)
		var p := at + Vector2(cos(angle) * distance, -absf(sin(angle)) * (36 + age * 120) + age * age * 100)
		draw_line(p, p + Vector2(cos(angle) * 5, -5 - n % 4 * 2), Color(tint, fade * 0.8), 1.5, true)
	if kind in ["flame", "blood"]:
		for n in range(11):
			var base := at + Vector2((n - 5) * 19, 0)
			var height := (45 + sin(n * 1.9) * 20) * fade
			draw_colored_polygon(PackedVector2Array([base + Vector2(-10, 0), base + Vector2(3 + sin(tail_time * 14 + n) * 8, -height), base + Vector2(10, 0)]), Color(tint, 0.5 * fade))
	elif kind == "water":
		draw_set_transform(at, 0, Vector2(1, 0.26))
		for n in range(3):
			draw_arc(Vector2.ZERO, 32 + n * 24 + tail_time * 54, 0, TAU, 60, Color(tint, fade * 0.55), 3 - n * 0.6, true)
		draw_set_transform(Vector2.ZERO)
	elif kind == "beast":
		# Inosuke: two jagged cyan cuts crossing at the victim (the saw-toothed blades), the
		# second shorter, so they never mirror each other.
		for cut in [[Vector2(-78, -118), Vector2(70, -8), 3.2], [Vector2(56, -96), Vector2(-40, -14), 2.2]]:
			var from: Vector2 = cut[0]
			var to: Vector2 = cut[1]
			var points := PackedVector2Array()
			for n in range(11):
				var u := n / 10.0
				var tooth := (5.0 if n % 2 == 0 else -5.0) * (1.0 - u * 0.6)
				points.append(at + from.lerp(to, u) + (to - from).normalized().orthogonal() * tooth)
			draw_polyline(points, Color(tint, fade * 0.8), float(cut[2]) + 1.5, true)
			draw_polyline(points, Color(1, 1, 1, fade * 0.65), float(cut[2]) * 0.4, true)
	elif kind == "shockwave":
		draw_set_transform(at, 0, Vector2(1, 0.36))
		draw_arc(Vector2.ZERO, 70 + tail_time * 85, 0, TAU, 64, Color(tint, fade * 0.6), 2, true)
		for n in range(12):
			var direction := Vector2.from_angle(n * TAU / 12)
			draw_line(direction * 25, direction * 100, Color(tint, fade * 0.35), 1.5, true)
		draw_set_transform(Vector2.ZERO)
	if tail_time >= 0.24:
		var dust_age := tail_time - 0.24
		for n in range(9):
			var side := -1 if n % 2 == 0 else 1
			var p := at + Vector2(side * (12 + n * 8 + dust_age * 55), -4 - sin(n * 1.7) * 8)
			draw_circle(p, (6 + n % 3 * 3) * maxf(0, 1 - dust_age), Color(0.66, 0.69, 0.72, fade * 0.24))
