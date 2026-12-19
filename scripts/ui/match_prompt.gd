extends "res://scripts/ui/system_dialog.gd"

## The card on the screen, and in it the button.
const CARD := Rect2(300, 220, 680, 280)
const ACCEPT_AT := Rect2(180, 186, 320, 60)
## Where the light comes from.
const MIDDLE := Vector2(640, 360)
## Seconds the card shows 双方已接受 before 正在连接对手. The host takes both to the select screen no
## sooner than HOLD after the match is made (main.gd), so the moment is seen.
const BOTH := 1.6
const HOLD := 1.2
## The guard against a stray press when the two are matched (Esc gives up the match).
const MATCHED_GUARD := 0.25
## The light's beams: how many, and each one's layers (width, alpha).
const RAYS := 13
const RAY_LAYERS := [[1.0, 1.0], [1.7, 0.5], [2.6, 0.22]]
## The beams' radial fade (fraction of RAY_REACH, alpha) and their reach.
const RAY_STOPS := [[0.0, 1.0], [0.3, 0.6], [0.65, 0.16], [1.0, 0.0]]
const RAY_REACH := 900.0
const MOTES_PER_SECOND := 24.0
const GLINTS_PER_SECOND := 2.4
const OPEN_BURST := 70
const MATCH_BURST := 130
const WARM := 3.0
## Texts.
const TITLE := "对局已就绪"
const TITLE_MATCHED := "对局开始"
const WAITING := "已接受，等待对手…"
const LABELS := {"invited": "接受", "accepted": "已接受", "both": "双方已接受", "connecting": "正在连接对手"}
const DECLINES := {"invited": "拒绝对局", "accepted": "取消", "connecting": "取消"}
const TIPS := {"invited": "拒绝后退出匹配", "accepted": "取消后退出匹配", "connecting": "放弃这场对局"}
const IDS := {"invited": "match", "accepted": "match_wait", "both": "match_connect", "connecting": "match_connect"}
const DECLINE_FONT := 16
const DECLINE_HEIGHT := 30.0
const DECLINE_INSET := Vector2(24, 8)
const DECLINE_ICON := 7.0
const TIP_FONT := 14

const Art = preload("res://scripts/ui/rank_art.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
const NetSignal = preload("res://scripts/ui/net_signal.gd")

## "invited", "accepted", "both" or "connecting".
var phase := "invited"
var opponent := ""
var opponent_id := 0
var opponent_face: Texture2D
## About how far the two games are (ms, -1 not known) and where it comes from (matchmaker.estimate_ms,
## read every frame while the invitation stands); the grade shown, for the signal's hysteresis.
var rtt_ms := -1.0
var rtt_source := Callable()
var _grade := 0
## When (time) the player accepted and the two were matched (-1: not yet).
var accepted_at := -1.0
var matched_at := -1.0
var accept_button: Button
var decline_button: Button
var paper := false
var look: Dictionary = {}
var card_node: Control
var light: Control
var flash: Control
var fonts: Dictionary = {}

## The light: its own clock, the beams ([angle, half width, alpha, length, sway, phase]), the haze
## and the particles (Mote), the arrivals' accumulators.
var _t := 0.0
var _rays: Array = []
var _puffs: Array = []
var _motes: Array = []
var _glints: Array = []
var _mote_due := 0.0
var _glint_due := 0.0
var _rng := RandomNumberGenerator.new()
## One batch of triangles (see _flush()).
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
static var _dot: Texture2D

class Mote:
	var at := Vector2.ZERO
	var velocity := Vector2.ZERO
	var lift := 0.0
	var drag := 0.0
	var radius := 1.0
	var age := 0.0
	var life := 1.0
	var tint := 0
	var phase := 0.0
	var twinkle := 1.0

class Puff:
	var at := Vector2.ZERO
	var velocity := Vector2.ZERO
	var radius := 200.0
	var spin := 0.0
	var turn := 0.0
	var age := 0.0
	var life := 9.0
	var growth := 0.03
	## Soft blobs: [offset (in radii), size (in radii), weight].
	var blobs: Array = []

class Glint:
	var at := Vector2.ZERO
	var size := 8.0
	var age := 0.0
	var life := 0.8
	var turn := 0.0

class Layer extends Control:
	var host
	var draw_with := ""
	func _init(owner_prompt: Control, function: String, additive: bool) -> void:
		host = owner_prompt
		draw_with = function
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if additive:
			var light_material := CanvasItemMaterial.new()
			light_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			material = light_material
	func _draw() -> void:
		host.call(draw_with, self)

class AcceptButton extends "res://scripts/ui/duel_button.gd":
	var host
	func _process(delta: float) -> void:
		super(delta)
		queue_redraw()
	func _draw() -> void:
		host.draw_accept(self)

## 拒绝对局 / 取消: grey text after an ⓘ, brighter under the mouse or with the focus, a tip
## above it saying what it does.
class DeclineLink extends Button:
	const UiKit = preload("res://scripts/ui/kit.gd")
	var host
	var lit := 0.0
	func _ready() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Color.TRANSPARENT)
	func _gui_input(event: InputEvent) -> void:
		UiKit.follow_mouse(self, event)
	func _process(delta: float) -> void:
		var goal := 1.0 if is_hovered() or has_focus() else 0.0
		if not is_equal_approx(lit, goal):
			lit = move_toward(lit, goal, delta * 8.0)
			queue_redraw()
	func _draw() -> void:
		host.draw_decline(self)

# --- Building ------------------------------------------------------------------------------------

