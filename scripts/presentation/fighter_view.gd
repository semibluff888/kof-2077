extends Node2D
const AwakeningEffects = preload("res://scripts/presentation/awakening_effects.gd")
const TRAIL_SHADER = preload("res://scripts/presentation/afterimage.gdshader")
const CAMO_SHADER = preload("res://scripts/presentation/camo.gdshader")
const CamoCloak = preload("res://scripts/presentation/camo_cloak.gd")
const Arena = preload("res://scripts/arena_rules.gd")
const Flow = preload("res://scripts/round_flow.gd")
const IDLE_BREATH_SECONDS: float = 3.2
const IDLE_BREATH_AMOUNT: float = 0.003
## A waiting fighter's "wait" drawings (character voices) change every this many ticks.
const WAIT_STEP_TICKS := 4
var fighter: RefCounted
var visual: Resource
var combat: RefCounted
var clock_ticks: float = 0.0
var texture: Texture2D
var clip: String = "idle"
var frame_index: int = 0
var last_state: String = ""
var player_accent := Color("77dce0")
var show_player_mark: bool = true
var afterimages: Array[Dictionary] = []
var trail_layer: Node2D
var trail_clock: float = 0.0
var last_trail_pose: Dictionary = {}
var previous_attack_instance: int = -1
var previous_move_frame: int = -1
var previous_stun: int = 0
var was_grounded: bool = true
var landing_ticks: float = 0.0
var restart_requested: bool = false
var previous_form: bool = false
var cinematic_pose: Dictionary = {}
var awakening_effects: Node2D
## Optical camouflage (MovePresentation.camo, camo_cloak.gd): how cloaked the fighter is (0..1)
## and the clock its shimmer runs on (stops with the pose); camo_layer draws the body through
## camo.gdshader instead of `_draw` while it is above zero. Display only.
var camo: float = 0.0
var camo_clock: float = 0.0
var camo_layer: Node2D

func _ready() -> void:
	awakening_effects = AwakeningEffects.new()
	awakening_effects.actor = self
	add_child(awakening_effects)
	trail_layer = Node2D.new()
	trail_layer.name = "SuperAfterimages"
	trail_layer.show_behind_parent = true
	var ink := ShaderMaterial.new()
	ink.shader = TRAIL_SHADER
	trail_layer.material = ink
	add_child(trail_layer)
	trail_layer.draw.connect(_draw_super_trails)
	camo_layer = Node2D.new()
	camo_layer.name = "Camouflage"
	var cloak := ShaderMaterial.new()
	cloak.shader = CAMO_SHADER
	camo_layer.material = cloak
	add_child(camo_layer)
	camo_layer.draw.connect(_draw_camo)

func reset_pose() -> void:
	cinematic_pose.clear()
	clock_ticks = 0
	camo = 0.0
	camo_clock = 0.0
	previous_form = false
	if awakening_effects != null:
		awakening_effects.reset()
	trail_clock = 0
	afterimages.clear()
	last_trail_pose.clear()
	previous_attack_instance = -1
	texture = null
	clip = "idle"
	last_state = ""
	previous_move_frame = -1
	previous_stun = 0
	was_grounded = true
	landing_ticks = 0
	restart_requested = false
	if trail_layer != null:
		trail_layer.queue_redraw()

func consume(events: Array, slot: int) -> void:
	for event: Dictionary in events:
		if event.type == "swing" and event.get("attacker", -1) == slot:
			restart_requested = true
		elif event.type in ["hit", "throw", "block"] and event.get("attacker", slot) != slot:
			restart_requested = true

