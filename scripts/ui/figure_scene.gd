extends Control
## A full-screen scene of full-figure victory portraits (art/characters/<id>/victory.png, placed by
## art/ui/result/figures.json): the pieces the result screen (result_screen.gd) and the order
## screen (order_screen.gd) build from. Motion runs on one clock: `time` counts seconds since the
## entry started (negative while a transition holds it back), and each piece added with _motion()
## is driven from it. A stage backdrop made with _stage_backdrop() keeps a slow drift afterwards.
const Kit = preload("res://scripts/ui/kit.gd")
const FIGURE = preload("res://scripts/ui/shaders/result_figure.gdshader")
const STAGE = preload("res://scripts/ui/shaders/result_stage.gdshader")
const REVEAL = preload("res://scripts/ui/shaders/result_reveal.gdshader")
const FIGURES := "res://art/ui/result/figures.json"
static var _figures: Dictionary = {}

var catalog: RefCounted
## Seconds since the entry started (negative while held back).
var time: float = 0.0
## Keeps every frame applying the motions after the entry (a scene that keeps moving).
var live: bool = false
var _motions: Array[Dictionary] = []
var _entry_end: float = 0.0
## The blurred stage behind everything, drifting slowly once the entry has started.
var _backdrop: TextureRect

func _init() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func figures() -> Dictionary:
	if _figures.is_empty():
		_figures = JSON.parse_string(FileAccess.get_file_as_string(FIGURES))
	return _figures

## The victory art of `ids` (for warming it in the background).
static func figure_paths(visuals: RefCounted, ids: Array) -> PackedStringArray:
	var paths := PackedStringArray()
	for id: String in ids:
		var visual = visuals.characters.get(id)
		if visual != null:
			paths.append((visual.asset_directory if not visual.asset_directory.is_empty() else "res://art/characters/%s/" % id) + "victory.png")
	return paths

func hold_entry(delay: float) -> void:
	time = minf(time, 0.0) - delay
	_apply()

func _process(delta: float) -> void:
	time += delta
	if time <= _entry_end + 0.1 or live or _backdrop != null:
		_apply()

func _apply() -> void:
	for motion: Dictionary in _motions:
		var t := clampf((time - float(motion.start)) / float(motion.length), 0.0, 1.0)
		(motion.apply as Callable).call(t)
	if _backdrop != null and time > 0.0:
		# The stage backdrop keeps a slow drift after its push-in.
		_backdrop.position.x = -40.0 + sin(time * 0.11) * 8.0

## `apply(t)` runs with t from 0 to 1 over `length` seconds from `start`.
func _motion(start: float, length: float, apply: Callable) -> void:
	_motions.append({"start": start, "length": length, "apply": apply})
	_entry_end = maxf(_entry_end, start + length)

func _fade_in(node: CanvasItem, start: float, length: float, offset: Vector2 = Vector2.ZERO) -> void:
	var origin: Vector2 = node.position
	_motion(start, length, func(t: float):
		var eased := Kit.ease_out_expo(t)
		node.modulate.a = Kit.ease_out(t)
		node.position = origin + offset * (1.0 - eased))

func accent(id: String) -> Color:
	return catalog.characters[id].accent

func _painter(draw: Callable) -> Control:
	var node := Control.new()
	node.size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.draw.connect(func(): draw.call(node))
	add_child(node)
	return node

func _picture(texture: Texture2D, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

## `path` drawn `height` px tall with its top at `at.y`; `align` 0/1/2 puts `at.x` at its
## left edge, centre or right edge.
func _image(path: String, height: float, at: Vector2, align: int = 0) -> TextureRect:
	var texture: Texture2D = load(path)
	var drawn := Vector2(texture.get_width(), texture.get_height()) * (height / texture.get_height())
	var x := at.x - (drawn.x * 0.5 if align == 1 else (drawn.x if align == 2 else 0.0))
	return _picture(texture, Rect2(Vector2(x, at.y), drawn))

func _brushed(node: CanvasItem, direction: Vector2, start: float, length: float) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = REVEAL
	paint.set_shader_parameter("direction", direction)
	node.material = paint
	_motion(start, length, func(t: float): paint.set_shader_parameter("reveal", Kit.ease_out(t)))

func _radial(color: Color, falloff: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in range(9):
		var f := float(i) / 8
		offsets.append(f)
		colors.append(Color(color, color.a * pow(1.0 - f, falloff)))
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	return texture

func _glow(center: Vector2, radius: Vector2, color: Color, additive: bool) -> TextureRect:
	var node := _picture(_radial(color, 2.2), Rect2(center - radius, radius * 2))
	if additive:
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		node.material = blend
	return node

## Where fighter `id` stands: its art's rect with the feet at `feet`, `tallest` px high for the
## tallest fighter, mirrored when `flip` (the art faces right). Empty without victory art.
static func figure_rect(texture: Texture2D, id: String, feet: Vector2, tallest: float, flip: bool) -> Rect2:
	var info: Dictionary = figures().get(id, {})
	if texture == null or info.is_empty():
		return Rect2()
	var drawn := Vector2(texture.get_width(), texture.get_height()) * (tallest * float(info.height) / texture.get_height())
	var anchor := float(info.feet_x)
	if flip:
		anchor = 1.0 - anchor
	return Rect2(feet.x - anchor * drawn.x, feet.y - drawn.y, drawn.x, drawn.y)

## Fighter `id` standing with its feet at `feet`, `tallest` px high for the tallest fighter,
## mirrored when `flip` (the art faces right). Null when it has no victory art.
func _figure(id: String, feet: Vector2, tallest: float, flip: bool, params: Dictionary) -> TextureRect:
	var texture: Texture2D = catalog.characters[id].victory_art()
	var bounds := figure_rect(texture, id, feet, tallest, flip)
	if bounds.size == Vector2.ZERO:
		return null
	var node := _picture(texture, bounds)
	node.name = "Figure_" + id
	node.flip_h = flip
	var paint := ShaderMaterial.new()
	paint.shader = FIGURE
	for key: String in params:
		paint.set_shader_parameter(key, params[key])
	if flip and params.has("rim_dir"):
		# The shader works in the art's own space, which the mirror turns around.
		var direction: Vector2 = params.rim_dir
		paint.set_shader_parameter("rim_dir", Vector2(-direction.x, direction.y))
	node.material = paint
	return node

## The stage `art` out of focus and graded (result_stage.gdshader: night, or with `ink` a pale
## wash on paper), a little larger than the screen, pushed in over the entry and drifting after.
## `copied`: `art` is already a small_copy().
func _stage_backdrop(art: Texture2D, tint: Color, ink: float = 0.0, copied: bool = false) -> TextureRect:
	var blurred := art if copied else small_copy(art)
	if blurred == null:
		return null
	_backdrop = _picture(blurred, Rect2(-40, -24, 1360, 768))
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.pivot_offset = _backdrop.size * 0.5
	var grade := ShaderMaterial.new()
	grade.shader = STAGE
	grade.set_shader_parameter("accent", tint)
	grade.set_shader_parameter("ink", ink)
	_backdrop.material = grade
	var backdrop := _backdrop
	_motion(0.0, 1.6, func(t: float): backdrop.scale = Vector2.ONE * lerpf(1.07, 1.0, Kit.ease_out(t)))
	return _backdrop

## The stage art shrunk (it is blurred anyway) with mipmaps, so the shader can blur it further.
static func small_copy(art: Texture2D) -> Texture2D:
	if art == null:
		return null
	var image := art.get_image()
	if image == null or image.is_empty():
		return null
	image = image.duplicate()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	image.resize(320, maxi(1, roundi(320.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
