extends Node2D
const StageView = preload("res://scripts/presentation/stage_view.gd")
const FighterView = preload("res://scripts/presentation/fighter_view.gd")
const EffectsView = preload("res://scripts/presentation/effects_view.gd")
const SuperView = preload("res://scripts/presentation/super_view.gd")
const HUDView = preload("res://scripts/presentation/hud_view.gd")
const Camera = preload("res://scripts/presentation/duel_camera.gd")
const Flow = preload("res://scripts/round_flow.gd")
const FINALE_WHITE = preload("res://scripts/presentation/finale_white.gdshader")
const Curtain = preload("res://scripts/ui/curtain_open.gd")
const Kit = preload("res://scripts/ui/kit.gd")
var combat: RefCounted
var catalog: RefCounted
var screen: String = "home"
var characters: Array[String] = ["tanjiro", "zenitsu"]
var debug_boxes: bool = false
var cpu: bool = true
var player_names: Array[String] = ["", ""]
## Online the side this machine plays (its key legend alone on the HUD), -1 offline.
var local_slot: int = -1
var paused: bool = false
var input_hints: Array[String] = ["WASD / UI · JK", "↑↓←→ / Num56 · Num23"]
var camera := Camera.new()
var stage: Node2D
var effects: Node2D
var hud: Control
var super_view: Node2D
var cinematic: Node2D
var fighters: Array[Node2D] = []
var shadow_layer: Node2D
var debug_layer: Node2D
var foreground_layer: Node2D
## The blow that wins the match fades the battle to white (over the video and the HUD).
var curtain: ColorRect
## The scene change: black bars meeting before the next round or the result screen, the black
## splitting open at the start of the next round (Flow.CURTAIN_*; over everything, the
## finale's paper too).
var round_curtain: ColorRect
var time: float = 0

func _ready() -> void:
	stage = StageView.new()
	stage.visual = catalog.stage
	stage.camera = camera
	add_child(stage)
	shadow_layer = Node2D.new()
	shadow_layer.z_index = 1
	shadow_layer.draw.connect(_draw_shadows)
	add_child(shadow_layer)
	for i in range(2):
		var actor := FighterView.new()
		actor.combat = combat
		actor.player_accent = preload("res://scripts/ui/kit.gd").player_color(i)
		actor.z_index = 2
		add_child(actor)
		fighters.append(actor)
	effects = EffectsView.new()
	effects.combat = combat
	effects.camera = camera
	effects.actors = fighters
	effects.z_index = 10
	add_child(effects)
	foreground_layer = Node2D.new()
	foreground_layer.draw.connect(func(): stage.draw_foreground(foreground_layer))
	add_child(foreground_layer)
	super_view = SuperView.new()
	super_view.combat = combat
	super_view.catalog = catalog
	super_view.camera = camera
	super_view.z_index = 20
	add_child(super_view)
	hud = HUDView.new()
	hud.combat = combat
	hud.catalog = catalog
	hud.super_view = super_view
	hud.size = Vector2(1280, 720)
	hud.z_index = 30
	add_child(hud)
	cinematic = preload("res://scripts/presentation/cinematic_view.gd").new()
	cinematic.world = self
	cinematic.z_index = 25
	add_child(cinematic)
	curtain = ColorRect.new()
	curtain.name = "FinaleWhite"
	curtain.size = Vector2(1280, 720)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.z_index = 35
	var white := ShaderMaterial.new()
	white.shader = FINALE_WHITE
	# The battle fades into the UI's paper; the result screen lifts out of the same colour.
	white.set_shader_parameter("paper", Kit.PAPER)
	curtain.material = white
	curtain.visible = false
	add_child(curtain)
	round_curtain = ColorRect.new()
	round_curtain.name = "RoundCurtain"
	round_curtain.size = Vector2(1280, 720)
	round_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	round_curtain.z_index = 36
	round_curtain.material = Curtain.paint()
	round_curtain.visible = false
	add_child(round_curtain)
	debug_layer = Node2D.new()
	debug_layer.z_index = 40
	debug_layer.draw.connect(_draw_debug)
	add_child(debug_layer)