func sync(delta: float, freeze_pose: bool) -> void:
	if fighter == null or visual == null:
		return
	if not cinematic_pose.is_empty():
		clip = cinematic_pose.clip
		var frames: SpriteFrames = _frames()
		if frames != null and frames.has_animation(clip):
			frame_index = clampi(int(cinematic_pose.frame), 0, frames.get_frame_count(clip) - 1)
			texture = frames.get_frame_texture(clip, frame_index)
		afterimages.clear()
		last_trail_pose.clear()
		camo = 0.0
		if awakening_effects != null:
			awakening_effects.sync(delta, freeze_pose)
		queue_redraw()
		trail_layer.queue_redraw()
		camo_layer.queue_redraw()
		return
	if not freeze_pose:
		if not was_grounded and fighter.grounded and fighter.move == null and fighter.state == "idle":
			landing_ticks = 6
		else:
			landing_ticks = maxf(0, landing_ticks - delta * 60)
	was_grounded = fighter.grounded
	var awakened := form_active()
	if awakened != previous_form:
		afterimages.clear()
		last_trail_pose.clear()
		previous_form = awakened
	var desired := _clip()
	var repeat_move: bool = fighter.move != null and fighter.move_frame < previous_move_frame
	var renewed_stun: bool = fighter.state in ["hit", "block", "knockdown"] and fighter.stun > previous_stun
	var new_attack: bool = fighter.move != null and fighter.attack_instance != previous_attack_instance
	if desired != clip or restart_requested or repeat_move or renewed_stun or new_attack:
		clock_ticks = 0
		if desired == "crouch" and (clip == "guard_low" or previous_move_frame >= 0 or last_state in ["attack", "throwing", "landing", "block", "hit", "knockdown", "roll", "awakening"]) and _frames() != null and _frames().has_animation(desired):
			clock_ticks = maxi(0, _frames().get_frame_count(desired) - 1) * 3
		if combat.phase != "round_end" or fighter.hp <= 0:
			afterimages.clear()
			last_trail_pose.clear()
			trail_clock = 0
		clip = desired
		restart_requested = false
	previous_move_frame = fighter.move_frame if fighter.move != null else -1
	last_state = fighter.state
	previous_stun = fighter.stun
	previous_attack_instance = fighter.attack_instance
	if not freeze_pose:
		clock_ticks += delta * 60
		trail_clock += delta
		camo_clock += delta
		for ghost: Dictionary in afterimages:
			ghost.life -= delta
		afterimages = afterimages.filter(func(ghost: Dictionary) -> bool: return ghost.life > 0)
	if combat.phase == "round_end":
		clock_ticks = combat.outro_pose_ticks(fighter.slot)
	elif combat.phase == "intro":
		# The model's opening clock: this fighter's round intro (it may wait for the other's
		# line first), then its idle, breathing on through "Round N" and "Ready".
		clock_ticks = combat.intro_pose_ticks(fighter.slot)
	texture = null
	if _frames() != null and _frames().has_animation(clip) and _frames().get_frame_count(clip) > 0:
		frame_index = _frame_index()
		texture = _frames().get_frame_texture(clip, frame_index)
	var profile: Resource = fighter.move.presentation if fighter.move != null else null
	camo = 0.0
	if fighter.move != null and combat.phase in ["fight", "round_end"] and combat.presents_attack(fighter.slot):
		camo = CamoCloak.strength(fighter.move, float(fighter.move_frame))
	if combat.phase not in ["fight", "round_end"] or (combat.phase == "round_end" and fighter.hp <= 0):
		afterimages.clear()
		last_trail_pose.clear()
	# A cloaked fighter leaves no ordinary afterimages (they would show the body it hides).
	if not freeze_pose and combat.presents_attack(fighter.slot) and texture != null and profile != null and profile.trail_count > 0 and camo <= 0.05:
		var move: Resource = fighter.move
		var emitting: bool = move.is_super() and fighter.move_frame < move.startup + move.active
		if not move.is_super():
			emitting = fighter.hitbox().has_area()
		var pose := {"at":Vector2(fighter.x, fighter.y), "texture":texture, "facing":pose_facing()}
		# Do not stack identical ghosts while stationary. Startup motion still
		# leaves a trail, and recovery lets existing samples finish fading.
		if emitting and pose != last_trail_pose and trail_clock + 0.000001 >= maxf(profile.trail_interval, 1.0 / 144):
			var duration: float = maxf(profile.trail_lifetime, 0.01)
			var tint: Color = profile.trail_color if profile.trail_color.a > 0 else profile.color
			var fade: Color = profile.trail_end_color if profile.trail_end_color.a > 0 else tint
			afterimages.append({"texture":texture, "x":fighter.x, "y":fighter.y, "facing":pose_facing(),
				"life":duration, "duration":duration, "color":tint, "end_color":fade, "silhouette":move.is_super(), "alpha":profile.trail_alpha,
				"scale":_pose_scale(), "anchor":visual.feet_anchor, "factor":visual.drawing_scale()})
			while afterimages.size() > profile.trail_count:
				afterimages.pop_front()
			last_trail_pose = pose
			trail_clock = fmod(maxf(0, trail_clock - profile.trail_interval), maxf(profile.trail_interval, 1.0 / 144))
	if not freeze_pose and fighter.awakening_ticks > 0 and fighter.character == "zenitsu" and fighter.state in ["walk", "dash"] and texture != null and trail_clock >= 0.045:
		afterimages.append({"texture":texture, "x":fighter.x, "y":fighter.y, "facing":pose_facing(),
			"life":0.16, "duration":0.16, "color":visual.awakening.color, "end_color":visual.awakening.color, "silhouette":false, "alpha":0.2,
			"scale":_pose_scale(), "anchor":visual.feet_anchor, "factor":visual.drawing_scale()})
		while afterimages.size() > 3:
			afterimages.pop_front()
		trail_clock = 0
	if awakening_effects != null:
		awakening_effects.sync(delta, freeze_pose)
	queue_redraw()
	if trail_layer != null:
		trail_layer.queue_redraw()
	if camo_layer != null:
		camo_layer.queue_redraw()

