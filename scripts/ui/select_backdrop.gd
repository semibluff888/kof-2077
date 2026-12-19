extends Control
## Character-select backdrop in the current look (select_style.gd): the look's painting or
## pattern through its shader, with its drifting particles over it (one normal and one additive
## layer). Each side's fighter colour eases in when the shown fighter changes.
## Decorative only: ignores the mouse and never takes focus.
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Kit = preload("res://scripts/ui/kit.gd")
var look: GDScript
var time: float = 0.0
var _white: ImageTexture
var _particles: Node2D
var _glow: Node2D
var _shown: Array[Color] = [Color(0, 0, 0), Color(0, 0, 0)]
var _target: Array[Color] = [Color(0, 0, 0), Color(0, 0, 0)]
var _primed := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	look = SelectStyle.look()
	var paint := ShaderMaterial.new()
	paint.shader = look.BACKDROP_SHADER
	var params: Dictionary = look.backdrop_params()
	for key: String in params:
		paint.set_shader_parameter(key, params[key])
	material = paint
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(image)
	_particles = Node2D.new()
	_particles.draw.connect(func() -> void: look.draw_particles(_particles, time, false))
	add_child(_particles)
	_glow = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = additive
	_glow.draw.connect(func() -> void: look.draw_particles(_glow, time, true))
	add_child(_glow)
	var wash := Control.new()
	wash.name = "HeaderWash"
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.size = size
	wash.draw.connect(_draw_wash.bind(wash))
	add_child(wash)
	_apply()

## Each side's shown fighter accent, and whether a fighter is shown there at all.
func set_accents(accents: Array[Color], shown: Array[bool]) -> void:
	for slot in range(2):
		_target[slot] = look.backdrop_target(accents[slot], shown[slot])
	if not _primed:
		_primed = true
		_shown = _target.duplicate()
		_apply()

## The ink-wash backdrop's API; this backdrop takes its colours from set_accents().
func set_tints(_left: Color, _right: Color, _strength: float = 0.55) -> void:
	pass

func _process(delta: float) -> void:
	time += delta
	var blend := 1.0 - exp(-delta * 7.0)
	for slot in range(2):
		_shown[slot] = _shown[slot].lerp(_target[slot], blend)
	_apply()
	_particles.queue_redraw()
	_glow.queue_redraw()

func _apply() -> void:
	var paint := material as ShaderMaterial
	paint.set_shader_parameter("phase", time + 3.0)
	look.backdrop_apply(paint, _shown[0], _shown[1])

func _draw() -> void:
	draw_texture_rect(_white, Rect2(Vector2.ZERO, size), false)

## Soft ink under the header (title, P1 / P2 tags, steps, mode chip) and the footer buttons,
## so the painting's busy corners never fight the text.
func _draw_wash(canvas: Control) -> void:
	var strength: float = look.wash_strength()
	if strength <= 0.0:
		return
	var ink := Color(0.012, 0.012, 0.02, strength)
	Kit.shade(canvas, Rect2(0, 0, 720, 290), ink, func(u: float, v: float) -> float:
		return (1.0 - smoothstep(0.3, 1.0, u)) * (1.0 - smoothstep(0.35, 1.0, v)), 12, 8)
	Kit.shade(canvas, Rect2(560, 0, 720, 290), ink, func(u: float, v: float) -> float:
		return smoothstep(0.0, 0.7, u) * (1.0 - smoothstep(0.35, 1.0, v)), 12, 8)
	Kit.shade(canvas, Rect2(360, 580, 560, 140), Color(ink, strength * 0.8), func(u: float, v: float) -> float:
		return smoothstep(0.0, 0.55, v) * pow(clampf(1.0 - absf(u - 0.5) * 2.0, 0, 1), 0.6), 12, 6)
