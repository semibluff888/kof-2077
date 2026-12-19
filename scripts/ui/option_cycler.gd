extends Control
signal item_selected(index: int)
signal toggled(toggled_on: bool)
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
var font: Font
var font_size: int = 19
## Where the value draws (an empty rect: the whole control).
var value_rect := Rect2()
## The SettingsRow this lies on (entry slide and light); null draws on its own focus, over an
## ink plate of its own (the guide's character choice).
var row: Control
## Optional face beside the value: called with an item index, returns its texture (the guide's
## character choice shows each fighter's portrait card).
var portrait: Callable
var selected: int = -1
var _labels: Array[String] = []
var _metadata: Array = []
## Seconds since the value changed, and the direction it moved (the new label slides in
## from that side and that chevron kicks).
var _swap: float = 1.0
var _direction: int = 1
const SWAP := 0.16
var spread: bool = false
## The chip under the mouse (-1: none), and where the crimson plate slides from.
var _hover_chip: int = -1
var _from_chip := Rect2()
## Chips: height, room between them, the label's margin and size, the narrowest chip.
const CHIP_HEIGHT := 32.0
const CHIP_GAP := 6.0
const CHIP_PAD := 28.0
const CHIP_FONT := 15
const CHIP_MIN := 58.0

var item_count: int:
	get:
		return _labels.size()

## Bool cyclers: item 1 is on.
var button_pressed: bool:
	get:
		return selected == 1
	set(value):
		_choose(1 if value else 0, 1 if value else -1)

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_meta("interactive", true)

func add_item(label: String, _id: int = -1) -> void:
	_labels.append(label)
	_metadata.append(null)
	if selected < 0:
		selected = 0
	queue_redraw()

func set_item_metadata(index: int, value: Variant) -> void:
	_metadata[index] = value

func get_item_metadata(index: int) -> Variant:
	return _metadata[index] if index >= 0 and index < _metadata.size() else null

func get_item_text(index: int) -> String:
	return _labels[index] if index >= 0 and index < _labels.size() else ""

func clear() -> void:
	_labels.clear()
	_metadata.clear()
	selected = -1
	queue_redraw()

## Shows `index` without signalling (OptionButton.select).
func select(index: int) -> void:
	selected = clampi(index, -1, item_count - 1)
	queue_redraw()

func set_pressed_no_signal(value: bool) -> void:
	select(1 if value else 0)

## Steps `direction` items on, wrapping, and signals the change.
func step(direction: int) -> void:
	if item_count > 1:
		_choose(posmod(selected + direction, item_count), direction)

func _choose(index: int, direction: int) -> void:
	if index == selected or index < 0 or index >= item_count:
		return
	if spread:
		_from_chip = item_rect(selected) if selected >= 0 else item_rect(index)
	selected = index
	_direction = direction
	_swap = 0.0
	queue_redraw()
	item_selected.emit(index)
	toggled.emit(index == 1)

func _zone() -> Rect2:
	return value_rect if value_rect.has_area() else Rect2(Vector2.ZERO, size)

## A chip's rect in spread mode: every chip as wide as the widest label, right-aligned in the
## value zone and centred on it.
func item_rect(index: int) -> Rect2:
	var zone := _zone()
	var w := CHIP_MIN
	for label: String in _labels:
		w = maxf(w, Kit.width(font, label, CHIP_FONT) + CHIP_PAD)
	var total := item_count * w + (item_count - 1) * CHIP_GAP
	var x := zone.end.x - total + index * (w + CHIP_GAP)
	return Rect2(x, zone.get_center().y - CHIP_HEIGHT * 0.5, w, CHIP_HEIGHT)

func _chip_at(at: Vector2) -> int:
	for i in range(item_count):
		if item_rect(i).grow(CHIP_GAP * 0.5).has_point(at):
			return i
	return -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_chip >= 0:
		_hover_chip = -1
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	Kit.follow_mouse(self, event)
	if spread:
		_spread_input(event)
		return
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true) or event.is_action_pressed("ui_accept"):
		step(1)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var zone := _zone()
		if event.position.x >= zone.position.x - 8:
			step(-1 if event.position.x < zone.position.x + 44 else 1)
		accept_event()