func _clip() -> String:
	if fighter.reaction == "cinematic_landed" and fighter.state == "knockdown":
		return _state_clip("round_defeat", "knockdown")
	if fighter.awakening_startup > 0 and fighter.state == "awakening" and visual.awakening_frames != null:
		return visual.awakening.start_clip
	if combat.phase == "intro" and combat.intro_pose(fighter.slot) != "idle":
		return _state_clip("round_intro", "idle")
	if combat.phase == "round_end":
		if combat.outro_ticks >= combat.victory_at and combat.round_winner == fighter.slot:
			return _state_clip("round_victory", "victory")
		if fighter.hp == 0 and combat.outro_ticks >= Flow.FREEZE and not combat.preserves_throw_pose(fighter.slot):
			return _state_clip("round_defeat", "knockdown")
		if not combat.is_knockout() and fighter.grounded:
			return "idle"
	if combat.phase == "match_end":
		# A team match can end on a draw: the winning side's fighter then lies with the loser.
		if combat.match_winner == fighter.slot and fighter.hp > 0:
			return _state_clip("round_victory", "victory")
		if fighter.hp > 0:
			return "idle"
		return _state_clip("thrown_back" if fighter.throw_back else "thrown_forward", "thrown") if combat.preserves_throw_pose(fighter.slot) else _state_clip("round_defeat", "knockdown")
	if fighter.reaction == "throw_tech" and fighter.stun > 0:
		return _state_clip("throw_tech", "guard")
	if fighter.throw_role == "thrower":
		return _state_clip("throw_back" if fighter.throw_back else "throw_forward", "throw_success")
	if fighter.throw_role == "victim" or (fighter.state == "knockdown" and fighter.throw_frame >= Arena.THROW_IMPACT_TICK):
		return _state_clip("thrown_back" if fighter.throw_back else "thrown_forward", "thrown")
	if fighter.move != null:
		return fighter.move.clip_id()
	if fighter.roll_frame >= 0:
		return _state_clip("roll_back" if fighter.roll_direction * fighter.facing < 0 else "roll_forward", "jump_back" if fighter.roll_direction * fighter.facing < 0 else "jump_forward")
	if fighter.state == "dash":
		return "dash_back" if fighter.dash_back else "dash_forward"
	if fighter.state == "air" and fighter.flip_jump and not fighter.air_used_move:
		return "jump_back" if fighter.jump_back else "jump_forward"
	# Blockstun ends in idle for one tick; retain the held crouch on that tick.
	if fighter.grounded and fighter.crouching and fighter.stun == 0 and fighter.state in ["idle", "crouch"]:
		return "guard_low" if fighter.down and fighter.axis == -fighter.facing else "crouch"
	if fighter.state == "landing":
		var landing := _landing_clip()
		if not landing.is_empty():
			return landing
	if landing_ticks > 0 and fighter.state == "idle":
		return "jump"
	match fighter.state:
		"walk": return "walk_back" if fighter.axis * fighter.facing < 0 else "walk"
		"crouch": return "crouch"
		"air", "landing": return "jump"
		"block": return "guard_low" if fighter.crouching else "guard"
		"hit": return "knockdown" if launched() else "hit"
		"knockdown": return "knockdown"
	return "idle"

