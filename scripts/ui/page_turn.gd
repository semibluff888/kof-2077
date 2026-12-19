extends Control
const TURN = preload("res://scripts/ui/shaders/page_turn.gdshader")
const PAPER = preload("res://art/ui/hakuboku/paper-sheet.png")
const DURATION := 0.65
const PAGE := Vector2(1280, 720)
## The corner the turn lifts first.
const CORNER := Vector2(0, 720)
## The fold line's lean from upright (degrees): diagonal while the corner peels, nearly upright as
## the page sweeps over.
const LEAN := Vector2(40.0, 12.0)
## The bend's radius (px): tight at the corner, rounder once the page is under way.
const RADIUS := Vector2(36.0, 115.0)
## The turned stretch's rise from the page (radians): curling over flat at first, standing up as
## it is carried across.
const LIFT := Vector2(0.05, 0.5)

var time: float = 0.0
var page: Texture2D
var back := false
var seed: float = 0.0
var paint: ShaderMaterial
var curves: Array[Vector2] = [LEAN, RADIUS, LIFT]
var _blank: Texture2D

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = PAGE
	z_index = 5
	paint = ShaderMaterial.new()
	paint.shader = TURN
	paint.set_shader_parameter("paper", PAPER)
	paint.set_shader_parameter("page_size", PAGE)
	paint.set_shader_parameter("corner", CORNER)
	material = paint
	# The shader reads the new screen under it: copy it fresh, whatever read the screen earlier in
	# the frame (the pause veil does).
	var copy := BackBufferCopy.new()
	copy.name = "ScreenCopy"
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.show_behind_parent = true
	add_child(copy)

## `previous`: the old screen's capture (or null); `backward`: going back a step.
func setup(previous: Texture2D, backward: bool, variant: float = 0.0) -> void:
	page = previous
	back = backward
	seed = variant
	paint.set_shader_parameter("has_old", page != null)
	paint.set_shader_parameter("backward", back)
	paint.set_shader_parameter("seed", seed)
	_update()

## Seconds from now until the new screen's entry motion starts: at once, under the page.
func entry_delay() -> float:
	return 0.04

## How far the turn has come `t` seconds in: 0 the page lies flat, 1 it has gone. Eased in and
## out, the ease-in short (x^0.75 under the smoothstep): the corner lifts at once with the press,
## the page sweeps over, the turn eases off its far edge.
static func progress(t: float) -> float:
	var x := pow(clampf(t / DURATION, 0.0, 1.0), 0.75)
	return x * x * (3.0 - 2.0 * x)

static func fold_at(p: float, leans: Vector2 = LEAN, radii: Vector2 = RADIUS, lifts: Vector2 = LIFT) -> Dictionary:
	var lean := deg_to_rad(lerpf(leans.x, leans.y, smoothstep(0.0, 0.8, p)))
	var last := deg_to_rad(leans.y)
	var reach := radii.y + PAGE.x * cos(last) + PAGE.y * sin(last) + 4.0
	return {
		"normal": Vector2(-cos(lean), sin(lean)),
		"fold": p * reach,
		"radius": lerpf(radii.x, radii.y, smoothstep(0.0, 0.4, p)),
		"lift": lerpf(lifts.x, lifts.y, smoothstep(0.0, 0.5, p)),
	}

func _process(delta: float) -> void:
	time += delta
	_update()
	if time >= DURATION:
		queue_free()

func _update() -> void:
	var p := progress(time)
	var state := fold_at(1.0 - p if back else p, curves[0], curves[1], curves[2])
	paint.set_shader_parameter("fold_normal", state.normal)
	paint.set_shader_parameter("fold", state.fold)
	paint.set_shader_parameter("radius", state.radius)
	paint.set_shader_parameter("lift", state.lift)

func _draw() -> void:
	if page != null:
		draw_texture_rect(page, Rect2(Vector2.ZERO, size), false)
		return
	if _blank == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_blank = ImageTexture.create_from_image(image)
	draw_texture_rect(_blank, Rect2(Vector2.ZERO, size), false)
