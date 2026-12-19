extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const TextField = preload("res://scripts/ui/text_field.gd")
const Log = preload("res://scripts/ui/chat_log.gd")
const Chat = preload("res://scripts/net/lobby_chat.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
const ERRORS := {
	"chat_invalid": "请输入有效的单行文字", "chat_fast": "请间隔两秒再发送",
	"chat_repeat": "请勿重复发送", "chat_reset": "聊天已重连，请重新发送",
	"bad_auth": "身份已过期，请重试", "too_many": "操作太频繁，请稍后再试",
	"server": "未收到确认，请检查消息", "sync": "昵称同步失败，请重试",
}
const LIST_PAGE := 5
## The writing line's height, and the room between it and the newest message.
const LINE := 38.0
const GAP := 6.0
## Where the text starts after the bubble, and each mark's width at the line's right end.
const TEXT_LEFT := 30.0
const MARK := 32.0
const HINT_SIZE := 14
## Opening over the page, and how long it stays open once the mouse has left it.
const OPEN := 0.24
const LINGER := 0.45
## The mist reaches this far past the text on each side and, where the log rises, over and under
## it; elsewhere only MIST_REST, short of the controls over it. On the poster it is the foot's own
## dusk rising from the screen's corner, with no edge on those sides, this far past the text.
const MIST := Vector2(22, 64)
const POSTER_MIST := Vector2(170, 100)
const POSTER_DEPTH := 0.78
const MIST_REST := 14.0
## How long a message may take before the line says it is on its way.
const SLOW := 0.6

var app: Node
var chat: Chat
var paper := false
var on_poster := false
var log: Log
var field := TextField.new()
var send_button: Mark
var blocks_button: Mark
var jump: Pill
var hint := Label.new()
## How much higher the log reaches while it is open (0: it has room enough where it stands).
var lift := 0.0
## Gives the control that takes the focus after typing, when the one that had it is gone.
var home := Callable()
var opened := 0.0
var time := 0.0
var _mist: Mist
var _rest := 0.0
var _reading := false
var _away := 0.0
## What had the focus before the typing.
var _from: Control
## The key that started the typing is still down.
var _held := false
## The writing line as last drawn: its light, and whether the chat is connected.
var _look := Vector2.ZERO
var _generation := 0
var _hint_left := 0.0
var _sent_for := 0.0
var _waiting := ""

## Stands in `place` (the log, then the line at its foot). `ground` (0..1) is how strong the mist is
## at rest, for a page whose painting would fight the text.
func build(owner: Node, place: Rect2, rise := 0.0, ground := 0.0) -> void:
	app = owner
	chat = app.lobby_chat
	paper = Haku.active() and not on_poster
	lift = rise
	name = "Chat"
	position = place.position
	size = place.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_mist = Mist.new()
	_mist.ground = ground
	_mist.reach = Vector2(MIST.x, MIST.y if lift > 0.0 else MIST_REST)
	_mist.position = Vector2(0, -lift) - _mist.reach
	_mist.size = Vector2(size.x, size.y + lift) + _mist.reach * 2.0
	if on_poster:
		_mist.rising = true
		_mist.position = Vector2(-position.x, -lift - POSTER_MIST.y)
		_mist.size = Vector2(position.x + size.x + POSTER_MIST.x, 720.0 - position.y - _mist.position.y)
	_mist.show_behind_parent = true
	add_child(_mist)
	_rest = size.y - LINE - GAP
	log = Log.new()
	log.paper = paper
	log.name_font = app.catalog.title_font
	log.font = app.catalog.body_font
	log.size = Vector2(size.x + Log.THUMB_ROOM, _rest)
	log.name_picked.connect(_ask_block)
	log.pressed.connect(_start)
	log.moved.connect(_moved)
	add_child(log)
	field.position = Vector2(0, size.y - LINE)
	field.size = Vector2(size.x - MARK, LINE)
	field.font = app.catalog.body_font
	field.font_size = 16
	field.follows_mouse = false
	field.bare = true
	field.on_ink = on_poster
	field.pad = Vector2(TEXT_LEFT, 6)
	field.edit.max_length = Packets.CHAT_CHARS
	field.edit.keep_editing_on_text_submit = true
	field.edit.text = chat.draft
	field.submitted.connect(_submit)
	field.edit.editing_toggled.connect(func(_on: bool) -> void: refresh_hint())
	add_child(field)
	field.edit.select_all_on_focus = false
	field.edit.add_to_group(Kit.TYPES_ON)
	send_button = _mark("send", "发送", _submit)
	blocks_button = _mark("blocks", "屏蔽名单", _show_blocks)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_override("font", app.catalog.body_font)
	hint.add_theme_font_size_override("font_size", HINT_SIZE)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(hint)
	jump = Pill.new()
	jump.paper = paper
	jump.font = app.catalog.title_font
	jump.visible = false
	jump.pressed.connect(log.to_end)
	add_child(jump)
	jump.fit(size.x, _rest)
	chat.changed.connect(refresh)
	chat.posted.connect(_posted)
	_message("", 0)
	refresh()

func _mark(kind: String, caption: String, callback: Callable) -> Mark:
	var mark := Mark.new()
	mark.kind = kind
	mark.paper = paper
	mark.name = "chat_" + kind
	mark.tooltip_text = caption
	mark.accessibility_name = caption
	mark.size = Vector2(MARK, LINE)
	mark.pressed.connect(callback)
	add_child(mark)
	return mark

## Holds the entry back while a screen change covers it (MenuView.reveal()).
func hold_entry(delay: float) -> void:
	time = -delay

## Moves its top to `y`, the foot staying where it is: what stands over it grew or shrank.
func reach_to(y: float) -> void:
	var grown := position.y - y
	if is_zero_approx(grown):
		return
	position.y = y
	size.y += grown
	_mist.size.y += grown
	_rest += grown
	log.size.y += grown
	field.position.y = size.y - LINE
	jump.fit(size.x, _rest)
	_fit()
	log.queue_redraw()
	queue_redraw()

# --- Typing ------------------------------------------------------------------------------------

## T is free to start typing: no player fights with it.
func _shortcut() -> bool:
	return not app.router.current_keys(0).has(KEY_T) and not app.router.current_keys(1).has(KEY_T)

func refresh_hint() -> void:
	var text := ""
	match chat.state:
		"ready":
			var verb := "打个招呼" if chat.rows.is_empty() else "聊天"
			text = "按 T " + verb if _shortcut() and not typing() else "说点什么…"
		"loading":
			text = "正在连接…"
		"unavailable":
			text = "聊天暂不可用"
	field.edit.placeholder_text = text

func typing() -> bool:
	return field.edit.has_focus() and field.edit.is_editing()

## Keys before the page sees them: T to start typing; while typing, Esc to stop and the arrows and
## Page Up / Down to read back (the menus would move the focus with them).
func handle(event: InputEvent) -> bool:
	if event is not InputEventKey or not is_visible_in_tree():
		return false
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_T and not event.echo:
		_held = false
	if not event.pressed:
		return false
	if code == KEY_T and _held:
		# Still the press that started the typing, not a letter.
		return true
	if typing() and not field.edit.has_ime_text():
		match code:
			KEY_ESCAPE:
				_give_back()
				return true
			KEY_UP, KEY_PAGEUP:
				log.nudge(log.size.y * 0.8 if code == KEY_PAGEUP else Log.NOTCH * 0.5)
				return true
			KEY_DOWN, KEY_PAGEDOWN:
				log.nudge(log.size.y * -0.8 if code == KEY_PAGEDOWN else Log.NOTCH * -0.5)
				return true
	# Another field may be taking text (a room's address or password): T is a letter there.
	var focus := get_viewport().gui_get_focus_owner() as LineEdit
	if focus != null and focus.is_editing():
		return false
	if code == KEY_T and not event.echo and not event.get_modifiers_mask() and _shortcut() and field.edit.editable:
		_start()
		_held = true
		return true
	return false

## Goes on typing where the text was left.
func _start() -> void:
	if not field.edit.editable or app.system.blocking():
		return
	_remember()
	field.start_typing()
	field.edit.deselect()
	field.edit.caret_column = field.edit.text.length()

## Keeps what has the focus, to give it back after the typing.
func _remember() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and focus != field.edit and not app.system.blocking():
		_from = focus

## The typing is over: the focus goes back where it was, or to the page's own place for it.
func _give_back() -> void:
	var to: Control = _from if is_instance_valid(_from) and _from.is_visible_in_tree() and _from.focus_mode != Control.FOCUS_NONE else null
	if to is BaseButton and to.disabled:
		to = null
	if to == null:
		to = home.call()
	to.grab_focus()

func _submit(_value := "") -> void:
	if app.system.blocking() or chat.state != "ready" or not _waiting.is_empty() or chat.sending():
		return
	var value := field.edit.text
	if value.strip_edges().is_empty() or value.length() > Packets.CHAT_CHARS or value.to_utf8_buffer().size() > Packets.CHAT_BYTES:
		_message(ERRORS.chat_invalid)
		return
	if app.profile.nickname.is_empty():
		app.ask_nickname(_after_naming)
		return
	if app.account != null or app.account_state != "ok" or app.profile.id <= 0:
		_waiting = value
		_message("正在同步昵称…", 0)
		if app.account == null:
			app.sync_profile()
		return
	_message("", 0)
	chat.send(app.profile, value, Time.get_ticks_msec())

func _after_naming() -> void:
	if field.edit.editable:
		_start()
		_submit()
	else:
		_give_back()

func _posted(value: String, reason: String) -> void:
	if reason.is_empty():
		if field.edit.text == value:
			field.edit.clear()
		_message("", 0)
		log.to_end()
		return
	_message(ERRORS.get(reason, "发送失败，请重试"))
	if reason == "bad_auth":
		app._identity_refused()

## A word at the line's right end, the text making room for it: why a message was not sent, gone
## after `seconds`, or (0) what is under way, quieter and until the next word.
func _message(value: String, seconds := 3.5) -> void:
	_hint_left = seconds
	hint.text = value
	hint.visible = not value.is_empty()
	if paper:
		Haku.paper_label(hint, Haku.SHU_DEEP if seconds > 0.0 else Haku.SUMI_DIM)
	else:
		hint.add_theme_color_override("font_color", Kit.GOLD_HI if seconds > 0.0 else Kit.PAPER_DIM)
	_fit()

## The line's right end: the plane, the block list's mark while someone is on it, the word before
## them, and the text up to there.
func _fit() -> void:
	var y := size.y - LINE
	var x := size.x - MARK
	# The plane's tail ends with the times over it.
	send_button.position = Vector2(x + 5.0, y)
	blocks_button.visible = not chat.blocked.is_empty()
	if blocks_button.visible:
		x -= MARK - 2.0
		blocks_button.position = Vector2(x + 5.0, y)
	if hint.visible:
		var wide := Kit.width(app.catalog.body_font, hint.text, HINT_SIZE) + 2.0
		x -= wide + 8.0
		hint.position = Vector2(x + 6.0, y)
		hint.size = Vector2(wide, LINE)
	field.size.x = x - 2.0
	field.edit.size = field.size

# --- The feed ------------------------------------------------------------------------------------

func refresh() -> void:
	var ready := chat.state == "ready"
	visible = chat.state != "offline"
	if not ready and field.edit.has_focus() and not app.system.blocking():
		_give_back()
	field.edit.focus_mode = Control.FOCUS_CLICK if ready else Control.FOCUS_NONE
	field.edit.editable = ready
	refresh_hint()
	_fit()
	var rows: Array[Dictionary] = []
	for row in chat.rows:
		if not chat.blocked.has(row.id):
			rows.append(row)
	log.set_rows(rows, app.profile.id, int(Time.get_time_zone_from_system().bias), _generation != chat.generation)
	_generation = chat.generation

func _moved() -> void:
	if lift > 0.0 and not log.at_end():
		_reading = true
		_away = 0.0

func _process(delta: float) -> void:
	time += delta
	modulate.a = clampf((time - 0.2) / 0.3, 0.0, 1.0)
	chat.draft = field.edit.text
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_message("", 0)
	if not _waiting.is_empty() and app.account == null:
		var value := _waiting
		_waiting = ""
		if app.account_state != "ok" or app.profile.id <= 0:
			_message(ERRORS.sync)
		else:
			_message("", 0)
			if field.edit.text == value:
				_submit()
	_sent_for = _sent_for + delta if chat.sending() else 0.0
	if _sent_for > SLOW and not hint.visible:
		_message("发送中…", 0)
	_remember()
	if field.edit.has_focus() and not field.edit.is_editing() and not app.system.blocking():
		# A dialog that interrupted the typing has closed: the keys are the page's again.
		_give_back()
	send_button.disabled = chat.state != "ready" or chat.sending() or not _waiting.is_empty() or field.edit.text.strip_edges().is_empty()
	jump.visible = log.unread > 0
	_open_up(delta)
	var look := Vector2(field.light, 1.0 if chat.state == "ready" else 0.0)
	if _look != look:
		_look = look
		queue_redraw()

## The log rises while the player types, or reads back with the mouse on it; let go, it sinks back
## onto the newest messages.
func _open_up(delta: float) -> void:
	if _reading:
		var over := get_viewport().gui_get_hovered_control()
		_away = 0.0 if log.dragging or (over != null and is_ancestor_of(over)) else _away + delta
		if _away > LINGER:
			_reading = false
	var wanted := 1.0 if lift > 0.0 and (typing() or _reading) else 0.0
	if opened == wanted:
		return
	if wanted == 0.0 and not log.at_end():
		log.to_end()
	opened = move_toward(opened, wanted, delta / OPEN)
	var rise := roundf(lift * Kit.ease_out(opened))
	log.position.y = -rise
	log.size.y = _rest + rise
	_mist.open = Kit.ease_out(opened)

# --- Drawing --------------------------------------------------------------------------------------

## The writing line: the bubble and a hairline, which lights from the left while the player types.
func _draw() -> void:
	var lit := Kit.ease_out(field.light)
	var ready := chat.state == "ready"
	var y := size.y - 0.5
	var tone := Haku.SUMI_SOFT if paper else Kit.GOLD
	var line := Color(Haku.LINE, 0.34) if paper else Color(Kit.GOLD, 0.34)
	draw_line(Vector2(0, y), Vector2(size.x, y), line, 1.0, true)
	if lit > 0.0:
		var bright := Haku.SUMI if paper else Kit.GOLD_HI
		draw_line(Vector2(0, y), Vector2(size.x * lit, y), Color(bright, 0.9), 1.6, true)
	_bubble(Vector2(10.5, size.y - LINE * 0.5 - 1.0),
		Color(tone.lerp(Haku.SUMI if paper else Kit.GOLD_HI, lit), (0.8 + 0.2 * lit) if ready else 0.4))

## A speech bubble: a round-cornered outline with its tail at the lower left, three dots inside.
func _bubble(at: Vector2, tone: Color) -> void:
	var box := Rect2(-9.5, -8.0, 19.0, 13.5)
	var r := 4.5
	var points := PackedVector2Array()
	for corner: Array in [[Vector2(box.end.x - r, box.position.y + r), -PI * 0.5], [box.end - Vector2(r, r), 0.0],
			[Vector2(box.position.x + r, box.end.y - r), PI * 0.5], [box.position + Vector2(r, r), PI]]:
		if corner[1] == PI * 0.5:
			points.append_array([at + Vector2(0.5, box.end.y), at + Vector2(-4.5, box.end.y + 4.5), at + Vector2(-4.5, box.end.y)])
		for i in range(6):
			points.append(at + Vector2(corner[0]) + Vector2.from_angle(float(corner[1]) + PI * 0.1 * i) * r)
	draw_polyline(Kit.closed(points), tone, 1.5, true)
	for i in range(3):
		draw_circle(at + Vector2(-4.2 + 4.2 * i, box.get_center().y), 1.2, tone, true, -1, true)

# --- Blocking ------------------------------------------------------------------------------------

func _ask_block(row: Dictionary) -> void:
	if app.system.blocking():
		return
	app.system.open_dialog({"id": "chat_block", "heading": "屏蔽「%s」？" % row.name, "focus": 1,
		"buttons": [["chat_block_yes", "屏蔽", _block.bind(row.id, row.name)],
			["chat_cancel", "取消", app.system.close_dialog]]})

func _block(player: int, nickname: String) -> void:
	app.system.close_dialog()
	if chat.block(player, nickname) != OK:
		_message("无法保存屏蔽名单")

func _show_blocks(page := 0) -> void:
	var keys := chat.blocked.keys()
	var actions := [["chat_back", "返回", app.system.close_dialog]]
	for i in range(page * LIST_PAGE, mini(keys.size(), (page + 1) * LIST_PAGE)):
		var player: int = keys[i]
		actions.append(["chat_allow_%d" % i, "解除屏蔽　" + str(chat.blocked[player]), _block.bind(player, "")])
	if keys.size() > LIST_PAGE:
		var next := page + 1 if (page + 1) * LIST_PAGE < keys.size() else 0
		actions.append(["chat_next", "下一页", _show_blocks.bind(next)])
	app.system.open_dialog({"id": "chat_blocks", "heading": "屏蔽名单", "list": true, "buttons": actions})

# --- Parts ---------------------------------------------------------------------------------------

## A mark at the line's right end: the paper plane (send), or a figure struck through (blocks).
class Mark extends Button:
	var kind := ""
	var paper := false
	var hover := 0.0
	var ready_light := 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true

	func _ready() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
		var before := Vector2(hover, ready_light)
		hover = move_toward(hover, 1.0 if is_hovered() and not disabled else 0.0, delta * 8.0)
		ready_light = move_toward(ready_light, 0.0 if disabled else 1.0, delta * 8.0)
		if before != Vector2(hover, ready_light):
			queue_redraw()

	func _draw() -> void:
		var at := size * 0.5 - Vector2(0, 1)
		var rest := Haku.SUMI_SOFT if paper else Kit.GOLD
		var tone := rest.lerp(Haku.SHU if paper else Kit.GOLD_HI, hover)
		if kind == "send":
			tone = (Haku.SUMI_DIM if paper else Kit.GOLD).lerp(Haku.SHU if paper else Kit.GOLD_HI, maxf(hover, ready_light * 0.85))
			tone.a = lerpf(0.42, 1.0, ready_light)
			at.x += 2.0 * hover
			# Two wings folded along the middle, the lower one in shade.
			var nose := at + Vector2(9.5, 0)
			var fold := at + Vector2(-4.5, 0)
			for wing: Array in [[-8.0, 1.0], [8.0, 0.6]]:
				var shape := PackedVector2Array([at + Vector2(-8.5, wing[0]), nose, fold])
				var shade := Color(tone, tone.a * float(wing[1]))
				draw_colored_polygon(shape, shade)
				draw_polyline(Kit.closed(shape), shade, 1.0, true)
			return
		tone.a = 0.8 + 0.2 * hover
		draw_arc(at + Vector2(0, -3.5), 3.4, 0, TAU, 20, tone, 1.5, true)
		draw_arc(at + Vector2(0, 8.5), 6.4, PI * 1.08, PI * 1.92, 16, tone, 1.5, true)
		draw_line(at + Vector2(-8, -8), at + Vector2(8, 8), tone, 1.6, true)

## 新消息 over the foot of the log while the player reads back: a click goes to the newest.
class Pill extends Button:
	const CAPTION := "新消息"
	var paper := false
	var font: Font
	var hover := 0.0

	func _init() -> void:
		name = "chat_jump"
		focus_mode = Control.FOCUS_NONE
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		accessibility_name = CAPTION

	func _ready() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func fit(width: float, foot: float) -> void:
		size = Vector2(roundf(Kit.width(font, CAPTION, 14)) + 44.0, 26.0)
		position = Vector2(roundf((width - size.x) * 0.5), foot - size.y - 2.0)

	func _process(delta: float) -> void:
		var before := hover
		hover = move_toward(hover, 1.0 if is_hovered() else 0.0, delta * 8.0)
		if before != hover:
			queue_redraw()

	func _draw() -> void:
		var r := size.y * 0.5
		var points := PackedVector2Array()
		for side: Array in [[Vector2(size.x - r, r), -PI * 0.5], [Vector2(r, r), PI * 0.5]]:
			for i in range(13):
				points.append(Vector2(side[0]) + Vector2.from_angle(float(side[1]) + PI * i / 12.0) * (r - 0.5))
		var fill := (Haku.SHU if paper else Kit.CRIMSON).lerp(Haku.SHU_HI if paper else Kit.VERMILION, hover * 0.5)
		draw_colored_polygon(points, fill)
		draw_polyline(Kit.closed(points), fill, 1.0, true)
		var ink := Haku.PAPER_HI if paper else Kit.GOLD_HI
		var baseline := r + (font.get_ascent(14) - font.get_descent(14)) * 0.5
		var wide := Kit.text_aligned(self, font, CAPTION, Vector2(size.x * 0.5 - 8.0, baseline), 14, ink, 1)
		var at := Vector2(size.x * 0.5 - 8.0 + wide * 0.5 + 12.0, r)
		draw_polyline(PackedVector2Array([at + Vector2(-4, -2), at + Vector2(0, 2.5), at + Vector2(4, -2)]), ink, 1.6, true)

## Ink drifting in behind the text: soft on every side, so the page under it dissolves instead of
## being cut by a box.
class Mist extends Control:
	## Over the home screen's poster: thick in the corner, gone at the top and the right.
	var rising := false
	var ground := 0.0
	var reach := Vector2.ZERO
	var open := 0.0:
		set(value):
			open = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var strength := maxf(ground, open)
		if strength <= 0.0:
			return
		if rising:
			Kit.shade(self, Rect2(Vector2.ZERO, size), Haku.DUSK if Haku.active() else Kit.INK_900, func(u: float, v: float) -> float:
				return POSTER_DEPTH * strength * (1.0 - smoothstep(0.45, 1.0, u)) * smoothstep(0.0, 0.5, v), 24, 16)
			return
		var across := _stops(size.x, reach.x - 8.0, reach.x - 8.0)
		var down := _stops(size.y, reach.y * 1.5, reach.y)
		for j in range(down.size() - 1):
			for i in range(across.size() - 1):
				var points := PackedVector2Array()
				var colors := PackedColorArray()
				for corner: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
					var at := Vector2(across[corner.x].x, down[corner.y].x)
					var a: float = strength * across[corner.x].y * down[corner.y].y
					points.append(at)
					colors.append(Color(Kit.INK_900, a))
				draw_polygon(points, colors)

	## Places along `length` with how strong the mist is there: up over `lead`, full, down over `tail`.
	func _stops(length: float, lead: float, tail: float) -> Array[Vector2]:
		var stops: Array[Vector2] = []
		for i in range(7):
			stops.append(Vector2(lead * i / 6.0, smoothstep(0.0, 1.0, i / 6.0)))
		for i in range(7):
			stops.append(Vector2(length - tail * (1.0 - i / 6.0), smoothstep(0.0, 1.0, 1.0 - i / 6.0)))
		return stops