## An airborne fighter in hitstun that is knocked off its feet for good (bound for a
## knockdown, like a 623's victim, or held up by a cross-up rush) shows the knockdown's
## flight drawing (_frame_index) instead of a standing flinch that would play on to its
## recovered drawing in midair.
func launched() -> bool:
	if fighter.state != "hit" or fighter.grounded:
		return false
	return fighter.knockdown_pending or combat.fighters[1 - fighter.slot].rushing()

## Dedicated recovery clip of the air move that just landed, if its profile has one.
func _landing_clip() -> String:
	var move: Resource = combat.moves.get(fighter.landing_move)
	if move == null or move.presentation == null:
		return ""
	var landing: String = move.presentation.landing_clip
	return landing if not landing.is_empty() and _frames() != null and _frames().has_animation(landing) else ""

func idle_cycles() -> bool:
	return visual != null and bool(_drawn_info("idle").get("cycle", false))

func _drawn_info(name: String) -> Dictionary:
	if form_active() and visual.awakening_frames != null and visual.awakening_frames.has_animation(name):
		return visual.awakening_metadata.get(name, visual.clip_metadata.get(name, {}))
	return visual.clip_metadata.get(name, {})

func _state_clip(key: String, fallback: String) -> String:
	return visual.state_animations.get(key, fallback)

## Drawing of a round intro or victory at clock_ticks: by the clip's timeline (the tick each
## drawing starts on) when it has one, else spread evenly over its "length" (ticks; the fixed
## `fallback` for clips without one). The last drawing holds once the clip has played.
func _round_clip_frame(count: int, fallback: int) -> int:
	var info := _drawn_info(clip)
	if not info.get("timeline", []).is_empty():
		return _timeline_frame(int(clock_ticks), count)
	return mini(count - 1, int(clock_ticks * count / maxf(1.0, float(info.get("length", fallback)))))

## This fighter's voice line as the model plans with it (DuelCombat.voice_lines), or {}.
func _voice_line(line: String) -> Dictionary:
	return combat.voice_lines.get(fighter.character, {}).get(line, {})

## Round intro drawing. Waiting for the other fighter's line, it holds its first drawing (or
## plays its line's "wait" drawings back and forth); speaking, it follows its line's
## timeline, so the key drawings hold while the words are spoken; otherwise its own pace.
func _intro_frame(count: int) -> int:
	var line := _voice_line("intro")
	if combat.intro_pose(fighter.slot) == "wait":
		var wait: Array = line.get("wait", [0, 0])
		var span := maxi(0, int(wait[1]) - int(wait[0]))
		var step := int(combat.intro_elapsed() / WAIT_STEP_TICKS) % maxi(1, span * 2)
		return clampi(int(wait[0]) + (step if step <= span else span * 2 - step), 0, count - 1)
	if int(combat.intro_plan[fighter.slot].voice) >= 0 and line.has("timeline"):
		return _staged_frame(line.timeline, int(clock_ticks), count)
	return _round_clip_frame(count, Flow.ACTOR_INTRO)