func build(host: Control, spec: Dictionary) -> void:
	menu = host
	paper = Haku.active()
	look = _look(paper)
	fonts = {"display": host.catalog.display_font, "serif": host.catalog.title_font, "sans": host.catalog.body_font,
		"number": host.catalog.numeric_font}
	note = str(spec.get("note", ""))
	opponent = str(spec.get("opponent", ""))
	opponent_id = int(spec.get("opponent_id", 0))
	opponent_face = Art.face(spec.get("avatar", ""))
	rtt_source = spec.get("rtt", Callable())
	cancel = spec.get("cancel", Callable())
	guard = float(spec.get("guard", 0.0))
	countdown = float(spec.get("countdown", -1.0))
	timeout = spec.get("timeout", Callable())
	time = float(spec.get("elapsed", 0.0))
	card = CARD
	_read_rtt()
	host.add_child(self)
	_rng.randomize()
	_ensure_dot()
	_start_light()
	light = Layer.new(self, "draw_light", true)
	add_child(light)
	card_node = Layer.new(self, "draw_card", false)
	card_node.position = CARD.position
	card_node.size = CARD.size
	card_node.pivot_offset = CARD.size * 0.5
	add_child(card_node)
	var entries: Array = spec.get("buttons", [])
	accept_button = AcceptButton.new()
	accept_button.host = self
	accept_button.primary = true
	_hook(host, accept_button, entries[0])
	accept_button.position = ACCEPT_AT.position
	accept_button.size = ACCEPT_AT.size
	decline_button = DeclineLink.new()
	decline_button.host = self
	_hook(host, decline_button, entries[1])
	flash = Layer.new(self, "draw_flash", false)
	add_child(flash)
	buttons.assign([accept_button, decline_button])
	_link_prompt()
	_set_phase(str(spec.get("phase", "invited")))
	if phase in ["both", "connecting"]:
		matched_at = time
	accept_button.grab_focus()
	# The host stays quiet through the build (no tick for the first focus), then moves sound.
	host.call_deferred("_unquiet")

## As MenuView.button() wires its buttons: the cues, the callback, the name the tests use.
func _hook(host, node: Button, entry: Array) -> void:
	node.name = str(entry[0])
	node.text = str(entry[1])
	node.focus_mode = Control.FOCUS_ALL
	node.add_theme_font_override("font", fonts.serif)
	node.add_theme_font_size_override("font_size", 26)
	node.pressed.connect(host._press_cue.bind(node))
	node.pressed.connect(entry[2])
	node.focus_entered.connect(host._focus_cue)
	node.set_meta("sfx_hooked", true)
	card_node.add_child(node)
	host.actions[node.name] = node

## Down (or right) from 接受 goes to the corner's 拒绝对局 and back up; neither lets the focus out.
func _link_prompt() -> void:
	var to_decline := accept_button.get_path_to(decline_button)
	var to_accept := decline_button.get_path_to(accept_button)
	var stay := accept_button.get_path_to(accept_button)
	var stay_down := decline_button.get_path_to(decline_button)
	accept_button.focus_neighbor_bottom = to_decline
	accept_button.focus_neighbor_right = to_decline
	accept_button.focus_neighbor_top = stay
	accept_button.focus_neighbor_left = stay
	accept_button.focus_next = to_decline
	accept_button.focus_previous = to_decline
	decline_button.focus_neighbor_top = to_accept
	decline_button.focus_neighbor_left = to_accept
	decline_button.focus_neighbor_bottom = stay_down
	decline_button.focus_neighbor_right = stay_down
	decline_button.focus_next = to_accept
	decline_button.focus_previous = to_accept

## Back on the layer after a screen change (SystemLayer.put_dialog()): its buttons are the host's
## actions again and 接受 (inert by then) holds the focus, so a press is not taken by the screen
## under it.
func rehost(host) -> void:
	menu = host
	host.actions[accept_button.name] = accept_button
	host.actions[decline_button.name] = decline_button
	accept_button.grab_focus()

# --- Phases ----------------------------------------------------------------------------------------

## 接受 was pressed: the server has heard.
func accept() -> void:
	if phase != "invited":
		return
	accepted_at = time
	_set_phase("accepted")

## Both accepted: the burst, the flash, then 正在连接对手 (Esc gives the match up after a moment).
func matched() -> void:
	if phase in ["both", "connecting"]:
		return
	matched_at = time
	guard = time + MATCHED_GUARD
	_burst(MATCH_BURST)
	_set_phase("both")

## Seconds since the two were matched (0 before).
func since_matched() -> float:
	return time - matched_at if matched_at >= 0.0 else 0.0

func _set_phase(next: String) -> void:
	phase = next
	id = IDS[next]
	heading = TITLE_MATCHED if next in ["both", "connecting"] else TITLE
	body = WAITING if next == "accepted" else "对手  " + opponent
	accept_button.text = LABELS[next]
	accept_button.disabled = next != "invited"
	decline_button.visible = next != "both"
	if DECLINES.has(next):
		decline_button.text = DECLINES[next]
	_size_decline()
	if next == "both" and decline_button.has_focus():
		accept_button.grab_focus()
	card_node.queue_redraw()
	decline_button.queue_redraw()

## The link as wide as its icon and its words, in the card's bottom-right corner.
func _size_decline() -> void:
	var width := _decline_text_x() + Kit.tracked_width(fonts.sans, decline_button.text, DECLINE_FONT, 1.0) + 4.0
	decline_button.size = Vector2(width, DECLINE_HEIGHT)
	decline_button.position = CARD.size - DECLINE_INSET - decline_button.size

## Where 拒绝对局's words start in its link: after the ⓘ and a gap.
func _decline_text_x() -> float:
	return 2.0 + DECLINE_ICON * 2.0 + 8.0

## The estimate as it stands (read while the invitation does; the last one known stays).
func _read_rtt() -> void:
	if rtt_source.is_valid():
		var value := float(rtt_source.call())
		if value >= 0.0:
			rtt_ms = value
	_grade = NetSignal.grade(rtt_ms, _grade)

