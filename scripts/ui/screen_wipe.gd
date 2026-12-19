extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const INK_PAGE = preload("res://scripts/ui/shaders/ink_page.gdshader")
const COVER := 0.18
const HOLD := 0.04
const REVEAL := 0.33
const DURATION := COVER + HOLD + REVEAL
## Gold leaf flakes along the stroke.
const FLAKES := 14

var time: float = 0.0
var page: Texture2D
var back := false
var seed: float = 0.0
var paint: ShaderMaterial
var _blank: Texture2D
var _leaf: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	z_index = 5
	paint = ShaderMaterial.new()
	paint.shader = INK_PAGE
	paint.set_shader_parameter("ink", Kit.INK_900)
	paint.set_shader_parameter("ink_light", Kit.INK_700)
	paint.set_shader_parameter("crimson", Kit.CRIMSON)
	paint.set_shader_parameter("gold", Kit.GOLD)
	material = paint
	_leaf = Control.new()
	_leaf.name = "GoldLeaf"
	_leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leaf.focus_mode = Control.FOCUS_NONE
	_leaf.size = size
	_leaf.draw.connect(_flakes)
	add_child(_leaf)

## `previous`: the old screen's capture (or null); `backward`: going back a step.
func setup(previous: Texture2D, backward: bool, variant: float = 0.0) -> void:
	page = previous
	back = backward
	seed = variant
	# Without the old screen there is nothing to cover: start fully inked.
	time = 0.0 if page != null else COVER
	paint.set_shader_parameter("has_old", page != null)
	paint.set_shader_parameter("direction", -1.0 if back else 1.0)
	paint.set_shader_parameter("seed", seed)
	_update()

## Seconds from now until the new screen starts to show (entry motion waits for it).
func entry_delay() -> float:
	return maxf(0.0, COVER + HOLD * 0.5 - time)

## The previous screen as shown, cropped to the 1280 x 720 canvas, or null when it
## cannot be read (headless runs, an empty frame).
static func capture(viewport: Viewport) -> Texture2D:
	if DisplayServer.get_name() == "headless" or viewport == null:
		return null
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		return null
	var window := (viewport as Window).size if viewport is Window else image.get_size()
	var area := shown_area(image.get_size(), window, viewport.get_final_transform())
	if area.size.x >= 16 and area.size.y >= 9 and area.size != image.get_size():
		image = image.get_region(area)
	return ImageTexture.create_from_image(image)

## Where the 1280 x 720 canvas lies in a viewport image of `image_size` pixels. A window's image
## holds only what lies between its black bars, while its final transform still places the canvas
## past the bars (a 1200 x 800 window: a 1200 x 675 image, the canvas at y 63), so the bars, as
## the window centres them, come off the transform first: without that the capture took the
## wrong rows and stretched them back over the page (any letterboxed window size).
static func shown_area(image_size: Vector2i, window_size: Vector2i, final: Transform2D) -> Rect2i:
	var shown := final * Rect2(Vector2.ZERO, Vector2(1280, 720))
	var bars := (Vector2(window_size - image_size) * 0.5).round()
	return Rect2i((shown.position - bars).round(), shown.size.round()).intersection(Rect2i(Vector2i.ZERO, image_size))

func _process(delta: float) -> void:
	time += delta
	_update()
	queue_redraw()
	if time >= DURATION:
		queue_free()

func _update() -> void:
	var cover := clampf(time / COVER, 0.0, 1.0)
	paint.set_shader_parameter("cover", cover * cover * (3.0 - 2.0 * cover))
	paint.set_shader_parameter("reveal", Kit.ease_out((time - COVER - HOLD) / REVEAL) if time > COVER + HOLD else 0.0)

func _draw() -> void:
	if page != null:
		draw_texture_rect(page, Rect2(Vector2.ZERO, size), false)
	else:
		if _blank == null:
			var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			image.fill(Color.WHITE)
			_blank = ImageTexture.create_from_image(image)
		draw_texture_rect(_blank, Rect2(Vector2.ZERO, size), false)
	if _leaf != null:
		_leaf.queue_redraw()

## Gold leaf glinting along the stroke as it lands, drifting on as the ink pulls away
## (a child without the ink shader).
func _flakes() -> void:
	var start := COVER * 0.6
	if time < start:
		return
	var age := time - start
	var life := DURATION - start
	var fade := 1.0 - smoothstep(life * 0.55, life, age)
	for n in range(FLAKES):
		var u := (n + _rand(n) * 0.8) / FLAKES
		var x := lerpf(120.0, 1160.0, u) + age * lerpf(60.0, 160.0, _rand(n + 40))
		var at := Vector2(1280.0 - x if back else x, lerpf(90.0, 630.0, _rand(n + 20)) - age * lerpf(10.0, 40.0, _rand(n + 60)))
		var appear := smoothstep(0.0, 0.05, age - _rand(n + 80) * 0.08)
		var glint := 0.6 + 0.4 * sin(age * 30.0 + n * 1.7)
		var radius := lerpf(2.0, 4.5, _rand(n + 100))
		Kit.diamond(_leaf, at, radius, Color(Kit.GOLD_HI.lerp(Kit.GOLD, _rand(n + 120)), appear * fade * glint * 0.9))

func _rand(n: int) -> float:
	return fposmod(sin(float(n) * 12.9898 + seed * 78.233) * 43758.5453, 1.0)