## The drawing whose start tick in `timeline` was last reached by `tick`.
func _staged_frame(timeline: Array, tick: int, count: int) -> int:
	for n in range(mini(count, timeline.size()) - 1, -1, -1):
		if tick >= int(timeline[n]):
			return n
	return 0

func _timeline_frame(tick: int, count: int) -> int:
	var timeline: Array = _drawn_info(clip).get("timeline", [])
	for n in range(mini(count, timeline.size()) - 1, -1, -1):
		if tick >= int(timeline[n]):
			return n
	return 0

func _frame_index() -> int:
	var count: int = _frames().get_frame_count(clip)
	if visual.awakening != null and clip == visual.awakening.start_clip:
		var duration := 6 if fighter.awakening_quick else 18
		return mini(count - 1, int(float(duration - fighter.awakening_startup) / duration * count))
	if clip == "round_intro":
		return _intro_frame(count)
	if fighter.reaction == "cinematic_landed" and fighter.state == "knockdown":
		return count - 1
	if clip == "round_defeat":
		return mini(count - 1, combat.defeat_frame(fighter.slot))
	if clip == "round_victory":
		if combat.phase == "match_end":
			return count - 1
		var win := _voice_line("win")
		if combat.win_voice_at >= 0 and combat.round_winner == fighter.slot and win.has("timeline"):
			return _staged_frame(win.timeline, int(clock_ticks), count)
		return _round_clip_frame(count, Flow.VICTORY_CLIP)
	if clip == "knockdown" and launched():
		return 0
	if clip == "hit" and not visual.hit_reaction_frames.is_empty():
		var reaction_step := mini(visual.hit_reaction_frames.size() - 1, int(clock_ticks / 5.0))
		return clampi(visual.hit_reaction_frames[reaction_step], 0, count - 1)
	if combat.phase == "round_end" and clip in ["victory", "knockdown", "hit"]:
		return mini(count - 1, int(clock_ticks / 60.0 * _frames().get_animation_speed(clip)))
	if clip == "idle" and not idle_cycles():
		return 0
	if fighter.reaction == "throw_tech" and fighter.stun > 0:
		return mini(count - 1, int((16 - fighter.stun) * float(count) / 16))
	if not fighter.throw_role.is_empty() or (fighter.state == "knockdown" and fighter.throw_frame >= Arena.THROW_IMPACT_TICK):
		if not _drawn_info(clip).get("timeline", []).is_empty():
			return _timeline_frame(fighter.throw_frame, count)
		if fighter.throw_frame >= Arena.THROW_IMPACT_TICK:
			return mini(count - 1, 8 + int((fighter.throw_frame - Arena.THROW_IMPACT_TICK) / 3))
		return mini(7, int(fighter.throw_frame / 20.0 * 8))
	if fighter.roll_frame >= 0:
		if _drawn_info(clip).get("timeline", []).is_empty():
			return mini(count - 1, int(fighter.roll_frame * float(count) / 28))
		return _timeline_frame(fighter.roll_frame, count)
	if clip in ["dash_forward", "dash_back"]:
		return dash_clip_frame(count)
	if clip in ["jump_forward", "jump_back"]:
		var duration := Arena.HOP_TICKS if fighter.jump_duration == Arena.HOP_TICKS else Arena.JUMP_TICKS
		return mini(count - 1, int(fighter.air_ticks * float(count) / duration))
	if fighter.move != null and clip == fighter.move.clip_id():
		return move_clip_frame(fighter.move_frame)
	if fighter.state == "landing" and not fighter.landing_move.is_empty() and clip == _landing_clip():
		var recovery: int = maxi(1, combat.moves[fighter.landing_move].landing_recovery)
		return mini(count - 1, int(clock_ticks * count / recovery))
	if clip == "jump":
		if fighter.grounded:
			return mini(count - 1, 4 if fighter.state == "landing" or landing_ticks > 3 else 5)
		if fighter.air_used_move:
			return mini(count - 1, 3)
		if fighter.vy < -5:
			return mini(count - 1, 1)
		return mini(count - 1, 2 if fighter.vy < 2 else 3)
	if clip in ["guard", "guard_low"]:
		# The first drawing is preparation; impact drawings require a real block.
		if fighter.state != "block":
			return 0
		return mini(count - 1, 1 + int(clock_ticks / 5))
	if clip == "crouch":
		return mini(count - 1, int(clock_ticks / 3))
	var frame := int(clock_ticks / 60.0 * _frames().get_animation_speed(clip))
	return frame % count if _frames().get_animation_loop(clip) else mini(frame, count - 1)