# --- The clock -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	time += delta
	if phase in ["invited", "accepted"]:
		_read_rtt()
		if countdown >= 0.0 and time >= countdown and not _fired:
			_fired = true
			if timeout.is_valid():
				timeout.call()
				if not is_inside_tree() or is_queued_for_deletion():
					return
	if phase == "both" and since_matched() >= BOTH:
		_set_phase("connecting")
	_advance(minf(delta, 0.05), power())
	# The card comes up a touch small and settles with a little overshoot.
	var rise := clampf(time / 0.26, 0.0, 1.0)
	card_node.scale = Vector2.ONE * lerpf(0.94, 1.0, Kit.ease_out_back(rise, 1.4))
	card_node.modulate.a = clampf(time / 0.2, 0.0, 1.0)
	if time < 0.4:
		queue_redraw()
	light.queue_redraw()
	card_node.queue_redraw()
	if matched_at >= 0.0 and since_matched() < 0.8:
		flash.queue_redraw()

func power() -> float:
	var strength := 1.0 + 0.9 * exp(-time * 3.2)
	if phase == "accepted":
		strength += 0.12 + 0.08 * sin(time * 5.0)
	if matched_at >= 0.0:
		strength += 1.7 * exp(-since_matched() * 2.0) + 0.35
	return strength

## The light's fade in (0..1).
func _fade() -> float:
	return Kit.ease_out(clampf(time / 0.25, 0.0, 1.0))

# --- The light -----------------------------------------------------------------------------------

static func _look(on_paper: bool) -> Dictionary:
	if on_paper:
		return {"veil": Color(Haku.SUMI, 0.68), "edge": Color(Haku.SUMI, 0.5), "glow": Color("f6efe0"), "ray": Color("f6efe0"),
			"sparks": [Color("e0513f"), Color("f6efe0"), Color("b3302a")], "puff": Color8(200, 190, 172), "puff_alpha": 0.07,
			"glint": Color("f6efe0"), "rays": 1.4, "flash": [[0.0, Color8(246, 239, 224, 255)], [0.45, Color8(246, 239, 224, 153)], [0.8, Color8(246, 239, 224, 0)]]}
	return {"veil": Color(Kit.INK_900, 0.76), "edge": Color(Kit.INK_900, 0.62), "glow": Color8(255, 206, 128), "ray": Color8(255, 226, 170),
		"sparks": [Color8(255, 236, 186), Color8(236, 190, 104), Color8(255, 176, 96)], "puff": Color8(214, 168, 98), "puff_alpha": 0.12,
		"glint": Color8(255, 246, 222), "rays": 1.0, "flash": [[0.0, Color8(255, 246, 220, 255)], [0.4, Color8(255, 214, 140, 140)], [0.75, Color8(255, 214, 140, 0)]]}

## The soft dot every particle is drawn with (white, its alpha falling off from the middle).
static func _ensure_dot() -> void:
	if _dot != null:
		return
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	_dot = texture

func _start_light() -> void:
	_rays.clear()
	for i in range(RAYS):
		_rays.append([TAU * i / RAYS + _rng.randf_range(-0.14, 0.14), _rng.randf_range(0.075, 0.15), _rng.randf_range(0.55, 1.0),
			_rng.randf_range(0.8, 1.1), _rng.randf_range(0.6, 1.4), _rng.randf_range(0.0, TAU)])
	_puffs.clear()
	for i in range(10):
		var puff := _new_puff()
		puff.age = _rng.randf_range(0.0, puff.life)
		_move_puff(puff, puff.age)
		_puffs.append(puff)
	_motes.clear()
	_glints.clear()
	var step := 1.0 / 30.0
	for i in range(roundi(WARM / step)):
		_advance(step, 1.0)
	_t = 0.0
	_burst(OPEN_BURST)

func _new_puff() -> Puff:
	var puff := Puff.new()
	var angle := _rng.randf_range(0.0, TAU)
	var distance := _rng.randf_range(20.0, 150.0)
	puff.at = MIDDLE + Vector2(cos(angle) * distance * 1.6, sin(angle) * distance * 0.7)
	puff.velocity = Vector2(cos(angle) * _rng.randf_range(8.0, 20.0), sin(angle) * _rng.randf_range(4.0, 10.0) - _rng.randf_range(4.0, 10.0))
	puff.radius = _rng.randf_range(150.0, 280.0)
	puff.spin = _rng.randf_range(0.0, TAU)
	puff.turn = _rng.randf_range(-0.06, 0.06)
	puff.life = _rng.randf_range(7.0, 11.0)
	puff.growth = _rng.randf_range(0.02, 0.05)
	for i in range(4):
		puff.blobs.append([Vector2(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.28, 0.28)), _rng.randf_range(0.4, 0.65), _rng.randf_range(0.6, 1.0)])
	return puff

func _move_puff(puff: Puff, step: float) -> void:
	puff.at += puff.velocity * step
	puff.spin += puff.turn * step
	puff.radius *= 1.0 + puff.growth * step

## A point on the card's edge and the way out of it there.
func _edge() -> Array:
	var along := _rng.randf_range(0.0, 2.0 * (CARD.size.x + CARD.size.y))
	if along < CARD.size.x:
		return [Vector2(CARD.position.x + along, CARD.position.y), Vector2.UP]
	along -= CARD.size.x
	if along < CARD.size.y:
		return [Vector2(CARD.end.x, CARD.position.y + along), Vector2.RIGHT]
	along -= CARD.size.y
	if along < CARD.size.x:
		return [Vector2(CARD.end.x - along, CARD.end.y), Vector2.DOWN]
	along -= CARD.size.x
	return [Vector2(CARD.position.x, CARD.end.y - along), Vector2.LEFT]

