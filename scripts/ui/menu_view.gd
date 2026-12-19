extends Control
## Native controls over illustrated scenery in the 「大正墨金」style.
## Entry motion only offsets drawing, so controls are clickable immediately.
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")
const PracticePanel = preload("res://scripts/ui/practice_panel.gd")
const RosterCard = preload("res://scripts/ui/roster_card.gd")
const SideTag = preload("res://scripts/ui/side_tag.gd")
const Selection = preload("res://scripts/ui/selection_controller.gd")
const Unlocks = preload("res://scripts/unlocks.gd")
const StageCard = preload("res://scripts/ui/stage_card.gd")
const StageList = preload("res://scripts/ui/stage_list.gd")
const DuelButton = preload("res://scripts/ui/duel_button.gd")
const BattleStyle = preload("res://scripts/presentation/battle_style.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const Backdrop = preload("res://scripts/ui/screen_backdrop.gd")
const SelectBackdrop = preload("res://scripts/ui/select_backdrop.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Header = preload("res://scripts/ui/screen_header.gd")
const NetBadge = preload("res://scripts/ui/net_badge.gd")
const RecoveryOverlay = preload("res://scripts/ui/recovery_overlay.gd")
const PromptLabel = preload("res://scripts/ui/prompt_label.gd")
const Wipe = preload("res://scripts/ui/screen_wipe.gd")
const PageTurn = preload("res://scripts/ui/page_turn.gd")
const CurtainOpen = preload("res://scripts/ui/curtain_open.gd")
const ResultScreen = preload("res://scripts/ui/result_screen.gd")
const RankResult = preload("res://scripts/ui/rank_result.gd")
const ArcadeEnd = preload("res://scripts/ui/arcade_end.gd")
const TrialBoard = preload("res://scripts/ui/trial_board.gd")
const ArcadeNext = preload("res://scripts/ui/arcade_next.gd")
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const OrderScreen = preload("res://scripts/ui/order_screen.gd")
const LadderRank = preload("res://scripts/ui/ladder_rank.gd")
const OnlineRoom = preload("res://scripts/ui/online_room.gd")
const HomeScreen = preload("res://scripts/ui/home_screen.gd")
const HomeBar = preload("res://scripts/ui/home_bar.gd")
const TabFade = preload("res://scripts/ui/tab_fade.gd")
const Showcase = preload("res://scripts/ui/fighter_showcase.gd")
const StagePreview = preload("res://scripts/ui/stage_preview.gd")
const GradientText = preload("res://scripts/ui/gradient_text.gd")
const Brush = preload("res://scripts/ui/brush_stroke.gd")
const TabStrip = preload("res://scripts/ui/tab_strip.gd")
const Cycler = preload("res://scripts/ui/option_cycler.gd")
const GuidePages = preload("res://scripts/ui/guide_pages.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const PAUSE_SHADER = preload("res://scripts/ui/shaders/pause_backdrop.gdshader")
const MENU_PAINTING = preload("res://art/ui/menu-backdrop.png")
const PAPER := Kit.PAPER
const GOLD := Kit.GOLD
const MUTED := Kit.MUTED
const RED := Kit.CRIMSON
## The character grid's plate: four rows of 100 px cells with a 13 px margin all round,
## centred between the header rule and the buttons below.
const ROSTER_PLATE := Rect2(412, 122, 456, 456)
## The select screen's P1 tag, as large as the order screen's (mirrored for the other side).
const SIDE_TAG := Rect2(24, 107, 64, 26)
## Stage screen: the preview's gilt frame, and the card column beside it. The cards inside
## the column (StageList.INSET in) start and end level with the frame.
const STAGE_FRAME := Rect2(40, 108, 776, 470)
const STAGE_COLUMN := Rect2(840, 104, 404, 478)
const MODE_NAMES := {"cpu": "快速开始", "local": "本地双人", "practice": "自由练习", "online": "自定义房间"}
## Menu list rows (the pause menu): a column is as wide as its longest label plus this, so the
## plates end just past the centred text instead of running on empty.
const LIST_TRAILER := 92.0
## Every label the pause column shows in either mode, so it keeps one width.
const PAUSE_LABELS := ["重新开始比赛", "重置练习", "练习设置", "游戏设置", "帮助", "返回选人", "返回主菜单", "退出游戏"]
const PAUSE_FONT := 20
const PAUSE_RESUME_FONT := 24
const HELP_TABS := [["guide_start", "新手入门", "start"], ["guide_modes", "模式说明", "modes"],
	["guide_basics", "基础攻防", "basics"], ["guide_normals", "普通技", "normals"],
	["guide_specials", "特殊技·派生", "specials"], ["guide_moves", "必杀与奥义", "moves"]]
## The pages about one fighter, with the fighter's choice at the right end of the tabs' line.
const FIGHTER_PAGES := ["normals", "specials", "moves"]
const FIGHTER_CHOICE := Rect2(1006, 102, 234, 44)
## Where the page tabs of the guide and the settings start (TabStrip; the row grows rightward).
const TABS_AT := Vector2(40, 104)
const TAB_FONT := 20
const HOTKEYS := [["F1", "判定框"], ["F2", "静音"], ["F3", "练习设置"], ["Backspace", "重置练习"], ["Esc", "菜单 / 返回"],
	["视图", "系统菜单"]]
## Back buttons (DuelButton.back: the chevron before the label points left) have this label size.
## A screen's own way back is the round icon in the top-left corner (corner_back(), BACK_ICON), its
## centre level with the header's title, which starts after it (ScreenHeader.TITLE_X); the result
## screen's choices stay buttons.
const BACK_FONT := 19
const BACK_ICON := Rect2(40, 45, 38, 38)
const FOOT_LINE := 684.0
## The main button on the bottom line: its size, centred on the screen.
const FOOT_BUTTON := Vector2(230, 54)
## An overlay instance on the system layer (system_layer.gd): it builds only the pages (the guide,
## the settings, 个人资料, the leaderboard; or hosts the system dialogs) over the screen, under `page` instead of app.screen;
## the select screen's clocks and app's screen controls are not its own.
var overlay: bool = false
var page: String = ""
## The control a screen under an open page or dialog wanted to focus (take_focus()), given the
## focus when that closes.
var _held_focus: Control
var profile_panel: RefCounted
var leaderboard_panel: RefCounted
var trial_board: RefCounted
var settings_panel: RefCounted
var online_room: RefCounted
var home_screen: Control
## The home screen's bar over one of its tabs' pages (page_top()), null on any other page.
var home_bar: Control
## The screen being built is paper in the 破墨宿命 look (the guide, the settings, 练习设置, the stage,
## order and result screens, the pause menu): its buttons and footer are drawn in ink.
var on_paper: bool = false
var settings_page: String = "battle"
## The open guide tab and the character its move pages show.
var help_tab: String = "basics"
var help_character: String = ""
## Draws the guide's pages while the guide is open (its painters are bound to it).
var guide_pages: RefCounted
## Holds the open tab's own controls (settings, guide). Switching tabs rebuilds only this
## layer; the header, tabs and footer stay. Null on screens without tabs.
var tab_layer: Control
## The page tabs' rail (settings, guide); null on screens without tabs.
var tabs_strip: Control
var _tab_fade: Tween
## Builders add their nodes here: the menu itself, or the tab layer while a tab is built.
var _host: Control
var roster_scroll: ScrollContainer
## Character cells by id; `roster_cells` holds every grid cell in display order.
var roster_cards: Dictionary = {}
var roster_cells: Array[Button] = []
var random_card: Button
## Matchup lock-in over the grid once both players are ready: ink veil, crimson brush band
## and a gilt VS; the footer buttons are dimmed and disabled meanwhile.
var lockin: Control
var lockin_band: Node2D
var lockin_vs: Node2D
var _lockin_cued: bool = false
## One on one with a random stage: the rolled stage's name under the VS, and the roll's hop it
## shows (-1: none yet) and whether it has shown the landing.
var lockin_stage: Control
var _lockin_hop: int = -1
var _lockin_landed: bool = false
var _lockin_land_time: float = 10.0
var stage_cards: Dictionary = {}
## The stage screen's scrolling card column.
var stage_list: Control
## The order screen (出场顺序, team format), and the header and buttons it fades out at the reveal.
var order_screen: Control
var _order_chrome: Array[Control] = []
var fighter_portraits: Array = []
var fighter_names: Array[Label] = []
## The select screen's ladder standings: [LadderRank, the nickname's label over it] per side.
var player_ranks: Array = []
var fighter_states: Array[Label] = []
var slot_buttons: Array[SideTag] = []
var app: Node2D
var catalog: RefCounted
var actions: Dictionary = {}
## Online: the battle footer's connection signal (net_badge.gd: the round trip, or 等待对手… /
## 连接不稳定) and the result screen's line about 再来一场 (who waits for whom).
var net_status: NetBadge
var recovery_overlay: RecoveryOverlay
var vote_line: Label
var motion_time: float = 0.0
var battle_style: bool = false
var backdrop: Control
var preview: Control
var _last_screen: String = ""
## Screen changes so far (varies the ink of each transition).
var _wipes: int = 0
var _quiet: bool = true
## When the last mouse press landed; focus taken within MOUSE_FOCUS_MS of it is a click's.
var _mouse_press_ms: int = -1000
## The grid cell the active cursor rested on when the last mouse press landed (-1: none or
## used); a click on that same cell confirms it, a click elsewhere moves the cursor there.
var _press_cell: int = -1
const MOUSE_FOCUS_MS := 50

func _init() -> void:
	_host = self

func _ready() -> void:
	# Godot's defaults may only bind keyboard accept/cancel; native menus also
	# need explicit all-device gamepad bindings. Fighter input remains sampled
	# by InputRouter and battle footer buttons never take keyboard/pad focus.
	var menu_buttons := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
	for action: String in menu_buttons:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = menu_buttons[action]
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
	if not overlay:
		name = "Interface"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# An overlay shares the screens' theme.
	theme = app.gui.theme if overlay and app.gui != null and app.gui.theme != null else catalog.ui_assets().build_theme(catalog.body_font, catalog.title_font)

func _process(delta: float) -> void:
	if profile_panel != null:
		profile_panel.tick(delta)
	if leaderboard_panel != null:
		leaderboard_panel.tick()
	if trial_board != null:
		trial_board.tick()
	# A frozen room keeps polling the network but must not roll, lock in,
	# count down the order or repeat an arrow held across the outage.
	if overlay:
		motion_time += delta
		return
	if app.system == null or not app.system.frozen():
		app.selection.tick(delta)
	elif app.online != null:
		app.selection.held.clear()
		app.selection.repeat_time.clear()
		return
	# The battle footer comes and goes with the HUD (in on the "Fight" call, out for a knockout's fall).
	if app.screen == "battle" and not app.paused and app.view != null:
		for id: String in ["practice_options", "practice_reset"]:
			var node = actions.get(id)
			if is_instance_valid(node):
				node.modulate.a = app.view.hud.chrome
				node.visible = app.view.hud.chrome > 0.0
		if is_instance_valid(net_status):
			_refresh_connection()
	if app.paused:
		return
	motion_time += delta
	_animate_lockin(delta)
	_animate_order()
	for pair: Array in player_ranks:
		# The nickname alone stands level with its tag; over its rank it rises.
		pair[1].position.y = 104.0 - 10.0 * pair[0].entered()

func clear() -> void:
	profile_panel = null
	if leaderboard_panel != null:
		app.ranked.clear_boards()
		leaderboard_panel = null
	trial_board = null
	settings_panel = null
	online_room = null
	home_screen = null
	home_bar = null
	net_status = null
	recovery_overlay = null
	vote_line = null
	guide_pages = null
	tab_layer = null
	tabs_strip = null
	_host = self
	if _tab_fade != null:
		_tab_fade.kill()
		_tab_fade = null
	roster_cards.clear()
	roster_cells.clear()
	random_card = null
	lockin = null
	lockin_band = null
	lockin_vs = null
	_lockin_cued = false
	lockin_stage = null
	_lockin_hop = -1
	_lockin_landed = false
	_lockin_land_time = 10.0
	stage_cards.clear()
	stage_list = null
	order_screen = null
	_order_chrome.clear()
	fighter_portraits.clear()
	fighter_names.clear()
	player_ranks.clear()
	fighter_states.clear()
	slot_buttons.clear()
	battle_style = false
	on_paper = false
	modulate = Color.WHITE
	backdrop = null
	preview = null
	_quiet = true
	for child in get_children():
		remove_child(child)
		child.queue_free()
	actions.clear()
	if overlay:
		return
	app.setup_options.clear()
	app.device_notice = null
	app.start_button = null

func reveal() -> void:
	var shown := current()
	var fresh: bool = shown != _last_screen
	var previous := _last_screen
	_last_screen = shown
	modulate = Color.WHITE
	var delay := 0.04 if fresh else 0.0
	if fresh and shown in ["result", "arcade_end"] and previous == "battle":
		# The battle drew the stage curtain shut (over the finale's paper after a knockout):
		# the result screen (or 无尽试炼's end page) opens behind it.
		var curtain := CurtainOpen.new()
		add_child(curtain)
		delay = curtain.entry_delay()
		for node in find_children("*", "", true, false):
			if node.has_method("hold_entry"):
				node.hold_entry(delay)
	elif fresh and on_home():
		# From one of the home screen's tabs to another: the bar stays, the page under it changes.
		_fade_from(Wipe.capture(get_viewport()))
	elif fresh and shown != "battle" and not (Haku.active() and previous.is_empty()):
		# The old screen (still in the last frame) gives way to this one. 破墨宿命 turns it over
		# like a book's page (PageTurn), this screen's entry motion playing under it, and opens the
		# first screen with no turn; 金屏雪月 covers it with ink that then pulls away (Wipe), the
		# entry motion waiting for the ink to lift.
		var wipe
		if Haku.active():
			wipe = PageTurn.new()
		else:
			wipe = Wipe.new()
		var page: Texture2D = null if previous.is_empty() else Wipe.capture(get_viewport())
		# 无尽试炼 goes on from a won stage's result to the next stage's order screen: forward.
		var back: bool = backward(previous, shown) and not (previous == "result" and app.arcade_on())
		wipe.setup(page, back, float(_wipes % 7))
		_wipes += 1
		add_child(wipe)
		if page != null and app.sound != null:
			app.sound.ui("ui.wipe_back" if back else "ui.wipe")
		if page != null:
			delay = wipe.entry_delay()
			for node in find_children("*", "", true, false):
				if node.has_method("hold_entry"):
					node.hold_entry(delay)
	_stagger(actions.values(), delay)
	_link_focus()
	_unquiet.call_deferred()

## What this instance shows: the screen, or an overlay's page.
func current() -> String:
	return page if overlay else app.screen

## Sets what the last frame showed (an overlay opening over `shown` turns its page in from it; ""
## once it has closed, so the next page is fresh).
func last_screen(shown: String) -> void:
	_last_screen = shown

## The last frame (`shot`, null without one) fades off what is under it (TabFade).
func _fade_from(shot: Texture2D) -> void:
	if shot != null:
		add_child(TabFade.new(shot))

## An overlay page has closed: the page (`shot`, captured as it was) turns back off the screen
## under it, which the transition reads live; one of the home screen's tabs (`tab`) only fades.
## Silent without a capture.
func turn_back(shot: Texture2D, tab: bool = false) -> void:
	if tab:
		_fade_from(shot)
		return
	if shot == null:
		return
	var wipe
	if Haku.active():
		wipe = PageTurn.new()
	else:
		wipe = Wipe.new()
	wipe.setup(shot, true, float(_wipes % 7))
	_wipes += 1
	add_child(wipe)
	if app.sound != null:
		app.sound.ui("ui.wipe_back")

## Gives `control` the focus, unless a page or dialog on the system layer holds it: then the
## control gets it once that closes (restore_focus()). A refresh of a screen under a page (online,
## the peer's moves) must not pull the focus out of the page.
func take_focus(control: Control) -> void:
	if control == null:
		return
	if not overlay and app.system != null and app.system.claims_focus():
		_held_focus = control
		return
	control.grab_focus()

## The system layer has closed what it held: the control the screen last asked for takes the
## focus. Returns whether there was one.
func restore_focus() -> bool:
	var control := _held_focus
	_held_focus = null
	if is_instance_valid(control) and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
		control.grab_focus()
		return true
	return false

## Screen depth for the direction of a screen change: going back to a shallower
## screen (or out of help and settings) sweeps the ink the other way.
const DEPTH := {"home": 0, "online": 2, "setup": 3, "stage": 4, "order": 5, "battle": 6, "result": 7,
	"arcade_end": 8}

static func backward(from: String, to: String) -> bool:
	if to in ["help", "settings", "leaderboard"]:
		return false
	if from in ["help", "settings", "leaderboard"]:
		return true
	return int(DEPTH.get(to, 0)) < int(DEPTH.get(from, 0))

## Replays the entry slide of menu buttons. Short, capped stagger: everything settles
## within ~0.35 s.
func _stagger(nodes: Array, delay: float) -> void:
	var order := 0
	for child in nodes:
		if child is DuelButton and not child.battle_style and not child.keycap and not child.tab:
			child.intro_delay = delay + mini(order, 5) * 0.025
			child.intro_time = 0.0
			order += 1

## Up / down and Tab cycle through the visible, enabled buttons in build order.
func _link_focus() -> void:
	var focusable: Array[Control] = []
	for child in actions.values():
		if child is BaseButton and child.visible and child.focus_mode != Control.FOCUS_NONE and not child.disabled:
			focusable.append(child)
	for i in range(focusable.size()):
		var previous := focusable[(i - 1 + focusable.size()) % focusable.size()]
		var next := focusable[(i + 1) % focusable.size()]
		focusable[i].focus_neighbor_top = focusable[i].get_path_to(previous)
		focusable[i].focus_neighbor_bottom = focusable[i].get_path_to(next)
		focusable[i].focus_previous = focusable[i].get_path_to(previous)
		focusable[i].focus_next = focusable[i].get_path_to(next)
	hook_controls()

func _unquiet() -> void:
	_quiet = false

## Page tabs (TabStrip) from TABS_AT: `entries` are [id, label, callback]. Each tab is a DuelButton
## as wide as its label, laid left to right on the strip, which is built first so it draws behind.
## Under the home screen's bar, whose tabs Q / E turn, the strip is plain: the focus moving onto a
## tab opens it (a mouse passing over one does not).
func tab_strip(entries: Array) -> Control:
	var strip := TabStrip.new()
	strip.name = "TabStrip"
	strip.menu = self
	strip.turn = cycle_tab
	strip.plain = on_home()
	strip.font = catalog.body_font
	strip.position = TABS_AT
	add_child(strip)
	var room := 0.0 if strip.plain else TabStrip.PROMPT
	var x := TABS_AT.x + room
	for entry: Array in entries:
		var w := ceilf(maxf(Kit.width(catalog.title_font, entry[1], TAB_FONT) + TabStrip.PAD * 2, TabStrip.MIN_WIDTH))
		var tab := button(entry[0], entry[1], Rect2(x, TABS_AT.y, w, TabStrip.HEIGHT), entry[2], false, false, TAB_FONT)
		tab.tab = true
		if strip.plain:
			# One sound for it: the tab's own.
			tab.focus_entered.disconnect(_focus_cue)
			tab.focus_entered.connect(_open_focused_tab.bind(tab))
		strip.tabs.append(tab)
		x += w + TabStrip.GAP
	strip.size = Vector2(x - TabStrip.GAP + room - TABS_AT.x, TabStrip.HEIGHT + 8)
	tabs_strip = strip
	return strip

func _open_focused_tab(tab: Button) -> void:
	if not _quiet and not tab.selected and not Kit.following_mouse and not _focus_from_mouse():
		tab.pressed.emit()

## A page's plain tabs and the one control beside them (`below`: the guide's fighter, the
## leaderboard's 刷新): ← / → go round the tabs, up and down between the open one and `below`.
func link_tabs(below: Control) -> void:
	if not is_instance_valid(tabs_strip) or not tabs_strip.plain:
		return
	var tabs: Array = tabs_strip.tabs
	var open: Control = tabs[maxi(0, tabs_strip.selected_index())]
	var other: Control = below if below.visible else open
	var ring: Array = tabs + ([below] if below.visible else [])
	for i in range(ring.size()):
		var node: Control = ring[i]
		node.focus_previous = node.get_path_to(ring[posmod(i - 1, ring.size())])
		node.focus_next = node.get_path_to(ring[(i + 1) % ring.size()])
		var to: Control = open if node == below else other
		node.focus_neighbor_top = node.get_path_to(to)
		node.focus_neighbor_bottom = node.get_path_to(to)
		node.focus_neighbor_left = node.get_path_to(node if node == below else tabs[posmod(i - 1, tabs.size())])
		node.focus_neighbor_right = node.get_path_to(node if node == below else tabs[(i + 1) % tabs.size()])

func cycle_tab(step: int) -> bool:
	if not is_instance_valid(tabs_strip) or tabs_strip.tabs.is_empty():
		return false
	var tabs: Array = tabs_strip.tabs
	var next: Button = tabs[posmod(maxi(0, tabs_strip.selected_index()) + step, tabs.size())]
	next.pressed.emit()
	if is_instance_valid(next):
		next.grab_focus()
	return true

## Builds a tab's page with `build` inside the tab layer and returns what `build` returns.
## On a switch only the previous page is dropped and the new one fades in; the rest of
## the screen keeps its nodes and does not replay its entry motion.
func show_tab(build: Callable) -> Variant:
	var switching := tab_layer != null
	if switching:
		for id: String in actions.keys():
			if tab_layer.is_ancestor_of(actions[id]):
				actions.erase(id)
		for child in tab_layer.get_children():
			tab_layer.remove_child(child)
			child.queue_free()
	else:
		tab_layer = Control.new()
		tab_layer.name = "TabLayer"
		tab_layer.size = Vector2(1280, 720)
		tab_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab_layer.focus_mode = Control.FOCUS_NONE
		add_child(tab_layer)
	_host = tab_layer
	var built: Variant = build.call()
	_host = self
	if switching:
		_stagger(actions.values().filter(func(node: Control) -> bool: return tab_layer.is_ancestor_of(node)), 0.0)
		if _tab_fade != null:
			_tab_fade.kill()
		tab_layer.modulate.a = 0.0
		_tab_fade = tab_layer.create_tween()
		_tab_fade.tween_property(tab_layer, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return built

## Menu sounds go through the UI pool (audible under the pause menu). Focus changes are
## silent while a screen is being built and during live combat (P2's arrow keys must not
## tick the battle footer). A mouse press also takes focus before the click lands; that is
## part of the click, whose own cue plays on release, so it stays silent too.
func _focus_cue() -> void:
	if _quiet or app.sound == null or (app.screen == "battle" and not app.paused) or _focus_from_mouse() or Kit.following_mouse:
		return
	app.sound.ui("ui.focus")

## _input runs before the GUI handles the same event, so a press is stamped before its focus
## change (real and pushed input alike).
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_mouse_press_ms = Time.get_ticks_msec()
		_press_cell = app.selection.cursor_cell(app.selection.active_slot) if app.screen == "setup" else -1
	elif (event is InputEventKey or event is InputEventJoypadButton) and event.pressed:
		# What a key moves right after a click is not the mouse's.
		_mouse_press_ms = -MOUSE_FOCUS_MS

func _focus_from_mouse() -> bool:
	return Time.get_ticks_msec() - _mouse_press_ms < MOUSE_FOCUS_MS

## Buttons whose action plays its own cue (lock-in, match start, pause in/out).
const SELF_CUED := ["start", "replay", "resume", "pause", "practice_reset"]
const BACK_IDS := ["back", "home", "settings_back", "setup", "main_menu", "quit_cancel", "online_back",
	"leave_cancel", "system_close", "match_decline", "arcade_menu_close", "arcade_restart_cancel"]

func _press_cue(node: Control) -> void:
	if app.sound == null or not is_instance_valid(node):
		return
	if node.name in BACK_IDS:
		app.sound.ui("ui.back")
	elif node is DuelButton and node.tab:
		app.sound.ui("ui.tab")
	elif not node.name in SELF_CUED:
		app.sound.ui("ui.confirm")

## Gives focus/change sounds to the controls not built through button(): check boxes,
## sliders, dropdowns, the settings rows' cyclers and stage cards. Safe to call repeatedly.
func hook_controls() -> void:
	for node in actions.values():
		if not is_instance_valid(node) or node.has_meta("sfx_hooked"):
			continue
		node.set_meta("sfx_hooked", true)
		if node is Control and not node is OptionButton:
			node.focus_entered.connect(_focus_cue)
		if node is CheckButton:
			node.toggled.connect(func(_on: bool) -> void: _ui_cue("ui.toggle"))
		elif node is Range:
			node.value_changed.connect(func(_value: float) -> void: _ui_cue("ui.slider", true))
		elif node is OptionButton:
			node.item_selected.connect(func(_index: int) -> void: _ui_cue("ui.confirm"))
		elif node.has_signal("item_selected"):
			node.item_selected.connect(func(_index: int) -> void: _ui_cue("ui.toggle"))
		elif node is BaseButton:
			var cue_id := "ui.select_move" if str(node.name).begins_with("stage_") else "ui.confirm"
			node.pressed.connect(func() -> void: _ui_cue(cue_id))

func _ui_cue(cue_id: String, respect_quiet: bool = false) -> void:
	if app.sound != null and not (respect_quiet and _quiet):
		app.sound.ui(cue_id)

## The header's step trail for the coming match: 角色, 场景 when the stage is picked by hand (never
## in practice), 顺序 in team format, then 开战.
func steps() -> PackedStringArray:
	var trail := PackedStringArray(["角色"])
	if app.mode != "practice" and app.rule("stage_pick") == "manual" and not app.arcade_on():
		trail.append("场景")
	if app.format == "team" and app.mode != "practice":
		trail.append("顺序")
	trail.append("开战")
	return trail

func _header(title_text: String, chip: String = "", step: int = -1) -> Control:
	var header := Header.new()
	header.title = title_text
	header.chip = chip
	header.step = step
	if step >= 0:
		header.steps = steps()
		header.news = func() -> Vector2: return app.system.notices.reach()
	header.display_font = catalog.display_font
	header.title_font = catalog.title_font
	header.numeric_font = catalog.numeric_font
	add_child(header)
	return header

## The page is one of the home screen's tabs, open over it: it stands under the bar.
func on_home() -> bool:
	return overlay and app.screen == "home" and page in app.HOME_PAGES

## A page's top: over any other screen its header and the way back to it (returned), as one of the
## home screen's tabs the bar, which is its way back (null returned).
func page_top(title_text: String, back_id: String, callback: Callable) -> Button:
	if on_home():
		home_bar = HomeBar.new()
		home_bar.build(self, page)
		return null
	_header(title_text).ink = Haku.active()
	return corner_back(back_id, "返回", callback)

func _backdrop(left: Color, right: Color, strength: float = 0.55) -> Control:
	backdrop = Backdrop.new()
	backdrop.set_tints(left, right, strength)
	add_child(backdrop)
	return backdrop

## The pages' backdrop: the gold-leaf painting under an ink veil, or in the 破墨宿命 look the court
## paper with its golden lilies in the lower right (`blank`: only its bare paper).
func painted_backdrop(blank: bool = false) -> Control:
	backdrop = Backdrop.new()
	if Haku.active():
		backdrop.use_paper(Haku.BACKDROP, Haku.BLANK_PAPER if blank else Rect2())
	else:
		backdrop.use_painting(MENU_PAINTING)
	add_child(backdrop)
	return backdrop

func _pause_veil() -> void:
	var veil := ColorRect.new()
	veil.name = "PauseVeil"
	veil.size = Vector2(1280, 720)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = PAUSE_SHADER
	# 破墨宿命: the fight washed into the paper instead of under a cool ink wash.
	paint.set_shader_parameter("paper", 1.0 if Haku.active() else 0.0)
	veil.material = paint
	add_child(veil)

# --- The home screen and its pages --------------------------------------------------------------

func home() -> void:
	home_screen = HomeScreen.new()
	home_screen.build(self)

static func version_text() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))

## 自定义房间's page (online_room.gd): the way in outside a room, the room inside one.
func online() -> void:
	on_paper = true
	online_room = OnlineRoom.new()
	online_room.build(self)

func profile() -> void:
	on_paper = true
	profile_panel = preload("res://scripts/ui/profile_panel.gd").new()
	profile_panel.build(self)

func leaderboard() -> void:
	on_paper = true
	leaderboard_panel = preload("res://scripts/ui/leaderboard_panel.gd").new()
	leaderboard_panel.build(self)

## Opens the settings on `page` (battle, sound or keys), or on the tab used last this session.
func settings(page: String = "") -> void:
	if not page.is_empty():
		settings_page = page
	on_paper = true
	settings_panel=SettingsPanel.new()
	settings_panel.build(self, settings_page)

# --- Character select ------------------------------------------------------------------

func setup() -> void:
	backdrop = SelectBackdrop.new()
	add_child(backdrop)
	_header("选择角色", _mode_chip(), 0)
	var avatars: Array[Texture2D] = []
	for id: String in catalog.characters:
		var face := card_art(id)
		if face != null:
			avatars.append(face)
	for slot in range(2):
		var showcase := Showcase.new()
		showcase.slot = slot
		showcase.display_font = catalog.display_font
		showcase.title_font = catalog.title_font
		showcase.body_font = catalog.body_font
		showcase.avatars = avatars
		# A landing changes what the panel, the state line and the cards show.
		showcase.roulette_landed.connect(refresh_setup)
		showcase.roulette_landed.connect(func() -> void: _ui_cue("ui.lock"))
		showcase.roulette_tick.connect(func() -> void: _ui_cue("ui.roulette"))
		# A line-up rolled at once: each token stops with a lock, its card takes the seal and the
		# panel shows that member.
		showcase.reel_landed.connect(refresh_setup)
		showcase.reel_landed.connect(func() -> void: _ui_cue("ui.lock"))
		add_child(showcase)
		fighter_portraits.append(showcase)
	for slot in range(2):
		var left := slot == 0
		var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
		slot_buttons.append(_side_tag(slot))
		fighter_states.append(label("", Rect2(24 if left else 1056, 140, 200, 22), 15, MUTED, false, align))
		fighter_names.append(label("", Rect2(24 if left else 876, 486, 380, 66), 56, PAPER, false, align, "display"))
		fighter_portraits[slot].name_label = fighter_names[slot]
	if app.selection.auto_cpu():
		# The CPU picks for itself: its tag only names the side.
		slot_buttons[1].mouse_filter = Control.MOUSE_FILTER_IGNORE
	if app.online != null or app.bot_room != null:
		for tag: SideTag in slot_buttons:
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# In a team match the line-up tokens stand beside the tags first (fighter_showcase.gd).
		var team: bool = app.format == "team"
		for slot in range(2):
			var player: String = app.player_name(slot)
			if not player.is_empty():
				var start: float = Showcase.TOKEN_END + 14.0 if team else Showcase.TOKEN_LEFT
				var width: float = ROSTER_PLATE.position.x - 10.0 - start if team else 260.0
				var named := label(player, Rect2(start if slot == 0 else 1280.0 - start - width, 104, width, 32), 18, PAPER, true,
					HORIZONTAL_ALIGNMENT_LEFT if slot == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
				named.name = "player_name_%d" % [slot + 1]
				named.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				named.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				# A match that counts: the rank and the points under the nickname, which rises to make
				# room as they come in (_process()).
				var rank := LadderRank.new()
				rank.name = "player_rank_%d" % [slot + 1]
				rank.position = Vector2(start if slot == 0 else 1280.0 - start, 138)
				rank.setup(slot, app.ladder_ratings, catalog.title_font, catalog.numeric_font, 14)
				add_child(rank)
				player_ranks.append([rank, named])
	paint(ROSTER_PLATE, _draw_roster_plate)
	roster_scroll = ScrollContainer.new()
	roster_scroll.name = "RosterScroll"
	roster_scroll.position = ROSTER_PLATE.position + Vector2(13, 13)
	roster_scroll.size = Vector2(430, 430)
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(roster_scroll)
	var grid := GridContainer.new()
	grid.columns = Selection.COLS
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	roster_scroll.add_child(grid)
	var cells: Array[String] = app.selection.cells()
	for index in range(cells.size()):
		var id := cells[index]
		var card := RosterCard.new()
		card.tag_font = catalog.numeric_font
		card.glyph_font = catalog.display_font
		card.label_font = catalog.body_font
		var key := "character_" + id
		var visual: Resource = catalog.visual(id)
		if visual != null:
			card.portrait = card_art(id)
			card.accent = visual.accent
			card.tooltip_text = visual.display_name
			card.barred = catalog.teasers.has(id) or not app.unlocked(id)
			card.pressed.connect(_click_cell.bind(index))
			if catalog.characters.has(id):
				roster_cards[id] = card
		elif id == Selection.RANDOM:
			key = "random"
			card.kind = "random"
			card.tooltip_text = "随机角色"
			card.pressed.connect(_click_cell.bind(index))
			random_card = card
		else:
			key = "empty_%d" % index
			card.kind = "empty"
			card.tooltip_text = "敬请期待"
			card.pressed.connect(_click_cell.bind(index))
		card.name = key
		# The selection controller voices cursor moves and locks; the generic focus/press
		# hooks would double them.
		card.set_meta("sfx_hooked", true)
		# Unowned arrow keys move GUI focus; keep the active cursor on the focused cell.
		card.focus_entered.connect(func():
			if app.screen == "setup" and app.selection.cursor_cell(app.selection.active_slot) != index:
				app.selection.point(app.selection.active_slot, index))
		for signal_name: String in ["mouse_entered", "mouse_exited", "focus_entered", "focus_exited"]:
			card.connect(signal_name, card.queue_redraw)
		grid.add_child(card)
		roster_cells.append(card)
		actions[key] = card
	corner_back("back", app.selection_back_label(), app.selection_back)
	app.device_notice = prompt_label(Rect2(160, 670, 960, 30))
	app.start_button = button("start", "确认", Rect2(530, 610, 220, 48), func(): app.selection.confirm(app.selection.active_slot), true, true, 22)
	lockin = paint(ROSTER_PLATE, _draw_lockin)
	lockin.name = "LockIn"
	lockin_band = Brush.new(4.2)
	var middle := ROSTER_PLATE.get_center().y
	lockin_band.configure(Rect2(398, middle - 38, 484, 90), Color(Kit.CRIMSON, 0.95), 26.0, 0.0)
	add_child(lockin_band)
	lockin_vs = GradientText.new()
	lockin_vs.setup(catalog.numeric_font, "VS", 104)
	lockin_vs.skew = -0.2
	lockin_vs.outline = 10
	lockin_vs.position = Vector2(640, middle + 44)
	add_child(lockin_vs)
	lockin_stage = paint(Rect2(ROSTER_PLATE.position.x, middle + 70, ROSTER_PLATE.size.x, 90), _draw_lockin_stage)
	lockin_stage.name = "LockInStage"
	_animate_lockin()
	_own_cursor()
	refresh_setup()
	reveal()
	_link_grid()

## The select screen's tag of `slot` (SideTag): a click takes that side up again.
func _side_tag(slot: int) -> SideTag:
	var node := SideTag.new()
	node.name = "slot_%d" % [slot + 1]
	node.slot = slot
	node.font = catalog.numeric_font
	node.position = Vector2(SIDE_TAG.position.x if slot == 0 else 1280.0 - SIDE_TAG.end.x, SIDE_TAG.position.y)
	node.size = SIDE_TAG.size
	node.pressed.connect(_press_cue.bind(node))
	node.pressed.connect(func() -> void: app.selection.activate(slot))
	node.set_meta("sfx_hooked", true)
	_host.add_child(node)
	actions["slot_%d" % [slot + 1]] = node
	return node

func _own_cursor() -> void:
	for node in actions.values():
		if node is DuelButton:
			node.follows_mouse = false

## A click on grid cell `index`: on the cell the active cursor already rested on when the press
## landed it confirms (as the confirm key does); anywhere else it moves the cursor there. The
## press itself moves the cursor through focus, so the first click on a cell only points.
func _click_cell(index: int) -> void:
	var again := _press_cell == index
	_press_cell = -1
	if again:
		app.selection.confirm(app.selection.active_slot)
	else:
		app.selection.point(app.selection.active_slot, index)

func _mode_chip() -> String:
	if app.arcade_on():
		# 无尽试炼: the order screen names the stage and what it holds, and so does the select screen
		# when a lost stage is picked for again.
		if app.screen == "order" or app.arcade.begun:
			var note: String = app.arcade.note()
			return "无尽试炼 · " + ArcadeRun.stage_name(app.arcade.stage) + ("" if note.is_empty() else " · " + note)
		return "无尽试炼 · 三人组队" if app.format == "team" else "无尽试炼"
	var chip: String = MODE_NAMES.get(app.mode, "")
	if app.bot_room != null:
		chip = "Bot自助房"
	elif app.online != null and app.online.kind == "random":
		chip = "天梯匹配"
	return chip + " · 三人组队" if app.format == "team" and app.mode != "practice" else chip

## Team format: the avatars of `slot`'s line-up so far, in fighting order.
func team_avatars(slot: int) -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	for id: String in app.teams[slot]:
		result.append(card_art(id))
	return result

## `id`'s portrait card in the current look, or its avatar when the look has none.
func card_art(id: String) -> Texture2D:
	var visual: Resource = catalog.visual(id)
	var face := SelectStyle.card(visual.card_id if not visual.card_id.is_empty() else id)
	return face if face != null else visual.avatar

## The matchup lock-in over the grid. In team format it only holds (the seals, the dimmed
## buttons): the VS comes with the order screen's reveal, just before the fight.
func _animate_lockin(delta: float = 0.0) -> void:
	if not is_instance_valid(lockin):
		return
	var t: float = app.selection.lockin_time()
	var shown := t >= 0.0
	var versus: bool = shown and app.format != "team"
	lockin.visible = versus
	lockin_band.visible = versus
	lockin_vs.visible = versus
	_animate_lockin_stage(delta, versus)
	if not shown:
		if _lockin_cued:
			_lockin_cued = false
			_dim_footer(false)
		return
	if not _lockin_cued:
		_lockin_cued = true
		_dim_footer(true)
		if versus:
			app.sound.ui("ui.vs")
	if not versus:
		return
	lockin.queue_redraw()
	lockin_band.set_reveal(Kit.ease_out_expo(clampf(t / 0.22, 0, 1)))
	var pop := Kit.ease_out_back(clampf((t - 0.08) / 0.3, 0, 1), 2.0)
	lockin_vs.scale = Vector2.ONE * lerpf(1.9, 1.0, pop)
	lockin_vs.modulate.a = clampf((t - 0.08) / 0.12, 0, 1)

## One on one with a random stage: the roll flicks the stage names under the VS (each hop with the
## roulette's tick) and lands with the lock; 加载中… follows while the match still loads.
func _animate_lockin_stage(delta: float, versus: bool) -> void:
	if not is_instance_valid(lockin_stage):
		return
	var roll: RefCounted = app.selection.stage_roll
	lockin_stage.visible = versus and roll.active and app.selection.rolled_lockin()
	_lockin_land_time += delta
	if not lockin_stage.visible:
		_lockin_hop = -1
		_lockin_landed = false
		return
	lockin_stage.queue_redraw()
	var hop: int = roll.hop_count()
	var landed: bool = roll.landed()
	if hop == _lockin_hop and landed == _lockin_landed:
		return
	var first := _lockin_hop < 0
	_lockin_hop = hop
	if landed and not _lockin_landed:
		_lockin_landed = true
		_lockin_land_time = 0.0
		_ui_cue("ui.lock")
	elif not first and not landed:
		_ui_cue("ui.roulette")

func _draw_lockin_stage(canvas: Control) -> void:
	var roll: RefCounted = app.selection.stage_roll
	var visual = catalog.stages.get(roll.shown())
	if visual == null or roll.clock <= 0.0 and roll.hop_count() == 0 and app.selection.lockin_time() < 0.15:
		return
	var appear := Kit.ease_out(clampf(app.selection.lockin_time() / 0.3, 0.0, 1.0))
	var landed: bool = roll.landed()
	var pop := 1.0
	if landed and _lockin_land_time < 0.35:
		pop = lerpf(1.25, 1.0, Kit.ease_out_back(_lockin_land_time / 0.35, 1.6))
	var center := canvas.size.x * 0.5
	var color := Color(Kit.PAPER, appear * (1.0 if landed else 0.62))
	Kit.text_aligned(canvas, catalog.display_font, visual.display_name, Vector2(center, 44), int(34 * pop), color, 1, 5)
	var w := Kit.width(catalog.display_font, visual.display_name, 34) * 0.5 + 18.0
	for side in [-1.0, 1.0]:
		Kit.diamond(canvas, Vector2(center + side * w, 32), 4, Color(Kit.GOLD, appear * 0.85))
	if app.selection.loading:
		Kit.text_aligned(canvas, catalog.title_font, "加载中…", Vector2(center, 76), 15, Color(Kit.PAPER_DIM, 0.6 + 0.4 * sin(motion_time * 4.0)), 1, 3)

func _draw_lockin(canvas: Control) -> void:
	var t: float = maxf(app.selection.lockin_time(), 0.0)
	var veil := Kit.ease_out(clampf(t / 0.2, 0, 1))
	canvas.draw_colored_polygon(Kit.chamfer(Rect2(Vector2.ZERO, canvas.size), 16, 5), Color(Kit.INK_900, 0.62 * veil))

func _dim_footer(dimmed: bool) -> void:
	for id: String in ["back", "start"]:
		var node: BaseButton = actions.get(id)
		if node != null:
			node.disabled = dimmed
			node.modulate.a = 0.35 if dimmed else 1.0
	if is_instance_valid(app.device_notice):
		app.device_notice.modulate.a = 0.35 if dimmed else 1.0
	if not dimmed:
		app._validate_setup()

## Arrow-key focus inside the grid wraps on both axes like the selection cursors;
## reveal() keeps Tab cycling through the grid, back and start.
func _link_grid() -> void:
	var columns := Selection.COLS
	var rows := int(roster_cells.size() / float(columns))
	for i in range(roster_cells.size()):
		var card := roster_cells[i]
		var row := int(i / float(columns))
		var column := i % columns
		card.focus_neighbor_left = card.get_path_to(roster_cells[row * columns + posmod(column - 1, columns)])
		card.focus_neighbor_right = card.get_path_to(roster_cells[row * columns + posmod(column + 1, columns)])
		card.focus_neighbor_top = card.get_path_to(roster_cells[posmod(row - 1, rows) * columns + column])
		card.focus_neighbor_bottom = card.get_path_to(roster_cells[posmod(row + 1, rows) * columns + column])

func _draw_roster_plate(canvas: Control) -> void:
	SelectStyle.look().roster_plate(canvas)

## The character `slot`'s showcase presents: a random pick's rolled member while it is being
## revealed, the latest landed member while a line-up rolled at once lands, else the one under
## the cursor (a teaser too).
func _shown_id(slot: int) -> String:
	if app.selection.revealing(slot):
		return app.selection.reveal_id[slot]
	var showcase: Control = fighter_portraits[slot]
	var team: Array = app.teams[slot]
	var landed: int = showcase.reels_landed()
	if showcase.reels > 1 and showcase.rolling() and landed > 0 and team.size() >= showcase.reels:
		return team[team.size() - showcase.reels + landed - 1]
	var under: String = app.selection.cell_id(slot)
	return under if catalog.teasers.has(under) else app.characters[slot]

func _cell_kind(slot: int) -> String:
	if app.selection.revealing(slot):
		return "character"
	var id: String = app.selection.cell_id(slot)
	return "random" if id == Selection.RANDOM else ("empty" if id.is_empty() else "character")

## Grid cursor of `slot` as presented: while its random roulette spins it stays on the
## random cell, so the rolled character is revealed only when the roulette lands.
func _shown_cell(slot: int) -> int:
	return roster_cells.size() - 1 if fighter_portraits[slot].rolling() else app.selection.cursor_cell(slot)

## Whether `slot`'s grid cursor shows: not once the side has finished picking (its picks carry
## its seal), except on the random cell while a random lock is still spinning, and not for a CPU
## picking for itself until it starts.
func _cursor_shown(slot: int) -> bool:
	if slot == 1 and app.selection.cpu_hidden():
		return false
	return not app.selection.ready[slot] or fighter_portraits[slot].rolling()

## Grid cursors, lock seals and backdrop tints; refreshed on every change and again when
## a roulette lands.
func _sync_cells() -> void:
	if app.screen != "setup" or fighter_portraits.size() != 2: return
	var accents: Array[Color] = []
	var shown: Array[bool] = []
	for slot in range(2):
		accents.append(catalog.visual(_shown_id(slot)).accent)
		shown.append(fighter_portraits[slot]._shown_kind() == "character" and fighter_portraits[slot].visible)
	if backdrop != null and backdrop.has_method("set_accents"):
		backdrop.set_accents(accents, shown)
	var ids: Array[String] = app.selection.cells()
	var team_mode: bool = app.format == "team"
	for i in range(roster_cells.size()):
		var card := roster_cells[i]
		card.cursors.clear()
		card.locked.assign(app.selection.ready)
		for slot in range(2):
			var rolling: bool = fighter_portraits[slot].rolling()
			if _cursor_shown(slot) and _shown_cell(slot) == i: card.cursors.append(slot)
			# A picked card carries its side's seal: every member of a team line-up, the locked
			# pick one on one (a random pick's only once its roulette has landed).
			var team: Array = app.teams[slot]
			if team_mode:
				var member: int = team.find(ids[i])
				card.picked[slot] = member >= 0 and fighter_portraits[slot].member_landed(member)
			else:
				card.picked[slot] = app.selection.ready[slot] and not rolling and ids[i] == app.characters[slot]
		card.queue_redraw()

## `slot`'s player tried to pick a character they may only look at (selection_controller.barred()).
func refuse_locked(slot: int) -> void:
	if app.screen == "setup" and fighter_portraits.size() == 2:
		fighter_portraits[slot].refuse()

func refresh_setup() -> void:
	if app.screen != "setup" or fighter_portraits.size() != 2: return
	var selection: RefCounted = app.selection
	for slot in range(2):
		var kind := _cell_kind(slot)
		var shown := _shown_id(slot)
		var visual: Resource = catalog.visual(shown)
		var definition: Resource = app.combat.catalog.characters.get(shown)
		var active: bool = app.mode == "local" or selection.active_slot == slot or selection.picking(slot)
		# A CPU picking for itself shows nothing until P1 has finished; then its panel slides in.
		var hidden: bool = slot == 1 and selection.cpu_hidden()
		if fighter_portraits[slot].visible and hidden:
			fighter_portraits[slot].visible = false
		elif not fighter_portraits[slot].visible and not hidden:
			fighter_portraits[slot].visible = true
			fighter_portraits[slot].hold_entry(0.0)
		fighter_names[slot].visible = not hidden
		fighter_portraits[slot].locked = Unlocks.lines(shown) if kind == "character" and selection.barred(slot, shown) else []
		fighter_portraits[slot].set_team(team_avatars(slot), app.TEAM_SIZE if app.format == "team" else 0)
		fighter_portraits[slot].configure(kind, visual, definition, selection.ready[slot], active, selection.rolled[slot], selection.spin_serial[slot],
			selection.reels[slot])
		fighter_names[slot].text = visual.display_name if kind == "character" else ("随机角色" if kind == "random" else "敬请期待")
		# A side reads 已就绪 once its last pick has landed (a random one spins first).
		var settled: bool = selection.ready[slot] and not fighter_portraits[slot].rolling()
		fighter_states[slot].text = "已就绪" if settled else ("选择中…" if active or selection.ready[slot] else "")
		fighter_states[slot].modulate = Kit.player_color(slot)
		slot_buttons[slot].text = "P1" if slot == 0 else ("木桩" if app.mode == "practice" else "AI" if app.mode == "cpu" else "P2")
	_sync_cells()
	var current := roster_cells[_shown_cell(selection.active_slot)]
	take_focus(current)
	roster_scroll.ensure_control_visible.call_deferred(current)
	app.start_button.text = "确认 P%d" % [selection.active_slot + 1] if app.mode == "local" else "确认"
	app._validate_setup()

# --- Stage select -------------------------------------------------------------------

## The stage screen (the 场景选择 setting on 手动; a random stage is rolled on the order screen or
## under the select screen's VS instead). In a team match its button leads on to the order screen.
func stages() -> void:
	on_paper = Haku.active()
	if on_paper:
		painted_backdrop(true)
	else:
		_backdrop(Color("27304f"), Color("4a2034"))
	_header("选择场景", _mode_chip(), steps().find("场景")).ink = on_paper
	preview = StagePreview.new()
	preview.frame = STAGE_FRAME
	preview.display_font = catalog.display_font
	preview.numeric_font = catalog.numeric_font
	for slot in range(2):
		preview.avatars.append(card_art(app.characters[slot]))
		if app.team_match():
			preview.teams.append(team_avatars(slot))
	add_child(preview)
	stage_list = StageList.new(STAGE_COLUMN)
	add_child(stage_list)
	for id: String in catalog.stages:
		var visual = catalog.stages[id]
		var card := StageCard.new()
		card.name = "stage_" + id
		card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		card.caption = visual.display_name
		card.preview = visual.thumbnail
		card.title_font = catalog.title_font
		card.body_font = catalog.body_font
		card.pressed.connect(func(): app.point_stage(id))
		stage_list.add_card(card)
		actions["stage_" + id] = card
		stage_cards[id] = card
	# 开战 in the middle of the bottom line (FOOT_LINE), the device notice over it. In a
	# team match the button reads 确定: the order screen comes before the fight.
	# The corner icon leads out of the match, as on the select screen: there is no way back to it.
	corner_back("back", app.selection_back_label(), app.selection_back)
	app.device_notice = prompt_label(Rect2(250, 606, 780, 30), Haku.SUMI_SOFT if on_paper else Kit.PAPER_DIM)
	app.start_button = button("start", "确定" if app.team_match() else "开战", foot_button(), func(): app.selection.confirm(0), true, true, 25)
	_own_cursor()
	refresh_stages(true)
	reveal()

## `instant` places the column without easing (the screen's first frame).
func refresh_stages(instant: bool = false) -> void:
	for id: String in stage_cards:
		stage_cards[id].selected = id == app.stage_id
		stage_cards[id].queue_redraw()
	if preview != null and catalog.stages.has(app.stage_id):
		preview.set_stage(catalog.stages[app.stage_id])
	if stage_cards.has(app.stage_id):
		take_focus(stage_cards[app.stage_id])
		if stage_list != null:
			stage_list.reveal(stage_cards[app.stage_id], instant)
	app._validate_setup()
	app.warm_match()

# --- Order screen (出场顺序) ------------------------------------------------------------------

## How the order and result screens tag a side: P1, P2, or AI for the computer's.
func side_tag(slot: int) -> String:
	return "P1" if slot == 0 else ("AI" if app.mode == "cpu" else "P2")

func order() -> void:
	var screen := OrderScreen.new()
	var tags: Array[String] = [side_tag(0), side_tag(1)]
	screen.players.assign([app.player_name(0), app.player_name(1)])
	screen.ladder = app.ladder_ratings
	screen.setup(catalog, SelectStyle.current, app.selection.order, app.selection.stage_roll, catalog.stages, app.stage_id, tags, _ui_cue)
	screen.member_pointed.connect(func(slot: int, id: String) -> void: app.selection.order_point(slot, id))
	screen.member_pressed.connect(func(slot: int, id: String) -> void: app.selection.order_click(slot, id))
	add_child(screen)
	order_screen = screen
	var paper: bool = screen.look == "hakuboku"
	on_paper = paper
	var header := _header("出场顺序", _mode_chip(), steps().find("顺序"))
	header.ink = paper
	_order_chrome.append(header)
	# The corner icon leads out of the match, as on the select and stage screens (there is no way back to
	# them); 确认 stands alone in the middle.
	var back := corner_back("back", app.selection_back_label(), app.selection_back)
	app.start_button = button("start", "确认", Rect2(533, 640, 214, 48), app.selection.order_place_all, true, true, 22)
	app.device_notice = prompt_label(Rect2(160, 690, 960, 28), Color(Kit.INK_900, 0.8) if paper else Kit.PAPER_DIM)
	for node: Control in [back, app.start_button, app.device_notice]:
		node.focus_mode = Control.FOCUS_NONE
		_order_chrome.append(node)
	reveal()
	# Nothing holds the focus here (unless a page on the system layer does).
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and not (app.system != null and app.system.is_ancestor_of(focused)):
		focused.release_focus()
	app._validate_setup()

func _animate_order() -> void:
	if app.screen != "order" or not is_instance_valid(order_screen):
		return
	var order_state: RefCounted = app.selection.order
	var owner: int = app.selection.order_owner()
	order_screen.pointer_slot = owner if order_state.ordering() else -1
	if order_state.ordering() and is_instance_valid(app.start_button):
		# 确认 places the first player's side: nothing to do once it is placed.
		var blocked: bool = (app.mode == "local" and app.devices[0] == app.devices[1]) or not app._devices_ready()
		app.start_button.disabled = blocked or not order_state.can_order(owner)
	if not order_state.revealing():
		return
	var fade := 1.0 - clampf(order_state.reveal_clock / 0.2, 0.0, 1.0)
	for node: Control in _order_chrome:
		if is_instance_valid(node):
			node.modulate.a = fade
			if node is BaseButton:
				node.disabled = true

# --- Battle footer and pause ------------------------------------------------------------

func battle() -> void:
	battle_style = true
	# No transition into a fight, but the next screen change starts from here (a
	# rematch's result screen gets its transition too).
	_last_screen = "battle"
	var keys: Array = []
	if app.mode == "practice":
		keys.append(["practice_options", "练习设置", "fn+F3" if OS.has_feature("macos") else "F3", app.show_practice_options])
		keys.append(["practice_reset", "重置练习", "delete" if OS.has_feature("macos") else "Backspace", app.reset_practice])
	var widths: Array[float] = []
	var total := FOOTER_GAP * maxf(keys.size() - 1, 0)
	for entry: Array in keys:
		widths.append(_footer_key_width(entry[1], entry[2]))
		total += widths[-1]
	var x := roundf(640.0 - total * 0.5)
	for i in range(keys.size()):
		var entry: Array = keys[i]
		var node := button(entry[0], entry[1], Rect2(x, 694, widths[i], 26), entry[3], false, false, 13)
		node.focus_mode = Control.FOCUS_NONE
		node.hotkey = entry[2]
		x += widths[i] + FOOTER_GAP
	if app.online != null:
		# Online the connection's signal, in the bottom-left corner as on the other screens: under
		# P1's gauge, on the line of 天梯匹配's slim bar under P2's (match_status.gd).
		net_status = NetBadge.new()
		net_status.name = "net_status"
		net_status.app = app
		net_status.font_size = 14
		net_status.position = FOOTER_SIGNAL.position
		net_status.size = FOOTER_SIGNAL.size
		add_child(net_status)
		# Rebuilt with the footer on return from Esc. The session owns the
		# clock so the menu never restarts or delays recovery.
		recovery_overlay = RecoveryOverlay.new()
		recovery_overlay.app = app
		add_child(recovery_overlay)
		_refresh_connection()

func _refresh_connection() -> void:
	recovery_overlay.refresh()
	net_status.visible = not recovery_overlay.visible
	if net_status.visible:
		# Warnings stay legible even when the regular HUD fades out.
		net_status.modulate.a = 1.0 if net_status.warning() else app.view.hud.chrome

## Battle footer: room between its hotkey buttons, and one button's width (label, keycap and
## the margin the footer's buttons have always had).
const FOOTER_GAP := 16.0
## Online, the connection's signal in the footer: in the bottom-left corner under P1's gauge (its
## crest's left edge), its line's middle on 天梯匹配's slim bar's (match_status.FIGHT_BOTTOM).
const FOOTER_SIGNAL := Rect2(24, 692, 240, 26)

func _footer_key_width(value: String, key: String) -> float:
	var font: Font = catalog.body_font
	var h := 26.0
	var cap := maxf(h - 8, Kit.width(font, key, int((h - 8) * 0.56)) + (h - 8) * 0.6) + 8
	return ceilf(Kit.width(font, value, 13) + cap + 64)

func pause(reason: String) -> void:
	battle_style=false
	# 破墨宿命: the list on its scroll, the 招式速查 on its leaf and the footer, all ink on paper.
	on_paper = true
	var brush := Haku.active()
	_pause_veil()
	paint(Rect2(0, 0, 1280, 720), _draw_pause_panel)
	var width := pause_width()
	var top := PAUSE_PAPER_TOP if brush else 252.0
	if brush and reason.contains("\n"):
		# Clear of a second line (a pad that came unplugged).
		top += PAUSE_PAPER_LINE
	var left := pause_axis() - width * 0.5
	var resume:=button("resume","继续练习" if app.mode=="practice" else "继续对战",Rect2(left,top,width,44 if brush else 54),func():app.set_paused(false),false,false,PAUSE_RESUME_FONT)
	resume.list_row = true
	resume.disabled=not app._devices_ready()
	var items := [["restart","重置练习" if app.mode=="practice" else "重新开始比赛",app.start_match],
		["settings","游戏设置",app.show_settings],["move_list","帮助",app.show_help]]
	if app.mode=="practice":
		items.insert(1, ["practice_options","练习设置",app.show_practice_options])
	# 无尽试炼 neither restarts a stage nor picks again: 返回主菜单 leaves the run for the home screen's
	# 继续第N关, and costs the stage (main.leave_arcade()).
	var run: bool = app.arcade_on()
	if run:
		items.remove_at(0)
	else:
		items.append(["setup","返回选人",app.show_setup])
	items.append(["main_menu","返回主菜单",app.leave_arcade if run else app.show_home])
	items.append(["quit","退出游戏",app.system.confirm_quit])
	if app.bot_room != null:
		items = [["settings","游戏设置",app.show_settings],["move_list","帮助",app.show_help],
			["leave_match","离开对战",app.online_leave_room]]
	if app.online != null:
		items = [["settings","游戏设置",app.show_settings],["move_list","帮助",app.show_help],
			["leave_match","离开对战",app.online_quit_match]]
	for i in range(items.size()):
		var y := top + PAUSE_PAPER_PITCH * (i + 1) if brush else 318.0 + i * 50
		button(items[i][0],items[i][1],Rect2(left,y,width,44),items[i][2],false,false,PAUSE_FONT).list_row = true
	var notice := label(reason,Rect2(pause_axis() - 150,184 if brush else 206,300,26 if brush else 40),14,Haku.SHU if brush else Kit.GOLD_HI,false,HORIZONTAL_ALIGNMENT_CENTER)
	if brush:
		Haku.paper_label(notice, Haku.SHU)
	take_focus(actions.settings if resume.disabled else resume)
	reveal()

func _draw_pause_panel(canvas: Control) -> void:
	if Haku.active():
		_draw_pause_paper(canvas)
		return
	var edge := pause_edge()
	var panel := PackedVector2Array([Vector2(0, 0), Vector2(edge, 0), Vector2(edge - 50, 720), Vector2(0, 720)])
	var colors := PackedColorArray([Color(Kit.INK_800, 0.97), Color(Kit.INK_800, 0.9), Color(Kit.INK_900, 0.9), Color(Kit.INK_900, 0.97)])
	canvas.draw_polygon(panel, colors)
	canvas.draw_line(Vector2(edge, 0), Vector2(edge - 50, 720), Kit.GOLD, 2.0, true)
	canvas.draw_line(Vector2(edge + 10, 0), Vector2(edge - 40, 720), Color(Kit.CRIMSON, 0.7), 1.0, true)
	var axis := pause_axis()
	Kit.text_aligned(canvas, catalog.display_font, _menu_title(), Vector2(axis, 150), 76, Kit.PAPER, 1, 6)
	var model = app.combat
	Kit.text_aligned(canvas, catalog.title_font, _pause_info(), Vector2(axis, 186), 16, Kit.GOLD_HI, 1, 3)
	Kit.rule(canvas, Vector2(axis - pause_width() * 0.5, 200), Vector2(axis + pause_width() * 0.5, 200), Kit.GOLD, 1.5)
	# Quick reference for the specials of this player's fighter (in a team match, the member on the
	# field): P1's, or online this machine's side.
	var fighter_id: String = model.fighters[_menu_slot()].character
	var definition = model.catalog.characters.get(fighter_id)
	if definition == null:
		return
	var card := PAUSE_CARD
	var shape := Kit.chamfer(card, 18, 5)
	Kit.gradient_fill(canvas, shape, Color(Kit.INK_700, 0.9), Color(Kit.INK_900, 0.92))
	Kit.frame(canvas, shape, Kit.GOLD, 0.9, 2.0, 1.0)
	Kit.text(canvas, catalog.display_font, catalog.characters[fighter_id].display_name + " · 招式速查", Vector2(card.position.x + 26, card.position.y + 62), 30, Kit.PAPER, 4)
	Kit.rule_out(canvas, card.position + Vector2(24, 82), card.position + Vector2(card.size.x - 24, 82), Color(Kit.GOLD, 0.7))
	# Name over description (GuidePages.move_row), the cost left in the description: seven rows
	# fill the card at PAUSE_PITCH; a longer list tightens the pitch.
	var count: int = definition.move_list.size()
	var pitch := minf(PAUSE_PITCH, floorf((card.size.y - 126.0) / maxi(count, 1)))
	var faces: Array[Font] = [catalog.title_font, catalog.body_font, catalog.numeric_font]
	for i in range(count):
		var row: Dictionary = definition.move_list[i]
		var line := Rect2(card.position.x + 20, card.position.y + 102 + i * pitch, card.size.x - 40, pitch - 4)
		GuidePages.move_row(canvas, faces, line, row.input, row.name, row.description, 212.0, 20.0)

func _draw_pause_paper(canvas: Control) -> void:
	Haku.scroll(canvas, PAUSE_SCROLL)
	Kit.text_aligned(canvas, catalog.display_font, _menu_title(), Vector2(pause_axis(), 132), 84, Haku.SUMI, 1)
	var model = app.combat
	Kit.tracked(canvas, catalog.title_font, _pause_info(), Vector2(pause_axis(), 174), 16, Haku.SUMI_SOFT, 2.0, 1)
	var fighter_id: String = model.fighters[_menu_slot()].character
	var definition = model.catalog.characters.get(fighter_id)
	if definition == null:
		return
	var card := PAUSE_CARD
	Haku.leaf(canvas, card)
	var heading: String = catalog.characters[fighter_id].display_name + " · 招式速查"
	Kit.text(canvas, catalog.display_font, heading, Vector2(card.position.x + 26, card.position.y + 64), 34, Haku.SUMI)
	var count: int = definition.move_list.size()
	var pitch := minf(PAUSE_PITCH, floorf((card.size.y - 126.0) / maxi(count, 1)))
	var faces: Array[Font] = [catalog.title_font, catalog.body_font, catalog.numeric_font]
	for i in range(count):
		var row: Dictionary = definition.move_list[i]
		var line := Rect2(card.position.x + 20, card.position.y + 102 + i * pitch, card.size.x - 40, pitch - 4)
		GuidePages.move_row(canvas, faces, line, row.input, row.name, row.description, 212.0, 20.0, true)

func _pause_info() -> String:
	var model = app.combat
	if model.practice:
		return "修炼模式"
	var info := "第%d回合  ·  比分 %d : %d" % [model.round_number, model.wins[0], model.wins[1]]
	if app.arcade_on():
		info = "%s  ·  第%d回合  ·  剩余挑战次数%d" % [ArcadeRun.stage_name(app.arcade.stage), model.round_number, app.arcade.tries_left()]
	return info

## The pause menu's heading: online the match goes on behind it (菜单, not 暂停).
func _menu_title() -> String:
	return "菜单" if app.online != null else "暂停"

## Whose moves the pause menu lists: P1's, online this machine's side.
func _menu_slot() -> int:
	return app.online.local_slot if app.online != null else 0

# --- Result -------------------------------------------------------------------------------

func refresh_bot_result() -> void:
	var replay: Button = actions.replay
	var back: Button = actions.home
	var places := ResultScreen.row(SelectStyle.current, 2 if app.bot_room.again else 1)
	replay.visible = app.bot_room.again
	back.position = places[-1].position
	back.size = places[-1].size
	take_focus(replay if replay.visible else back)

func result() -> void:
	var model = app.combat
	var winner: int = model.match_winner
	# The winner's last fighter standing (a team match can end on a draw; then its next member)
	# in front, the rest of its line-up behind, in fighting order from left to right.
	var front: String = model.member(winner)
	var line_up: Array[String] = []
	var score := ""
	if model.format == "team":
		var team: Array = model.teams[winner]
		var standing := mini(model.eliminated[winner], team.size() - 1)
		for n in range(team.size()):
			if n != standing:
				line_up.append(team[n])
	else:
		score = "%d : %d" % [model.wins[0], model.wins[1]]
	var stage = catalog.stages.get(app.stage_id)
	var screen := ResultScreen.new()
	screen.tag = side_tag(winner)
	screen.winner_name = app.player_name(winner)
	screen.lost = app.lost_to(winner)
	screen.setup(catalog, SelectStyle.current, winner, front, line_up, score, stage.thumbnail if stage != null else null)
	add_child(screen)
	var layout: Dictionary = ResultScreen.LAYOUT[screen.look]
	on_paper = screen.look == "hakuboku"
	if app.bot_room != null:
		var panel := RankResult.new()
		panel.setup(app, on_paper, app.bot_room.UNRANKED)
		add_child(panel)
		var positions := ResultScreen.row(screen.look, 2)
		button("replay", "再来一场", positions[0], app.rematch, false, true, layout.fonts[0]).shu_focus = true
		back_button("home", "返回房间列表", positions[1], app.online_leave_room, layout.fonts[1]).shu_focus = true
		refresh_bot_result()
		reveal()
		return
	if app.arcade_on():
		_arcade_result(screen.look, layout)
		reveal()
		return
	var places := ResultScreen.row(screen.look, 3)
	var replay := button("replay", "再来一场", places[0], app.rematch, false, true, layout.fonts[0])
	take_focus(replay)
	if app.online != null and (app.online.kind == "random" or not app.ranked.game_of(app.online).is_empty()):
		var score_panel := RankResult.new()
		score_panel.setup(app, on_paper)
		add_child(score_panel)
	if app.online != null and app.online.kind == "random":
		button("setup", "继续匹配", places[1], app.continue_matching, false, true, layout.fonts[1])
		back_button("home", "返回主菜单", places[2], app.leave_random, layout.fonts[1])
	else:
		back_button("setup", "返回选人", places[1], app.show_setup, layout.fonts[1])
		# Online the last button takes both machines back to the room page.
		if app.online != null:
			back_button("home", "返回房间", places[2], app.online_back, layout.fonts[1])
		else:
			back_button("home", "返回主菜单", places[2], app.show_home, layout.fonts[1])
	for id in ["replay", "setup", "home"]:
		actions[id].shu_focus = true
	if app.online != null:
		# On the buttons' line, before 再来一场 and after the connection's signal (system_corner.BADGE).
		vote_line = label("", Rect2(150, 670, places[0].position.x - 24.0 - 150.0, 28), 16, Kit.PAPER_DIM, false, HORIZONTAL_ALIGNMENT_RIGHT)
		vote_line.name = "vote_line"
		refresh_votes()
	reveal()

## 无尽试炼's result: a won stage has no buttons, only the way on (ArcadeNext) on their line; a lost
## one offers 继续挑战 (the same stage again), 重新选人 (the same stage with another line-up) and 返回主菜单
## (the run waits there at this stage), with the tries left on their line, where the online vote's words
## stand.
func _arcade_result(look: String, layout: Dictionary) -> void:
	if app.arcade.advance_left < 0.0:
		var places := ResultScreen.row(look, 3)
		var retry := button("arcade_retry", "继续挑战", places[0], app.arcade_retry, false, true, layout.fonts[0])
		button("arcade_repick", "重新选人", places[1], app.arcade_repick, false, true, layout.fonts[1])
		back_button("home", "返回主菜单", places[2], app.show_home, layout.fonts[1])
		for id in ["arcade_retry", "arcade_repick", "home"]:
			actions[id].shu_focus = true
		take_focus(retry)
		var tries := label("剩余挑战次数%d" % app.arcade.tries_left(), Rect2(150, 670, places[0].position.x - 24.0 - 150.0, 28), 18, Kit.GOLD_HI, true, HORIZONTAL_ALIGNMENT_RIGHT)
		tries.name = "arcade_tries"
		if on_paper:
			Haku.paper_label(tries, Haku.SUMI)
		return
	var next := ArcadeNext.new()
	next.app = app
	next.font = catalog.title_font
	next.paper = look == "hakuboku"
	var line := ResultScreen.row(look, 3)
	next.position = line[0].position
	next.size = line[0].merge(line[2]).size
	add_child(next)

# --- 无尽试炼's end ----------------------------------------------------------------------------

## The page a run ends on (arcade_end.gd), straight after its last fight: the player's line-up in the
## result screen's look, how far the run got, the board of its format (trial_board.gd); 重新挑战 (a new
## run with the same line-up) and 返回主菜单 (the run ends there).
func arcade_end() -> void:
	var run: ArcadeRun = app.arcade
	var model = app.combat
	var front: String = model.member(0)
	var line_up: Array[String] = []
	if model.format == "team":
		for id: String in model.teams[0]:
			if id != front:
				line_up.append(id)
	var stage = catalog.stages.get(app.stage_id)
	var screen := ArcadeEnd.new()
	screen.setup_run(catalog, SelectStyle.current, run, front, line_up, stage.thumbnail if stage != null else null)
	add_child(screen)
	var layout: Dictionary = ResultScreen.LAYOUT[screen.look]
	on_paper = screen.look == "hakuboku"
	var places := ResultScreen.row(screen.look, 2)
	var again := button("arcade_again", "重新挑战", places[0], app.arcade_again, false, true, layout.fonts[0])
	back_button("home", "返回主菜单", places[1], app.show_home, layout.fonts[1])
	for id in ["arcade_again", "home"]:
		actions[id].shu_focus = true
	trial_board = TrialBoard.new()
	trial_board.build(self)
	take_focus(again)
	reveal()

## The buttons' focus ring again, after one of them came or went.
func link_visible() -> void:
	_link_focus()

## Online: 再来一场 is a vote (online_flow.gd). Ours dims the button; the line says who waits, brighter
## when it is the other player, waiting for us.
func refresh_votes() -> void:
	if app.screen != "result" or app.net_flow == null or not is_instance_valid(vote_line):
		return
	var votes: Array = app.net_flow.votes
	var mine: bool = votes[app.net_flow.local()]
	var theirs: bool = votes[app.net_flow.remote()]
	var returning: bool = not app.net_flow.pending_return.is_empty()
	var replay: Button = actions.get("replay")
	if replay != null and replay.disabled != (mine or returning):
		replay.disabled = mine or returning
		if replay.disabled and replay.has_focus():
			take_focus(actions.setup)
	var asked := theirs and not mine
	vote_line.text = "等待对手确认…" if mine and not theirs else ("对手想再来一场" if asked else "")
	if returning:
		vote_line.text = "等待对手结算…"
	if on_paper:
		Haku.paper_label(vote_line, Haku.SUMI if asked else Haku.SUMI_DIM)
	else:
		vote_line.add_theme_color_override("font_color", Kit.GOLD_HI if asked else Kit.PAPER_DIM)

# --- Help -------------------------------------------------------------------------------------

func help(page: String = "start", character_id: String = "") -> void:
	on_paper = true
	painted_backdrop()
	# Over whatever screen it opened on (the system layer): back is back to that screen.
	page_top("操作指南", "home", app.close_help)
	help_character = character_id if not character_id.is_empty() else app.menu_character()
	tab_strip(HELP_TABS.map(func(entry: Array) -> Array:
		var target: String = entry[2]
		return [entry[0], entry[1], func(): _help_page(target)]))
	# The character choice stays across the move tabs; the general ones hide it. It is changed in
	# place like a setting (< 名字 >), not through a dropdown.
	var selector := Cycler.new()
	selector.name = "guide_character"
	selector.font = catalog.title_font
	selector.font_size = 19
	selector.position = FIGHTER_CHOICE.position
	selector.size = FIGHTER_CHOICE.size
	selector.portrait = func(index: int) -> Texture2D: return card_art(app.combat.catalog.characters.keys()[index])
	var ids: Array = app.combat.catalog.characters.keys()
	for id in ids:
		selector.add_item(app.combat.catalog.characters[id].display_name)
	selector.item_selected.connect(func(index: int): _help_page(help_tab, ids[index]))
	add_child(selector)
	actions["guide_character"] = selector
	_show_help(page)
	actions[_help_tab_id(help_tab)].grab_focus()
	reveal()
	link_tabs(selector)

## The guide tab's action id for `page`.
static func _help_tab_id(page: String) -> String:
	for entry: Array in HELP_TABS:
		if entry[2] == page:
			return entry[0]
	return HELP_TABS[0][0]

## Switches the guide to `page` (and character `id`, if given) in place: only the page
## panel is rebuilt, and focus stays on the tab or selector that asked for it.
func _help_page(page: String, id: String = "") -> void:
	if page == help_tab and (id.is_empty() or id == help_character):
		return
	if not id.is_empty():
		help_character = id
	_show_help(page)
	_link_focus()
	link_tabs(actions.guide_character)

## The open page (GuidePages): a general one in two columns, a character page as one table across it.
func _show_help(page: String) -> void:
	help_tab = page
	for entry in HELP_TABS:
		var tab: Button = actions[entry[0]]
		tab.selected = entry[2] == page
		tab.queue_redraw()
	var selector: Control = actions.guide_character
	selector.visible = page in FIGHTER_PAGES
	selector.select(app.combat.catalog.characters.keys().find(help_character))
	if guide_pages == null:
		guide_pages = GuidePages.new(self)
	show_tab(func(): guide_pages.build(page, help_character))

# --- Practice options ---------------------------------------------------------------------

## 练习设置 (PracticePanel): option rows over the paused practice fight.
func training_options() -> void:
	battle_style = false
	on_paper = true
	_pause_veil()
	PracticePanel.new().build(self)

# --- Builders -----------------------------------------------------------------------------

## Width of a menu list column whose rows show `labels` at `font_size` (see LIST_TRAILER).
func _list_width(labels: Array, font_size: int) -> float:
	var widest := 0.0
	for value: String in labels:
		widest = maxf(widest, Kit.width(catalog.title_font, value, font_size))
	return ceilf(widest + LIST_TRAILER)

const PAUSE_CARD := Rect2(470, 96, 754, 544)
const PAUSE_PITCH := 60.0
## 破墨宿命's pause menu: the scroll, the list's first row and its pitch (one for every row).
const PAUSE_SCROLL := Rect2(0, 0, 396, 720)
const PAUSE_PAPER_TOP := 214.0
const PAUSE_PAPER_PITCH := 54.0
const PAUSE_PAPER_LINE := 30.0

func pause_width() -> float:
	return maxf(_list_width(PAUSE_LABELS, PAUSE_FONT), _list_width(["继续对战", "继续练习"], PAUSE_RESUME_FONT))

func pause_axis() -> float:
	return (PAUSE_SCROLL.end.x - Haku.ROD - Haku.MOUNTING) * 0.5 if Haku.active() else pause_edge() * 0.5 - 16.0

## Where the pause sidebar's slanted edge meets the top of the screen; it leans in by 50 px
## to the bottom and stays clear of the column all the way down.
func pause_edge() -> float:
	return 48.0 + pause_width() + 112.0

## Decorative custom-drawn control; `painter` receives the control to draw on.
func paint(bounds: Rect2, painter: Callable) -> Control:
	var node := Control.new()
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.focus_mode = Control.FOCUS_NONE
	node.draw.connect(func(): painter.call(node))
	_host.add_child(node)
	return node

func prompt_label(bounds: Rect2, color: Color = Kit.PAPER_DIM) -> Label:
	var node := PromptLabel.new()
	node.color = color
	node.position = bounds.position
	node.add_theme_font_override("font", catalog.body_font)
	_host.add_child(node)
	node.size = bounds.size
	return node

func keycap(value: String, bounds: Rect2) -> void:
	paint(bounds, func(canvas: Control):
		Kit.keycap(canvas, catalog.body_font, value, Vector2(0, canvas.size.y * 0.5), canvas.size.y))

func label(value: String, bounds: Rect2, font_size: int = 18, color: Color = PAPER, serif: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, kind: String = "") -> Label:
	var node := Label.new()
	node.text = value
	node.position = bounds.position
	var face: Font = catalog.display_font if kind == "display" else (catalog.title_font if serif else catalog.body_font)
	node.add_theme_font_override("font", face)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(Kit.INK_900, 0.6))
	node.add_theme_constant_override("shadow_offset_y", 2)
	node.add_theme_color_override("font_outline_color", Color(Kit.INK_900, 0.85))
	node.add_theme_constant_override("outline_size", 6 if font_size >= 40 else (4 if font_size >= 20 else 3))
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(node)
	node.size = bounds.size
	return node

func button(id: String, value: String, bounds: Rect2, callback: Callable, primary: bool = false, arrow: bool = false, font_size: int = 23) -> Button:
	var node := DuelButton.new()
	node.name = id
	node.text = value
	node.position = bounds.position
	node.primary = primary
	node.on_ink = not on_paper
	node.battle_style = battle_style
	node.text_only = battle_style and bounds.size.y < 30
	node.arrow = arrow
	node.add_theme_font_override("font", catalog.body_font if battle_style else catalog.title_font)
	node.add_theme_font_size_override("font_size", font_size)
	# The cue is decided before the callback, which may tear this screen down.
	node.pressed.connect(_press_cue.bind(node))
	node.pressed.connect(callback)
	node.focus_entered.connect(_focus_cue)
	node.set_meta("sfx_hooked", true)
	_host.add_child(node)
	node.size = bounds.size
	actions[id] = node
	return node

## A button back to a shallower screen: the left-pointing chevron before its label.
func back_button(id: String, value: String, bounds: Rect2, callback: Callable, font_size: int = BACK_FONT) -> Button:
	var node := button(id, value, bounds, callback, false, false, font_size)
	node.back = true
	return node

## The main button on the bottom line, centred (FOOT_BUTTON).
func foot_button() -> Rect2:
	return Rect2(Vector2(640.0 - FOOT_BUTTON.x * 0.5, FOOT_LINE - FOOT_BUTTON.y * 0.5), FOOT_BUTTON)

func corner_back(id: String, value: String, callback: Callable) -> Button:
	var node := back_button(id, value, BACK_ICON, callback)
	node.icon_back = true
	# The label is only the icon's caption: it must not widen the button.
	node.clip_text = true
	node.size = BACK_ICON.size
	node.z_index = 2
	return node

func texture(value: Texture2D, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = value
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(node)
	return node

func rect(bounds: Rect2, color: Color) -> void:
	var node := ColorRect.new()
	node.position = bounds.position
	node.size = bounds.size
	node.color = color
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(node)

func rule(at: Vector2, length: float, color: Color) -> void:
	paint(Rect2(at - Vector2(0, 2), Vector2(length, 4)), func(canvas: Control):
		Kit.rule(canvas, Vector2(0, 2), Vector2(canvas.size.x, 2), color))

func slash(bounds: Rect2, color: Color, cut: float = 40) -> void:
	var stroke := Brush.new(bounds.position.x * 0.013)
	stroke.configure(bounds, color, cut * 0.5)
	_host.add_child(stroke)

func panel(bounds: Rect2) -> void:
	paint(bounds, func(canvas: Control):
		var area := Rect2(Vector2.ZERO, canvas.size)
		var shape := Kit.chamfer(area, 16, 5)
		Kit.gradient_fill(canvas, shape, Color(Kit.INK_700, 0.9), Color(Kit.INK_900, 0.93))
		Kit.frame(canvas, shape, Kit.GOLD, 0.85, 2.0, 1.0)
		Kit.brackets(canvas, area.grow(-6), 12, Color(Kit.GOLD_HI, 0.45), 1.2))