func _spread_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		_choose(selected - 1, -1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		_choose(selected + 1, 1)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		step(1)
		accept_event()
	elif event is InputEventMouseMotion:
		var chip := _chip_at(event.position)
		if chip != _hover_chip:
			_hover_chip = chip
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var chip := _chip_at(event.position)
		if chip >= 0:
			_choose(chip, signi(chip - selected))
		accept_event()

func _process(delta: float) -> void:
	if _swap < SWAP:
		_swap += delta
		queue_redraw()

func _draw() -> void:
	var enter := 1.0
	var light := 1.0 if has_focus() else 0.0
	if row != null:
		enter = row.enter()
		light = Kit.ease_out(row.light)
		draw_set_transform(Vector2(row.slide(), 0))
	if enter <= 0.0 or selected < 0:
		return
	if spread:
		if Haku.active():
			_draw_spread_brush(enter, light)
		else:
			_draw_spread(enter, light)
		return
	if Haku.active():
		_draw_brush(enter, light)
		return
	var zone := _zone()
	var many := item_count > 1
	if row == null:
		_draw_plate(zone, light)
	var mid := zone.get_center().y - (4.0 if many else 0.0)
	var kick := 1.0 - Kit.ease_out(_swap / SWAP)
	if many:
		var tint := Color(Kit.GOLD_HI, (0.32 + 0.68 * light) * enter)
		_chevron(Vector2(zone.position.x + 16 - (5.0 * kick if _direction < 0 else 0.0), mid), -1, tint)
		_chevron(Vector2(zone.end.x - 16 + (5.0 * kick if _direction > 0 else 0.0), mid), 1, tint)
	var label := _labels[selected]
	var face: Texture2D = portrait.call(selected) if portrait.is_valid() else null
	var face_size := zone.size.y - 12.0 if face != null else 0.0
	var px := Kit.fitted(font, label, font_size, zone.size.x - 84 - face_size)
	var baseline := mid + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	var arrive := Kit.ease_out(_swap / SWAP)
	var ink := Kit.PAPER.lerp(Kit.GOLD_HI, light)
	var shift := _direction * 18.0 * (1.0 - arrive)
	var center := zone.get_center().x + face_size * 0.5 + shift
	var drawn := Kit.text_aligned(self, font, label, Vector2(center, baseline), px, Color(ink, enter * arrive), 1, 3)
	if face != null:
		var box := Rect2(center - drawn * 0.5 - face_size - 10, zone.position.y + 4, face_size, face_size)
		draw_texture_rect(face, box, false, Color(1, 1, 1, enter * arrive))
		draw_rect(box, Color(Kit.GOLD, 0.7 * enter * arrive), false, 1.0, true)
	if many and item_count <= 12:
		var gap := 13.0
		var start := zone.get_center().x - (item_count - 1) * gap * 0.5
		for i in range(item_count):
			var at := Vector2(start + i * gap, zone.end.y - 7.0)
			if i == selected:
				Kit.diamond(self, at, 3.4, Color(Kit.GOLD_HI if light > 0.5 else Kit.GOLD, enter))
			else:
				Kit.diamond(self, at, 2.5, Color(Kit.GOLD, 0.4 * enter), false, 1.0)

## Spread: the chips, the set one under a crimson lacquer plate sliding over from the last one.
func _draw_spread(enter: float, light: float) -> void:
	var arrive := Kit.ease_out(_swap / SWAP)
	for i in range(item_count):
		if i == selected:
			continue
		var chip := item_rect(i)
		var hot := 1.0 if i == _hover_chip else 0.0
		var shape := Kit.chamfer(chip, 5, 5)
		Kit.gradient_fill(self, shape, Color(Kit.INK_700, 0.6 * enter), Color(Kit.INK_900, 0.7 * enter))
		draw_polyline(Kit.closed(shape), Color(Kit.GOLD, (0.24 + 0.42 * hot) * enter), 1.0, true)
		_chip_label(i, chip, Color(Kit.PAPER_DIM.lerp(Kit.PAPER, hot), enter))
	var target := item_rect(selected)
	var plate := target
	if _from_chip.has_area():
		plate = Rect2(_from_chip.position.lerp(target.position, arrive), _from_chip.size.lerp(target.size, arrive))
	var shape := Kit.chamfer(plate, 5, 5)
	Kit.gradient_fill(self, shape, Color(Kit.CRIMSON, 0.92 * enter), Color(Kit.CRIMSON_DEEP, 0.95 * enter))
	draw_polyline(Kit.closed(shape), Color(Kit.GOLD.lerp(Kit.GOLD_HI, maxf(light, 0.4)), enter), 1.2 + 0.4 * light, true)
	if light > 0.0:
		Kit.diamond(self, Vector2(plate.get_center().x, plate.end.y), 3.0, Color(Kit.GOLD_HI, light * enter))
	_chip_label(selected, target, Color(Kit.PAPER, enter * (0.4 + 0.6 * arrive)))

func _chip_label(index: int, chip: Rect2, color: Color, outline: int = 3) -> void:
	var px := Kit.fitted(font, _labels[index], CHIP_FONT, chip.size.x - 10)
	var baseline := chip.get_center().y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	Kit.text_aligned(self, font, _labels[index], Vector2(chip.get_center().x, baseline), px, color, 1, outline)

## 破墨宿命 < value >: the value in sumi, the chevrons faint ink at rest and vermilion with focus, the
## diamonds in ink with the set one vermilion while lit. Standalone (the guide's character choice)
## it rests on an ink hairline that a firmer gold-brown one replaces with focus.
func _draw_brush(enter: float, light: float) -> void:
	var zone := _zone()
	var many := item_count > 1
	if row == null:
		if light < 1.0:
			Kit.rule(self, Vector2(zone.position.x + 24, zone.end.y - 1), Vector2(zone.end.x - 24, zone.end.y - 1), Color(Haku.LINE, 0.35 * (1.0 - light) * enter))
		if light > 0.0:
			Kit.rule(self, Vector2(zone.position.x + 24, zone.end.y - 1), Vector2(zone.end.x - 24, zone.end.y - 1), Color(Haku.GILT, light * enter), 1.5)
	var mid := zone.get_center().y - (4.0 if many else 0.0)
	var kick := 1.0 - Kit.ease_out(_swap / SWAP)
	if many:
		var tint := Color(Haku.LINE, 0.35).lerp(Haku.SHU, light)
		tint.a *= enter
		_chevron(Vector2(zone.position.x + 16 - (5.0 * kick if _direction < 0 else 0.0), mid), -1, tint)
		_chevron(Vector2(zone.end.x - 16 + (5.0 * kick if _direction > 0 else 0.0), mid), 1, tint)
	var label := _labels[selected]
	var face: Texture2D = portrait.call(selected) if portrait.is_valid() else null
	var face_size := zone.size.y - 12.0 if face != null else 0.0
	var px := Kit.fitted(font, label, font_size, zone.size.x - 84 - face_size)
	var baseline := mid + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	var arrive := Kit.ease_out(_swap / SWAP)
	var center := zone.get_center().x + face_size * 0.5 + _direction * 18.0 * (1.0 - arrive)
	var drawn := Kit.text_aligned(self, font, label, Vector2(center, baseline), px, Color(Haku.SUMI_SOFT.lerp(Haku.SUMI, light), enter * arrive), 1)
	if face != null:
		var box := Rect2(center - drawn * 0.5 - face_size - 10, zone.position.y + 4, face_size, face_size)
		draw_texture_rect(face, box, false, Color(1, 1, 1, enter * arrive))
		draw_rect(box.grow(2), Color(Haku.SUMI, 0.55 * enter * arrive), false, 1.0, true)
	if many and item_count <= 12:
		var gap := 13.0
		var start := zone.get_center().x - (item_count - 1) * gap * 0.5
		for i in range(item_count):
			var at := Vector2(start + i * gap, zone.end.y - 7.0)
			if i == selected:
				Kit.diamond(self, at, 3.4, Color(Haku.SHU if light > 0.5 else Haku.SUMI_SOFT, enter))
			else:
				Kit.diamond(self, at, 2.6, Color(Haku.LINE, 0.28 * enter))

## 破墨宿命 chips: bare labels in faint ink parted by short ink rules, the set one on a small
## enamel plate (bare of lilies: it is too short for them) that slides over from the one before.
func _draw_spread_brush(enter: float, _light: float) -> void:
	var arrive := Kit.ease_out(_swap / SWAP)
	for i in range(item_count):
		if i == selected:
			continue
		var chip := item_rect(i)
		var hot := 1.0 if i == _hover_chip else 0.0
		_chip_label(i, chip, Color(Haku.SUMI_DIM.lerp(Haku.SUMI, hot), enter), 0)
		if i < item_count - 1 and i + 1 != selected:
			var x := chip.end.x + CHIP_GAP * 0.5
			var y := chip.get_center().y
			draw_line(Vector2(x, y - 6), Vector2(x, y + 6), Color(Haku.LINE, 0.22 * enter), 1.0)
	var target := item_rect(selected)
	var plate := target
	if _from_chip.has_area():
		plate = Rect2(_from_chip.position.lerp(target.position, arrive), _from_chip.size.lerp(target.size, arrive))
	Plate.plate(self, plate, "primary", 1.0, enter)
	_chip_label(selected, target, Color(Plate.TEXT_PRIMARY, enter * (0.4 + 0.6 * arrive)), 0)

## Standalone: a slim ink plate with a gold hairline, warmed and bracketed while focused.
func _draw_plate(zone: Rect2, light: float) -> void:
	var shape := Kit.chamfer(zone, 7, 5)
	Kit.gradient_fill(self, shape, Color(Kit.INK_700, 0.72), Color(Kit.INK_900, 0.82))
	if light > 0.0:
		Kit.gradient_fill(self, shape, Color(Kit.CRIMSON_DEEP, 0.5 * light), Color(Kit.CRIMSON_DEEP, 0.2 * light))
	draw_polyline(Kit.closed(shape), Color(Kit.GOLD, 0.3 + 0.5 * light), 1.0, true)
	if light > 0.0:
		Kit.brackets(self, zone.grow(3), 9.0, Color(Kit.GOLD_HI, light), 1.5)

func _chevron(at: Vector2, direction: int, tint: Color) -> void:
	var tip := at + Vector2(direction * 4.0, 0)
	draw_polyline(PackedVector2Array([tip + Vector2(-direction * 7.0, -8), tip, tip + Vector2(-direction * 7.0, 8)]), tint, 2.2, true)
