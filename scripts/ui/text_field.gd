extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")

signal submitted(text: String)

var edit := Line.new()
var row: Control
var font: Font
var font_size: int = 18
var follows_mouse := true
var bare := false
## On ink (or a dark poster) in either look: light text in 破墨宿命 too.
var on_ink := false
## The room before and after the text.
var pad := Vector2(PAD, PAD)
## Focus light, eased toward 0 or 1.
var light: float = 0.0
const PAD := 14.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	edit.name = "Edit"
	edit.size = size
	edit.select_all_on_focus = true
	edit.context_menu_enabled = true
	edit.caret_blink = true
	var paper := Haku.active() and not on_ink
	for style in ["normal", "focus", "read_only"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = pad.x
		empty.content_margin_right = pad.y
		edit.add_theme_stylebox_override(style, empty)
	if font != null:
		edit.add_theme_font_override("font", font)
	edit.add_theme_font_size_override("font_size", font_size)
	edit.add_theme_color_override("font_color", Haku.SUMI if paper else Kit.PAPER)
	edit.add_theme_color_override("font_placeholder_color", Color(Haku.SUMI_DIM, 0.8) if paper else Color(Kit.PAPER_DIM, 0.5))
	edit.add_theme_color_override("font_uneditable_color", Color(Haku.SUMI_DIM, 0.8) if paper else Color(Kit.PAPER_DIM, 0.6))
	edit.add_theme_color_override("caret_color", Haku.SHU if paper else Kit.GOLD_HI)
	edit.add_theme_color_override("selection_color", Color(Haku.SHU, 0.22) if paper else Color(Kit.GOLD, 0.3))
	edit.add_theme_color_override("font_selected_color", Haku.SUMI if paper else Kit.PAPER)
	edit.add_theme_constant_override("outline_size", 0)
	edit.text_submitted.connect(func(value: String) -> void: submitted.emit(value))
	if follows_mouse:
		edit.gui_input.connect(func(event: InputEvent) -> void: Kit.follow_mouse(edit, event))
	add_child(edit)

func _process(delta: float) -> void:
	var before := light
	light = move_toward(light, 1.0 if Kit.lit(edit) else 0.0, delta * 7.0)
	var slide: float = row.slide() if row != null else 0.0
	if edit.position.x != slide:
		edit.position.x = slide
	if before != light or slide != 0.0:
		queue_redraw()

func _draw() -> void:
	var enter: float = row.enter() if row != null else 1.0
	if enter <= 0.0:
		return
	edit.modulate.a = enter
	if bare:
		return
	draw_set_transform(Vector2(row.slide() if row != null else 0.0, 0))
	var rect := Rect2(Vector2.ZERO, size)
	var a := Kit.ease_out(light)
	if Haku.active() and not on_ink:
		var wash := Color(Haku.SUMI, (0.035 + 0.03 * a) * enter)
		draw_rect(rect, wash)
		var line := Color(Haku.LINE, (0.3 + 0.45 * a) * enter)
		draw_line(Vector2(0, rect.end.y - 1), Vector2(rect.end.x, rect.end.y - 1), line, 1.0 + a, true)
		return
	var shape := Kit.chamfer(rect, 6, 5)
	Kit.gradient_fill(self, shape, Color(Kit.INK_900, 0.62 * enter), Color(Kit.INK_800, 0.72 * enter))
	draw_polyline(Kit.closed(shape), Color(Kit.GOLD.lerp(Kit.GOLD_HI, a), (0.32 + 0.6 * a) * enter), 1.0 + 0.4 * a, true)
	if a > 0.0:
		Kit.brackets(self, rect.grow(-3), 8, Color(Kit.GOLD_HI, 0.5 * a * enter), 1.2)

func start_typing() -> void:
	edit.wanted = true
	edit.grab_focus()
	edit.wanted = false
	if not edit.is_editing():
		edit.edit()
		edit.select_all()

## The native LineEdit. Since Godot 4.4 one starts typing whenever it takes the focus, unless an
## arrow key is held: a screen opening on it, W A S D (main pushes them as ui_* actions, which
## the engine does not count as held) or a mouse passing over it (focus follows the mouse) would
## all start typing, and the next key would land in the text. Here the focus only lights it;
## a click (the engine's own), Enter (the engine's) or U starts the typing.
class Line extends LineEdit:
	## Set by start_typing() while it takes the focus: this focus types.
	var wanted: bool = false

	func _notification(what: int) -> void:
		# Runs after the engine's own focus handling, which has started the typing.
		if what == NOTIFICATION_FOCUS_ENTER and is_editing() and not wanted:
			unedit()
			deselect()

	func _gui_input(event: InputEvent) -> void:
		if editable and not is_editing() and event is InputEventAction and event.action == "ui_accept" and event.pressed:
			edit()
			accept_event()