## Drawing of a dash clip with `count` drawings. A short dash plays it once over the
## dash. A held forward dash runs on (KOF run): a looping clip keeps turning; a clip
## that ends on stop drawings cycles its strides (after the push-off drawing, before its
## second phase break) while held, then plays the stop drawings over the last
## Arena.RUN_STOP_TICKS once the direction is let go. A clip with a timeline paces itself: it
## names the tick of the short dash each drawing starts on, and "run_ticks" is one turn of
## the strides (two steps), counted from the first footfall, the second stride drawing, so
## that the feet come down with the footsteps (Claude).
func dash_clip_frame(count: int) -> int:
	var duration: int = Arena.DASH_BACK_TICKS if fighter.dash_back else Arena.DASH_FORWARD_TICKS
	var info: Dictionary = _drawn_info(clip)
	var timeline: Array = info.get("timeline", [])
	var step := float(count) / duration
	if _frames().get_animation_loop(clip):
		return int(maxi(0, fighter.dash_frame - 1) * step) % count
	# Where a short dash would be: it holds before the stop while the run goes on.
	var clock: int = duration - fighter.dash_ticks
	if fighter.dash_held and fighter.dash_frame > clock:
		var breaks: Array = visual.phases.get(clip, [count, count])
		if uses_awakened_frames():
			breaks = info.get("phase_breaks", breaks)
		var running: int = clampi(int(breaks[1]) if breaks.size() > 1 else count, 1, count)
		# The first drawing pushes off (Nezuko and Inosuke crouch on it): the run cycles the
		# strides after it.
		var first: int = 1 if running > 2 else 0
		var turn: int = int(info.get("run_ticks", 0))
		if turn > 0 and timeline.size() > first + 1:
			var since: int = maxi(0, fighter.dash_frame - 1 - int(timeline[first + 1]))
			return first + (1 + int(since * float(running - first) / turn)) % (running - first)
		return first + int(maxi(0, fighter.dash_frame - 1) * step) % (running - first)
	if not timeline.is_empty():
		return _timeline_frame(clock - 1, count)
	return clampi(int((clock - 1) * step), 0, count - 1)