## A mote leaving the card's edge, outward and a little away from the middle; a burst's are fast
## and slow down hard.
func _new_mote(fast: bool) -> Mote:
	var edge := _edge()
	var at: Vector2 = edge[0]
	var normal: Vector2 = edge[1]
	var away := (at - MIDDLE).normalized()
	var heading := away * 0.55 + normal * 0.45
	var mote := Mote.new()
	mote.at = at + normal * _rng.randf_range(0.0, 6.0)
	mote.velocity = heading * (_rng.randf_range(150.0, 420.0) if fast else _rng.randf_range(16.0, 64.0))
	mote.lift = _rng.randf_range(10.0, 36.0)
	mote.drag = _rng.randf_range(1.8, 2.8) if fast else _rng.randf_range(0.15, 0.45)
	mote.radius = _rng.randf_range(0.6, 2.1 if fast else 1.8)
	mote.life = _rng.randf_range(1.8, 3.2 if fast else 4.4)
	mote.tint = _rng.randi_range(0, 2)
	mote.phase = _rng.randf_range(0.0, TAU)
	mote.twinkle = _rng.randf_range(3.0, 9.0)
	return mote

func _burst(count: int) -> void:
	for i in range(count):
		_motes.append(_new_mote(true))

func _advance(step: float, strength: float) -> void:
	_t += step
	for i in range(_puffs.size()):
		var puff: Puff = _puffs[i]
		puff.age += step
		_move_puff(puff, step)
		if puff.age > puff.life:
			_puffs[i] = _new_puff()
	_mote_due += step * MOTES_PER_SECOND * minf(strength, 2.2)
	while _mote_due > 1.0:
		_mote_due -= 1.0
		_motes.append(_new_mote(false))
	_glint_due += step * GLINTS_PER_SECOND * minf(strength, 2.0)
	while _glint_due > 1.0:
		_glint_due -= 1.0
		var edge := _edge()
		var glint := Glint.new()
		glint.at = edge[0] + edge[1] * _rng.randf_range(6.0, 80.0) + Vector2(_rng.randf_range(-24.0, 24.0), _rng.randf_range(-16.0, 16.0))
		glint.size = _rng.randf_range(5.0, 12.0)
		glint.life = _rng.randf_range(0.5, 1.1)
		glint.turn = _rng.randf_range(-0.3, 0.3)
		_glints.append(glint)
	var kept: Array = []
	for mote: Mote in _motes:
		mote.age += step
		mote.velocity *= exp(-mote.drag * step)
		mote.at += Vector2(mote.velocity.x + sin(_t * 1.3 + mote.phase) * 7.0, mote.velocity.y - mote.lift) * step
		if mote.age < mote.life and Rect2(-20, -20, 1320, 760).has_point(mote.at):
			kept.append(mote)
	_motes = kept
	var shining: Array = []
	for glint: Glint in _glints:
		glint.age += step
		if glint.age < glint.life:
			shining.append(glint)
	_glints = shining

func _draw() -> void:
	var fade := _fade()
	draw_rect(Rect2(Vector2.ZERO, size), Color(look.veil, look.veil.a * fade))
	_begin()
	var edge: Color = look.edge
	_radial(Vector2(640, 354), Vector2.ONE, [[160.0 / 820.0, Color(edge, 0.0)], [1.0, Color(edge, edge.a * fade)]], 820.0)
	_flush(self, false)

## The light, added onto the veil: the glow the card sits in, the beams, the light over its lid,
## its rim, the haze, the motes and the glints.
func draw_light(canvas: CanvasItem) -> void:
	var fade := _fade()
	var strength := power()
	var glow: Color = look.glow
	_begin()
	var breath := 1.0 + 0.05 * sin(_t * 1.6)
	_radial(MIDDLE, Vector2(1.5, 1.0), [[0.0, Color(glow, 0.5 * minf(strength, 2.0) * fade)], [0.32, Color(glow, 0.17 * strength * fade)],
		[1.0, Color(glow, 0.0)]], 430.0 * breath)
	_beams(strength, fade)
	_lid(Color(glow, 0.26 * minf(strength, 2.0) * fade))
	_rim(glow, strength, fade)
	_haze(strength, fade)
	_particles(fade)
	_flush(canvas, true)

## Wide soft beams from behind the card, swaying slowly, the upward ones (the lid's side) brightest.
func _beams(strength: float, fade: float) -> void:
	var ray: Color = look.ray
	var scale := Vector2(1.3, 1.0)
	for beam: Array in _rays:
		var angle: float = beam[0] + sin(_t * 0.25 * beam[4] + beam[5]) * 0.06 + _t * 0.012
		var reach: float = RAY_REACH * beam[3]
		var up := maxf(0.0, -sin(angle))
		for layer: Array in RAY_LAYERS:
			var half: float = beam[1] * layer[0]
			var alpha := clampf(0.075 * float(look.rays) * (0.5 + 0.8 * up) * beam[2] * layer[1] * strength * fade, 0.0, 1.0)
			if alpha <= 0.002:
				continue
			var radii := PackedFloat32Array([0.0, 0.3 * RAY_REACH, 0.65 * RAY_REACH, reach])
			for i in range(3):
				var near := radii[i]
				var far := radii[i + 1]
				var a := Color(ray, alpha * _ray_fade(near))
				var b := Color(ray, alpha * _ray_fade(far))
				_quad(_polar(near, angle - half, scale), _polar(near, angle + half, scale), _polar(far, angle + half, scale), _polar(far, angle - half, scale),
					a, a, b, b)

func _ray_fade(radius: float) -> float:
	var x := radius / RAY_REACH
	for i in range(RAY_STOPS.size() - 1):
		var from: Array = RAY_STOPS[i]
		var to: Array = RAY_STOPS[i + 1]
		if x <= to[0]:
			return lerpf(from[1], to[1], (x - from[0]) / (to[0] - from[0]))
	return 0.0

func _polar(radius: float, angle: float, scale: Vector2) -> Vector2:
	return MIDDLE + Vector2(cos(angle) * radius * scale.x, sin(angle) * radius * scale.y)