func _process(delta: float) -> void:
	var battle: bool = screen == "battle" and combat.fighters.size() == 2
	var cinematic_locked: bool = cinematic.blocks_combat()
	var movie_active: bool = cinematic.is_video_visible()
	var stage_hidden: bool = cinematic.hides_stage()
	var speed: float = 1.0 if cinematic_locked else (combat.presentation_speed() if battle else 1.0)
	var presentation_delta: float = delta * speed
	var visual_freeze: bool = paused or cinematic_locked or (battle and (combat.hitstop > 0 or combat.super_freeze > 0 or is_zero_approx(speed)))
	if not paused and combat.hitstop == 0 and combat.super_freeze == 0:
		time += presentation_delta
	stage.visible = not stage_hidden
	foreground_layer.visible = not stage_hidden
	stage.menu_mode = not battle
	stage.freeze = paused or movie_active or (battle and (combat.hitstop > 0 or combat.super_freeze > 0 or is_zero_approx(speed)))
	stage.playback_speed = speed
	hud.visible = screen == "battle"
	effects.visible = battle and not cinematic_locked
	super_view.visible = battle and not cinematic_locked
	# KO freezes the observed presentation clock, but keeps cinematic artwork visible.
	super_view.paused = paused
	effects.playback_speed = speed
	effects.freeze = visual_freeze
	shadow_layer.visible = battle and not stage_hidden
	debug_layer.visible = battle and debug_boxes and not stage_hidden
	for i in range(2):
		fighters[i].visible = battle and not stage_hidden
	_sync_curtain(battle)
	if not battle:
		round_curtain.visible = false
		return
	for i in range(2):
		var f = combat.fighters[i]
		fighters[i].fighter = f
		fighters[i].visual = catalog.characters[f.character]
		fighters[i].sync(presentation_delta, visual_freeze)
	if not visual_freeze:
		camera.update(combat.fighters, presentation_delta)
		if combat.phase == "round_end" and presentation_delta > 0:
			var bounds: Array[Rect2] = [fighters[0].visual_bounds(), fighters[1].visual_bounds()]
			camera.frame_round_actors(combat.fighters, bounds)
		camera.shake = Vector2(sin(time * 79), cos(time * 93)) * effects.trauma * 11
	stage.sync_camera()
	for i in range(2):
		var f = combat.fighters[i]
		fighters[i].z_index = 3 if f.throw_role == "victim" and f.throw_frame >= 8 else 2
		# Keep pain readable above opaque elemental ink (z=9). The later
		# additive effect node still draws its glow and impact sparks over the body.
		if f.state == "hit":
			fighters[i].z_index = effects.z_index
		fighters[i].position = camera.point(Vector2(f.x, f.y))
		fighters[i].scale = Vector2.ONE * camera.zoom
	hud.cpu = cpu
	hud.player_names = player_names
	hud.local_slot = local_slot
	hud.cinematic_mode = movie_active
	hud.frozen = paused
	# Cinematics keep their own clock; the HUD runs through the video as before.
	hud.held = not cinematic_locked and (combat.hitstop > 0 or combat.super_freeze > 0)
	hud.playback_speed = speed
	hud.input_hints = input_hints
	_sync_round_curtain()
	shadow_layer.queue_redraw()
	debug_layer.queue_redraw()

## How white the battle is: the cinematic's own fade when a lethal video won the match,
## otherwise the model's finale clock (round_flow.gd); 0 without a finale.
func finale_white() -> float:
	if screen != "battle" or combat.fighters.size() != 2:
		return 0.0
	if cinematic.finale_active():
		return cinematic.finale_white()
	var elapsed: int = combat.finale_ticks()
	return Flow.finale_white(float(elapsed)) if elapsed >= 0 else 0.0

func _sync_curtain(battle: bool) -> void:
	var amount := finale_white() if battle else 0.0
	curtain.visible = amount > 0.0
	if not curtain.visible:
		return
	var paint := curtain.material as ShaderMaterial
	paint.set_shader_parameter("amount", amount)
	# The light spreads from the blow: the fallen fighter (the middle of a video's frame).
	var focus := Vector2(0.5, 0.5)
	if not cinematic.finale_active():
		for f in combat.fighters:
			if f.hp <= 0:
				focus = (camera.point(Vector2(f.x, f.y - 36.0)) / Vector2(1280, 720)).clamp(Vector2.ZERO, Vector2.ONE)
	paint.set_shader_parameter("focus", focus)