## Drawing of the current move's own clip on `tick` of that move. Effects use
## it to find where the blade was on earlier ticks of the same swing, and, naming
## the clip as `drawn`, before the view has turned to it (a move's first tick).
func move_clip_frame(tick: int, drawn: String = clip) -> int:
	var count: int = _frames().get_frame_count(drawn)
	# A clip with a timeline (a composed clip, art/characters/<id>/sequences.json) starts
	# drawing n on move frame timeline[n] instead of splitting the move at its phase breaks.
	if not _drawn_info(drawn).get("timeline", []).is_empty():
		return _timeline_frame(tick, count)
	var cuts: Array = visual.phases.get(drawn, [maxi(1, count / 3), maxi(2, count * 2 / 3)])
	if uses_awakened_frames():
		cuts = _drawn_info(drawn).get("phase_breaks", cuts)
	var first := clampi(int(cuts[0]), 1, count)
	var second := clampi(int(cuts[1]), first, count)
	var move: Resource = fighter.move
	if tick < move.startup:
		return mini(first - 1, int(float(tick) / move.startup * first))
	if tick < move.startup + move.active:
		if _drawn_info(drawn).get("segment_sync", false):
			var segment: int = move.segment(tick)
			var group_start := first + int(segment * float(second - first) / move.hit_count())
			var group_end := first + int((segment + 1) * float(second - first) / move.hit_count())
			return mini(group_end - 1, group_start + int(move.segment_progress(tick) * (group_end - group_start)))
		return mini(count - 1, first + int(float(tick - move.startup) / move.active * maxi(1, second - first)))
	if move.lift != 0 and not fighter.grounded:
		# Active ascent -> apex -> falling pose. Never show the planted final
		# recovery drawing in midair (especially visible on Zenitsu's upward iai).
		return maxi(first, second - 1) if fighter.vy < 0 else mini(count - 2, second)
	return mini(count - 1, second + int(float(tick - move.startup - move.active) / move.recovery * maxi(1, count - second)))

## Maps a point on the shared atlas canvas to effect-local units, where +x is
## the fighter's forward (EffectsView draws with fighter.facing).
func canvas_to_local(point: Vector2) -> Vector2:
	var local: Vector2 = (point - visual.feet_anchor) * _pose_scale() * visual.drawing_scale()
	if pose_facing() != fighter.facing:
		local.x = -local.x
	return local

func uses_awakened_frames() -> bool:
	return visual.awakening_frames != null and _frames() == visual.awakening_frames

## Current drawing's rectangle in actor units before the pose_facing() flip.
func sprite_rect() -> Rect2:
	var pose_factor: Vector2 = _pose_scale() * visual.drawing_scale()
	return Rect2(-visual.feet_anchor * pose_factor, texture.get_size() * pose_factor)

func visual_bounds() -> Rect2:
	if texture == null or visual == null:
		return Rect2(-36, -84, 72, 84)
	var factor: Vector2 = _pose_scale() * visual.drawing_scale()
	var bounds := Rect2(Vector2.ZERO, texture.get_size())
	if texture is AtlasTexture:
		bounds = Rect2(texture.margin.position, texture.region.size)
	bounds.position = (bounds.position - visual.feet_anchor) * factor
	bounds.size *= factor
	if pose_facing() < 0:
		bounds.position.x = -bounds.end.x
	return bounds

func _pose_scale() -> Vector2:
	var size: float = float(visual.awakening.form_scale) if form_active() and visual.awakening != null else 1.0
	var breath := 1.0 + sin(clock_ticks / 60.0 * TAU / IDLE_BREATH_SECONDS) * IDLE_BREATH_AMOUNT if clip == "idle" and not idle_cycles() else 1.0
	return Vector2(size, size * breath)

func _draw() -> void:
	if fighter == null:
		return
	if texture != null:
		var factor: float = visual.drawing_scale()
		for ghost: Dictionary in afterimages:
			if not ghost.get("silhouette", false):
				_draw_ghost(self, ghost)
		draw_set_transform(Vector2.ZERO, 0, Vector2(pose_facing(), 1))
		var pose_factor := _pose_scale() * factor
		var rect := Rect2(-visual.feet_anchor * pose_factor, texture.get_size() * pose_factor)
		# A cloaked body is drawn by camo_layer instead (optical camouflage).
		if camo <= 0.01:
			# A restrained rim distinguishes mirrors without recoloring the costume.
			if combat.fighters[0].character == combat.fighters[1].character:
				for offset in [Vector2(-0.45, 0), Vector2(0.45, 0)]:
					draw_texture_rect(texture, Rect2(rect.position + offset, rect.size), false, player_accent * Color(1, 1, 1, 0.65))
			draw_texture_rect(texture, rect, false)
		draw_set_transform(Vector2.ZERO)
	# The P1/P2 foot mark is HUD: it waits for the "Fight" call and clears for a knockout, with the rest.
	if show_player_mark and not combat.hud_cleared():
		draw_colored_polygon(PackedVector2Array([Vector2(-2, 3), Vector2(2, 3), Vector2(0, 5)]), player_accent)