## Light pouring up over the lid: a trapezoid fading upward, its sides soft.
func _lid(color: Color) -> void:
	if color.a <= 0.0:
		return
	var bottom := CARD.position.y
	var top := bottom - 230.0
	var soft := 22.0
	var clear := Color(color, 0.0)
	var inner := [Vector2(CARD.position.x + 30 + soft, bottom), Vector2(CARD.end.x - 30 - soft, bottom),
		Vector2(CARD.end.x + 110 - soft, top), Vector2(CARD.position.x - 110 + soft, top)]
	_quad(inner[0], inner[1], inner[2], inner[3], color, color, clear, clear)
	# The soft sides: from the inner edge out to nothing.
	var outer_left := [Vector2(CARD.position.x + 30 - soft, bottom), Vector2(CARD.position.x - 110 - soft, top)]
	var outer_right := [Vector2(CARD.end.x - 30 + soft, bottom), Vector2(CARD.end.x + 110 + soft, top)]
	_quad(outer_left[0], inner[0], inner[3], outer_left[1], clear, color, clear, clear)
	_quad(inner[1], outer_right[0], outer_right[1], inner[2], color, clear, clear, clear)

## Light leaking round the card's edges: a bright seam, and a halo that breathes.
func _rim(glow: Color, strength: float, fade: float) -> void:
	var seam := Color(glow, clampf(0.5 * minf(strength, 1.8) * fade, 0.0, 1.0))
	var spread := 34.0 + 10.0 * sin(_t * 2.1)
	var halo := Color(glow, 0.16 * fade * minf(strength, 1.8))
	var clear := Color(glow, 0.0)
	var inner := _loop(CARD, 0.0)
	var seam_out := _loop(CARD, 4.0)
	_ring(inner, seam_out, seam, Color(seam, seam.a * 0.6))
	var middle := _loop(CARD, 4.0 + spread * 0.45)
	_ring(seam_out, middle, halo, Color(halo, halo.a * 0.4))
	_ring(middle, _loop(CARD, 4.0 + spread * 1.2), Color(halo, halo.a * 0.4), clear)

## A faint warm haze drifting round the card.
func _haze(strength: float, fade: float) -> void:
	var tint: Color = look.puff
	for puff: Puff in _puffs:
		var lived := puff.age / puff.life
		var alpha := clampf(float(look.puff_alpha) * 0.8 * _life(lived) * fade * (0.7 + 0.3 * strength), 0.0, 1.0)
		if alpha <= 0.002:
			continue
		var turn := Transform2D(puff.spin, puff.at)
		for blob: Array in puff.blobs:
			var offset: Vector2 = blob[0]
			var at := turn * (offset * puff.radius * Vector2(1.0, 0.8))
			var extent := puff.radius * float(blob[1])
			_sprite(at, Vector2(extent * 2.0, extent * 1.6), Color(tint, alpha * 0.6 * float(blob[2])))

static func _life(lived: float) -> float:
	return smoothstep(0.0, 0.2, lived) * (1.0 - smoothstep(0.6, 1.0, lived))

