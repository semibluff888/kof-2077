extends CanvasLayer
const Menu = preload("res://scripts/ui/menu_view.gd")
const Dialog = preload("res://scripts/ui/system_dialog.gd")
const MatchPrompt = preload("res://scripts/ui/match_prompt.gd")
const Corner = preload("res://scripts/ui/system_corner.gd")
const MatchStatus = preload("res://scripts/ui/match_status.gd")
const Notices = preload("res://scripts/ui/notices.gd")
const RecoveryOverlay = preload("res://scripts/ui/recovery_overlay.gd")
const FpsMeter = preload("res://scripts/ui/fps_meter.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
## Above the battle, the menus and their transitions; below --net-sim's readout (90).
const LAYER := 50
## The pause reason when a page closes over a fight whose controller is gone.
const DEVICE_REASON := "请重连手柄，或在游戏设置中切换为键盘。"

var app: Node2D
var corner: Control
var match_status: Control
var notices: Notices
var room_overlay: RecoveryOverlay
var fps: FpsMeter
## Builds the open page (help, settings); `page` names it, "" while none is open.
var menu: Control
var page: String = ""
## Holds the open dialog (`dialog`, null while none).
var dialogs: Control
var dialog: Control = null
## The look changed on the settings page: the screen under it is built again when the page closes.
var restyled: bool = false
## A controller came or went while a page was open: the screen under it reacts when it closes.
var joy_pending: bool = false
## What had the focus when the page or the dialog opened, given back when it closes.
var _page_focus: Control
var _dialog_focus: Control

func _init() -> void:
	name = "System"
	layer = LAYER

func _ready() -> void:
	corner = Corner.new()
	corner.app = app
	corner.system = self
	add_child(corner)
	menu = _overlay("Pages")
	# Over the pages (matching shows through 游戏设置 and 帮助), under the dialogs.
	match_status = MatchStatus.new()
	match_status.app = app
	match_status.system = self
	add_child(match_status)
	dialogs = _overlay("Dialogs")
	notices = Notices.new()
	notices.app = app
	notices.system = self
	add_child(notices)
	# Above any settings page or dialog, independent of the underlying
	# screen and its transitions. The battle footer owns its own overlay.
	room_overlay = RecoveryOverlay.new()
	room_overlay.app = app
	room_overlay.for_room = true
	add_child(room_overlay)
	fps = FpsMeter.new()
	fps.app = app
	fps.system = self
	add_child(fps)

func _process(_delta: float) -> void:
	room_overlay.refresh()
	if app.confirming_forfeit():
		room_overlay.visible = false

func _overlay(node_name: String) -> Control:
	var view := Menu.new()
	view.overlay = true
	view.app = app
	view.catalog = app.catalog
	view.name = node_name
	add_child(view)
	view.visible = false
	return view

## A page or a dialog is open: it takes the input (and the focus) from the screen under it.
func blocking() -> bool:
	return not page.is_empty() or dialog != null

## Offline a page or dialog stops the clocks. Online only a frozen room does.
func frozen() -> bool:
	return app.online.room_frozen() if app.online != null else blocking()

## Whether a screen under the layer must leave the focus where it is (MenuView.take_focus()).
func claims_focus() -> bool:
	return blocking()

## Whether what stands under the layer's own strips (天梯匹配's bar, the news) is 破墨宿命's paper: the
## open page's, else the screen's. Never in a fight.
func paper() -> bool:
	if not Haku.active() or match_status.in_fight():
		return false
	if not page.is_empty():
		return menu.on_paper
	return app.gui != null and app.gui.on_paper

## Whether the home screen's bar (home_bar.gd) is the top of what is up: on its poster and on the
## pages that are its tabs, not on 个人资料 over it.
func under_bar() -> bool:
	return app.screen == "home" and (page.is_empty() or page in app.HOME_PAGES)

## The open settings page's panel, for key capture, or null.
func settings_panel() -> RefCounted:
	return menu.settings_panel if page == "settings" else null

# --- Pages ---------------------------------------------------------------------------------------

## Opens the guide ("help") or the settings ("settings", on `sub`'s tab) over the current screen.
## Over an offline fight the fight is paused first (the pause menu stays under the page).
func open_page(which: String, sub: String = "") -> void:
	if page == which:
		return
	close_dialog(false)
	if app.screen == "battle":
		if app.online == null and not app.paused:
			app.set_paused(true)
		app._reset_inputs()
	var focus: Control = get_viewport().gui_get_focus_owner()
	if page.is_empty():
		_page_focus = focus if focus != null and not is_ancestor_of(focus) else null
	notices.hush("page")
	page = which
	if which == "settings":
		app.hold_rules()
	corner.drop()
	menu.page = which
	menu.clear()
	# The page turns in from the screen it opens over.
	menu.last_screen(app.screen)
	menu.visible = true
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	if which == "profile":
		menu.profile()
	elif which == "leaderboard":
		menu.leaderboard()
	elif which == "help":
		# In a fight it is the controls that are looked up; anywhere else it starts at the start.
		menu.help("basics" if app.screen == "battle" else "start")
	else:
		menu.settings(sub)

## Closes the open page: the screen under it shows again as it was, the page turning back off it
## (`transition`; a screen change closes it at once instead, its own transition reading the page);
## a tab of the home screen only fades.
func close_page(transition: bool = true) -> void:
	if page.is_empty():
		return
	var shot: Texture2D = Menu.Wipe.capture(get_viewport()) if transition else null
	var tab: bool = menu.on_home()
	notices.hush("page")
	page = ""
	menu.page = ""
	menu.clear()
	menu.last_screen("")
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if shot != null:
		# The page itself turns away: the transition reads the screen below it live.
		menu.turn_back(shot, tab)
	else:
		menu.visible = false
	if not transition:
		return
	var rebuilt := restyled
	restyled = false
	if rebuilt:
		app.rebuild_screen()
	if joy_pending:
		joy_pending = false
		app._on_joy_connection(-1, false)
	if app.screen == "battle" and app.paused and app.online == null and not app._devices_ready():
		app.set_paused(true, DEVICE_REASON)
	elif not rebuilt and not app.gui.restore_focus() and is_instance_valid(_page_focus) and _page_focus.is_visible_in_tree():
		_page_focus.grab_focus()
	_page_focus = null

# --- Dialogs -------------------------------------------------------------------------------------

## Opens a dialog (system_dialog.gd's spec), replacing any open one.
func open_dialog(spec: Dictionary) -> Control:
	var focus: Control = get_viewport().gui_get_focus_owner()
	if dialog == null:
		_dialog_focus = focus if focus != null and not dialogs.is_ancestor_of(focus) else null
	_drop_dialog()
	corner.drop()
	dialogs.visible = true
	dialog = MatchPrompt.new() if spec.get("prompt", "") == "match" else Dialog.new()
	dialog.build(dialogs, spec)
	return dialog

func lift_dialog() -> Control:
	var kept := dialog
	if kept == null:
		return null
	dialog = null
	dialogs.remove_child(kept)
	dialogs.clear()
	dialogs.visible = false
	_dialog_focus = null
	return kept

## Puts a lifted dialog back over the screen now up; the focus goes back there when it closes.
func put_dialog(kept: Control) -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	_drop_dialog()
	_dialog_focus = focus if focus != null and not dialogs.is_ancestor_of(focus) else null
	corner.drop()
	dialogs.visible = true
	dialogs.add_child(kept)
	dialog = kept
	kept.rehost(dialogs)
	dialogs.call_deferred("_unquiet")

## Closes the open dialog; the focus goes back where it was (`refocus`).
func close_dialog(refocus: bool = true) -> void:
	if dialog == null:
		return
	_drop_dialog()
	dialogs.visible = false
	var focus := _dialog_focus
	_dialog_focus = null
	if refocus and is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()
	if joy_pending and not blocking():
		joy_pending = false
		app._on_joy_connection(-1, false)

func _drop_dialog() -> void:
	dialog = null
	dialogs.clear()

func confirm_quit() -> void:
	if app.confirm_leave(app.quit_game):
		return
	open_dialog({"id": "quit", "heading": "退出游戏？", "focus": 1,
		"buttons": [["quit_confirm", "退出", app.quit_game], ["quit_cancel", "取消", close_dialog]]})

## The system menu (a pad's View button anywhere but in the fight; Esc on the home screen, and on the
## stage and order screens, main.phase_menu()): 返回
## (closes it, as Esc / B do; it opens with the focus, so a stray confirm press is harmless), the
## profile, the settings, the guide, 取消匹配 while this game is matching, the way back to the room
## before a room's match, the way to the home screen and the exit. On the home screen itself the bar has
## the settings and the guide, and 更多游戏 is here for the keys and pads, which its icon does not take.
func open_menu() -> void:
	if not page.is_empty():
		return
	var entries: Array = [
		["system_close", "返回", close_dialog],
		["system_profile", "个人资料", app.show_profile]]
	if app.screen != "home":
		entries.append_array([["system_settings", "游戏设置", func() -> void: close_dialog(false); app.show_settings()],
			["system_help", "帮助", func() -> void: close_dialog(false); app.show_help()]])
	if app.matchmaker != null and app.matchmaker.queued():
		entries.append(["system_match", "取消匹配", func() -> void: close_dialog(); app.stop_matching()])
	if app.screen in ["setup", "stage", "order"] and app.selection_back_label() != "返回主菜单":
		entries.append(["system_room", app.selection_back_label(), func() -> void: close_dialog(false); app.selection_back()])
	if app.screen != "home":
		entries.append(["system_home", "返回主菜单", _to_home])
	else:
		entries.append(["system_site", "更多游戏", func() -> void: close_dialog(); app.open_site()])
	entries.append(["system_quit", "退出游戏", confirm_quit])
	open_dialog({"id": "menu", "heading": "菜单", "list": true, "buttons": entries})

## The pad's View button: opens the system menu, or closes it when it is open. Not in a fight
## (Start pauses it). Returns whether it did anything.
func toggle_menu() -> bool:
	if dialog != null and dialog.id == "menu":
		app.sound.ui("ui.back")
		close_dialog()
		return true
	if blocking() or app.screen == "battle":
		return false
	app.sound.ui("ui.pause_open")
	open_menu()
	return true

## 返回主菜单: in a room it asks first (leaving it closes the room for the other player too; a random
## match ends for both).
func _to_home() -> void:
	if app.confirm_forfeit(app.show_home):
		return
	if app.online != null or app.bot_room != null:
		var random: bool = app.online != null and app.online.kind == "random"
		open_dialog({"id": "leave", "heading": "离开对战？" if random else "离开房间？", "focus": 1,
			"buttons": [["leave_confirm", "离开", app.show_home], ["leave_cancel", "取消", close_dialog]]})
		return
	app.show_home()

# --- Back and screen changes ---------------------------------------------------------------------

## Esc / B / Start: closes the open dialog (its cancel) or the open page. Returns whether it did.
func back() -> bool:
	if dialog != null:
		app.sound.ui("ui.back")
		var cancel: Callable = dialog.cancel
		if cancel.is_valid():
			cancel.call()
		else:
			close_dialog()
		return true
	if page == "profile" and menu.profile_panel.picking:
		menu.profile_panel.cancel_picker()
		return true
	if not page.is_empty():
		app.sound.ui("ui.back")
		close_page()
		return true
	return false

## A screen change: whatever is open closes at once (the new screen's own transition reads it off
## the last frame), and the old screen's answers go with it.
func close_all() -> void:
	notices.hush("page")
	close_dialog(false)
	close_page(false)
	restyled = false
	joy_pending = false
	_page_focus = null
