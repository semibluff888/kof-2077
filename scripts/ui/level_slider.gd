extends Range
## A 0 to 100 level on a settings row: a gilt bar with a diamond knob and its number. ←/→ step it
## by `nudge` on that grid; a press or drag on the bar sets it. The control may cover its whole
## row (so the mouse reaches it anywhere) and draws in `bar_rect`, the number ending at
## `number_at`. `mute`, the row's 静音 cycler, greys the bar while it is on.
## In the 破墨宿命 look (Haku.active()) it is drawn in ink: a hairline track filled in sumi
## (vermilion with focus), an ink diamond knob and the number in sumi.
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
var font: Font
var bar_rect := Rect2()
var number_at: float = 0.0
## The SettingsRow this lies on (entry slide and light).
var row: Control
var mute: Control
var nudge: float = 5.0
var _dragging: bool = false
var _dimmed: bool = false

func _init() -> void:
	min_value = 0
	max_value = 100
	step = 1
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_meta("interactive", true)
	value_changed.connect(func(_value: float) -> void: queue_redraw())

func _bar() -> Rect2:
	return bar_rect if bar_rect.has_area() else Rect2(0, 0, size.x - 72, size.y)

func _number_x() -> float:
	return number_at if number_at > 0.0 else size.x - 8

func _gui_input(event: InputEvent) -> void:
	Kit.follow_mouse(self, event)
	if event.is_action_pressed("ui_left", true):
		value = ceilf(value / nudge) * nudge - nudge
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		value = floorf(value / nudge) * nudge + nudge
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			var bar := _bar()
			_dragging = event.position.x >= bar.position.x - 14 and event.position.x <= bar.end.x + 14
			if _dragging:
				_drag_to(event.position.x)
		else:
			_dragging = false
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_drag_to(event.position.x)
		accept_event()

func _drag_to(x: float) -> void:
	var bar := _bar()
	value = roundf(lerpf(min_value, max_value, clampf((x - bar.position.x) / bar.size.x, 0, 1)))

func _process(_delta: float) -> void:
	var dimmed: bool = is_instance_valid(mute) and mute.selected == 1
	if dimmed != _dimmed:
		_dimmed = dimmed
		queue_redraw()

func _draw() -> void:
	var enter := 1.0
	var light := 1.0 if has_focus() else 0.0
	if row != null:
		enter = row.enter()
		light = Kit.ease_out(row.light)
		draw_set_transform(Vector2(row.slide(), 0))
	if enter <= 0.0:
		return
	if Haku.active():
		_draw_brush(enter, light)
		return
	var bar := _bar()
	var y := bar.get_center().y
	var dim := 0.4 if _dimmed else 1.0
	var track := Rect2(bar.position.x, y - 3, bar.size.x, 6)
	draw_colored_polygon(Kit.chamfer(track.grow(1), 2), Color(Kit.INK_900, 0.92 * enter))
	draw_polyline(Kit.closed(Kit.chamfer(track.grow(2), 3)), Color(Kit.GOLD, (0.22 + 0.25 * light) * enter), 1.0, true)
	for i in range(1, 10):
		var x := track.position.x + track.size.x * i / 10.0
		draw_line(Vector2(x, y + 7), Vector2(x, y + (11 if i == 5 else 9)), Color(Kit.GOLD, 0.25 * enter), 1.0)
	var fraction := clampf(ratio, 0, 1)
	var knob := Vector2(track.position.x + track.size.x * fraction, y)
	if fraction > 0.0:
		var from := Color(Kit.GOLD_DEEP.lerp(Kit.GOLD_LO, 0.5), enter * dim)
		var to := Color(Kit.GOLD.lerp(Kit.GOLD_HI, light * 0.6), enter * dim)
		draw_polygon(PackedVector2Array([track.position, Vector2(knob.x, track.position.y), Vector2(knob.x, track.end.y), Vector2(track.position.x, track.end.y)]),
			PackedColorArray([from, to, to, from]))
	if light > 0.0:
		Kit.glow(self, knob, 20, Color(Kit.GOLD, 0.35 * light * enter * dim))
	Kit.diamond(self, knob, 10.0 + light, Color(Kit.INK_900, 0.9 * enter))
	Kit.diamond(self, knob, 7.5 + light, Color((Kit.GOLD_HI if light > 0.5 else Kit.GOLD).lerp(Kit.MUTED, 1.0 - dim), enter))
	var px := 22
	var baseline := y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	var ink := Kit.PAPER.lerp(Kit.GOLD_HI, light).lerp(Kit.MUTED, 1.0 - dim)
	Kit.text_aligned(self, font, "%d" % roundi(value), Vector2(_number_x(), baseline), px, Color(ink, enter), 2, 3)

func _draw_brush(enter: float, light: float) -> void:
	var bar := _bar()
	var y := bar.get_center().y
	var dim := 0.4 if _dimmed else 1.0
	var track := Rect2(bar.position.x, y - 1.5, bar.size.x, 3)
	draw_rect(track, Color(Haku.LINE, 0.2 * enter))
	for i in range(1, 10):
		var x := track.position.x + track.size.x * i / 10.0
		draw_line(Vector2(x, y + 6), Vector2(x, y + (10 if i == 5 else 8)), Color(Haku.LINE, 0.25 * enter), 1.0)
	var fraction := clampf(ratio, 0, 1)
	var knob := Vector2(track.position.x + track.size.x * fraction, y)
	var tone := Haku.SUMI_SOFT.lerp(Haku.SHU, light)
	if fraction > 0.0:
		draw_rect(Rect2(track.position.x, y - 2, knob.x - track.position.x, 4), Color(tone, enter * dim))
	Kit.diamond(self, knob, 9.0 + light, Color(Haku.PAPER_HI, enter))
	Kit.diamond(self, knob, 7.0 + light, Color(tone, enter * dim))
	var px := 22
	var baseline := y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	Kit.text_aligned(self, font, "%d" % roundi(value), Vector2(_number_x(), baseline), px, Color(Haku.SUMI.lerp(Haku.SHU, light), enter * (0.55 if _dimmed else 1.0)), 2)
