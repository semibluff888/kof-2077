extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Nameplate = preload("res://scripts/ui/nameplate.gd")
const KEYS := ["online", "rooms"]
const FONT := 19
const ICON := Vector2(17, 18)
## From an icon to its number, from a number to the next icon, and to the nameplate's text.
const ICON_GAP := 8.0
const APART := 22.0
const BEFORE_NAME := 26.0
## The mouse's room round them.
const MARGIN := 8.0
const FADE := 5.0
const RUN := 0.5

## One of the two: its value (-1 not known yet), where it ran from and how long ago, how far in it
## is, and how far the mouse lights it.
class Count:
	var value := -1
	var from := 0.0
	var since := RUN * 2.0
	var alpha := 0.0
	var light := 0.0

	func shown() -> int:
		return roundi(lerpf(from, value, Kit.ease_out(since / RUN)))

var app: Node2D
var plate: Nameplate
var counts: Dictionary = {}
## Left to right, each count's stretch of this control.
var _cells: Dictionary = {}
var _inside := false
var _mouse := Vector2.ZERO
var _tips: Dictionary = {}

## Stands before `nameplate`, on its line, there at once with what is known.
func setup(nameplate: Nameplate) -> void:
	plate = nameplate
	app = plate.app
	name = "OnlineCounts"
	focus_mode = Control.FOCUS_NONE
	set_meta("interactive", true)
	mouse_entered.connect(func() -> void: _inside = true)
	mouse_exited.connect(func() -> void: _inside = false)
	for key: String in KEYS:
		counts[key] = Count.new()
	_take()
	for key: String in KEYS:
		counts[key].alpha = 1.0 if counts[key].value >= 0 else 0.0
		_tips[key] = tip(key)
	_place()

## What it says now, left to right ({} while nothing is known).
func told() -> Dictionary:
	var values := {}
	if not plate.hidden_here and not app.relay_server().is_empty():
		for pair: Array in [["online", app.online_count()], ["rooms", app.room_count()]]:
			if int(pair[1]) >= 0:
				values[pair[0]] = int(pair[1])
	return values

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = get_global_transform() * event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var key := _cell_at(event.position)
		if not _clickable(key):
			return
		accept_event()
		app.sound.ui("ui.confirm")
		if key == "rooms":
			app.enter_online()
		else:
			app.confirm_start_matching()

func _cell_at(at: Vector2) -> String:
	for key: String in _cells:
		if _cells[key].has_point(at):
			return key
	return ""

func _clickable(key: String) -> bool:
	if key.is_empty() or app.system.dialog != null or not told().has(key) or _clear() <= 0.0:
		return false
	if key == "rooms":
		return app.screen == "home"
	return not app.matchmaker.queued() and app.online == null and app.bot_room == null

## The count under the mouse ("" none).
func pointed() -> String:
	if _inside and is_visible_in_tree():
		return _cell_at(get_global_transform().affine_inverse() * _mouse)
	return ""

## What `key`'s caption says: 在线, with who is matching and who is fighting once the server has
## said, or 房间.
func tip(key: String) -> String:
	if key == "rooms":
		return "房间"
	if not app.lobby_activity.has("searching"):
		return "在线"
	return "在线 %d · 匹配中 %d · 对战中 %d" % [counts.online.value, int(app.lobby_activity.searching), int(app.lobby_activity.get("battling", 0))]

func _take() -> void:
	var values := told()
	for key: String in KEYS:
		var count: Count = counts[key]
		if not values.has(key) or count.value == int(values[key]):
			continue
		count.from = count.shown() if count.value >= 0 and count.alpha > 0.0 else float(values[key])
		count.since = 0.0 if count.from != float(values[key]) else RUN * 2.0
		count.value = int(values[key])

func _process(delta: float) -> void:
	_take()
	var values := told()
	var over := pointed()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _clickable(over) else Control.CURSOR_ARROW
	if over == "online":
		app.look_at_counts()
	for key: String in KEYS:
		var count: Count = counts[key]
		count.since += delta
		count.alpha = move_toward(count.alpha, 1.0 if values.has(key) else 0.0, delta * FADE)
		count.light = move_toward(count.light, 1.0 if key == over else 0.0, delta * 7.0)
		# The words stay as they were while they fade.
		if key == over:
			_tips[key] = tip(key)
	_place()
	queue_redraw()

## Right-aligned before the nickname: each number in fixed cells, so that it runs without the icons
## moving.
func _place() -> void:
	var digit := 0.0
	for d in range(10):
		digit = maxf(digit, Kit.width(app.catalog.numeric_font, str(d), FONT))
	var wide := 0.0
	_cells.clear()
	for key: String in KEYS:
		var count: Count = counts[key]
		if count.alpha <= 0.0:
			continue
		if wide > 0.0:
			wide += APART
		var span := ICON.x + ICON_GAP + ceilf(digit * str(maxi(count.value, count.shown())).length())
		_cells[key] = Rect2(MARGIN + wide, 0, span, 0)
		wide += span
	visible = wide > 0.0 and not plate.hidden_here
	mouse_filter = Control.MOUSE_FILTER_STOP if visible else Control.MOUSE_FILTER_IGNORE
	size = Vector2(wide + MARGIN * 2.0, 44)
	position = Vector2(roundf(plate.left_edge() - BEFORE_NAME - wide - MARGIN), plate.middle - 22.0)
	for key: String in _cells:
		_cells[key].position.x -= APART * 0.5
		_cells[key].size = Vector2(_cells[key].size.x + APART, size.y)