## Fine motes: a soft glow round a bright point, twinkling; four-point glints round the card.
func _particles(fade: float) -> void:
	var sparks: Array = look.sparks
	for mote: Mote in _motes:
		var lived := mote.age / mote.life
		var alpha := clampf(smoothstep(0.0, 0.12, lived) * pow(1.0 - lived, 0.7) * (0.55 + 0.45 * sin(_t * mote.twinkle + mote.phase)) * fade, 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var tint: Color = sparks[mote.tint]
		_sprite(mote.at, Vector2.ONE * mote.radius * 8.0, Color(tint, alpha * 0.7))
		_sprite(mote.at, Vector2.ONE * mote.radius * 2.2, Color(tint, alpha))
	var shine: Color = look.glint
	for glint: Glint in _glints:
		var k := sin(PI * glint.age / glint.life)
		var reach := glint.size * k
		if reach <= 0.2:
			continue
		var color := Color(shine, clampf(0.9 * k * fade, 0.0, 1.0))
		var turn := Transform2D(glint.turn, glint.at)
		_diamond(turn, Vector2(0, -reach), Vector2(reach * 0.13, 0), Vector2(0, reach), Vector2(-reach * 0.13, 0), color)
		_diamond(turn, Vector2(-reach * 0.7, 0), Vector2(0, reach * 0.11), Vector2(reach * 0.7, 0), Vector2(0, -reach * 0.11), color)
		_sprite(glint.at, Vector2.ONE * reach * 1.2, color)

func _diamond(turn: Transform2D, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	_quad(turn * a, turn * b, turn * c, turn * d, color, color, color, color)

## The flash when both have accepted, over everything (the card too).
func draw_flash(canvas: CanvasItem) -> void:
	if matched_at < 0.0:
		return
	var lived := since_matched() / 0.7
	if lived >= 1.0:
		return
	var strength := 0.85 * (lived / 0.12 if lived < 0.12 else 1.0 - Kit.ease_out((lived - 0.12) / 0.88))
	if strength <= 0.0:
		return
	var stops: Array = []
	for stop: Array in look.flash:
		var color: Color = stop[1]
		stops.append([stop[0], Color(color, color.a * strength)])
	_begin()
	_radial(Vector2(640, 354), Vector2.ONE, stops, 737.0)
	_flush(canvas, false)

# --- Triangles -------------------------------------------------------------------------------------

func _begin() -> void:
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_indices.clear()

## Four corners and their colours; a solid quad samples the dot's opaque middle.
func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color,
		uv_a := Vector2(0.5, 0.5), uv_b := Vector2(0.5, 0.5), uv_c := Vector2(0.5, 0.5), uv_d := Vector2(0.5, 0.5)) -> void:
	var n := _points.size()
	_points.append(a)
	_points.append(b)
	_points.append(c)
	_points.append(d)
	_colors.append(ca)
	_colors.append(cb)
	_colors.append(cc)
	_colors.append(cd)
	_uvs.append(uv_a)
	_uvs.append(uv_b)
	_uvs.append(uv_c)
	_uvs.append(uv_d)
	for i in [0, 1, 2, 0, 2, 3]:
		_indices.append(n + i)

## The soft dot over `extent`, centred on `at`.
func _sprite(at: Vector2, extent: Vector2, color: Color) -> void:
	var half := extent * 0.5
	_quad(at - half, at + Vector2(half.x, -half.y), at + half, at + Vector2(-half.x, half.y), color, color, color, color,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

## A radial gradient as rings round `center` (`scale` stretches it): `stops` are [fraction of
## `radius`, colour]; the first stop at 0 makes a fan from the middle.
func _radial(center: Vector2, scale: Vector2, stops: Array, radius: float) -> void:
	var segments := 48
	for s in range(stops.size() - 1):
		var near: float = stops[s][0] * radius
		var far: float = stops[s + 1][0] * radius
		var inner_color: Color = stops[s][1]
		var outer_color: Color = stops[s + 1][1]
		if inner_color.a <= 0.0 and outer_color.a <= 0.0:
			continue
		for i in range(segments):
			var a0 := TAU * i / segments
			var a1 := TAU * (i + 1) / segments
			var d0 := Vector2(cos(a0), sin(a0)) * scale
			var d1 := Vector2(cos(a1), sin(a1)) * scale
			_quad(center + d0 * near, center + d1 * near, center + d1 * far, center + d0 * far, inner_color, inner_color, outer_color, outer_color)

## `rect` grown by `grow`, its corners rounded by `grow` (as light spreading round a corner): the
## same number of points for every grow, so two loops make a ring.
static func _loop(rect: Rect2, grow: float, steps: int = 6) -> PackedVector2Array:
	var r := rect.grow(grow)
	var radius := maxf(grow, 0.0)
	var points := PackedVector2Array()
	var corners := [[Vector2(r.position.x + radius, r.position.y + radius), PI], [Vector2(r.end.x - radius, r.position.y + radius), PI * 1.5],
		[Vector2(r.end.x - radius, r.end.y - radius), 0.0], [Vector2(r.position.x + radius, r.end.y - radius), PI * 0.5]]
	for corner: Array in corners:
		for i in range(steps + 1):
			var angle: float = corner[1] + PI * 0.5 * i / steps
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * radius)
	return points

func _ring(inner: PackedVector2Array, outer: PackedVector2Array, inner_color: Color, outer_color: Color) -> void:
	var count := inner.size()
	for i in range(count):
		var j := (i + 1) % count
		_quad(inner[i], inner[j], outer[j], outer[i], inner_color, inner_color, outer_color, outer_color)

## Draws the batch on `canvas` in one call (`textured`: with the dot, for sprites).
func _flush(canvas: CanvasItem, textured: bool) -> void:
	if _indices.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors, _uvs,
		PackedInt32Array(), PackedFloat32Array(), _dot.get_rid() if textured else RID())

# --- The card --------------------------------------------------------------------------------------