func trail_modulate(ghost: Dictionary) -> Color:
	var remaining := clampf(float(ghost.life) / float(ghost.duration), 0, 1)
	if not ghost.get("silhouette", false):
		return Color(ghost.color, ghost.alpha * remaining)
	var tint: Color = ghost.color.lerp(ghost.end_color, 1 - remaining)
	# Hold the fresh silhouette briefly, then fade smoothly through blue-violet.
	return Color(tint, ghost.alpha * smoothstep(0.0, 0.85, remaining))

func _draw_ghost(canvas: Node2D, ghost: Dictionary) -> void:
	canvas.draw_set_transform(Vector2(ghost.x - fighter.x, ghost.y - fighter.y), 0, Vector2(ghost.facing, 1))
	var factor: Vector2 = ghost.scale * ghost.factor
	canvas.draw_texture_rect(ghost.texture, Rect2(-ghost.anchor * factor, ghost.texture.get_size() * factor), false, trail_modulate(ghost))

func _draw_super_trails() -> void:
	if fighter == null:
		return
	for ghost: Dictionary in afterimages:
		if ghost.get("silhouette", false):
			_draw_ghost(trail_layer, ghost)
	trail_layer.draw_set_transform(Vector2.ZERO)

## The body through the optical camouflage (camo.gdshader), while `camo` is above zero.
func _draw_camo() -> void:
	if fighter == null or texture == null or camo <= 0.01:
		return
	var paint := camo_layer.material as ShaderMaterial
	paint.set_shader_parameter("strength", camo)
	paint.set_shader_parameter("clock", camo_clock)
	var region := Vector4(0.0, 0.0, 1.0, 1.0)
	if texture is AtlasTexture and texture.atlas != null:
		var page: Vector2 = texture.atlas.get_size()
		var cell: Rect2 = texture.region
		region = Vector4(cell.position.x / page.x, cell.position.y / page.y, cell.end.x / page.x, cell.end.y / page.y)
	paint.set_shader_parameter("region", region)
	camo_layer.draw_set_transform(Vector2.ZERO, 0, Vector2(pose_facing(), 1))
	var pose_factor: Vector2 = _pose_scale() * visual.drawing_scale()
	camo_layer.draw_texture_rect(texture, Rect2(-visual.feet_anchor * pose_factor, texture.get_size() * pose_factor), false)
	camo_layer.draw_set_transform(Vector2.ZERO)

func pose_facing() -> int:
	if not cinematic_pose.is_empty():
		return int(cinematic_pose.facing)
	if clip == "round_defeat" and not combat.outro_paths[fighter.slot].is_empty():
		return int(combat.outro_paths[fighter.slot].pose_facing)
	if not fighter.throw_role.is_empty() or (fighter.state == "knockdown" and fighter.throw_frame >= Arena.THROW_IMPACT_TICK):
		return fighter.throw_facing
	if clip in ["jump_forward", "jump_back"]:
		return fighter.facing if fighter.roll_frame >= 0 else fighter.jump_facing
	return fighter.facing

func form_active() -> bool:
	if fighter == null or fighter.hp <= 0:
		return false
	if not cinematic_pose.is_empty() and cinematic_pose.get("awakened", false):
		return true
	if combat != null and combat.cinematic_victory_form_slot == fighter.slot and combat.phase in ["round_end", "match_end"]:
		return true
	if fighter.awakening_ticks > 0 or fighter.presents_awakened_finisher():
		return true
	return fighter.character == "nezuko" and fighter.move != null and fighter.move.clip_id() == "awakened_combo"

func _frames() -> SpriteFrames:
	if form_active() and visual.awakening_frames != null and visual.awakening_frames.has_animation(clip):
		return visual.awakening_frames
	return visual.frames