## News on the same line (自定义房间's page; under the bar it stands lower) takes its place meanwhile.
func _clear() -> float:
	if plate.on_bar:
		return 1.0
	var reach: Vector2 = app.system.notices.reach()
	return 1.0 - reach.y if position.x < reach.x else 1.0

func _draw() -> void:
	var paper: bool = Haku.active() and app.gui.on_paper and not plate.on_bar
	var outline := 0 if paper else 3
	var font: Font = app.catalog.numeric_font
	var middle := size.y * 0.5
	var clear := _clear()
	for key: String in _cells:
		var count: Count = counts[key]
		var cell: Rect2 = _cells[key]
		var a := Kit.ease_out(count.alpha) * clear
		var lit := Kit.ease_out(count.light)
		var flash := 1.0 - clampf(count.since / (RUN * 2.0), 0.0, 1.0)
		var bright: Color = Haku.SHU if paper else Kit.GOLD_HI
		var mark: Color = (Haku.SUMI_SOFT if paper else Kit.GOLD).lerp(bright, lit)
		var ink: Color = (Haku.SUMI if paper else Kit.PAPER).lerp(bright, maxf(lit, flash))
		var left := cell.position.x + APART * 0.5
		_icon(key, Vector2(left + ICON.x * 0.5, middle), Color(mark, a), outline > 0)
		var base := roundf(middle + (font.get_ascent(FONT) - font.get_descent(FONT)) * 0.5)
		Kit.text(self, font, str(count.shown()), Vector2(left + ICON.x + ICON_GAP, base), FONT, Color(ink, a), outline)
		var at := cell.get_center().x
		if plate.on_bar:
			Kit.tag(self, app.catalog.title_font, _tips[key], at, middle + 37.0, lit * a)
		elif lit > 0.0:
			var caption: Color = (Haku.SUMI if paper else Haku.TEXT_ON_INK) if Haku.active() else Kit.GOLD_HI
			Kit.text_aligned(self, app.catalog.title_font, _tips[key], Vector2(at, middle + 39.0), 15, Color(caption, lit * a), 1, 0 if Haku.active() else 3)

## The two marks, drawn solid like the nameplate's crest: a head over shoulders, and a door standing
## open in its frame. `edged`: an ink edge under them, as the number has.
func _icon(key: String, center: Vector2, color: Color, edged: bool) -> void:
	if edged:
		_shapes(key, center, Color(Kit.INK_900, 0.8 * color.a), 1.6)
	_shapes(key, center, color, 0.0)

## The figure: a head over shoulders (the room list's hosts have it too, at a smaller `scale`).
static func figure(canvas: CanvasItem, center: Vector2, color: Color, grow: float = 0.0, scale: float = 1.0) -> void:
	canvas.draw_circle(center + Vector2(0, -4.6) * scale, 4.1 * scale + grow, color, true, -1, true)
	var shoulders := PackedVector2Array()
	for i in range(17):
		var t := PI + PI * i / 16.0
		shoulders.append(center + Vector2(cos(t) * (7.6 * scale + grow), 8.4 * scale + grow + sin(t) * (7.6 * scale + grow * 2.0)))
	_solid(canvas, shoulders, color)

func _shapes(key: String, center: Vector2, color: Color, grow: float) -> void:
	if key == "online":
		figure(self, center, color, grow)
		return
	var frame := PackedVector2Array([center + Vector2(-6.4, 7.6), center + Vector2(-6.4, -8.2), center + Vector2(6.4, -8.2), center + Vector2(6.4, 7.6)])
	draw_polyline(frame, color, 1.7 + grow * 2.0, true)
	draw_line(center + Vector2(-8.6 - grow, 8.0), center + Vector2(8.6 + grow, 8.0), color, 1.7 + grow * 2.0, true)
	if grow > 0.0:
		return
	# The leaf, hinged on the left, its free edge nearer the eye; the knob is cut out of it.
	var knob := center + Vector2(0.0, 1.4)
	_solid(self, PackedVector2Array([center + Vector2(-6.4, -8.2), center + Vector2(2.4, -5.4), center + Vector2(2.4, 8.0), center + Vector2(-6.4, 8.0)]), color)
	draw_circle(knob, 1.25, Color(Kit.INK_900 if color.get_luminance() > 0.4 else Haku.PAPER_HI, 0.9 * color.a), true, -1, true)

static func _solid(canvas: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	canvas.draw_colored_polygon(points, color)
	canvas.draw_polyline(Kit.closed(points), color, 0.8, true)
