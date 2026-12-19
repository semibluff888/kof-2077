extends RefCounted
const Router = preload("res://scripts/input_router.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const Buses = preload("res://scripts/audio_buses.gd")
const Row = preload("res://scripts/ui/settings_row.gd")
const Cycler = preload("res://scripts/ui/option_cycler.gd")
const Level = preload("res://scripts/ui/level_slider.gd")
const Notices = preload("res://scripts/ui/notices.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const PosterPreview = preload("res://scripts/ui/poster_preview.gd")
const ACTION_HINTS := ["左移", "右移", "蹲 / 防", "跳跃", "A 轻攻击", "B 轻体术", "C 重攻击", "D 重体术"]
## Key table rows top to bottom (keymap indices): jump, crouch, left, right, then A to D.
const KEY_ROWS := [3, 2, 0, 1, 4, 5, 6, 7]
const PAGES := [["settings_tab_battle", "对战", "battle"], ["settings_tab_display", "画面", "display"], ["settings_tab_sound", "声音", "sound"],
	["settings_tab_keys", "按键", "keys"]]
## 对战 rows: the GameSettings field (also the row's id), its label and its choices as [value, label].
const RULES := [["match_format", "对战形式", [["team", "三人组队"], ["solo", "一对一"]]],
	["cpu_pick", "AI 选人", [["random", "随机"], ["manual", "玩家指定"]]],
	["stage_pick", "场景选择", [["random", "随机"], ["manual", "玩家选择"]]]]
const SWITCH := [[false, "关"], [true, "开"]]
const UI_STYLES := [["kinbyobu", "玄漆描金"], ["hakuboku", "圣典彩绘"]]
## 主界面海报 (GameSettings.home_poster, home_screen.gd), in GameSettings.HOME_POSTERS order: the snowy
## station, the ensemble at dawn.
const HOME_POSTERS := [["snow", "风雪夜归"], ["dawn", "长夜将明"]]
## 显示模式 (GameSettings.display_mode), in GameSettings.DISPLAY_MODES order.
const DISPLAY_MODES := [["windowed", "窗口"], ["fullscreen", "全屏"]]
## The foot on the home screen: the version's line, on the list's left edge and the screens' bottom
## line (menu_view.FOOT_LINE).
const VERSION := "版本 %s"
const VERSION_AT := Rect2(56, 670, 300, 28)
## Level id, label and the GameSettings field it edits.
const LEVELS := [["audio_volume", "主音量", "volume"], ["music_volume", "音乐", "music_volume"], ["sfx_volume", "音效", "sfx_volume"], ["voice_volume", "语音", "voice_volume"]]
## Music row id, label and the music scene it chooses for.
const MUSIC_ROWS := [["music_title", "主界面", "title"], ["music_select", "选人", "select"], ["music_battle", "战斗", "battle"]]
## The list: rows span the content width under the tabs, each group under a caption.
const LEFT := 40.0
const WIDTH := 1200.0
const TOP := 162.0
const ROW := 44.0
const PITCH := 48.0
const CAPTION := 32.0
const GROUP_GAP := 16.0
## Inside a row: the value zone (cycler chevrons, slider bar and number) and, on the key
## table, the P1 and P2 columns.
const VALUE := Rect2(700, 0, 480, 44)
const COLUMNS := [Rect2(700, 0, 232, 40), Rect2(948, 0, 232, 40)]
const KEY_ROW := 40.0
const KEY_PITCH := 44.0
var app: Node
var menu: Control
var page: String = "battle"
var waiting_player: int = -1
## The 界面风格 the screen was built in (_restyle() rebuilds it once that changes).
var built_look: String = ""
var waiting_action: int = -1
var key_buttons: Dictionary = {}
var control_options: Array = []
var tabs: Array[Button] = []
## What closes the list under its last row: the way back, or on the home screen 检查更新.
var last: Button
## Layout cursor and row count while a page is built.
var _y: float = TOP
var _rows: int = 0

## Header, tabs, status and back are built once; switching tabs swaps only the page.
func build(owner: Control, shown: String = "battle") -> void:
	menu = owner
	app = menu.app
	built_look = SelectStyle.current
	menu.painted_backdrop()
	# The same corner icon as the guide's: back to the screen the page opened over.
	last = menu.page_top("游戏设置", "settings_back", app.close_settings)
	var strip: Control = menu.tab_strip(PAGES.map(func(entry: Array) -> Array:
		var target: String = entry[2]
		return [entry[0], entry[1], func(): _switch(target)]))
	tabs.assign(strip.tabs)
	if last == null:
		last = _foot()
	var rows := _show(shown if shown in ["battle", "display", "sound", "keys"] else "battle")
	menu.reveal()
	rows[0][0].grab_focus()
	_link(rows)

func _foot() -> Button:
	var paper := Haku.active()
	var version: Label = menu.label(VERSION % menu.version_text(), VERSION_AT, 16, Haku.SUMI_DIM if paper else Color(Kit.PAPER_DIM, 0.9))
	version.name = "Version"
	if paper:
		Haku.paper_label(version, Haku.SUMI_DIM)
	var wide := ceilf(version.get_theme_font("font").get_string_size(version.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	version.size.x = wide
	return menu.button("update", "检查更新", Rect2(VERSION_AT.position.x + wide + 28.0, VERSION_AT.get_center().y - 19.0, 150, 38),
		app.check_updates, false, false, 16)

func _switch(target: String) -> void:
	if target != page:
		_link(_show(target))
	menu.actions["settings_tab_" + target].grab_focus()

## Rebuilds the tab layer for `shown`; returns its focusable controls row by row (one per
## row, or a cell per column on the key table).
func _show(shown: String) -> Array:
	_cancel_listen()
	page = shown
	menu.settings_page = shown
	key_buttons.clear()
	control_options.clear()
	for i in range(tabs.size()):
		tabs[i].selected = PAGES[i][2] == page
		tabs[i].queue_redraw()
	_y = TOP
	_rows = 0
	var builder: Callable = {"battle": _build_battle, "display": _build_display, "sound": _build_sound, "keys": _build_keys}[page]
	return menu.show_tab(builder)

## Focus: down from the tabs into the list, up and down along it (within a column on the key
## table, ←/→ between the columns), on to the corner's 返回 (or the foot's 检查更新) and round to the
## open tab; up from the tabs reaches it too. Tab / Shift+Tab walk everything in reading order.
func _link(rows: Array) -> void:
	menu.hook_controls()
	var current: Control = tabs[maxi(0, PAGES.map(func(entry: Array) -> String: return entry[2]).find(page))]
	var footed := last.name == "update"
	var ring: Array[Control] = []
	if not footed:
		ring.append(last)
	ring.append_array(tabs)
	for cells: Array in rows:
		for cell: Control in cells:
			ring.append(cell)
	if footed:
		ring.append(last)
	for i in range(ring.size()):
		ring[i].focus_previous = ring[i].get_path_to(ring[posmod(i - 1, ring.size())])
		ring[i].focus_next = ring[i].get_path_to(ring[(i + 1) % ring.size()])
	for tab in tabs:
		_set_vertical(tab, last, rows[0][0])
	for r in range(rows.size()):
		var cells: Array = rows[r]
		for c in range(cells.size()):
			var cell: Control = cells[c]
			var above: Control = current if r == 0 else rows[r - 1][mini(c, rows[r - 1].size() - 1)]
			var below: Control = last if r == rows.size() - 1 else rows[r + 1][mini(c, rows[r + 1].size() - 1)]
			_set_vertical(cell, above, below)
			# Cells with a value of their own take ←/→; keycaps move across the row, and a button
			# alone on its row (恢复默认 on 对战) stays.
			cell.focus_neighbor_left = cell.get_path_to(cells[maxi(c - 1, 0)])
			cell.focus_neighbor_right = cell.get_path_to(cells[mini(c + 1, cells.size() - 1)])
	_set_vertical(last, rows[rows.size() - 1][0], current)
	last.focus_neighbor_left = last.get_path_to(last)
	last.focus_neighbor_right = last.get_path_to(last)

func _set_vertical(node: Control, above: Control, below: Control) -> void:
	node.focus_neighbor_top = node.get_path_to(above)
	node.focus_neighbor_bottom = node.get_path_to(below)

# --- Page builders ------------------------------------------------------------------------------

func _build_battle() -> Array:
	var rows: Array = []
	_caption("规则")
	for rule: Array in RULES:
		var field: String = rule[0]
		rows.append([_choice(field, rule[1], rule[2], app.settings.get(field), func(value: Variant) -> void:
			app.settings.set(field, value)
			_save())])
	_y += GROUP_GAP
	_caption("演出")
	rows.append([_choice("cinematic_enabled", "必杀动画", SWITCH, app.settings.cinematic_enabled, func(on: Variant) -> void:
		app.settings.cinematic_enabled = on
		_save())])
	# 恢复默认 under the values, sized as the key table's.
	_y += 8
	var defaults_width: float = COLUMNS[0].size.x - 40
	rows.append([menu.button("battle_defaults", "恢复默认", Rect2(LEFT + VALUE.get_center().x - defaults_width * 0.5, _y, defaults_width, 38),
		_restore_battle, false, false, 16)])
	return rows

## 对战 → 恢复默认: every row of the tab back to its default, saved and shown at once.
func _restore_battle() -> void:
	app.settings.restore_battle()
	for field: String in ["match_format", "cpu_pick", "stage_pick", "cinematic_enabled"]:
		var option: Control = menu.actions[field]
		for index in range(option.item_count):
			if option.get_item_metadata(index) == app.settings.get(field):
				option.select(index)
	_save("已恢复默认")

func _build_display() -> Array:
	var rows: Array = []
	_caption("显示")
	rows.append([_choice("display_mode", "显示模式", DISPLAY_MODES, app.settings.display_mode, func(mode: Variant) -> void:
		app.settings.display_mode = str(mode)
		app.apply_display_mode()
		_save())])
	rows.append([_choice("show_fps", "显示帧率", SWITCH, app.settings.show_fps, func(on: Variant) -> void:
		app.settings.show_fps = on
		_save())])
	_y += GROUP_GAP
	_caption("界面")
	rows.append([_choice("ui_style", "界面风格", UI_STYLES, app.settings.ui_style, func(look: Variant) -> void:
		app.settings.ui_style = str(look)
		SelectStyle.use(app.settings.ui_style)
		_save()
		_restyle.call_deferred())])
	var preview := PosterPreview.new()
	rows.append([_choice("home_poster", "主界面海报", HOME_POSTERS, app.settings.home_poster, func(poster: Variant) -> void:
		app.settings.home_poster = str(poster)
		preview.show_poster(app.settings.home_poster)
		# The home screen under the page is built again with it when the page closes.
		if app.system != null and app.screen == "home":
			app.system.restyled = true
		_save())])
	preview.position = Vector2(LEFT + VALUE.get_center().x - PosterPreview.SIZE.x * 0.5, _y + 14.0)
	menu.tab_layer.add_child(preview)
	preview.show_poster(app.settings.home_poster)
	return rows

func _build_sound() -> Array:
	var rows: Array = []
	_caption("音量")
	var mute := _choice("audio_mute", "静音", SWITCH, app.settings.muted, func(on: Variant) -> void:
		app.settings.muted = on
		_audio_changed())
	rows.append([mute])
	for entry: Array in LEVELS:
		var field: String = entry[2]
		var level := _level(entry[0], entry[1], roundi(float(app.settings.get(field)) * 100), func(value: float) -> void:
			app.settings.set(field, value / 100.0)
			_audio_changed())
		level.mute = mute
		rows.append([level])
	_y += GROUP_GAP
	_caption("背景音乐")
	var library: RefCounted = app.music.library
	for entry: Array in MUSIC_ROWS:
		var scene: String = entry[2]
		var choices: Array = library.choices(scene).map(func(choice: String) -> Array: return [choice, library.label(choice)])
		rows.append([_choice(entry[0], entry[1], choices, app.settings.music.get(scene, ""), func(choice: Variant) -> void:
			_music_changed(scene, str(choice)))])
	return rows

## The key table: a caption with the P1 / P2 column chips, each player's control device, the
## eight bindings as keycaps (press to rebind), and a restore button under each column.
func _build_keys() -> Array:
	var rows: Array = []
	var heading := _caption("键位")
	heading.rule_end = COLUMNS[0].position.x - 24
	menu.paint(Rect2(LEFT, heading.position.y, WIDTH, CAPTION), _draw_columns)
	var devices := _row("控制方式", KEY_ROW)
	var cells: Array = []
	for player in range(2):
		var option := Cycler.new()
		option.name = "control_p%d" % [player + 1]
		option.font = menu.catalog.body_font
		option.font_size = 17
		option.position = devices.position + COLUMNS[player].position
		option.size = COLUMNS[player].size
		option.item_selected.connect(func(index: int) -> void: _change_controller(player, index))
		menu.tab_layer.add_child(option)
		menu.actions[option.name] = option
		devices.watch(option)
		control_options.append(option)
		cells.append(option)
	rows.append(cells)
	for action: int in KEY_ROWS:
		var line := _row(ACTION_HINTS[action], KEY_ROW)
		cells = []
		for player in range(2):
			var id := "key_%d_%d" % [player, action]
			var column: Rect2 = COLUMNS[player]
			var key: Button = menu.button(id, Router.key_name(app.settings.keymaps[player][action]),
				Rect2(line.position + column.position + Vector2(20, 3), Vector2(column.size.x - 40, KEY_ROW - 6)), func(): _listen(player, action), false, false, 18)
			key.keycap = true
			key_buttons[id] = key
			line.watch(key)
			cells.append(key)
		rows.append(cells)
	_y += 8
	cells = []
	for player in range(2):
		var column: Rect2 = COLUMNS[player]
		cells.append(menu.button("defaults_p%d" % [player + 1], "恢复默认", Rect2(LEFT + column.position.x + 20, _y, column.size.x - 40, 38), func(): _restore(player), false, false, 16))
	rows.append(cells)
	refresh_controllers()
	return rows

func _draw_columns(canvas: Control) -> void:
	var paper := Haku.active()
	for player in range(2):
		var column: Rect2 = COLUMNS[player]
		var label := "P%d" % [player + 1]
		var font: Font = menu.catalog.numeric_font
		var chip := Rect2(column.get_center().x - 26, CAPTION * 0.5 - 9, 52, 22)
		var tone: Color = (Haku.P1 if player == 0 else Haku.P2) if paper else Kit.player_color(player)
		Kit.side_tag(canvas, font, chip, label, player, 15)
		Kit.rule(canvas, Vector2(column.position.x, CAPTION * 0.5 + 2), Vector2(chip.position.x - 10, CAPTION * 0.5 + 2), Color(tone, 0.5))
		Kit.rule(canvas, Vector2(chip.end.x + 10, CAPTION * 0.5 + 2), Vector2(column.end.x, CAPTION * 0.5 + 2), Color(tone, 0.5))

# --- Row builders -------------------------------------------------------------------------------

func _caption(text: String) -> Control:
	var line := Row.new()
	line.caption = true
	line.text = text
	line.font = menu.catalog.title_font
	line.font_size = 16
	line.position = Vector2(LEFT, _y)
	line.size = Vector2(WIDTH, CAPTION)
	line.intro_delay = mini(_rows, 10) * 0.025
	menu.tab_layer.add_child(line)
	_rows += 1
	_y += CAPTION
	return line

func _row(text: String, height: float = ROW) -> Control:
	var line := Row.new()
	line.text = text
	line.font = menu.catalog.title_font
	line.position = Vector2(LEFT, _y)
	line.size = Vector2(WIDTH, height)
	line.intro_delay = mini(_rows, 10) * 0.025
	menu.tab_layer.add_child(line)
	_rows += 1
	_y += height + (KEY_PITCH - KEY_ROW if height == KEY_ROW else PITCH - ROW)
	return line

## A row whose value is one of `items` ([value, label]); `changed` gets the chosen value.
func _choice(id: String, text: String, items: Array, current: Variant, changed: Callable) -> Control:
	var line := _row(text)
	var option := Cycler.new()
	option.name = id
	option.font = menu.catalog.title_font
	option.position = line.position
	option.size = line.size
	option.value_rect = VALUE
	var values: Array = []
	for item: Array in items:
		option.add_item(item[1])
		option.set_item_metadata(option.item_count - 1, item[0])
		values.append(item[0])
	option.select(maxi(0, values.find(current)))
	option.item_selected.connect(func(index: int) -> void: changed.call(option.get_item_metadata(index)))
	menu.tab_layer.add_child(option)
	menu.actions[id] = option
	line.watch(option)
	return option

func _level(id: String, text: String, value: int, changed: Callable) -> Range:
	var line := _row(text)
	var level := Level.new()
	level.name = id
	level.font = menu.catalog.numeric_font
	level.position = line.position
	level.size = line.size
	level.bar_rect = Rect2(VALUE.position.x + 16, 0, VALUE.size.x - 96, ROW)
	level.number_at = VALUE.end.x - 8
	level.value = value
	level.value_changed.connect(changed)
	menu.tab_layer.add_child(level)
	menu.actions[id] = level
	line.watch(level)
	return level

# --- Changes ------------------------------------------------------------------------------------

## 界面风格 changes the menus' look too (破墨宿命's ink on paper), so the page is built again in
## place on this tab, without a page turn, the choice keeping the focus; the screen under it is
## built again when the page closes (SystemLayer.restyled). Deferred out of the cycler's own
## signal: by then the look may be back where it was, or the page left.
func _restyle() -> void:
	if not is_instance_valid(menu) or menu.settings_panel != self or menu.current() != "settings":
		return
	if page != "display" or SelectStyle.current == built_look:
		return
	if app.system != null:
		app.system.restyled = true
	var owner := menu
	owner.clear()
	owner.settings("display")
	owner.actions.ui_style.grab_focus()
	owner.app.say("已保存", false, Notices.BRIEF)

func _save(done: String = "已保存") -> void:
	var result: Error = app.settings.save_config()
	if result == OK:
		app.say(done, false, Notices.BRIEF)
	else:
		app.say(app.settings.last_error, true)

func _audio_changed() -> void:
	app.sound.set_levels(app.settings.muted, app.settings.volume)
	Buses.apply(app.settings)
	_save()

## Saves the scene's choice and lets the player hear it while settings stay open.
func _music_changed(scene: String, choice: String) -> void:
	app.settings.music[scene] = choice
	app.music.preview(scene, choice)
	_save()

func _listen(player: int, action: int) -> void:
	_cancel_listen()
	waiting_player = player
	waiting_action = action
	var key: Button = key_buttons["key_%d_%d" % [player, action]]
	key.text = "按下新按键…"
	key.selected = true
	key.queue_redraw()
	app.say("P%d · %s：按下新按键，Esc 取消" % [player + 1, ACTION_HINTS[action]], false, Notices.STAY)

func _cancel_listen() -> void:
	if waiting_player >= 0:
		var key: Button = key_buttons["key_%d_%d" % [waiting_player, waiting_action]]
		key.text = Router.key_name(app.settings.keymaps[waiting_player][waiting_action])
		key.selected = false
		key.queue_redraw()
		app.system.notices.hush("page")
	waiting_player = -1
	waiting_action = -1

func handle(event: InputEvent) -> bool:
	if waiting_player < 0:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_ESCAPE:
			_cancel_listen()
			app.say("已取消改键", false, Notices.BRIEF)
		elif app.settings.bind(waiting_player, waiting_action, code):
			_cancel_listen()
			_apply_keys()
		else:
			app.say(app.settings.last_error, true, Notices.STAY)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		_cancel_listen()
		app.say("已取消改键", false, Notices.BRIEF)
	return event is InputEventKey or event is InputEventJoypadButton

func _apply_keys() -> void:
	app.router.apply_keymaps(app.settings.keymaps)
	app._reset_inputs()
	for player in range(2):
		for action in range(8):
			var id := "key_%d_%d" % [player, action]
			if key_buttons.has(id):
				key_buttons[id].text = Router.key_name(app.settings.keymaps[player][action])
	app.refresh_input_hints()
	_save()

func _restore(player: int) -> void:
	_cancel_listen()
	if app.settings.restore_keyboard(player):
		_apply_keys()
	else:
		app.say(app.settings.last_error, true)

## Device lists live on the key table; the other tabs have none to refresh.
func refresh_controllers() -> void:
	var available: Array = app.router.available_devices()
	for player in range(control_options.size()):
		var option: Control = control_options[player]
		option.clear()
		for entry in available:
			if entry.id.begins_with("keyboard:") and entry.id != "keyboard:%d" % player:
				continue
			option.add_item("键盘" if entry.id.begins_with("keyboard:") else entry.label)
			option.set_item_metadata(option.item_count - 1, entry.id)
			if entry.id == app.devices[player]:
				option.select(option.item_count - 1)
		if not app.router.connected(app.devices[player]):
			option.add_item("手柄已断开")
			option.set_item_metadata(option.item_count - 1, app.devices[player])
			option.select(option.item_count - 1)

func _change_controller(player: int, index: int) -> void:
	var device: String = control_options[player].get_item_metadata(index)
	if device == app.devices[1 - player]:
		app.say("该控制器已由另一位玩家使用", true)
		refresh_controllers()
		return
	app.devices[player] = device
	app._reset_inputs()
	app.refresh_input_hints()
	app.say("控制方式已切换", false, Notices.BRIEF)
