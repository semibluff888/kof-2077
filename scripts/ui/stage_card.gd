extends Button
const Kit = preload("res://scripts/ui/kit.gd")
const Brush = preload("res://scripts/ui/brush_stroke.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const INK_PRINT = preload("res://scripts/ui/shaders/ink_print.gdshader")
## 破墨宿命: how far a thumbnail is washed into ink at rest and under the mouse (the chosen one is
## in full colour), and how fast the print and the highlight follow a change (per second).
const PRINT_REST := 0.74
const PRINT_HOT := 0.2
const PRINT_RATE := 4.0
const LIGHT_RATE := 5.0
const WASH := 0.16
const WASH_KNEE := 0.78
const EDGE_TOP := 0.32
const EDGE_FOOT := 0.75
const HOT_LIGHT := 0.5
const NUDGE := 4.0
## 破墨宿命: the thumbnail's hard shadow and its sumi border.
const PRINT_SHADOW := 4.0
const PRINT_BORDER := 3.0
var preview: Texture2D
var caption: String = ""
var selected: bool = false
var title_font: Font
var body_font: Font
var _band: Node2D
## 破墨宿命: the thumbnail drawn through ink_print, the border drawn over it, and how far each
## state has come in: the print's wash (ink), the mouse's light (0..1) and the chosen light (0..1).
var _print: Control
var _print_frame: Control
var _ink: float = PRINT_REST
var _hot: float = 0.0
var _chosen: float = 0.0

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_color_override("font_color", Color.TRANSPARENT)
	set_process(Haku.active())
	if Haku.active():
		_build_print()
		return
	_band = Brush.new(float(get_instance_id() % 53) * 0.71)
	_band.show_behind_parent = true
	_band.set_param("taper", 0.4)
	add_child(_band)

func _draw() -> void:
	if Haku.active():
		_draw_paper()
		return
	var hot := is_hovered() or has_focus()
	var plate := Kit.chamfer(Rect2(Vector2.ZERO, size), 12, 6)
	_band.configure(Rect2(size.x * 0.32, 8, size.x * 0.6, size.y - 16), Color(Kit.CRIMSON, 0.9), 12.0, 1.0)
	_band.visible = selected
	Kit.gradient_fill(self, plate, Color(Kit.INK_600, 0.62 if selected else 0.9), Color(Kit.INK_900, 0.7 if selected else 0.94))
	var thumb_rect := Rect2(6, 6, minf(size.x * 0.42, (size.y - 12) * 16.0 / 9.0), size.y - 12)
	var thumb := Kit.slant(thumb_rect, 14)
	if preview != null:
		Kit.clipped_texture(self, preview, thumb, thumb_rect, Kit.cover_region(preview, thumb_rect.size), false,
			Color.WHITE if selected or hot else Color(0.72, 0.74, 0.8))
	draw_polyline(Kit.closed(thumb), Color(Kit.GOLD, 0.7 if selected else 0.35), 1.0, true)
	var line := Kit.GOLD_HI if selected else (Kit.GOLD if hot else Color(Kit.GOLD, 0.3))
	draw_polyline(Kit.closed(plate), line, 2.0 if selected or hot else 1.0, true)
	var font: Font = title_font if title_font != null else get_theme_font("font")
	var x := thumb_rect.end.x + 18
	var size_title := Kit.fitted(font, caption, 26, size.x - x - 36)
	Kit.text(self, font, caption, Vector2(x, size.y * 0.5 + size_title * 0.36), size_title, Kit.PAPER if selected or hot else Kit.PAPER_DIM, 4)
	if selected:
		Kit.diamond(self, Vector2(size.x - 22, size.y * 0.5), 7, Kit.INK_900)
		Kit.diamond(self, Vector2(size.x - 22, size.y * 0.5), 5.5, Kit.GOLD_HI)
	if has_focus():
		Kit.brackets(self, Rect2(-3, -3, size.x + 6, size.y + 6), 9.0, Kit.GOLD_HI, 1.5)

# --- 破墨宿命 -----------------------------------------------------------------------------------

## The print's place: a 16:9 picture as tall as the entry allows, clear of its shadow.
func print_rect() -> Rect2:
	var h := size.y - 16.0
	return Rect2(6, 6, h * 16.0 / 9.0, h)

func _build_print() -> void:
	_print = Control.new()
	_print.name = "Print"
	_print.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = INK_PRINT
	paint.set_shader_parameter("ink", _ink)
	paint.set_shader_parameter("sumi", Haku.SUMI_SOFT)
	paint.set_shader_parameter("paper", Haku.PAPER)
	_print.material = paint
	_print.draw.connect(_draw_print)
	add_child(_print)
	_print_frame = Control.new()
	_print_frame.name = "PrintFrame"
	_print_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_print_frame.draw.connect(_draw_print_frame)
	add_child(_print_frame)
	resized.connect(_place_print)
	_place_print()

func _place_print() -> void:
	var rect := print_rect()
	for node: Control in [_print, _print_frame]:
		node.position = rect.position
		node.size = rect.size

func _process(delta: float) -> void:
	var hot := is_hovered() or has_focus()
	var ink_goal := 0.0 if selected else (PRINT_HOT if hot else PRINT_REST)
	var hot_goal := 1.0 if hot else 0.0
	var chosen_goal := 1.0 if selected else 0.0
	if _ink == ink_goal and _hot == hot_goal and _chosen == chosen_goal:
		return
	_ink = move_toward(_ink, ink_goal, delta * PRINT_RATE)
	_hot = move_toward(_hot, hot_goal, delta * PRINT_RATE * 2.0)
	_chosen = move_toward(_chosen, chosen_goal, delta * LIGHT_RATE)
	(_print.material as ShaderMaterial).set_shader_parameter("ink", _ink)
	_print_frame.queue_redraw()
	queue_redraw()

func _draw_paper() -> void:
	var chosen := Kit.ease_out(_chosen)
	var lit := Kit.ease_out(_hot) * (1.0 - chosen)
	Haku.row_rule(self, Rect2(Vector2.ZERO, size))
	_draw_wash(maxf(chosen, lit * HOT_LIGHT))
	var picture := print_rect()
	draw_rect(Rect2(picture.position + Vector2.ONE * PRINT_SHADOW, picture.size), Color(Haku.SUMI, 0.85))
	var font: Font = title_font if title_font != null else get_theme_font("font")
	var x := picture.end.x + 26
	var title_size := Kit.fitted(font, caption, 26, size.x - x - 34)
	var baseline := size.y * 0.5 + title_size * 0.36
	var ink := Haku.SUMI_SOFT.lerp(Haku.SUMI, maxf(lit, chosen))
	Kit.text(self, font, caption, Vector2(x + NUDGE * chosen, baseline), title_size, ink)

## The highlight: ink wash over the whole entry, even up to WASH_KNEE of its width, then fading
## out, edged by a faint hairline along its top and a firmer one along its foot (on the divider's
## line), `light` 0..1.
func _draw_wash(light: float) -> void:
	if light <= 0.0:
		return
	var w := size.x
	var h := size.y
	var knee := w * WASH_KNEE
	var wash := Color(Haku.SUMI, WASH * light)
	var clear := Color(Haku.SUMI, 0.0)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(knee, 0), Vector2(knee, h), Vector2(0, h)]), PackedColorArray([wash, wash, wash, wash]))
	draw_polygon(PackedVector2Array([Vector2(knee, 0), Vector2(w, 0), Vector2(w, h), Vector2(knee, h)]), PackedColorArray([wash, clear, clear, wash]))
	for edge: Vector2 in [Vector2(-1, EDGE_TOP), Vector2(h + 2, EDGE_FOOT)]:
		var line := Color(Haku.LINE, edge.y * light)
		draw_polyline_colors(PackedVector2Array([Vector2(0, edge.x), Vector2(knee, edge.x), Vector2(w, edge.x)]),
			PackedColorArray([line, line, Color(line, 0.0)]), 1.0, true)

func _draw_print() -> void:
	if preview != null:
		_print.draw_texture_rect_region(preview, Rect2(Vector2.ZERO, _print.size), _cover(preview, _print.size))

func _draw_print_frame() -> void:
	var rect := Rect2(Vector2.ZERO, _print_frame.size)
	_print_frame.draw_rect(rect.grow(-PRINT_BORDER * 0.5), Haku.SUMI, false, PRINT_BORDER)
	var lit := maxf(Kit.ease_out(_chosen), Kit.ease_out(_hot))
	_print_frame.draw_rect(rect.grow(-PRINT_BORDER - 1.5), Color(Haku.PAPER, 0.35 + 0.5 * lit), false, 1.0)

## Kit.cover_region in the texture's own pixels.
static func _cover(texture: Texture2D, target: Vector2) -> Rect2:
	var region := Kit.cover_region(texture, target)
	var full := texture.get_size()
	return Rect2(region.position * full, region.size * full)