## The card (in its own coordinates): 金屏雪月 an ink card with a gilt hairline, its title band
## darker; 破墨宿命 the album leaf. Then its text.
func draw_card(canvas: CanvasItem) -> void:
	var box := Rect2(Vector2.ZERO, CARD.size)
	if paper:
		Haku.leaf(canvas, box)
	else:
		_begin()
		# Its shadow, cast down.
		var shadow := Rect2(0, 26, box.size.x, box.size.y)
		_ring(_loop(shadow, -30.0), _loop(shadow, 30.0), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
		_flush(canvas, false)
		var band := Color8(12, 16, 25, 247)
		canvas.draw_rect(Rect2(0, 0, box.size.x, 96), band)
		canvas.draw_polygon(PackedVector2Array([Vector2(0, 96), Vector2(box.size.x, 96), box.end, Vector2(0, box.size.y)]),
			PackedColorArray([Color8(27, 33, 48, 247), Color8(27, 33, 48, 247), Color8(17, 22, 33, 250), Color8(17, 22, 33, 250)]))
		var facet := Color8(224, 180, 96, 20)
		var squeeze := box.size.y / 284.0
		for line: Array in [[0, 100, 190, 0], [120, 284, 360, 100], [360, 100, 520, 0], [560, 284, 680, 190], [360, 100, 680, 230], [0, 190, 360, 100]]:
			canvas.draw_line(Vector2(line[0], line[1] * squeeze), Vector2(line[2], line[3] * squeeze), facet, 1.0, true)
		canvas.draw_rect(box.grow(0.5), Color8(255, 226, 160, 191), false, 1.0)
		canvas.draw_rect(box.grow(1.5), Color8(120, 86, 34, 153), false, 1.0)
	_draw_title(canvas)
	if phase in ["invited", "accepted"]:
		_draw_clock(canvas)
	_draw_opponent(canvas)
	_draw_rules(canvas)

## Where a line of text of `size` sits whose box starts at `top` and is `line` high.
static func _baseline(font: Font, size: int, top: float, line: float) -> float:
	var ascent := font.get_ascent(size)
	return top + (line - ascent - font.get_descent(size)) * 0.5 + ascent

func _draw_title(canvas: CanvasItem) -> void:
	var font: Font = fonts.display
	var at := Vector2(CARD.size.x * 0.5, _baseline(font, 50, 24, 50))
	if paper:
		Kit.tracked(canvas, font, heading, at, 50, Haku.SUMI, 8.0, 1)
		return
	# A warm glow behind, a hard shadow under, paper on top.
	for spread: Array in [[14, 0.05], [8, 0.08], [4, 0.1]]:
		_tracked_outline(canvas, font, heading, at, 50, 8.0, spread[0], Color8(255, 206, 128, roundi(255 * spread[1])))
	Kit.tracked(canvas, font, heading, at + Vector2(0, 2), 50, Color(0, 0, 0, 0.55), 8.0, 1)
	Kit.tracked(canvas, font, heading, at, 50, Kit.PAPER, 8.0, 1)

static func _tracked_outline(canvas: CanvasItem, font: Font, value: String, at: Vector2, size: int, tracking: float, outline: int, color: Color) -> void:
	var x := at.x - Kit.tracked_width(font, value, size, tracking) * 0.5
	for character in value:
		canvas.draw_string_outline(font, Vector2(x, at.y), character, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, color)
		x += Kit.width(font, character, size) + tracking

## The seconds left top right, and the line under the title running down to the middle.
func _draw_clock(canvas: CanvasItem) -> void:
	var font: Font = fonts.number
	var lit := Haku.SHU if paper else Kit.GOLD_HI
	Kit.text_aligned(canvas, font, str(seconds_left()), Vector2(CARD.size.x - 32, _baseline(font, 30, 32, 30)), 30, lit, 2)
	var left := clampf(1.0 - time / maxf(countdown, 0.01), 0.0, 1.0) if countdown > 0.0 else 1.0
	if left <= 0.0:
		return
	var span := (CARD.size.x - 60.0) * left
	var x0 := CARD.size.x * 0.5 - span * 0.5
	var y := 96.0
	var ends := Color(lit, 0.0)
	var points := PackedVector2Array([Vector2(x0, y), Vector2(x0 + span * 0.18, y), Vector2(x0 + span * 0.82, y), Vector2(x0 + span, y)])
	if not paper:
		var glow := Color8(255, 214, 140, 60)
		canvas.draw_polyline_colors(points, PackedColorArray([Color(glow, 0.0), glow, glow, Color(glow, 0.0)]), 7.0, true)
	canvas.draw_polyline_colors(points, PackedColorArray([ends, lit, lit, ends]), 2.0, true)

## 对手  portrait  nickname      延迟  ▂▄▆█ 45ms, centred.
func _draw_opponent(canvas: CanvasItem) -> void:
	var sans: Font = fonts.sans
	var serif: Font = fonts.serif
	var number: Font = fonts.number
	var dim := Haku.SUMI_DIM if paper else Kit.PAPER_DIM
	var strong := Haku.SUMI if paper else Kit.PAPER
	var cap_track := 4.0
	var known := rtt_ms >= 0.0
	var label := NetSignal.text(rtt_ms) if known else ""
	var name_size := Kit.fitted(serif, opponent, 22, 310)
	var name_width := Kit.width(serif, opponent, name_size)
	var total := Kit.tracked_width(sans, "对手", 13, cap_track) + 10 + 36 + 10 + name_width + 42
	total += Kit.tracked_width(sans, "延迟", 13, cap_track) + 10 + NetSignal.width(label, number, 16) + (0 if known else 18)
	var x := (CARD.size.x - total) * 0.5
	var baseline := _baseline(serif, 22, 112, 29)
	x += Kit.tracked(canvas, sans, "对手", Vector2(x, baseline), 13, dim, cap_track) + 10.0
	Art.portrait(canvas, opponent_face, Rect2(x, 108, 36, 36), Haku.LINE if paper else Kit.GOLD)
	x += 46
	Kit.text(canvas, serif, opponent, Vector2(x, _baseline(serif, name_size, 112, 29)), name_size, strong, 0 if paper else 3)
	x += name_width + 42
	x += Kit.tracked(canvas, sans, "延迟", Vector2(x, baseline), 13, dim, cap_track) + 10.0
	var drawn := NetSignal.draw(canvas, Vector2(x, baseline - 1.0), _grade if known else 0, label, number, 16, paper)
	if not known:
		# Not known yet: dark bars and a dash.
		var dash := Haku.SUMI_DIM if paper else Color("9a9384")
		canvas.draw_line(Vector2(x + drawn + 6.0, baseline - 6.0), Vector2(x + drawn + 16.0, baseline - 6.0), dash, 2.0)

## The rules above the button; once accepted, 已接受，等待对手… there instead, pulsing.
func _draw_rules(canvas: CanvasItem) -> void:
	var serif: Font = fonts.serif
	if phase == "invited":
		var tint := Haku.SUMI_DIM if paper else Color(Kit.GOLD, 0.85)
		Kit.tracked(canvas, serif, note, Vector2(CARD.size.x * 0.5, _baseline(serif, 13, 152, 17)), 13, tint, 1.0, 1)
	elif phase == "accepted":
		var pulse := 0.625 + 0.375 * cos(TAU * (time - accepted_at) / 1.2)
		var tint := Haku.SHU if paper else Kit.GOLD_HI
		Kit.tracked(canvas, serif, WAITING, Vector2(CARD.size.x * 0.5, _baseline(serif, 14, 152, 18)), 14, Color(tint, pulse), 3.0, 1)

# --- The buttons -----------------------------------------------------------------------------------

## 接受 (invited): 金屏雪月 crimson lacquer with a gold hairline, a sheen passing every 2.6 s and the
## corner brackets with the focus; 圣典彩绘 the lily enamel plate, a gold line round it with the focus.
## Later (disabled): an ink plate with a gold label, or the enamel without its bloom,
## saying 已接受, 双方已接受, or 正在连接对手 after a spinner.
func draw_accept(node) -> void:
	var w: float = node.size.x
	var h: float = node.size.y
	var font: Font = fonts.serif
	var open := phase == "invited"
	var font_size := 26 if open else 20
	var tracking := 13.0 if open else 5.0
	var lit: float = node.hover_amount
	var spinner := 26.0 if phase == "connecting" else 0.0
	var text_width := Kit.tracked_width(font, node.text, font_size, tracking)
	var tx: float = (w - text_width - spinner) * 0.5 + spinner
	var baseline: float = (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var ink: Color
	if paper:
		var rect := Rect2(0, 0, w, h)
		Plate.plate(node, rect, "primary" if open else "focus", 1.0)
		if open:
			Plate.halo(node, rect, Kit.ease_out(lit))
		ink = Plate.text_color("primary" if open else "focus")
	else:
		var plate := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)])
		if open:
			var top := Color("e0384e").lerp(Color("f0566a"), lit * 0.35)
			node.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h * 0.48), Vector2(0, h * 0.48)]),
				PackedColorArray([top, top, Color("b5223a"), Color("b5223a")]))
			node.draw_polygon(PackedVector2Array([Vector2(0, h * 0.48), Vector2(w, h * 0.48), Vector2(w, h), Vector2(0, h)]),
				PackedColorArray([Color("b5223a"), Color("b5223a"), Color("7c1222"), Color("7c1222")]))
			node.draw_line(Vector2(1, 1.5), Vector2(w - 1, 1.5), Color(1, 1, 1, 0.28), 1.0)
			_sheen(node, w, h)
			node.draw_polyline(Kit.closed(plate), Color8(255, 233, 176, 204), 1.0, true)
			if node.has_focus() or node.is_hovered():
				Kit.brackets(node, Rect2(-8, -8, w + 16, h + 16), 14.0, Color(Kit.GOLD_HI, Kit.ease_out(lit)), 2.0)
			ink = Kit.PAPER
		else:
			node.draw_polygon(plate, PackedColorArray([Color("2a3142"), Color("2a3142"), Color("1a2030"), Color("1a2030")]))
			node.draw_polyline(Kit.closed(plate), Color8(224, 180, 96, 140), 1.0, true)
			ink = Kit.GOLD_HI
	if open and not paper:
		Kit.tracked(node, font, node.text, Vector2(tx, baseline + 2), font_size, Color8(60, 6, 14, 153), tracking)
	Kit.tracked(node, font, node.text, Vector2(tx, baseline), font_size, ink, tracking)
	if spinner > 0.0:
		var center := Vector2(tx - spinner + 8.0, h * 0.5)
		var start := fmod(time, 0.8) / 0.8 * TAU
		node.draw_arc(center, 7.0, start, start + PI * 1.5, 24, ink, 2.0, true)

