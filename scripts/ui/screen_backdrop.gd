extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const SHADER = preload("res://scripts/ui/shaders/ink_wash.gdshader")
var time: float = 0.0
var ember_color := Color(1.0, 0.74, 0.42)
var _white: ImageTexture
var _motes: Node2D
var _seeds: Array[Dictionary] = []
var painting: Texture2D
## A bare painting: no veil and no embers (破墨宿命's paper page, use_paper()).
var bare: bool = false
## The part of the painting stretched over the screen (no area: all of it).
var region: Rect2 = Rect2()
## The veil over a painting: ink from the left, thinning toward the art on the right (at the
## knee and the right edge), and bands of ink at the top and the bottom.
const VEIL_LEFT := 0.74
const VEIL_KNEE := [0.62, 0.52]
const VEIL_RIGHT := 0.3
const VEIL_TOP := [0.55, 0.18]
const VEIL_BOTTOM := [0.72, 0.18]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	var wash := ShaderMaterial.new()
	wash.shader = SHADER
	material = wash
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(image)
	_motes = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_motes.material = additive
	_motes.draw.connect(_draw_motes)
	add_child(_motes)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9127
	for i in range(36):
		_seeds.append({"x": rng.randf_range(0, 1280), "y": rng.randf_range(0, 760), "speed": rng.randf_range(10, 34),
			"phase": rng.randf_range(0, TAU), "size": rng.randf_range(1.0, 2.8)})

func set_tints(left: Color, right: Color, strength: float = 0.55) -> void:
	var wash := material as ShaderMaterial
	wash.set_shader_parameter("tint_left", left)
	wash.set_shader_parameter("tint_right", right)
	wash.set_shader_parameter("tint_strength", strength)

## Shows `texture` (16:9, stretched over the screen) under the veil instead of the ink wash.
func use_painting(texture: Texture2D) -> void:
	painting = texture
	material = null
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()

## Shows `texture` as it is, without the veil or the embers: the 破墨宿命 washi page of the guide
## and the settings (art/ui/hakuboku/backdrop.png); with `part`, only that part of it, stretched
## over the screen (the stage screen's bare paper, Haku.BLANK_PAPER).
func use_paper(texture: Texture2D, part: Rect2 = Rect2()) -> void:
	use_painting(texture)
	region = part
	bare = true
	_motes.visible = false

func _process(delta: float) -> void:
	time += delta
	if material != null:
		(material as ShaderMaterial).set_shader_parameter("phase", time + 7.0)
	_motes.queue_redraw()

func _draw() -> void:
	if painting == null:
		draw_texture_rect(_white, Rect2(Vector2.ZERO, size), false)
		return
	if region.has_area():
		draw_texture_rect_region(painting, Rect2(Vector2.ZERO, size), region)
	else:
		draw_texture_rect(painting, Rect2(Vector2.ZERO, size), false)
	if bare:
		return
	var w := size.x
	var h := size.y
	var ink := Kit.INK_900
	var knee: float = w * VEIL_KNEE[0]
	_band(Rect2(0, 0, knee, h), Color(ink, VEIL_LEFT), Color(ink, VEIL_KNEE[1]), true)
	_band(Rect2(knee, 0, w - knee, h), Color(ink, VEIL_KNEE[1]), Color(ink, VEIL_RIGHT), true)
	_band(Rect2(0, 0, w, h * VEIL_TOP[1]), Color(ink, VEIL_TOP[0]), Color(ink, 0.0), false)
	_band(Rect2(0, h * (1.0 - VEIL_BOTTOM[1]), w, h * VEIL_BOTTOM[1]), Color(ink, 0.0), Color(ink, VEIL_BOTTOM[0]), false)

## A linear gradient over `rect`, left to right (or top to bottom).
func _band(rect: Rect2, from: Color, to: Color, across: bool) -> void:
	var p := rect.position
	var e := rect.end
	var colors := PackedColorArray([from, to, to, from]) if across else PackedColorArray([from, from, to, to])
	draw_polygon(PackedVector2Array([p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]), colors)

func _draw_motes() -> void:
	for mote: Dictionary in _seeds:
		var y: float = fposmod(float(mote.y) - time * float(mote.speed), 780.0) - 30.0
		var x: float = float(mote.x) + sin(time * 0.6 + float(mote.phase)) * 18.0
		var flicker := 0.55 + 0.45 * sin(time * 3.1 + float(mote.phase) * 3.0)
		var life := clampf(y / 720.0, 0, 1)
		var color := Color(ember_color, 0.22 * flicker * life)
		_motes.draw_circle(Vector2(x, y), float(mote.size) * 2.6, Color(color, color.a * 0.35), true, -1, true)
		_motes.draw_circle(Vector2(x, y), float(mote.size), color, true, -1, true)