## The scene change between rounds (and into the result screen): how much of the screen is
## black (`amount`, 0..1), whether it is opening on the new round, the ticks into the closing
## bars (`closing`, -1 when opening) and the hairline's reach (`line`); from the model's clocks,
## so it holds through a pause.
func round_curtain_state() -> Dictionary:
	if screen == "battle" and combat.fighters.size() == 2:
		var left: int = combat.curtain_closing()
		if left > 0:
			var closing := Curtain.closing_state(left)
			closing.opening = false
			return closing
		var elapsed: int = combat.curtain_opening()
		if elapsed >= 0:
			var opening := Curtain.opening_state(elapsed)
			opening.opening = true
			return opening
	return {"amount": 0.0, "line": 0.0, "closing": -1.0, "opening": false}

func _sync_round_curtain() -> void:
	var state := round_curtain_state()
	round_curtain.visible = state.amount > 0.0
	if round_curtain.visible:
		Curtain.present(round_curtain.material, state)

func reset_effects() -> void:
	if cinematic != null:
		cinematic.cancel()
	for actor in fighters:
		actor.reset_pose()
	if effects != null:
		effects.reset_effects()
		hud.reset_effects()
		super_view.reset_effects()
	if combat.fighters.size() == 2:
		camera.reset(combat.fighters)

func retract_predictions(vanished: Array) -> void:
	var impact := false
	for event: Dictionary in vanished:
		if event.type in ["hit", "throw", "block", "clash", "throw_tech", "round_end"]:
			impact = true
		if event.type == "counter":
			hud.callout_time[int(event.attacker)] = 0.0
		if event.type in ["super", "cinematic_start"]:
			super_view.reset_effects()
		if event.type in ["swing", "dash", "jump", "super", "awakening_start"]:
			var slot := int(event.get("attacker", -1))
			if slot >= 0 and slot < fighters.size():
				fighters[slot].reset_pose()
				hud.callout_time[slot] = 0.0
				if event.type == "awakening_start":
					hud.awakening_reveal[slot] = 0.0
	if impact:
		camera.shake = Vector2.ZERO
		effects.reset_effects()
		hud.reset_effects()
		for actor in fighters:
			actor.reset_pose()

func consume(events: Array) -> void:
	for i in range(fighters.size()):
		fighters[i].consume(events, i)
	effects.consume(events)
	hud.consume(events)
	super_view.consume(events)

func _draw_shadows() -> void:
	for f in combat.fighters:
		var at := camera.point(Vector2(f.x, 286))
		var width := 18.0 * camera.zoom * clampf(1 - (286 - f.y) / 230.0, 0.45, 1)
		shadow_layer.draw_set_transform(at, 0, Vector2(width, 5))
		# A cloaked fighter's shadow all but goes too (optical camouflage, FighterView.camo).
		var cloaked: float = float(fighters[f.slot].camo) if f.slot < fighters.size() else 0.0
		shadow_layer.draw_circle(Vector2.ZERO, 1, Color(0.01, 0.02, 0.04, 0.46 * (1.0 - 0.6 * cloaked)), true, -1, true)
	shadow_layer.draw_set_transform(Vector2.ZERO)

func _draw_debug() -> void:
	for projectile in combat.projectiles:
		debug_layer.draw_rect(camera.rect(combat.projectile_box(projectile)), Color(1, 0.7, 0.2), false, 1.5)
	for f in combat.fighters:
		for pair in [[f.hurtbox(), Color(0.3, 0.8, 1, 0.7)], [f.hitbox(), Color(1, 0.3, 0.2, 0.8)], [f.pushbox(), Color(0.3, 1, 0.5, 0.6)]]:
			if pair[0].has_area():
				debug_layer.draw_rect(camera.rect(pair[0]), pair[1], false, 1.5)
		var info := "P%d %s %s %d" % [f.slot + 1, f.state, f.move.id if f.move != null else "-", f.move_frame]
		debug_layer.draw_string(catalog.body_font, camera.point(Vector2(f.x - 24, f.y - 82)), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

func set_stage(id: String) -> void:
	assert(catalog.stage_visual(id) != null)
	stage.set_visual(catalog.stage_visual(id))