## A band of light passing over the lacquer: 55% of the cycle at rest, then across.
func _sheen(node: CanvasItem, w: float, h: float) -> void:
	var cycle := fmod(time, 2.6) / 2.6
	if cycle < 0.55:
		return
	var travel := (cycle - 0.55) / 0.45
	var center := lerpf(-0.6 * w, 1.6 * w, travel)
	var half := 0.1 * w
	var lean := h * tan(deg_to_rad(15.0))
	var clear := Color8(255, 240, 210, 0)
	var bright := Color8(255, 240, 210, 82)
	var left := clampf(center - half, 0.0, w)
	var mid := clampf(center, 0.0, w)
	var right := clampf(center + half, 0.0, w)
	if right <= 0.0 or left >= w:
		return
	# Leaning a little (105°): the bottom shifted left; clipped to the plate by the clamps above.
	node.draw_polygon(PackedVector2Array([Vector2(left, 0), Vector2(mid, 0), Vector2(clampf(mid - lean, 0.0, w), h), Vector2(clampf(left - lean, 0.0, w), h)]),
		PackedColorArray([clear, bright, bright, clear]))
	node.draw_polygon(PackedVector2Array([Vector2(mid, 0), Vector2(right, 0), Vector2(clampf(right - lean, 0.0, w), h), Vector2(clampf(mid - lean, 0.0, w), h)]),
		PackedColorArray([bright, clear, clear, bright]))

## ⓘ and the words, grey; under the mouse or with the focus brighter, the tip above.
func draw_decline(node) -> void:
	var lit: float = node.lit
	var rest := Color(Haku.SUMI_DIM, 0.85) if paper else Color(Kit.PAPER_DIM, 0.55)
	var bright := Haku.SUMI if paper else Color(Kit.PAPER, 0.9)
	var tint := rest.lerp(bright, lit)
	var middle: Vector2 = Vector2(2.0 + DECLINE_ICON, node.size.y * 0.5)
	node.draw_arc(middle, DECLINE_ICON, 0.0, TAU, 28, tint, 1.4, true)
	node.draw_rect(Rect2(middle.x - 0.7, middle.y - 1.2, 1.4, 5.0), tint)
	node.draw_rect(Rect2(middle.x - 0.7, middle.y - 4.1, 1.4, 1.6), tint)
	var font: Font = fonts.sans
	var baseline: float = (node.size.y + font.get_ascent(DECLINE_FONT) - font.get_descent(DECLINE_FONT)) * 0.5
	Kit.tracked(node, font, node.text, Vector2(_decline_text_x(), baseline), DECLINE_FONT, tint, 1.0)
	if lit <= 0.0 or not TIPS.has(phase):
		return
	var tip: String = TIPS[phase]
	var tip_width := Kit.width(font, tip, TIP_FONT) + 20.0
	var box: Rect2 = Rect2(node.size.x - tip_width, -34.0, tip_width, 27.0)
	var fill := Haku.PAPER_HI if paper else Color8(6, 8, 13, 235)
	var edge := Color8(46, 36, 26, 64) if paper else Color8(224, 180, 96, 102)
	var ink := Haku.SUMI_SOFT if paper else Kit.PAPER_DIM
	node.draw_rect(box, Color(fill, fill.a * lit))
	node.draw_rect(box, Color(edge, edge.a * lit), false, 1.0)
	Kit.text(node, font, tip, Vector2(box.position.x + 10.0, box.position.y + (box.size.y + font.get_ascent(TIP_FONT) - font.get_descent(TIP_FONT)) * 0.5), TIP_FONT, Color(ink, lit))
