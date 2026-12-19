extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Row = preload("res://scripts/ui/settings_row.gd")
const NetSignal = preload("res://scripts/ui/net_signal.gd")
const OnlineCounts = preload("res://scripts/ui/online_counts.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
const BOT_FACE = preload("res://art/ui/alphago.svg")
const ROWS := 9
const ROW := 44.0
const PITCH := 48.0
## Where a row's parts start: the lock, the room's name, the rules, the signal (its bars line up down
## the list); the status ends STATUS_END from the right.
const LOCK_X := 40.0
const NAME_X := 62.0
const NAME_SIZE := 18
const HOST_SIZE := 14
## The two lines' baselines from the row's middle, and the host's figure before the nickname.
const NAME_LINE := -3.0
const HOST_LINE := 15.0
const FIGURE := 0.6
const FIGURE_WIDTH := 15.0
const RULES_X := 324.0
const SIGNAL_X := 568.0
const SIGNAL_SIZE := 14
const STATUS_END := 18.0
const ERROR := Color("ff8197")

## Called with the room ({code, id, name, room, stage, locked, playing, other, rules, rtt}) a row confirms.
var on_pick := Callable()
## Where the focus goes up from the first row, down from the last, and right (called with the
## row's y on screen, returns the control).
var on_top := Callable()
var on_bottom := Callable()
var on_right := Callable()
var menu: Control
var rooms: Array = []
## The first room shown.
var offset := 0
## Said in the list's place while it has no rooms.
var message := ""
var rows: Array[Row] = []
var slots: Array[Slot] = []
var time := 0.0

## One shown room: takes the focus, draws the room over its row.
class Slot extends Control:
	var list: Control
	var row: Row
	var index := 0

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		set_meta("interactive", true)

	func room() -> Dictionary:
		var at: int = list.offset + index
		return list.rooms[at] if at < list.rooms.size() else {}

	func _gui_input(event: InputEvent) -> void:
		Kit.follow_mouse(self, event)
		if event is InputEventMouseButton:
			if not event.pressed:
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_UP:
				list.scroll(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				list.pick(index)
			accept_event()
			return
		if event.is_action_pressed("ui_accept"):
			list.pick(index)
		elif event.is_action_pressed("ui_down", true):
			list.move(index, 1, event.is_echo())
		elif event.is_action_pressed("ui_up", true):
			list.move(index, -1, event.is_echo())
		elif event.is_action_pressed("ui_right"):
			list.leave(on_right_of())
		elif not event.is_action_pressed("ui_left"):
			return
		accept_event()

	func on_right_of() -> Control:
		return list.on_right.call(global_position.y + size.y * 0.5) if list.on_right.is_valid() else null

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var entry := room()
		var e: float = row.enter()
		if entry.is_empty() or e <= 0.0:
			return
		draw_set_transform(Vector2(row.slide(), 0))
		list.draw_room(self, entry, e, Kit.ease_out(row.light))

func build(owner: Control, area: Rect2, first_delay: float) -> void:
	menu = owner
	name = "RoomList"
	position = area.position
	size = area.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(ROWS):
		var line := Row.new()
		line.font = menu.catalog.title_font
		line.position = Vector2(0, i * PITCH)
		line.size = Vector2(size.x, ROW)
		line.intro_delay = first_delay + mini(i, 8) * 0.025
		add_child(line)
		rows.append(line)
		var slot := Slot.new()
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		slot.name = "online_room_%d" % i
		slot.list = self
		slot.row = line
		slot.index = i
		slot.position = line.position
		slot.size = line.size
		slot.focus_entered.connect(menu._focus_cue)
		add_child(slot)
		line.watch(slot)
		slots.append(slot)
	_show()

func _process(delta: float) -> void:
	time += delta
	queue_redraw()

## The rooms as the server listed them now; the focus stays on the room it was on if it is still
## listed (else on the same row, or the last one shown).
func set_rooms(listed: Array) -> void:
	var focused := _focused_slot()
	var code := -1
	if focused != null:
		code = int(focused.room().get("code", -1))
	rooms = listed.duplicate(true)
	var at := -1
	for i in range(rooms.size()):
		if int(rooms[i].code) == code:
			at = i
			break
	if focused != null and at >= 0:
		# The room keeps its row where it can.
		offset = clampi(at - focused.index, 0, maxi(0, rooms.size() - ROWS))
		if at < offset or at >= offset + ROWS:
			offset = clampi(at - ROWS + 1, 0, maxi(0, rooms.size() - ROWS))
	else:
		offset = clampi(offset, 0, maxi(0, rooms.size() - ROWS))
	_show()
	if focused == null:
		return
	var target: Control = null
	if at >= 0:
		target = slots[at - offset]
	elif shown() > 0:
		target = slots[mini(focused.index, shown() - 1)]
	elif on_top.is_valid():
		target = on_top.call()
	if target != null and target != focused:
		target.grab_focus()

## How many rows show a room.
func shown() -> int:
	return clampi(rooms.size() - offset, 0, ROWS)

func _show() -> void:
	var count := shown()
	for i in range(ROWS):
		slots[i].visible = i < count
		slots[i].focus_mode = Control.FOCUS_ALL if i < count else Control.FOCUS_NONE
		rows[i].visible = i < count
		slots[i].queue_redraw()

func _focused_slot() -> Slot:
	for slot in slots:
		if slot.has_focus():
			return slot
	return null

## The row nearest `y` on screen that shows a room (null when none does): where the focus comes in
## from the right.
func slot_near(y: float) -> Control:
	var best: Control = null
	var distance := INF
	for i in range(shown()):
		var gap := absf(slots[i].global_position.y + ROW * 0.5 - y)
		if gap < distance:
			distance = gap
			best = slots[i]
	return best

## Up or down from row `index`: the next row, the list scrolling at its ends, then out of it (a held
## key stops at the end).
func move(index: int, direction: int, held: bool) -> void:
	var to := index + direction
	if to >= 0 and to < shown():
		slots[to].grab_focus()
		return
	if direction > 0 and offset + ROWS < rooms.size():
		offset += 1
		_show()
		menu._focus_cue()
		return
	if direction < 0 and offset > 0:
		offset -= 1
		_show()
		menu._focus_cue()
		return
	if held:
		return
	leave(on_bottom.call() if direction > 0 and on_bottom.is_valid() else (on_top.call() if direction < 0 and on_top.is_valid() else null))

func leave(control: Control) -> void:
	if control != null and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
		control.grab_focus()

## The mouse wheel: the list moves a row, the focus with it.
func scroll(direction: int) -> void:
	var before := offset
	offset = clampi(offset + direction, 0, maxi(0, rooms.size() - ROWS))
	if offset != before:
		_show()

func pick(index: int) -> void:
	var at := offset + index
	if at < rooms.size() and on_pick.is_valid():
		on_pick.call(rooms[at])

## Rules as a room's row says them; `stage` is the name of the one its host set, "" when the server or
## this game does not know it.
static func rules_text(rules: Dictionary, stage: String = "") -> String:
	var delay := int(rules.get("online_delay", -1))
	return "%s · %s · %s" % ["一对一" if rules.get("match_format") == "solo" else "三人组队",
		"随机场景" if rules.get("stage_pick") != "manual" else ("指定场景" if stage.is_empty() else stage), "自动延迟" if delay < 0 else "延迟 %d 帧" % delay]

## The name of the stage a listed room's host set, "" when it named none this game has.
func stage_name(entry: Dictionary) -> String:
	var stages: Dictionary = menu.catalog.stages
	var id: String = entry.get("stage", "")
	return stages[id].display_name if stages.has(id) else ""

## A claimed Bot seat looks busy even while its challenger is choosing the rules.
static func status_text(entry: Dictionary) -> String:
	if entry.get("other", false):
		return "版本不同"
	return "等待中" if open(entry) else "对战中"

## Whether a room can be joined (a room playing or of another version is drawn faint).
static func open(entry: Dictionary) -> bool:
	return not entry.get("other", false) and not entry.get("playing", false) and not entry.get("held", false)

func draw_room(canvas: Control, entry: Dictionary, e: float, light: float) -> void:
	var paper := Haku.active()
	var h := canvas.size.y
	var fade := 1.0 if open(entry) else 0.5
	var title: Font = menu.catalog.title_font
	var body: Font = menu.catalog.body_font
	var numbers: Font = menu.catalog.numeric_font
	var ink: Color
	var dim: Color
	if paper:
		ink = Haku.SUMI_SOFT.lerp(Haku.SUMI, light)
		dim = Haku.SUMI_DIM
	else:
		ink = Kit.PAPER_DIM.lerp(Kit.PAPER, light)
		dim = Kit.PAPER_DIM
	var outline := 0 if paper else 3
	var mid := h * 0.5
	if entry.get("locked", false):
		Kit.padlock(canvas, Vector2(LOCK_X + 7.0, mid + 1.0), Color(Haku.SHU if paper else Kit.GOLD_HI, e * fade))
	var left := NAME_X + 4.0 * light
	var room := RoomName.listed(entry)
	Kit.text(canvas, title, room, Vector2(left, mid + NAME_LINE), Kit.fitted(title, room, NAME_SIZE, RULES_X - NAME_X - 20.0), Color(ink, e * fade), outline)
	var quiet := Color(dim, e * fade)
	var bot: bool = entry.get("bot", false)
	if bot:
		canvas.draw_texture_rect(BOT_FACE, Rect2(left, mid + HOST_LINE - 15, 18, 18), false, Color(Color.WHITE, e * fade))
	else:
		OnlineCounts.figure(canvas, Vector2(left + 5.0, mid + HOST_LINE - 5.0), quiet, 0.0, FIGURE)
	Kit.text(canvas, body, str(entry.get("name", "")), Vector2(left + (23.0 if bot else FIGURE_WIDTH), mid + HOST_LINE), HOST_SIZE, quiet, outline)
	var small := 15
	var small_line := (h + body.get_ascent(small) - body.get_descent(small)) * 0.5
	var rules := "对战形式可选 · 难度可选" if bot else rules_text(entry.get("rules", {}), stage_name(entry))
	Kit.text(canvas, body, rules, Vector2(RULES_X, small_line), small, Color(dim, e * fade), outline)
	if bot:
		Kit.text(canvas, title, "AI", Vector2(SIGNAL_X, small_line), 16, Color(Haku.SHU if paper else Kit.GOLD_HI, e * fade), outline)
	var rtt: float = -1.0 if bot or entry.get("other", false) else menu.app.room_rtt(entry)
	if rtt >= 0.0:
		NetSignal.draw(canvas, Vector2(SIGNAL_X, small_line), NetSignal.grade(rtt), NetSignal.text(rtt), numbers, SIGNAL_SIZE, paper,
			e * fade, outline)
	var status := status_text(entry)
	var tone: Color
	if entry.get("other", false):
		tone = Haku.SHU_DEEP if paper else ERROR
	elif not open(entry):
		tone = dim
	else:
		tone = Haku.SHU if paper else Kit.GOLD_HI
	Kit.text_aligned(canvas, title, status, Vector2(canvas.size.x - STATUS_END, (h + title.get_ascent(16) - title.get_descent(16)) * 0.5), 16,
		Color(tone, e * (1.0 if open(entry) else 0.7)), 2, outline)

## The message in the list's place, and chevrons where more rooms lie above or below.
func _draw() -> void:
	var paper := Haku.active()
	var enter: float = rows[0].enter() if not rows.is_empty() else 1.0
	if rooms.is_empty() and not message.is_empty():
		var font: Font = menu.catalog.body_font
		var color: Color = Haku.SUMI_DIM if paper else Kit.PAPER_DIM
		Kit.text_aligned(self, font, message, Vector2(size.x * 0.5, PITCH * 2.0), 17, Color(color, enter), 1, 0 if paper else 3)
		return
	var tint: Color = Color(Haku.SUMI_SOFT if paper else Kit.GOLD, 0.8 * enter)
	var centre := size.x * 0.5
	if offset > 0:
		draw_colored_polygon(PackedVector2Array([Vector2(centre - 7, -6), Vector2(centre + 7, -6), Vector2(centre, -12)]), tint)
	if offset + ROWS < rooms.size():
		var y := ROWS * PITCH - 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(centre - 7, y), Vector2(centre + 7, y), Vector2(centre, y + 6)]), tint)
