extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Row = preload("res://scripts/ui/settings_row.gd")
const Cycler = preload("res://scripts/ui/option_cycler.gd")
const RowHint = preload("res://scripts/ui/row_hint.gd")
const TextField = preload("res://scripts/ui/text_field.gd")
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")
const RoomList = preload("res://scripts/ui/room_list.gd")
const Art = preload("res://scripts/ui/rank_art.gd")
const RankResult = preload("res://scripts/ui/rank_result.gd")
const Nameplate = preload("res://scripts/ui/nameplate.gd")
const OnlineCounts = preload("res://scripts/ui/online_counts.gd")
const Notices = preload("res://scripts/ui/notices.gd")
const ChatPanel = preload("res://scripts/ui/lobby_chat_panel.gd")
const Address = preload("res://scripts/net/address.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const Packets = preload("res://scripts/net/relay_protocol.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
const BotRoom = preload("res://scripts/net/bot_room.gd")
## The list, as the settings' (SettingsPanel) but from just under the header (no tabs here).
const LEFT := 40.0
const WIDTH := 1200.0
const TOP := 128.0
const ROW := 44.0
const PITCH := 48.0
const CAPTION := 32.0
const GROUP_GAP := 12.0
const VALUE := Rect2(700, 0, 480, 44)
## A row's button (创建, 加入, 复制) closes the value zone; the address field and the addresses
## run from FIELD_AT in the row to just before it.
const SIDE_BUTTON := 168.0
const SIDE_GAP := 12.0
const FIELD_AT := 300.0
const VALUE_FONT := 18
## The players' plates, P1 left and P2 right of the VS, and the first row under them.
const PLATES := Rect2(40, 112, 1200, 88)
const PLATE_WIDTH := 540.0
const UNDER_PLATES := 216.0
## 开始对战 (the host), or the guest's 等待房主开始, in the middle of the bottom line (as the stage
## screen's 开战; menu_view.foot_button()), clear of the bottom-right corner that 天梯匹配's status
## bar takes.
const START := Rect2(525, 657, 230, 54)
## 输入延迟 (GameSettings.online_delay): 自动 has the host pick it from its round trip as each
## match starts (OnlineSession.chosen_delay); else frames.
const DELAYS := [[-1, "自动"], [0, "0 帧"], [1, "1 帧"], [2, "2 帧"], [3, "3 帧"], [4, "4 帧"]]
## What it does, on its row under the mouse, the host's and the guest's (row_hint.gd).
const DELAY_HINT := "按键晚几帧生效：越少越跟手，越多画面越稳"
## The host's addresses shown, one of each kind, most useful first (Address.local_addresses()):
## two with a relay server, whose 房间类型 row needs the room.
const ADDRESS_ROWS := 3
const CODE_FONT := 26
## The way in: the room list on the left (its caption line holding 刷新 and, while it runs, 正在刷新…), 创建房间
## and 加入房间 on the right, whose rows put their values and buttons in SIDE_VALUE.
const LIST_LEFT := 40.0
const LIST_WIDTH := 740.0
const LIST_TOP := 168.0
const REFRESH := Rect2(680, 129, 100, 30)
const STATE := Rect2(452, 128, 212, 32)
const SIDE_LEFT := 820.0
const SIDE_WIDTH := 420.0
const SIDE_VALUE := Rect2(150, 0, 260, 44)
## 房间类型 turning to 密码 makes room for the password's row: what is under it moves this long.
const OPEN := 0.16
## The public chat fills the right column from under 加入房间; its foot leaves the bottom line to
## 天梯匹配's bar. 金屏雪月's painting is darkened behind it (CHAT_GROUND).
const CHAT_FOOT := 626.0
const CHAT_GAP := 18.0
const CHAT_GROUND := 0.72
## 房间类型 (GameSettings.online_locked): open to anyone, or a password of 4 to 8 digits.
const ROOM_TYPES := [[false, "公开"], [true, "密码"]]
## The most room the line on the rules' caption takes (standing_text()).
const STANDING := 420.0
## The host's 房间类型 in its room: the value, then 修改 for the password.
const ROOM_TYPE_VALUE := Rect2(700, 0, 300, 44)
var menu: Control
var app: Node
var field: Control
var chat: ChatPanel
var start: Button
var nameplate: Nameplate
var counts: OnlineCounts
var plates: Control
var _portraits: Array[Texture2D] = [null, null]
var _avatar_ids := ["", ""]
## The way in: the room list, what it is doing, 刷新, the room's name, 房间类型, the password (its
## row and field, there only for a locked room), 创建 and 加入.
var room_list: RoomList
var state_label: Label
var refresh: Button
var name_field: Control
var room_type: Control
var password_row: Control
var password_field: Control
var create: Button
var join: Button
var back: Button
## The host's 房间码 row's value, and the text it last drew.
var code_view: Control
var _code_shown := ""
var _address_port := 0
var _address_views: Array[Control] = []
## The first control of the list (where the focus goes back to when 开始对战 goes dark).
var first_row: Control
var _y: float = TOP
var _rows: int = 0
## The controls under 房间类型 where they stand for an open room, [control, y], how far down they are
## for the password's row, and the motion between the two.
var _under: Array = []
var _drop := 0.0
var _drop_tween: Tween
## In a room: the rules' caption and the line on it.
var _rules_caption: Row
var _standing: Label
var _bot_countdown: Label

class Plates extends Control:
	var room: RefCounted
	var time: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func hold_entry(delay: float) -> void:
		time = -delay

	func _process(delta: float) -> void:
		time += delta
		room.update()
		queue_redraw()

	func _draw() -> void:
		room.draw_plates(self, time)

func build(owner: Control) -> void:
	menu = owner
	app = menu.app
	menu.painted_backdrop()
	nameplate = Nameplate.new()
	nameplate.name = "OnlinePlayer"
	nameplate.app = app
	var session = app.online
	var in_room: bool = app.online_in_room()
	var heading := "自定义房间"
	if in_room:
		heading = BotRoom.TITLE if app.bot_room != null else RoomName.of(session.room_name)
	var header: Control = menu._header(heading)
	header.ink = Haku.active()
	# In a room the plates name both players: no nameplate.
	nameplate.hidden_here = in_room
	menu.add_child(nameplate)
	menu.actions["online_player"] = nameplate
	nameplate.refresh()
	counts = OnlineCounts.new()
	counts.setup(nameplate)
	menu.add_child(counts)
	back = menu.corner_back("online_back", "离开房间" if in_room else "返回主菜单",
		app.online_leave_room if in_room else app.show_home)
	var rows: Array = _build_room(session) if in_room else _build_entry()
	menu.reveal()
	if in_room:
		_link(rows, back)
	else:
		_link_entry()
	first_row = rows[0][0] if not rows.is_empty() else back
	var first: Control = first_row
	if is_instance_valid(start) and not start.disabled:
		first = start
	# A guest's room has nothing to set: nothing is lit, so a stray confirm does not leave it (Esc
	# and the corner button do).
	if not rows.is_empty():
		menu.take_focus(first)

# --- Pages ------------------------------------------------------------------------------------

## The way in: the room list on the left, 创建房间 and 加入房间 on the right. Returns [[创建]], where
## the focus starts.
func _build_entry() -> Array:
	var server: bool = not app.relay_server().is_empty()
	# The room list under its caption, 正在刷新… and 刷新 on the caption's line.
	var heading := _caption("房间列表", LIST_LEFT, LIST_WIDTH)
	heading.rule_end = STATE.position.x - LIST_LEFT - 16.0
	state_label = menu.label("", STATE, 15, Kit.PAPER_DIM, false, HORIZONTAL_ALIGNMENT_RIGHT)
	state_label.name = "online_room_state"
	if Haku.active():
		Haku.paper_label(state_label, Haku.SUMI_DIM)
	if server:
		refresh = menu.button("online_refresh", "刷新", REFRESH, func(): app.refresh_rooms(), false, false, 16)
	room_list = RoomList.new()
	room_list.build(menu, Rect2(LIST_LEFT, LIST_TOP, LIST_WIDTH, RoomList.ROWS * RoomList.PITCH), 0.05)
	room_list.on_pick = func(entry: Dictionary) -> void: app.online_pick_room(entry)
	menu.add_child(room_list)
	# 创建房间: with a relay server the room has a name in the list and may be locked with a password.
	_y = TOP
	_rows = 1
	_caption("创建房间", SIDE_LEFT, SIDE_WIDTH)
	_under.clear()
	_drop = 0.0
	if server:
		var name_row := _row("房间名称", SIDE_LEFT, SIDE_WIDTH)
		name_field = _field(name_row, "online_name", SIDE_VALUE, RoomName.DEFAULT, _room_title(), RoomName.CHARS)
		name_field.edit.focus_exited.connect(_keep_name)
		name_field.submitted.connect(func(_text: String) -> void: _keep_name())
		var locked := func(value: Variant) -> void:
			app.settings.online_locked = bool(value)
			_save()
			_room_type_shown()
		room_type = _choice("online_room_type", "房间类型", ROOM_TYPES, app.settings.online_locked, locked, SIDE_LEFT, SIDE_WIDTH, SIDE_VALUE)
		password_row = _row("房间密码", SIDE_LEFT, SIDE_WIDTH)
		password_field = _field(password_row, "online_password", SIDE_VALUE, "4–8 位数字", app.settings.online_password, Packets.PASSWORD_MAX)
		password_field.edit.focus_exited.connect(func() -> void: _keep_password(password_field.edit.text, true))
		password_field.submitted.connect(func(text: String) -> void: _keep_password(text, true))
		# What follows is laid out as for an open room, over the hidden row.
		_y -= PITCH
	create = menu.button("online_create", "创建房间", Rect2(SIDE_LEFT + SIDE_VALUE.position.x, _y + 3, SIDE_VALUE.size.x, ROW - 6), _create,
		false, false, VALUE_FONT)
	_y += PITCH + GROUP_GAP
	# 加入房间: a room code (with a relay server) or the host's address.
	var join_caption := _caption("加入房间", SIDE_LEFT, SIDE_WIDTH)
	var join_row := _row("房间码" if server else "地址", SIDE_LEFT, SIDE_WIDTH)
	field = _field(join_row, "online_address", SIDE_VALUE, "房间码或房主的地址" if server else "房主的地址，如 192.168.1.5",
		app.settings.online_address, 80)
	field.submitted.connect(func(_text: String) -> void: _join())
	join = menu.button("online_join", "加入房间", Rect2(SIDE_LEFT + SIDE_VALUE.position.x, _y + 3, SIDE_VALUE.size.x, ROW - 6), _join,
		false, false, VALUE_FONT)
	if server:
		var top := _y + ROW + CHAT_GAP
		chat = ChatPanel.new()
		menu.add_child(chat)
		chat.home = func() -> Control: return create
		chat.build(app, Rect2(SIDE_LEFT, top, SIDE_WIDTH, CHAT_FOOT - top), 0.0, 0.0 if Haku.active() else CHAT_GROUND)
		for control: Control in [create, join_caption, join_row, field, join, chat]:
			_under.append([control, control.position.y])
	_room_type_shown(false)
	rooms_changed()
	return [[create]]

## A text field in a row's value zone, its LineEdit in the menu's actions under `id`.
func _field(line: Control, id: String, zone: Rect2, placeholder: String, text: String, longest: int) -> Control:
	var node := TextField.new()
	node.name = id
	node.font = menu.catalog.body_font
	node.font_size = VALUE_FONT
	node.position = line.position + zone.position + Vector2(0, 3)
	node.size = Vector2(zone.size.x, ROW - 6)
	node.row = line
	node.edit.placeholder_text = placeholder
	node.edit.text = text
	node.edit.max_length = longest
	menu.add_child(node)
	line.watch(node.edit)
	menu.actions[id] = node.edit
	return node

## 房间类型 密码 opens the password's row under it, 公开 takes it away (the password is kept for the
## next locked room); what stands below moves down or back (`moving`, else at once).
func _room_type_shown(moving: bool = true) -> void:
	if not is_instance_valid(password_field):
		return
	var locked: bool = app.settings.online_locked
	password_field.edit.text = app.settings.online_password
	password_row.visible = locked
	password_field.visible = locked
	password_field.edit.focus_mode = Control.FOCUS_ALL if locked else Control.FOCUS_NONE
	if moving and locked:
		# It slides in as the rows did with the page.
		password_row.intro_delay = OPEN * 0.5
		password_row.intro_time = 0.0
	_link_entry()
	if _drop_tween != null:
		_drop_tween.kill()
		_drop_tween = null
	var to := PITCH if locked else 0.0
	if not moving:
		_let_down(to)
	elif _drop != to:
		_drop_tween = create.create_tween()
		_drop_tween.tween_method(_let_down, _drop, to, OPEN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _let_down(drop: float) -> void:
	_drop = drop
	for item: Array in _under:
		var control: Control = item[0]
		var y := roundf(float(item[1]) + drop)
		if control == chat:
			chat.reach_to(y)
		else:
			control.position.y = y

func _room_title() -> String:
	return RoomName.of(app.settings.online_room_name)

## Keeps the room's name as typed: nothing typed, or the name it has by itself, leaves it without one
## of its own. Returns whether it can be one (one that cannot is said, and kept in the field to fix).
func _keep_name() -> bool:
	if not is_instance_valid(name_field):
		return true
	var typed: String = name_field.edit.text
	var title := RoomName.clean(typed)
	if title.is_empty() and not typed.strip_edges().is_empty():
		app.say("房间名称含有不能用的字符", true)
		return false
	if title == RoomName.DEFAULT:
		title = ""
	if title != app.settings.online_room_name:
		app.settings.online_room_name = title
		_save()
	if name_field.edit.text != _room_title():
		name_field.edit.text = _room_title()
	return true

## Keeps the password typed (4 to 8 digits; one that is not is said, and kept in the field to fix).
## Returns whether it is one.
func _keep_password(text: String, quiet_when_empty: bool) -> bool:
	var digits := Packets.password_digits(text)
	if digits.is_empty():
		if not (quiet_when_empty and text.strip_edges().is_empty()):
			app.say("房间密码是 4–8 位数字", true)
		return false
	if digits != app.settings.online_password:
		app.settings.online_password = digits
		_save()
	if is_instance_valid(password_field) and password_field.edit.text != digits:
		password_field.edit.text = digits
	return true

## 创建房间: with the name as typed; a locked room needs its password first.
func _create() -> void:
	if not _keep_name():
		name_field.start_typing()
		return
	if is_instance_valid(password_field) and app.settings.online_locked and not _keep_password(password_field.edit.text, false):
		password_field.start_typing()
		return
	app.online_create()

## The room list changed (main.refresh_rooms()): its rows, 正在刷新… on its caption line and what it
## says while it has no rooms. How many there are stands top right (online_counts.gd).
func rooms_changed() -> void:
	if not is_instance_valid(room_list):
		return
	room_list.message = rooms_message()
	room_list.set_rooms(app.rooms)
	if is_instance_valid(state_label):
		state_label.text = "正在刷新…" if app.rooms_loading() else ""
	_link_entry()

## What the list says with no rooms: why there are none, or that the server has none.
func rooms_message() -> String:
	if app.relay_server().is_empty():
		return "没有可用的服务器，可以输入房主的地址加入"
	match app.rooms_state:
		"ok":
			return "暂时没有房间"
		"", "loading":
			return "正在读取房间…"
		"server_version":
			return "服务器版本不同，请更新游戏"
		"too_many":
			return "刷新太频繁，请稍后再试"
	return "无法连接服务器"

func _build_room(session: Node) -> Array:
	var rows: Array = []
	plates = Plates.new()
	plates.name = "OnlinePlates"
	if app.bot_room != null:
		plates.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plates.room = self
	plates.position = PLATES.position
	plates.size = PLATES.size
	menu.add_child(plates)
	_y = UNDER_PLATES
	var bot: BotRoom = app.bot_room
	var host: bool = session != null and session.is_host()
	if host:
		# With a relay server the room code comes first: the way in from anywhere.
		_caption("加入方式" if session.relay != null else "房间地址")
		if session.relay != null:
			var code_row := _row("房间码")
			code_view = _code_value(code_row)
			rows.append([_side_button(code_row, "online_copy_code", "复制", _copy_code)])
		var found := Address.local_addresses()
		_address_port = session.link.local_port() if session.link.has_method("local_port") else Protocol.PORT
		_address_views.clear()
		if found.is_empty():
			_value_text(_row("你的地址"), "未找到可用的网络地址", true)
		for i in range(mini(found.size(), ADDRESS_ROWS - (1 if session.relay != null else 0))):
			var entry: Dictionary = found[i]
			var line := _row(Address.KIND_NAMES[entry.kind])
			_address_views.append(_value_text(line, Address.shown(entry.kind, entry.address)))
			var whole := Address.compact(entry.address)
			rows.append([_side_button(line, "online_copy_%d" % i, "复制", func(): _copy(Address.text(whole, _address_port)))])
		_y += GROUP_GAP
	# The rules arrive with the host's welcome (a guest comes to this page with them).
	if bot != null or host or session.state == "joined":
		_rules_caption = _caption("规则")
		_standing = menu.label("", Rect2(_rules_caption.position + Vector2(WIDTH - STANDING, 0), Vector2(STANDING - 18.0, CAPTION)), 15, Kit.PAPER_DIM,
			false, HORIZONTAL_ALIGNMENT_RIGHT)
		_standing.name = "online_standing"
		if Haku.active():
			Haku.paper_label(_standing, Haku.SUMI_SOFT)
		if bot != null:
			rows.append([_choice("match_format", "对战形式", SettingsPanel.RULES[0][2], bot.rules.match_format,
				func(value: Variant) -> void: bot.rules.match_format = value)])
			rows.append([_choice("bot_level", "AI 难度", [[1, "简单"], [2, "普通"], [3, "困难"]], bot.rules.level,
				func(value: Variant) -> void: bot.rules.level = value)])
			_shown_rule("cpu_pick", "AI 选人", SettingsPanel.RULES[1][2], "random")
			_shown_rule("stage_pick", "场景选择", SettingsPanel.RULES[2][2], "random")
			_bot_countdown = menu.label("", Rect2(440, 617, 400, 30), 16, Haku.SHU if Haku.active() else Kit.GOLD_HI,
				false, HORIZONTAL_ALIGNMENT_CENTER)
		for rule: Array in ([] if bot != null else room_rules()):
			var name: String = rule[0]
			var option: Control
			if host:
				option = _choice(name, rule[1], rule[2], session.rules.get(name), func(value: Variant) -> void:
					app.settings.set(rule[3], value)
					_save()
					app.online_rules_changed())
				rows.append([option])
			else:
				option = _shown_rule(name, rule[1], rule[2], session.rules.get(name))
			if name == "online_delay":
				_hint(option, DELAY_HINT)
		if host and session.relay != null:
			# 修改 after 房间类型 going down (the value takes left and right).
			rows.append_array(_room_type_rows())
	if host or bot != null:
		start = menu.button("online_start", "开始对战", START, func(): app.online_start(), false, true, 23)
		start.main_action = true
		start.disabled = bot.state != "held" if bot != null else session.state != "joined"
		rows.append([start])
	else:
		var waiting: Label = menu.label("", START.grow_individual(200, 0, 200, 0), 17, Kit.PAPER_DIM, false, HORIZONTAL_ALIGNMENT_CENTER)
		waiting.name = "online_waiting"
		if Haku.active():
			Haku.paper_label(waiting, Haku.SUMI_DIM)
	update()
	return rows

## Per frame from the plates: 开始对战 only with a guest in the room (taking the focus as the guest
## arrives); the guest's line at the bottom says what it waits for.
func update() -> void:
	var session = app.online
	if session == null and app.bot_room == null:
		return
	if is_instance_valid(_standing) and _standing.text != standing_text():
		_standing.text = standing_text()
		_rules_caption.rule_end = -1.0 if _standing.text.is_empty() \
			else WIDTH - 18.0 - Kit.width(menu.catalog.body_font, _standing.text, 15) - 16.0
		_rules_caption.queue_redraw()
	if is_instance_valid(_bot_countdown):
		if app.bot_room == null:
			return
		var left: int = app.bot_room.seconds_left(Time.get_ticks_msec())
		start.disabled = app.bot_room.state != "held"
		_bot_countdown.text = "请在 %d 秒内开始对战" % left if not start.disabled and left > 0 and left <= 10 else ""
		return
	if is_instance_valid(start):
		var ready: bool = session.state == "joined"
		if start.disabled == ready:
			var held := start.has_focus()
			start.disabled = not ready
			if ready:
				menu.take_focus(start)
			elif held and is_instance_valid(first_row):
				menu.take_focus(first_row)
	if is_instance_valid(code_view) and code_text() != _code_shown:
		code_view.queue_redraw()
	if not _address_views.is_empty() and session.is_host() and session.link.has_method("local_port") and _address_port != session.link.local_port():
		_address_port = session.link.local_port()
		for node in _address_views:
			if is_instance_valid(node):
				node.queue_redraw()
	var waiting: Label = menu.get_node_or_null("online_waiting")
	if waiting != null:
		# While joining, the host's plate says so.
		var text := "等待房主开始" if session.state == "joined" else ""
		if waiting.text != text:
			waiting.text = text

## How the two in the room stand on the ladder today: how many more of their matches count ("" when
## none can, or while the server has not said).
func standing_text() -> String:
	if app.bot_room != null:
		return BotRoom.UNRANKED
	var standing: Dictionary = app.ranked.standing
	if app.online == null or app.online.state != "joined" or standing.is_empty():
		return ""
	if standing.left > 0:
		return "今日还有 %d 场计入天梯" % standing.left
	return RankResult.DONE_TODAY if standing.reason == "limit" else ""

## The host's 房间类型 in its room: 公开, or 密码 with the password after it, and 修改 to change
## the password; the relay server hears of each change at once (main.online_room_changed()).
## Returns them as two rows of the focus, [[房间类型], [修改]].
func _room_type_rows() -> Array:
	var change := func(value: Variant) -> void:
		if bool(value) and Packets.password_digits(app.settings.online_password).is_empty():
			# No password yet: it is asked for first (the room stays open if none is given).
			app.ask_room_password()
			return
		app.settings.online_locked = bool(value)
		_save()
		app.online_room_changed()
		refresh_room_type()
	room_type = _choice("online_room_type", "房间类型", _room_types(), not app.room_password().is_empty(), change, LEFT, WIDTH,
		ROOM_TYPE_VALUE)
	var edit := _side_button(room_type.row, "online_password_edit", "修改", func(): app.ask_room_password())
	return [[room_type], [edit]]

## 房间类型's items in a room: 密码 says the password the room has.
func _room_types() -> Array:
	var password: String = Packets.password_digits(app.settings.online_password)
	return [[false, "公开"], [true, "密码 · " + password if not password.is_empty() else "密码"]]

## The host's 房间类型 row after a change elsewhere (a password set, its dialog cancelled).
func refresh_room_type() -> void:
	if not is_instance_valid(room_type) or app.online == null:
		return
	room_type.clear()
	for item: Array in _room_types():
		room_type.add_item(item[1])
		room_type.set_item_metadata(room_type.item_count - 1, item[0])
	room_type.select(0 if app.room_password().is_empty() else 1)

## The guest's rule rows follow the host's changes.
func refresh_rules() -> void:
	var session = app.online
	if session == null or session.is_host():
		return
	for rule: Array in room_rules():
		var option: Control = menu.get_node_or_null(NodePath(rule[0]))
		if option != null:
			option.clear()
			option.add_item(_rule_label(rule[2], session.rules.get(rule[0])))

# --- Rows -------------------------------------------------------------------------------------

## The room's rules as rows, [rule, label, [[value, label], …], field]: 对战形式 as in the settings
## (the AI picks nobody here), 场景选择 with every stage by name after 随机, and 输入延迟. `field` is the
## GameSettings one the host's value comes from (main.online_rules).
func room_rules() -> Array:
	var stages: Array = [["random", "随机"]]
	for id: String in app.catalog.stages:
		stages.append([id, app.catalog.stages[id].display_name])
	return [["match_format", "对战形式", SettingsPanel.RULES[0][2], "match_format"], ["stage_pick", "场景选择", stages, "online_stage"],
		["online_delay", "输入延迟", DELAYS, "online_delay"]]

func _caption(text: String, x: float = LEFT, width: float = WIDTH) -> Row:
	var line := Row.new()
	line.caption = true
	line.text = text
	line.font = menu.catalog.title_font
	line.font_size = 16
	line.position = Vector2(x, _y)
	line.size = Vector2(width, CAPTION)
	line.intro_delay = mini(_rows, 10) * 0.025
	menu.add_child(line)
	_rows += 1
	_y += CAPTION
	return line

func _row(text: String, x: float = LEFT, width: float = WIDTH) -> Control:
	var line := Row.new()
	line.text = text
	line.font = menu.catalog.title_font
	line.position = Vector2(x, _y)
	line.size = Vector2(width, ROW)
	line.intro_delay = mini(_rows, 10) * 0.025
	menu.add_child(line)
	_rows += 1
	_y += PITCH
	return line

## A row whose value is one of `items` ([value, label]); `changed` gets the chosen value.
func _choice(id: String, text: String, items: Array, current: Variant, changed: Callable, x: float = LEFT, width: float = WIDTH,
		zone: Rect2 = VALUE) -> Control:
	var line := _row(text, x, width)
	var option := Cycler.new()
	option.name = id
	option.font = menu.catalog.title_font
	option.position = line.position
	option.size = line.size
	option.value_rect = zone
	var values: Array = []
	for item: Array in items:
		option.add_item(item[1])
		option.set_item_metadata(option.item_count - 1, item[0])
		values.append(item[0])
	option.select(maxi(0, values.find(current)))
	option.item_selected.connect(func(index: int) -> void: changed.call(option.get_item_metadata(index)))
	menu.add_child(option)
	menu.actions[id] = option
	line.watch(option)
	return option

## `text` on the row of `option` while the mouse is over it.
func _hint(option: Control, text: String) -> void:
	var hint := RowHint.new()
	hint.lay(option.row, option, text, menu.catalog.body_font)
	menu.add_child(hint)

## A rule the guest only sees: the host's value, with nothing to change or focus.
func _shown_rule(id: String, text: String, items: Array, current: Variant) -> Control:
	var line := _row(text)
	var option := Cycler.new()
	option.name = id
	option.font = menu.catalog.title_font
	option.position = line.position
	option.size = line.size
	option.value_rect = VALUE
	option.focus_mode = Control.FOCUS_NONE
	option.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option.add_item(_rule_label(items, current))
	menu.add_child(option)
	line.watch(option)
	return option

static func _rule_label(items: Array, current: Variant) -> String:
	for item: Array in items:
		if item[0] == current:
			return item[1]
	return "—"

## 创建, 加入 and 复制: a button closing the row's value zone.
func _side_button(line: Control, id: String, text: String, callback: Callable) -> Button:
	var node: Button = menu.button(id, text, Rect2(line.position + Vector2(VALUE.end.x - SIDE_BUTTON, 3), Vector2(SIDE_BUTTON, ROW - 6)),
		callback, false, false, VALUE_FONT)
	line.watch(node)
	return node

## What the 房间码 row says: the code ("384 162"), or why there is none yet.
func code_text() -> String:
	var session = app.online
	if session == null or session.relay == null:
		return ""
	var relay = session.relay
	if relay.phase == "ready" or (relay.phase == "offline" and relay.code >= 0 and relay.error.is_empty()):
		return "%03d %03d" % [relay.code / 1000, relay.code % 1000]
	if relay.phase in ["offline", "failed"]:
		return {"server_version": "服务器版本不同", "busy": "服务器繁忙"}.get(relay.error, "无法连接服务器")
	return "正在获取…"

## The 房间码 row's value: the code large in the numeric face, or (dimmed) why there is none.
func _code_value(line: Control) -> Control:
	var node: Control = menu.paint(Rect2(line.position + Vector2(FIELD_AT, 0), Vector2(VALUE.end.x - SIDE_BUTTON - SIDE_GAP - FIELD_AT, ROW)),
		func(canvas: Control) -> void:
			var e: float = line.enter()
			_code_shown = code_text()
			if e <= 0.0:
				return
			canvas.draw_set_transform(Vector2(line.slide(), 0))
			var ready: bool = app.online != null and app.online.relay != null and app.online.relay.phase == "ready"
			var font: Font = menu.catalog.numeric_font if ready else menu.catalog.body_font
			var size := CODE_FONT if ready else VALUE_FONT
			var baseline := (ROW + font.get_ascent(size) - font.get_descent(size)) * 0.5
			if Haku.active():
				Kit.text(canvas, font, _code_shown, Vector2(TextField.PAD, baseline), size, Color(Haku.SUMI if ready else Haku.SUMI_DIM, e))
			else:
				Kit.text(canvas, font, _code_shown, Vector2(TextField.PAD, baseline), size, Color(Kit.GOLD_HI if ready else Kit.PAPER_DIM, e), 3))
	line.watch(node)
	return node

## Text in the row's value zone (an address), sliding in and fading with the row.
func _value_text(line: Control, address: String, dim: bool = false) -> Control:
	var font: Font = menu.catalog.body_font
	var node: Control = menu.paint(Rect2(line.position + Vector2(FIELD_AT, 0), Vector2(VALUE.end.x - SIDE_BUTTON - SIDE_GAP - FIELD_AT, ROW)),
		func(canvas: Control) -> void:
			var value := address if dim else Address.text(address, _address_port)
			var e: float = line.enter()
			if e <= 0.0:
				return
			canvas.draw_set_transform(Vector2(line.slide(), 0))
			var baseline := (ROW + font.get_ascent(VALUE_FONT) - font.get_descent(VALUE_FONT)) * 0.5
			if Haku.active():
				Kit.text(canvas, font, value, Vector2(TextField.PAD, baseline), VALUE_FONT, Color(Haku.SUMI_DIM if dim else Haku.SUMI_SOFT, e))
			else:
				Kit.text(canvas, font, value, Vector2(TextField.PAD, baseline), VALUE_FONT, Color(Kit.PAPER_DIM if dim else Kit.PAPER, e), 3))
	line.watch(node)
	return node

## Focus: down the rows (left and right within one, a cycler keeping ←/→ for its value), on to
## the corner icon and round to the top; up from the first row reaches it too. Tab / Shift+Tab walk
## everything in reading order, the corner icon first.
func _link(rows: Array, back: Button) -> void:
	menu.hook_controls()
	var ring: Array[Control] = [back]
	for cells: Array in rows:
		for cell: Control in cells:
			ring.append(cell)
	for i in range(ring.size()):
		ring[i].focus_previous = ring[i].get_path_to(ring[posmod(i - 1, ring.size())])
		ring[i].focus_next = ring[i].get_path_to(ring[(i + 1) % ring.size()])
	for r in range(rows.size()):
		var cells: Array = rows[r]
		for c in range(cells.size()):
			var cell: Control = cells[c]
			var above: Control = back if r == 0 else rows[r - 1][mini(c, rows[r - 1].size() - 1)]
			var below: Control = back if r == rows.size() - 1 else rows[r + 1][mini(c, rows[r + 1].size() - 1)]
			cell.focus_neighbor_top = cell.get_path_to(above)
			cell.focus_neighbor_bottom = cell.get_path_to(below)
			cell.focus_neighbor_left = cell.get_path_to(cells[maxi(c - 1, 0)])
			cell.focus_neighbor_right = cell.get_path_to(cells[mini(c + 1, cells.size() - 1)])
	var top: Control = rows[0][0] if not rows.is_empty() else back
	var bottom: Control = rows[rows.size() - 1][0] if not rows.is_empty() else back
	back.focus_neighbor_top = back.get_path_to(bottom)
	back.focus_neighbor_bottom = back.get_path_to(top)
	back.focus_neighbor_left = back.get_path_to(back)
	back.focus_neighbor_right = back.get_path_to(back)

## The way in's focus, again whenever the list changes: 刷新 and the rooms on the left (the list
## moves through its own rows), 创建房间 and 加入房间 down the right, left and right between the
## columns at the nearest height, the corner icon above both (and round from under them). Tab /
## Shift+Tab walk it all, the corner icon first.
func _link_entry() -> void:
	if not is_instance_valid(room_list) or not is_instance_valid(back):
		return
	menu.hook_controls()
	var side: Array[Control] = []
	for control: Control in [name_field.edit if is_instance_valid(name_field) else null, room_type, password_field.edit if is_instance_valid(password_field) else null, create,
			field.edit if is_instance_valid(field) else null, join]:
		if is_instance_valid(control) and control.focus_mode != Control.FOCUS_NONE:
			side.append(control)
	var rooms: Array[Control] = []
	for i in range(room_list.shown()):
		rooms.append(room_list.slots[i])
	var head: Control = refresh if is_instance_valid(refresh) else null
	var ring: Array[Control] = [back]
	if head != null:
		ring.append(head)
	ring.append_array(rooms)
	ring.append_array(side)
	for i in range(ring.size()):
		ring[i].focus_previous = ring[i].get_path_to(ring[posmod(i - 1, ring.size())])
		ring[i].focus_next = ring[i].get_path_to(ring[(i + 1) % ring.size()])
	for k in range(side.size()):
		var control := side[k]
		control.focus_neighbor_top = control.get_path_to(side[k - 1] if k > 0 else back)
		control.focus_neighbor_bottom = control.get_path_to(side[k + 1] if k < side.size() - 1 else back)
		var left: Control = room_list.slot_near(control.global_position.y + control.size.y * 0.5)
		if left == null:
			left = head if head != null else control
		control.focus_neighbor_left = control.get_path_to(left)
		control.focus_neighbor_right = control.get_path_to(control)
	if head != null:
		head.focus_neighbor_top = head.get_path_to(back)
		head.focus_neighbor_bottom = head.get_path_to(rooms[0] if not rooms.is_empty() else back)
		head.focus_neighbor_left = head.get_path_to(head)
		head.focus_neighbor_right = head.get_path_to(side[0] if not side.is_empty() else head)
	var above: Control = rooms[rooms.size() - 1] if not rooms.is_empty() else (head if head != null else side[side.size() - 1])
	back.focus_neighbor_top = back.get_path_to(above)
	back.focus_neighbor_bottom = back.get_path_to(head if head != null else side[0])
	back.focus_neighbor_left = back.get_path_to(back)
	back.focus_neighbor_right = back.get_path_to(side[side.size() - 1] if not side.is_empty() else back)
	room_list.on_top = func() -> Control: return head if head != null else back
	room_list.on_bottom = func() -> Control: return back
	room_list.on_right = func(y: float) -> Control: return _nearest(side, y)

## The control of `controls` whose middle is nearest `y` on screen.
static func _nearest(controls: Array[Control], y: float) -> Control:
	var best: Control = null
	var distance := INF
	for control in controls:
		if not is_instance_valid(control):
			continue
		var gap := absf(control.global_position.y + control.size.y * 0.5 - y)
		if gap < distance:
			distance = gap
			best = control
	return best

# --- Actions ----------------------------------------------------------------------------------

func _join() -> void:
	if is_instance_valid(field):
		app.online_join(field.edit.text)

func _copy(value: String) -> void:
	DisplayServer.clipboard_set(value)
	app.say("已复制地址", false, Notices.BRIEF)

## 复制 on the 房间码 row: the six digits, once the server has given them.
func _copy_code() -> void:
	var session = app.online
	if session == null or session.relay == null or session.relay.phase != "ready":
		app.say("还没有房间码", true)
		return
	DisplayServer.clipboard_set("%06d" % session.relay.code)
	app.say("已复制房间码", false, Notices.BRIEF)

func _save() -> void:
	if app.settings.save_config() == OK:
		app.say("已保存", false, Notices.BRIEF)
	else:
		app.say(app.settings.last_error, true)

# --- Plates -----------------------------------------------------------------------------------

func draw_plates(canvas: Control, time: float) -> void:
	var enter := Kit.ease_out(time / 0.32)
	if enter <= 0.0:
		return
	var session = app.online
	if session == null and app.bot_room == null:
		return
	for slot in range(2):
		var rect := Rect2(0.0 if slot == 0 else canvas.size.x - PLATE_WIDTH, 0.0, PLATE_WIDTH, canvas.size.y)
		rect.position.x += (-18.0 if slot == 0 else 18.0) * (1.0 - enter)
		_draw_plate(canvas, rect, slot, session, enter, time)
	var mid := canvas.size * 0.5
	var font: Font = menu.catalog.display_font
	if Haku.active():
		Kit.text_aligned(canvas, font, "VS", Vector2(mid.x, mid.y + 15), 42, Color(Haku.SHU, enter), 1)
	else:
		Kit.rule_out(canvas, Vector2(mid.x - 52, mid.y), Vector2(mid.x - 30, mid.y), Color(Kit.GOLD, 0.6 * enter))
		Kit.rule_out(canvas, Vector2(mid.x + 52, mid.y), Vector2(mid.x + 30, mid.y), Color(Kit.GOLD, 0.6 * enter))
		Kit.text_aligned(canvas, font, "VS", Vector2(mid.x, mid.y + 15), 42, Color(Kit.GOLD_HI, enter), 1, 5)

func _draw_plate(canvas: Control, rect: Rect2, slot: int, session: Node, enter: float, time: float) -> void:
	var bot: bool = app.bot_room != null
	var local: bool = slot == 0 if bot else session.local_slot == slot
	var here: bool = bot or local or session.state == "joined"
	var paper := Haku.active()
	var right := slot == 1
	var alpha := enter * (1.0 if here else 0.55)
	if paper:
		canvas.draw_rect(rect, Color(Haku.SUMI, (0.05 if here else 0.025) * enter))
		var y := rect.end.y - 1.0
		canvas.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(Haku.LINE, 0.5 * alpha), 1.5, true)
	else:
		var shape := Kit.chamfer(rect, 12, 5)
		Kit.gradient_fill(canvas, shape, Color(Kit.INK_700, (0.86 if here else 0.5) * enter), Color(Kit.INK_900, (0.9 if here else 0.55) * enter))
		Kit.frame(canvas, shape, Kit.GOLD, (0.75 if here else 0.3) * enter, 1.5, 1.0)
	var tone: Color = (Haku.P1 if slot == 0 else Haku.P2) if paper else Kit.player_color(slot)
	var chip := Rect2(rect.end.x - 26 - 56 if right else rect.position.x + 26, rect.position.y + 20, 56, 24)
	Kit.side_tag(canvas, menu.catalog.numeric_font, chip, "AI" if bot and right else "P%d" % [slot + 1], slot, 16, alpha)
	var align := 2 if right else 0
	var x := chip.position.x - 18 if right else chip.end.x + 18
	var role := "房主" if slot == 0 else "加入方"
	var ink: Color = Haku.SUMI if paper else Kit.PAPER
	var nickname: String = app.player_name(slot) if here else ""
	if here:
		var avatar: String = app.profile.avatar if local else ("bot" if bot else session.peer_avatar)
		if _portraits[slot] == null or _avatar_ids[slot] != avatar:
			_avatar_ids[slot] = avatar
			_portraits[slot] = RoomList.BOT_FACE if bot and right else Art.face(avatar)
		var face_rect := Rect2(x - 56 if right else x, rect.position.y + 16, 56, 56)
		Art.portrait(canvas, _portraits[slot], face_rect, Color(tone, alpha))
		x += -72 if right else 72
	var title := nickname if not nickname.is_empty() else role
	var font_size := Kit.fitted(menu.catalog.title_font, title, 26, PLATE_WIDTH - 196)
	Kit.text_aligned(canvas, menu.catalog.title_font, title, Vector2(x, rect.position.y + 42), font_size,
		Color(ink, alpha), align, 0 if paper else 4)
	var line := ""
	var color: Color = Haku.SUMI_DIM if paper else Kit.PAPER_DIM
	if local:
		line = "你"
		color = Haku.SHU if paper else Kit.GOLD_HI
	elif bot:
		line = "房主 · AI"
	elif session.state == "joined":
		# Whether the packets go straight between the two or through the relay server (a room
		# joined by its address has none: straight).
		line = "中转" if session.path() == "relay" else "直连"
	else:
		# Only the host sees an empty seat: a guest comes to the room page once it is in.
		line = "等待加入" + ".".repeat(1 + int(time * 2.5) % 3)
	if not bot and not nickname.is_empty():
		line = role + " · " + line
	Kit.text_aligned(canvas, menu.catalog.body_font, line, Vector2(x, rect.position.y + 72), 16, Color(color, alpha), align, 0 if paper else 3)
