extends Node2D
const Combat = preload("res://scripts/combat.gd")
const InputRouter = preload("res://scripts/input_router.gd")
const AI = preload("res://scripts/ai_controller.gd")
const Practice = preload("res://scripts/practice_controller.gd")
const World = preload("res://scripts/world_view.gd")
const Sound = preload("res://scripts/audio.gd")
const Buses = preload("res://scripts/audio_buses.gd")
const Music = preload("res://scripts/music/director.gd")
const Catalog = preload("res://scripts/presentation/visual_catalog.gd")
const Selection = preload("res://scripts/ui/selection_controller.gd")
const Menu = preload("res://scripts/ui/menu_view.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Settings = preload("res://scripts/game_settings.gd")
const AssetWarmer = preload("res://scripts/asset_warmer.gd")
const ResultScreen = preload("res://scripts/ui/result_screen.gd")
const FigureScene = preload("res://scripts/ui/figure_scene.gd")
const HomeScreen = preload("res://scripts/ui/home_screen.gd")
const OnlineSession = preload("res://scripts/net/online_session.gd")
const OnlineFlow = preload("res://scripts/net/online_flow.gd")
const OnlineController = preload("res://scripts/net/online_controller.gd")
const UdpLink = preload("res://scripts/net/udp_link.gd")
const RelayClient = preload("res://scripts/net/relay_client.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const Address = preload("res://scripts/net/address.gd")
const SystemLayer = preload("res://scripts/ui/system_layer.gd")
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const Profile = preload("res://scripts/profile.gd")
const LobbyClient = preload("res://scripts/net/lobby_client.gd")
const BotRoom = preload("res://scripts/net/bot_room.gd")
const RelayPackets = preload("res://scripts/net/relay_protocol.gd")
const Matchmaker = preload("res://scripts/net/matchmaker.gd")
const MatchPrompt = preload("res://scripts/ui/match_prompt.gd")
const Notices = preload("res://scripts/ui/notices.gd")
const Unlocks = preload("res://scripts/unlocks.gd")
## The stage and order screens start background loads once their page turn has played
## (uploading decoded atlas pages during the turn would make it stutter).
const WARM_DELAY := 0.6
const TEAM_SIZE := 3
## Online a slow frame catches up at most this many ticks (each may roll back up to eight).
const ONLINE_PHYSICS_STEPS := 3
## Online, after this long without a frame played the battle footer says 等待对手….
const ONLINE_WAIT_MS := 500.0
var settings := Settings.new()
var combat := Combat.new()
var router := InputRouter.new()
var ai := AI.new()
var practice_controller := Practice.new()
var catalog := Catalog.new(false)
var selection := Selection.new()
## The first stage in roster order until the player picks one (or the stage screen rolls one).
var stage_id: String = catalog.stage.id
var view: Node2D
var sound: Node
var music: Node
var gui: Control
var system: CanvasLayer
## Loads the coming match's fighters, stage and sounds on worker threads (stage and order
## screens, a lock-in that starts the match itself), and the order screen's figures meanwhile.
var warmer: Node
var _warm_open: bool = false
## The result screen's art is being warmed (from the blow that decides the match).
var _result_warm: bool = false
var screen: String = "home"
var mode: String = "cpu"
var menu_device: String = "keyboard:0"
var characters: Array[String] = []
## The format of the select screen and of the match it starts: the 对战规则 setting when the
## select screen opens (practice is always "solo"), kept for rematches and restarts.
var format: String = "solo"
## The line-ups picked on the select screen in team format, in fighting order.
var teams: Array = [[], []]
## The match rules a selection in progress goes on with (hold_rules(): the settings opened over
## it), read by rule() before the settings; empty otherwise. A fresh selection drops them.
var flow_rules: Dictionary = {}
var arcade: ArcadeRun = null
## The 无尽试炼 records (ArcadeRun.store()): kept in memory, and in this file unless it is empty
## (under a scripted SceneTree, so tests and tools never write the player's).
var records_path: String = "user://records.cfg"
var records := ConfigFile.new()
## Whether the select screen's locks hold (unlocks.gd): off under a scripted SceneTree, so tests and
## tools have the whole roster unless they turn it on.
var locks_on: bool = true
var devices: Array[String] = ["keyboard:0", "keyboard:1"]
## When set, supplies both players' commands for each combat step (called with the model
## before the step) in place of the devices and the CPU: the performance probe plays a
## scripted AI-versus-AI match through the real game loop with it.
var command_source: Callable
var paused: bool = false
var device_notice: Label
var start_button: Button
var setup_options: Array[OptionButton] = []
var pause_reason: String = ""
var quit_requested: bool = false
const SITE_CONFIG := "res://resources/site.json"
var site_requested: bool = false
var updates: Node
var online_controller := OnlineController.new(self)
var online: OnlineSession:
	get: return online_controller.session
## The screens between online matches (online_flow.gd), with the session.
var net_flow: OnlineFlow:
	get: return online_controller.flow
var _presented_round: int = 0
var _resolving: int = -1
var _resolving_port: int = 0
var profile := Profile.new()
var lobby_chat := preload("res://scripts/net/lobby_chat.gd").new()
## The screens that show the public chat (在线对战 only on its way in: show_online()): going between
## them keeps the feed.
const CHAT_SCREENS := ["home", "online"]
const HOME_TABS := ["solo", "online", "help", "settings", "leaderboard"]
const HOME_PAGES := ["help", "settings", "leaderboard"]
const Ranked = preload("res://scripts/net/ranked_client.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
var ranked: Ranked:
	get: return online_controller.ranked
var _quitting_at := 0
var _pending_rank_notice := {}
var account: LobbyClient = null
var account_state: String = ""
## The profile changed while a request ran: another goes once it is over.
var _account_again: bool = false
var rooms: Array = []
var rooms_state: String = ""
var _rooms_ms: float = -1.0e12
var room_lister: LobbyClient = null
var bot_room: BotRoom
var _bot_replay := false
const ROOMS_EVERY_MS := 2500.0
## Shared IPs can exhaust a per-minute budget. Slow the affected poll for two windows.
const POLL_BACKOFF_MS := 120000.0
var _rooms_slow_until := 0.0
var server_stats: Dictionary = {}
## Smoothed round trip to the relay server (ms, -1 unknown). On the online page
## only successful room lists from the current visit supply samples.
var server_rtt_ms := -1.0
var _stats_ms: float = -1.0e12
var stats_counter: LobbyClient = null
const STATS_EVERY_MS := 5000.0
const CHECK_IN_EVERY_MS := 30000.0
var _stats_slow_until := 0.0
## Other available opponents and players in connected rooms ({searching, battling}), polled only
## while the 在线 tab is up (天梯匹配's live dot) or the mouse is on the players online, whose caption
## says them (look_at_counts()). Keep this independent of the slower, backwards-compatible presence
## check-in.
const ACTIVITY_EVERY_MS := 1500.0
const ACTIVITY_RETRY_MS := 15000.0
const LOOK_MS := 400.0
var lobby_activity: Dictionary = {}
var _looked_ms := -1.0e12
var _activity_counter: LobbyClient = null
var _next_activity_ms := 0.0
var _activity_slow_until := 0.0
var session_mark := Crypto.new().generate_random_bytes(RelayPackets.SESSION)
## Off for the scripted runs (the release check, the probes): they are no game online.
var checks_in := true
var _joining_name: String = ""
var matchmaker: Matchmaker
const MATCH_NETWORK := {
	"identity": "玩家编号未就绪，已停止匹配",
	"address": "无法解析匹配服务器地址",
	"unanswered": "匹配服务器未响应",
	"joining": "加入匹配队列超时",
	"disconnected": "排队中连接中断，已停止匹配",
}
const MATCH_RULES := "三人组队 · 随机场景 · 自动延迟"
const MATCH_STOPPED := {"server": "无法连接服务器，已停止匹配", "server_version": "服务器版本不同，请更新游戏",
	"busy": "服务器繁忙，已停止匹配", "bad_auth": "服务器不认识这个玩家，已停止匹配", "timeout": "未在时限内接受，已停止匹配",
	"match_suspended": "你的匹配资格已暂停", "left": "已停止匹配"}
## Why the relay server turned a player's request down, as the settings say it (a server that does
## not answer is not mentioned: the next request tries again).
const ACCOUNT_REASONS := {"bad_name": "服务器不接受这个昵称", "too_many": "操作太频繁，请稍后再试",
	"server_version": "服务器版本不同，请更新游戏", "tls": "无法与注册服务器建立 TLS 连接，请检查服务器地址",
	"profile_storage": "无法保存联机数据，请检查本地存储"}
## The profile's key was one the server will never take again (exchanged on another machine with
## this profile, or by someone else who had it): the game signed up as a new player.
const ACCOUNT_RENEWED := "玩家编号已无法使用，已重新注册"
const ONLINE_REASONS := {"version": "双方游戏版本不同", "data": "双方游戏数据不一致", "full": "房间已满",
	"timeout": "连接超时", "address": "地址无效", "left": "对手已离开", "server": "无法连接服务器",
	"no_room": "房间不存在", "busy": "服务器繁忙，请稍后再试", "server_version": "服务器版本不同",
	"need_password": "这个房间需要密码", "wrong_password": "密码错误", "other_game": "房间的游戏版本与你不同，无法加入",
	"too_many": "尝试太频繁，请稍后再试"}
## The connection to a player who was in the room was lost (a timeout before that is a join's).
const PEER_LOST := "与对手的连接已断开"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "--mac-update-worker" and OS.has_feature("macos") and DisplayServer.get_name() == "headless":
		set_process(false)
		set_physics_process(false)
		get_tree().quit(preload("res://scripts/mac_update_worker.gd").new().run(args))
		return
	if not args.is_empty() and args[0] == "--net-replay":
		set_process(false)
		set_physics_process(false)
		get_tree().quit(preload("res://scripts/net/match_replay.gd").run(args.slice(1)))
		return
	settings.load_config()
	if get_tree().get_script() != null:
		records_path = ""
		profile.path = ""
		locks_on = false
	elif records.load(records_path) != OK:
		records = ConfigFile.new()
	profile.load_profile()
	ranked.bind(profile, relay_server())
	ranked.resolved.connect(_ranked_resolved)
	ranked.trial_taken.connect(_trial_taken)
	if get_tree().get_script() == null:
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_close_requested)
	SelectStyle.use(settings.ui_style)
	apply_display_mode()
	router.apply_keymaps(settings.keymaps)
	if OS.has_feature("macos") and DisplayServer.get_name() != "headless":
		get_window().focus_exited.connect(_release_keyboard)
		get_window().focus_entered.connect(_release_keyboard)
	selection.app = self
	var ids: Array = catalog.characters.keys()
	characters.assign([ids[0], ids[mini(1, ids.size() - 1)]])
	view = World.new()
	view.combat = combat
	view.catalog = catalog
	add_child(view)
	view.cinematic.app = self
	Buses.ensure()
	Buses.apply(settings)
	sound = Sound.new()
	add_child(sound)
	sound.camera = view.camera
	sound.set_levels(settings.muted,settings.volume)
	music = Music.new()
	music.app = self
	add_child(music)
	warmer = AssetWarmer.new()
	add_child(warmer)
	# Path lists for warming are built now, while booting, not on the stage screen.
	catalog.prime_asset_paths()
	sound.match_asset_paths(catalog.characters.keys())
	gui = Menu.new()
	gui.z_index = 60
	gui.app = self
	gui.catalog = catalog
	add_child(gui)
	system = SystemLayer.new()
	system.app = self
	add_child(system)
	matchmaker = Matchmaker.new()
	matchmaker.identity = profile
	matchmaker.identity_ready = func() -> bool: return profile.id > 0 and account == null
	matchmaker.on_bad_auth = _identity_refused
	matchmaker.verbose = true
	# After the tick that raised them: a handler may stop matching or take the socket.
	matchmaker.invited.connect(_on_match_invited, CONNECT_DEFERRED)
	matchmaker.requeued.connect(_on_match_requeued, CONNECT_DEFERRED)
	matchmaker.stopped.connect(_on_match_stopped, CONNECT_DEFERRED)
	matchmaker.matched.connect(_on_matched, CONNECT_DEFERRED)
	add_child(matchmaker)
	Input.joy_connection_changed.connect(_on_joy_connection)
	for scripted in ["--verify-release", "--perf-probe", "--net-bench", "--det-digest"]:
		if args.has(scripted):
			checks_in = false
	if checks_in:
		_restore_arcade()
	show_home()
	if checks_in and _trials_unsent():
		refresh_trials()
	var updater_script := preload("res://scripts/update_client.gd")
	updater_script.on_start(self, args)
	if OS.get_cmdline_user_args().has("--verify-release"):
		preload("res://scripts/release_verifier.gd").run.call_deferred(self)
	if OS.get_cmdline_user_args().has("--perf-probe"):
		# Loaded only when asked for, so the probe can never affect a normal start.
		var probe: Script = load("res://scripts/perf_probe.gd")
		if probe == null or not probe.can_instantiate():
			push_error("PERF PROBE FAILED: res://scripts/perf_probe.gd did not load")
			get_tree().quit(3)
		else:
			add_child(probe.new())
	if OS.get_cmdline_user_args().has("--net-bench"):
		var bench: Script = load("res://scripts/net/net_bench.gd")
		if bench == null or not bench.can_instantiate():
			push_error("NET BENCH FAILED: res://scripts/net/net_bench.gd did not load")
			get_tree().quit(3)
		else:
			add_child(bench.new())
	if OS.get_cmdline_user_args().has("--det-digest"):
		var digest: Script = load("res://scripts/net/det_digest.gd")
		if digest == null or not digest.can_instantiate():
			push_error("DET DIGEST FAILED: res://scripts/net/det_digest.gd did not load")
			get_tree().quit(3)
		else:
			add_child(digest.new())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--net-sim="):
			var sim: Script = load("res://scripts/net/net_sim.gd")
			if sim == null or not sim.can_instantiate():
				push_error("NET SIM FAILED: res://scripts/net/net_sim.gd did not load")
				get_tree().quit(3)
			else:
				add_child(sim.new())
			break

func _process(delta: float) -> void:
	ranked.tick()
	if _quitting_at > 0 and (not ranked.reporting() or Time.get_ticks_msec() >= _quitting_at):
		get_tree().quit()
		return
	if _resolving >= 0:
		_poll_resolve()
	var prompt: Control = system.dialog
	if prompt != null and prompt.id == "joining":
		var line := joining_line() + ".".repeat(1 + int(prompt.time * 2.5) % 3)
		if prompt.body != line:
			prompt.body = line
			prompt.queue_redraw()
	if account != null:
		account.tick(Time.get_ticks_msec())
	_tick_server_lists()
	_tick_bot_room()
	# 无尽试炼: a won stage's result screen counts down to the next stage (not under a page or a
	# dialog), and waits there while the player's controller is away.
	if arcade_on() and screen == "result" and arcade.advance_left >= 0.0 and not system.frozen():
		arcade.advance_left = maxf(0.0, arcade.advance_left - delta)
		if arcade.advance_left <= 0.0:
			arcade_advance()

func _physics_process(_delta: float) -> void:
	if online != null:
		online.poll()
		if screen == "battle" and online != null:
			_online_tick()
		return
	if screen != "battle" or paused:
		return
	# A cinematic super holds the fight: the model still takes its tick (the video's clock,
	# its damage and the landing are the model's), but no player or AI is read.
	var held: bool = combat.cinematic_blocks_combat()
	var commands: Array = [Combat.neutral(), Combat.neutral()] if held else [router.read(0, devices[0]), Combat.neutral()]
	if held:
		pass
	elif command_source.is_valid():
		commands = command_source.call(combat)
	elif mode == "cpu":
		commands[1] = ai.match_command(combat, 1)
	elif mode == "practice":
		commands[1] = practice_controller.command(combat)
	else:
		commands[1] = router.read(1, devices[1])
	var previous_phase := combat.phase
	combat.cinematic_moves = view.cinematic.available_moves() if settings.cinematic_enabled else {}
	combat.step(commands)
	if arcade_on():
		# A run's time counts the fights only (a paused one does not step), and the perfect
		# rounds the player wins.
		arcade.ticks += 1
		for event: Dictionary in combat.events:
			if event.type == "victory" and int(event.winner) == 0 and bool(event.perfect):
				arcade.perfects += 1
	if not combat.cinematic.is_empty() and not view.cinematic.active:
		if mode == "practice":
			practice_controller.after_step(combat)
		view.hud.consume(combat.events)
		view.cinematic.begin()
		_reset_inputs()
		return
	if mode == "practice":
		practice_controller.after_step(combat)
	if held:
		view.cinematic.consume(combat.events)
		if not combat.cinematic_blocks_combat():
			# Handed back on this tick: buttons held through the video are not fresh presses.
			_reset_inputs()
	else:
		view.consume(combat.events)
		sound.consume(combat.events,combat)
	if previous_phase == "round_end" and combat.phase == "intro":
		ai.reset_round()
		router.reset(devices)
		view.reset_effects()
		sound.reset_audio()
	if not _result_warm and mode != "practice" and combat.match_decided():
		_warm_result()
	if combat.phase == "match_end":
		show_result()

## The finale runs for seconds before the result screen opens: load its art meanwhile.
func _warm_result() -> void:
	_result_warm = true
	var side: int = combat.decided_winner()
	var ids: Array = combat.teams[side] if combat.format == "team" else [combat.fighters[side].character]
	warmer.warm(ResultScreen.asset_paths(catalog, SelectStyle.current, ids, lost_to(side)))

func _online_tick() -> void:
	var command: Dictionary = Combat.neutral()
	if not paused and not online.syncing:
		# A scripted source (tests, tools) plays our side, else our device.
		if command_source.is_valid():
			command = command_source.call(combat)[online.local_slot]
		elif not OS.has_feature("macos") or get_window().has_focus():
			command = router.read(online.local_slot, devices[0])
	var shown := online_controller.battle_tick(command)
	if not shown.vanished.is_empty():
		view.retract_predictions(shown.vanished)
	for entry: Dictionary in shown.frames:
		var events: Array = entry.events
		view.consume(events)
		sound.consume(events, combat)
		if entry.phase == "intro" and int(entry.round) != _presented_round:
			_presented_round = int(entry.round)
			router.reset(devices)
			view.reset_effects()
			sound.reset_audio()
	for event: Dictionary in shown.vanished:
		if event.type == "voice":
			sound.fade_lines()
	if not _result_warm and combat.match_decided():
		_warm_result()
	if online.rollback != null and not online.syncing and online.desync_frame < 0 and online.rollback.confirmed_phase() == "match_end":
		show_result()

## A key released while another macOS Space is active must not stick in the game.
## Only the device adapter changes. Never clear the rollback model's input history.
func _release_keyboard() -> void:
	for player in range(2):
		for action: String in InputRouter.ACTIONS:
			Input.action_release("p%d_%s" % [player + 1, action])
	router.reset(devices)

func _input(event: InputEvent) -> void:
	var chat := chat_panel()
	if chat != null and not system.blocking() and chat.handle(event):
		get_viewport().set_input_as_handled()
		return
	if online != null and online.room_frozen() and not confirming_forfeit():
		# The veil captures mouse clicks, including its leave button. Keep
		# keyboard and pad input away from any control focused underneath.
		if event.is_action_pressed("ui_cancel"):
			online_leave_room()
		elif event is InputEventMouse and system.room_overlay.visible:
			return
		get_viewport().set_input_as_handled()
		return
	# The settings page's key capture takes every key and button first (Esc cancels it).
	var panel: RefCounted = system.settings_panel()
	if panel != null and panel.handle(event):
		get_viewport().set_input_as_handled()
		return
	# The device that drives the menus where a mode is picked: the pad that picks one fights.
	if screen == "home":
		if event is InputEventJoypadButton and event.pressed:
			menu_device = "pad:%d" % event.device
		elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
			menu_device = "keyboard:0"
	# A pad's View button opens the system menu, before the select screens take the pad's buttons.
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK and system.toggle_menu():
		get_viewport().set_input_as_handled()
		return
	if _page_tabs(event):
		get_viewport().set_input_as_handled()
		return
	if _menu_keyboard(event):
		get_viewport().set_input_as_handled()
		return
	# A page or dialog over the select screens takes the input, not their cursors.
	if system.blocking():
		return
	if selection.handle(event):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	# A pad's B is ui_cancel (menu_view) but also the D button: in a running fight it only
	# attacks, and the pad pauses with Start, as the keyboard keeps its 返回 key out of the fight.
	var fight_button: bool = event is InputEventJoypadButton and screen == "battle" and not paused
	# 无尽试炼: a confirm press (or a click) on a won stage's result screen goes on at once.
	if screen == "result" and arcade_on() and arcade.advance_left > 0.0 and not system.blocking():
		if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			arcade.advance_left = 0.0
			arcade_advance()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel") and not fight_button:
		_back_or_pause()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			view.debug_boxes = not view.debug_boxes
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F2:
			toggle_audio()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F3 and screen == "battle" and mode == "practice" and not system.blocking():
			show_practice_options()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_BACKSPACE and screen == "battle" and mode == "practice" and not paused:
			reset_practice()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			_back_or_pause()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_back_or_pause()
		get_viewport().set_input_as_handled()

func _back_or_pause() -> void:
	# An open dialog or page on the system layer closes first.
	if system.back():
		return
	if screen == "home":
		# There is nowhere further back: the system menu (退出游戏 is on it).
		sound.ui("ui.pause_open")
		system.open_menu()
		return
	if screen == "setup":
		selection.cancel(selection.active_slot)
		return
	if screen == "stage" or screen == "order":
		# The select screen is behind for good (phase_menu()); once the orders are revealed the fight is
		# on its way.
		if screen == "stage" or selection.order.ordering():
			phase_menu()
		return
	if screen == "online":
		sound.ui("ui.back")
		if online != null or bot_room != null:
			online_leave_room()
		else:
			show_home()
		return
	if screen == "battle":
		if paused and not _devices_ready():
			return
		set_paused(not paused)
	elif screen == "result" and bot_room != null:
		sound.ui("ui.back")
		_leave_room()
	elif screen == "result" and online != null:
		sound.ui("ui.back")
		online_back()
	elif screen in ["setup", "result", "arcade_end"]:
		sound.ui("ui.back")
		show_home()

func phase_menu() -> void:
	sound.ui("ui.pause_open")
	system.open_menu()

## The public chat on the screen now up, or null.
func chat_panel() -> Control:
	if screen == "home" and gui.home_screen != null:
		return gui.home_screen.chat
	if screen == "online" and gui.online_room != null:
		return gui.online_room.chat
	return null

func _change_screen(next_screen: String) -> void:
	if next_screen not in CHAT_SCREENS:
		lobby_chat.leave()
	# A page or dialog over the old screen closes with it.
	system.close_all()
	if next_screen in ["home", "online", "setup", "stage", "order", "result", "arcade_end"]:
		view.cinematic.cancel()
	# Online a screen between matches takes this machine out of the last one (the result screen
	# still sends its last inputs: the peer's end may wait on them).
	if next_screen in ["home", "online", "setup", "stage", "order"]:
		_end_online_match()
	gui.visible = true
	screen = next_screen
	view.screen = next_screen
	view.characters = characters
	view.paused = paused and online == null
	sound.set_paused(paused and online == null)
	if next_screen in ["home","online","setup","stage","order","result","arcade_end"]:
		sound.reset_audio()
	gui.clear()

## The 显示模式 setting: borderless full screen, or back to the window. A window the player
## maximized stays as it is. Headless runs and a game embedded in the editor keep their window.
func apply_display_mode() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	var window := get_window()
	if settings.display_mode == "fullscreen":
		if window.mode != Window.MODE_FULLSCREEN and window.mode != Window.MODE_EXCLUSIVE_FULLSCREEN:
			window.mode = Window.MODE_FULLSCREEN
	elif window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED

func _update_client() -> Node:
	if updates == null:
		updates = preload("res://scripts/update_client.gd").new()
		add_child(updates)
	return updates

func check_updates() -> void:
	if screen != "home" or _asks_to_stop_matching(check_updates):
		return
	_update_client().check(self)

func _check_online_version() -> void:
	if DisplayServer.get_name() != "headless" and get_tree().get_script() == null:
		_update_client().online_hint(self)

func show_home(tab: String = "") -> void:
	leave_online()
	_set_arcade_aside()
	warmer.release()
	selection.reset()
	flow_rules.clear()
	paused = false
	if not tab.is_empty():
		HomeScreen.remembered_tab = tab
	_change_screen("home")
	lobby_chat.enter(relay_server(), profile.path)
	_refresh_lobby_activity()
	gui.home()
	home_tab_opened()

## The home screen's tab that is up: the open page's, else its poster's ("" under 个人资料 and on any
## other screen).
func home_tab() -> String:
	if screen != "home":
		return ""
	if not system.page.is_empty():
		return system.page if system.page in HOME_PAGES else ""
	return gui.home_screen.tab if gui.home_screen != null else ""

## A press on a tab of the home screen's bar, or a turn to it.
func open_home_tab(tab: String) -> void:
	if screen != "home" or tab == home_tab():
		return
	match tab:
		"help":
			show_help()
		"settings":
			show_settings()
		"leaderboard":
			show_leaderboard()
		_:
			# Under an open page first, so the page closes onto it.
			gui.home_screen.open(tab)
			system.close_page()

func turn_home(step: int) -> void:
	var at := HOME_TABS.find(home_tab())
	var next: String = HOME_TABS[posmod(at + step, HOME_TABS.size())] if at >= 0 else HomeScreen.remembered_tab
	if sound != null:
		sound.ui("ui.tab")
	open_home_tab(next)

## Where the server's numbers matter most, so they are asked for more often: the home screen's 在线
## tab with nothing over it, and 自定义房间's way in.
func showing_numbers() -> bool:
	return home_tab() == "online" or (screen == "online" and not online_in_room())

## How many games are online, and how many rooms there are, waiting or playing (-1 not known): on
## 自定义房间's way in what its list holds, so the number is what the player sees there.
func online_count() -> int:
	return int(server_stats.get("online", -1))

func room_count() -> int:
	if screen == "online" and rooms_state == "ok":
		return rooms.size()
	return -1 if server_stats.is_empty() else int(server_stats.get("waiting", 0)) + int(server_stats.get("playing", 0))

## The mouse is on the players online (online_counts.gd, every frame): its caption wants to know who
## is matching and who is fighting.
func look_at_counts() -> void:
	_looked_ms = Time.get_ticks_msec()

func _wants_activity() -> bool:
	return home_tab() == "online" or (screen in ["home", "online"] and Time.get_ticks_msec() - _looked_ms < LOOK_MS)

## A poster tab has opened: 在线 asks for the numbers at once.
func home_tab_opened() -> void:
	if showing_numbers() and stats_counter == null:
		refresh_stats()

## A 无尽试炼 run is being played (the single-player mode, offline).
func arcade_on() -> bool:
	return arcade != null and arcade.running and online == null and mode == "cpu"

## A run left half-way that the home screen can go on with (无尽试炼's menu), else null.
func arcade_waiting() -> ArcadeRun:
	return arcade if arcade != null and not arcade.running and arcade.begun and not arcade.over() else null

## Leaving for the home screen, however the player goes (the pause menu, the select or order screen's
## 返回主菜单, a result screen, the system menu): a run under way waits there with its progress; one that
## never got to a fight (or is over) is dropped. A fight left under way is lost (the ways out ask
## first: confirm_leave()), unless the deciding blow had fallen for the player or a ladder match broke
## into it (`interrupted`).
func _set_arcade_aside(interrupted: bool = false) -> void:
	if arcade == null or not arcade.running:
		return
	if arcade.begun and not arcade.over():
		if interrupted:
			arcade.recall()
		elif arcade.fighting:
			arcade.finish(combat.has_won(0))
		if not arcade.over():
			arcade.set_aside()
			_save_arcade()
			return
		_settle_arcade(arcade)
	arcade = null

func _save_arcade() -> void:
	arcade.save(records)
	save_records()

## A run has ended, however it did (cleared, out of lives, given up for a new one): its score is kept
## when it is the player's best, and goes to the boards.
func _settle_arcade(run: ArcadeRun) -> void:
	_keep_score(run)
	refresh_trials()

func _keep_score(run: ArcadeRun) -> void:
	run.store(records)
	ArcadeRun.forget(records)
	save_records()

## The run the last game left in the records file: it waits on the home screen. A game closed in the
## middle of a fight lost that stage; a run this game cannot go on with (another ladder, a fighter or
## a stage gone) only keeps its score, which goes up once the home screen is there (_ready()).
func _restore_arcade() -> void:
	var run: ArcadeRun = ArcadeRun.saved(records)
	if run == null:
		return
	run.forfeit()
	if run.over() or not run.fits(catalog.characters.keys(), catalog.stages.keys()):
		_keep_score(run)
		return
	arcade = run
	_save_arcade()

## A fight of the run is under way: leaving it costs a life, so the player is asked first, then
## `then` runs. Returns whether it asked.
func confirm_arcade_leave(then: Callable) -> bool:
	if not (arcade_on() and arcade.fighting and screen == "battle") or combat.match_decided():
		return false
	if not paused:
		# The window's close button: the fight stands still behind the question.
		set_paused(true)
	system.open_dialog({"id": "arcade_leave", "heading": "终止挑战？", "focus": 0,
		"body": "离开后本场判负，剩余挑战次数%d" % arcade.tries_left(),
		"buttons": [["arcade_leave_cancel", "继续战斗", system.close_dialog],
			["arcade_leave_confirm", "确认离开", func() -> void: system.close_dialog(false); then.call()]]})
	return true

## The ways out of a match that cost something ask first: a ladder match, a 无尽试炼 fight.
func confirm_leave(then: Callable) -> bool:
	return confirm_forfeit(then) or confirm_arcade_leave(then)

func leave_arcade() -> void:
	if not confirm_arcade_leave(_leave_arcade_fight):
		_leave_arcade_fight()

func _leave_arcade_fight() -> void:
	if arcade.final() and combat.has_won(0):
		arcade.finish(true)
		show_arcade_end()
	else:
		show_home()

func open_arcade_menu(restart: bool = false) -> void:
	var waiting := arcade_waiting()
	if waiting == null:
		return
	var rows: Array = [["arcade_continue", "继续" + ArcadeRun.stage_name(waiting.stage), continue_arcade],
		["arcade_restart", "重新开始", start_arcade],
		["arcade_menu_close", "返回", system.close_dialog]]
	system.open_dialog({"id": "arcade_menu", "heading": "无尽试炼", "list": true, "focus": 1 if restart else 0,
		"buttons": rows})

## 无尽试炼 with no run waiting, or its menu's 重新开始: a fresh run, picked on the select screen. A run
## waiting half-way is given up, once the player says so (取消 goes back to the menu); its score still
## counts.
func start_arcade(confirmed: bool = false) -> void:
	var waiting := arcade_waiting()
	if waiting != null and not confirmed:
		system.open_dialog({"id": "arcade_restart", "heading": "重新开始？",
			"body": "将放弃%s的进度" % ArcadeRun.stage_name(waiting.stage), "focus": 1, "cancel": open_arcade_menu.bind(true),
			"buttons": [["arcade_restart_confirm", "重新开始", func() -> void: system.close_dialog(false); start_arcade(true)],
				["arcade_restart_cancel", "取消", open_arcade_menu.bind(true)]]})
		return
	if waiting != null:
		_settle_arcade(waiting)
	arcade = ArcadeRun.new()
	choose_mode("cpu")

## The menu's 继续第N关: back into the waiting run, at the start of the stage it was left on.
func continue_arcade() -> void:
	if arcade_waiting() == null:
		return
	arcade.running = true
	mode = "cpu"
	_take_menu_device()
	flow_rules.clear()
	selection.reset()
	arcade_stage()

## P1's picks for the run, as they stand on the select screen.
func _arcade_picks() -> Array:
	return teams[0] if format == "team" else [characters[0]]

## P1 has finished picking for a new run: it draws its opponents and arenas now, before the AI's roll
## lands on the first stage's.
func arcade_begin() -> void:
	arcade.begin(format, _arcade_picks(), catalog.characters.keys(), catalog.stages.keys())

## 重新选人 on a lost stage's result screen, with tries left: the select screen again, for the same stage
## and opponents (selection.show_opponent()), in the run's format. Leaving it keeps the line-up the run
## had.
func arcade_repick() -> void:
	if not arcade_on() or not arcade.repick or arcade.over():
		return
	characters[0] = arcade.picks[0]
	show_setup()

## The run's current stage: in team format its order screen (a new stage's AI line-up is drawn there, its
## order hidden; the arena rolled in behind), one on one straight into the fight.
func arcade_stage() -> void:
	format = arcade.format
	mode = "cpu"
	if format == "team":
		teams[0].assign(arcade.order)
		teams[1].assign(arcade.opponent())
		open_order(stage_id != arcade.arena(), stage_id, arcade.arena())
	else:
		characters[0] = arcade.picks[0]
		characters[1] = str(arcade.opponent()[0])
		stage_id = arcade.arena()
		start_match()

## A won stage's result screen is done (its count ran out, or a confirm press): the next stage.
## It waits while the player's controller is away.
func arcade_advance() -> void:
	if not arcade_on() or screen != "result" or arcade.advance_left < 0.0:
		return
	if not _devices_ready():
		arcade.advance_left = 0.0
		return
	arcade.next()
	arcade_stage()

## 继续挑战 after a lost stage: the same stage, line-up and opponents again, on the lives left.
func arcade_retry() -> void:
	if arcade_on():
		arcade_stage()

## The end page's 重新挑战: a new run with the same line-up, straight into its first stage.
func arcade_again() -> void:
	if arcade == null:
		return
	var picks: Array = arcade.picks.duplicate()
	var match_format := arcade.format
	arcade = ArcadeRun.new()
	arcade.begin(match_format, picks, catalog.characters.keys(), catalog.stages.keys())
	mode = "cpu"
	arcade_stage()

## The run is over: its page (arcade_end.gd), with the boards. The last stage won or the last life lost
## opens it straight from the fight, out of the scene change's bars as a result screen would (no
## stage result before it).
func show_arcade_end() -> void:
	_settle_arcade(arcade)
	paused = false
	_change_screen("arcade_end")
	gui.arcade_end()
	if arcade.cleared:
		sound.cue("announce.winner")

## Starts loading stage `index` of the run under the result screen before it (the fighters, the
## arena, the sounds, and in team format the order screen's figures).
func _arcade_warm(index: int) -> void:
	if index >= arcade.count():
		return
	var ids: Array = arcade.order.duplicate()
	for id in arcade.opponents[index]:
		if not id in ids:
			ids.append(id)
	warmer.warm(catalog.match_asset_paths(ids, arcade.arenas[index]))
	warmer.warm(sound.match_asset_paths(ids))
	if arcade.format == "team":
		warmer.warm(FigureScene.figure_paths(catalog, ids))

## Whether this player may pick character `id` (unlocks.gd).
func unlocked(id: String) -> bool:
	return not locks_on or Unlocks.open(records, id)

## An online match (a Bot room's too) was played through to its result: it counts towards the locked
## characters, and the news names one it opens.
func _count_online_match() -> void:
	var opened := Unlocks.finish_online(records)
	save_records()
	for id in opened:
		say("已解锁新角色：" + catalog.characters[id].display_name, false, Notices.LONG, "unlock")

func save_records() -> void:
	if not records_path.is_empty():
		records.save(records_path)

## Builds the current screen again where it stands (the look changed on the settings page over it):
## no transition, its state kept.
func rebuild_screen() -> void:
	match screen:
		"home":
			gui.clear()
			gui.home()
		"online":
			gui.clear()
			gui.online()
		"setup":
			gui.clear()
			gui.setup()
		"stage":
			gui.clear()
			gui.stages()
		"order":
			gui.clear()
			gui.order()
		"result":
			gui.clear()
			gui.result()
		"arcade_end":
			gui.clear()
			gui.arcade_end()
		"battle":
			if paused:
				set_paused(true, pause_reason)
			else:
				gui.clear()
				gui.battle()

## The page open on the system layer ("help", "settings"), "" while none is.
func system_page() -> String:
	return system.page if system != null else ""

## The character the guide opens on: this machine's player's (in a fight, the member on the field).
func menu_character() -> String:
	var slot: int = online.local_slot if online != null else 0
	if screen == "battle" and combat.fighters.size() > slot:
		return combat.fighters[slot].character
	return characters[slot] if characters.size() > slot else characters[0]

func choose_mode(selected: String) -> void:
	if selected == "local" and _asks_to_stop_matching(choose_mode.bind(selected)):
		return
	mode = selected
	# A mode picked on the home screen starts a fresh selection, whatever screen came before.
	for team: Array in teams:
		team.clear()
	_take_menu_device()
	show_setup()

## The pad that picked the mode on the home screen fights (P2 in a local match takes the next pad, or the
## keyboard's second half).
func _take_menu_device() -> void:
	if menu_device.begins_with("pad:") and router.connected(menu_device):
		devices[0] = menu_device
		if mode == "local":
			devices[1] = "keyboard:1"
			for candidate in router.available_devices():
				if candidate.id.begins_with("pad:") and candidate.id != menu_device:
					devices[1] = candidate.id
					break

func select_character(player: int, id: String) -> void:
	selection.choose(player, id)

## A rule of the coming match: online the room's (the host's; its stage_pick is "random" or the id of
## the stage set in the room, never "manual"), else the setting.
func rule(name: String) -> Variant:
	if bot_room != null and bot_room.rules.has(name):
		return bot_room.rules[name]
	if online != null and online.rules.has(name):
		return online.rules[name]
	if flow_rules.has(name):
		return flow_rules[name]
	return settings.get(name)

## The settings open over a selection or a match (system_layer.gd): what goes on under them keeps
## the rules it began with, so a 对战形式, AI 选人 or 场景选择 changed there applies from the next
## selection (open_setup()) rather than turning the one in progress around half-way.
func hold_rules() -> void:
	if flow_rules.is_empty() and screen in ["setup", "stage", "order", "battle", "result"]:
		for name: String in ["match_format", "cpu_pick", "stage_pick"]:
			flow_rules[name] = settings.get(name)

## The select screen. Online both machines go there together (online_flow.gd: the host takes the
## guest along, the guest asks the host).
func show_setup() -> void:
	if online != null:
		net_flow.go_select()
		return
	open_setup()

func open_setup() -> void:
	warmer.release()
	paused = false
	flow_rules.clear()
	# A run keeps the format it began in, whatever the setting says by now.
	var run: bool = arcade_on() and arcade.begun
	format = "solo" if mode == "practice" else (arcade.format if run else rule("match_format"))
	if online != null and menu_device.begins_with("pad:") and router.connected(menu_device):
		devices[0] = menu_device
	selection.reset()
	# The line-ups always start empty, back from the stage screen too: both sides pick their
	# three again (one on one, both sides confirm again with the cursors on their picks).
	for team: Array in teams:
		team.clear()
	selection.show_opponent()
	var arena := room_stage()
	if not arena.is_empty():
		stage_id = arena
	_change_screen("setup")
	online_controller.enter_ranked()
	gui.setup()

## The select screen's lock-in hold is over. A team match goes on to the order screen (through the
## stage screen when the stage is picked by hand); one on one goes to the stage screen, or with a
## random stage (rolled under the lock-in's VS) straight into the match, as practice does (fought
## on the practice stage, with no stage screen).
func finish_setup() -> void:
	if online != null:
		# The host moves both machines on; the guest's lock-in waits for its word. There is no stage
		# screen: the stage is rolled, or was set in the room.
		if online.is_host():
			if team_match():
				net_flow.go_order(false)
			else:
				net_flow.go_match(false)
		return
	if arcade_on():
		if arcade.begun:
			arcade.change(_arcade_picks())
		arcade_stage()
	elif mode == "practice" and catalog.practice_stage != null:
		start_match()
	elif rule("stage_pick") == "manual":
		show_stages()
	elif team_match():
		show_order()
	else:
		start_match()

## The stage screen's 开战 / 确定 (or confirm key): a team match orders its line-ups next.
func stage_chosen() -> void:
	if team_match():
		show_order()
	else:
		start_match()

## The stage cursor moves to `id` (keys, pads, a click on a card).
func point_stage(id: String) -> void:
	stage_id = id
	gui.refresh_stages()

## The result screen's 再来一场: a team match orders its line-ups again (the same stage, each side
## starting from the order it just fought in), one on one starts straight away.
func rematch() -> void:
	if bot_room != null and bot_room.state != "playing":
		if bot_room.again:
			_join_bot(true)
		return
	if online != null:
		# Online it is a vote: the host starts the next match once both have voted.
		net_flow.vote()
		return
	if team_match():
		show_order(true)
	else:
		start_match()

## The stage the coming match is fought on: the practice stage in practice, else the picked one
## (`stage_id` keeps the last stage picked or rolled for the other modes).
func match_stage() -> String:
	return catalog.practice_stage.id if mode == "practice" and catalog.practice_stage != null else stage_id

## The stage screen (the 场景选择 setting on 手动; a random stage has no screen of its own), offline
## only: a room's stage is set on the room page (room_stage()).
func show_stages() -> void:
	_warm_open = false
	selection._end_hold(true)
	selection.stage_roll.stop()
	_change_screen("stage")
	gui.stages()
	get_tree().create_timer(WARM_DELAY).timeout.connect(_open_warm)

## The order screen (出场顺序, team format). A random stage is rolled as it opens, so warming
## starts on the stage that will be fought on and the screen plays the roll out behind the
## line-ups; `keep_stage` (a rematch) fights on the same stage again.
func show_order(keep_stage: bool = false) -> void:
	if online != null:
		if online.is_host():
			net_flow.go_order(keep_stage)
		return
	var target := stage_id
	var roll: bool = rule("stage_pick") == "random" and not keep_stage
	if roll:
		var ids: Array = catalog.stages.keys()
		target = ids[selection.rng.randi_range(0, ids.size() - 1)] if not ids.is_empty() else stage_id
	open_order(roll, stage_id, target)

## The order screen on `target` (`roll`: rolled there from `from`). Online the peer's side is
## covered, and the guest's reveal waits for the host's.
func open_order(roll: bool, from: String, target: String) -> void:
	if screen == "result":
		online_controller.enter_ranked()
	_warm_open = false
	selection._end_hold(true)
	if roll:
		stage_id = selection.stage_roll.begin_to(catalog.stages.keys(), from, target)
	else:
		selection.stage_roll.stop()
		stage_id = target
	# 无尽试炼 always keeps the AI's order hidden until the reveal, but tells who they are, drawing a
	# new stage's here.
	var trial := arcade_on()
	var cpu_orders: bool = mode == "cpu" and (rule("cpu_pick") == "random" or trial)
	var remote_slot := 1 - online.local_slot if online != null else -1
	selection.order.begin(teams[0], teams[1], cpu_orders, mode == "local", selection.rng, remote_slot, trial, trial and arcade.meet())
	selection.order.await_reveal = online != null and not online.is_host()
	warm_figures(teams[0] + teams[1])
	_change_screen("order")
	gui.order()
	get_tree().create_timer(WARM_DELAY).timeout.connect(_open_warm)

## Starts loading the victory art of `ids` for the order screen (team format), as each member is
## picked, so the screen opens with its figures ready.
func warm_figures(ids: Array) -> void:
	if format == "team" and mode != "practice":
		warmer.warm(FigureScene.figure_paths(catalog, ids))

func _open_warm() -> void:
	_warm_open = true
	warm_match()

## Starts loading the coming match (both fighters' art, the stage, the match's sounds) on
## background threads while the player picks a stage or the fighting order, so the start does
## not stall for 1-3 s on a cold cache. The stage screen calls it again for each newly picked
## stage; a lock-in that starts the match itself (practice, a random stage one on one) calls it
## from its hold.
func warm_match() -> void:
	var lockin := screen == "setup" and selection.holding() and selection.load_hold()
	if not lockin and (not screen in ["stage", "order"] or not _warm_open):
		return
	var ids := lineup()
	warmer.warm(catalog.match_asset_paths(ids, match_stage()))
	warmer.warm(sound.match_asset_paths(ids))

## A team match starts only from two full line-ups picked in team format, never in practice.
## Otherwise start_match() plays one on one with `characters` (as tools, probes and tests that
## set the two fighters directly do).
func team_match() -> bool:
	return format == "team" and mode != "practice" and teams[0].size() == TEAM_SIZE and teams[1].size() == TEAM_SIZE

## The coming match's characters, each once: both line-ups (the first members first), or the
## two fighters of a one-on-one match.
func lineup() -> Array:
	if not team_match():
		return characters.duplicate()
	var ids: Array = []
	for index in range(TEAM_SIZE):
		for team: Array in teams:
			if not team[index] in ids:
				ids.append(team[index])
	return ids

func _validate_setup() -> void:
	if screen not in ["setup", "stage", "order"] or not is_instance_valid(start_button):
		return
	var duplicate := mode == "local" and devices[0] == devices[1]
	var blocked := duplicate or not _devices_ready()
	# While the CPU picks for itself there is nothing to confirm (the device notice stays calm).
	start_button.disabled = blocked or (screen == "setup" and selection.awaiting_cpu())
	if is_instance_valid(device_notice):
		device_notice.text = "请选择不同设备" if duplicate else ("请连接操作设备" if not _devices_ready() else "")
		if device_notice.text.is_empty() and not selection.modal and mode == "local" and screen in ["setup", "order"]:
			device_notice.text = "P1 " + router.selection_hint(devices[0]) + "    P2 " + router.selection_hint(devices[1])
		device_notice.modulate = Color("ff8197") if blocked else Color.WHITE

## `curtained`: the order screen closed the scene change's bars over the line-ups, so the first
## round opens out of them (DuelCombat.opening_curtain); any other start cuts straight in. Online
## the host offers the match (net_flow.go_match).
func start_match(curtained: bool = false) -> void:
	if online != null:
		if online.is_host():
			net_flow.go_match(curtained)
		return
	if not _devices_ready() or (mode == "local" and devices[0] == devices[1]):
		return
	# A team match loads every member now: switching fighters between rounds must not load
	# (GL Compatibility uploads textures on the main thread).
	var ids := lineup()
	_load_battle(ids)
	combat.practice = mode == "practice"
	combat.voice_lines = sound.voice_timings(catalog.characters, ids)
	var humans := not command_source.is_valid()
	combat.voice_skippers.assign([humans, humans and mode == "local"])
	combat.opening_curtain = curtained and team_match()
	var head_start: Dictionary = {}
	var handicap: Dictionary = {}
	ai.level = 2 if mode == "cpu" else 1
	if bot_room != null:
		ai.level = bot_room.rules.level
	if arcade_on():
		if team_match():
			arcade.order.assign(teams[0])
		arcade.start_fight()
		_save_arcade()
		head_start = arcade.boosts()
		handicap = arcade.handicap()
		ai.level = arcade.level()
	ai.endless_awakening = str(head_start.get("awaken", "")) == "infinite"
	combat.boosts.assign([handicap, head_start])
	if team_match():
		combat.new_team_match(teams[0], teams[1])
	else:
		combat.new_match(characters[0], characters[1])
	ai.reset()
	_enter_battle(ids)

## Loads the coming match's fighters (`ids`), stage and super videos.
func _load_battle(ids: Array) -> void:
	# Answer the press now: loading the fighters, stage and sounds below can take a moment
	# on a cold cache. The UI pool survives reset_audio(), and the mixer plays on while the
	# main thread loads.
	sound.ui("ui.start")
	selection.modal = false
	selection.stage_roll.stop()
	selection.order.stop()
	view.reset_effects()
	catalog.prepare_match(ids, match_stage())
	view.cinematic.prepare(ids)
	view.set_stage(match_stage())

## The battle screen for the match the model has just been set up for.
func _enter_battle(ids: Array) -> void:
	router.reset(devices)
	if mode == "practice":
		practice_controller.reset(combat)
	view.reset_effects()
	sound.reset_audio()
	sound.begin_match(ids, mode)
	# The catalog and the sound bank now hold what was warmed (the order screen's figures go
	# with it, and with the screen).
	warmer.release()
	_result_warm = false
	music.begin_match()
	view.cpu = mode == "cpu"
	view.local_slot = online.local_slot if online != null else -1
	view.player_names.assign([player_name(0), player_name(1)])
	view.hud.training = practice_controller if mode == "practice" else null
	refresh_input_hints()
	paused = false
	_change_screen("battle")
	gui.battle()

func begin_online(session: OnlineSession) -> void:
	online_controller.begin(session)
	mode = "online"

func show_online() -> void:
	warmer.release()
	selection.reset()
	paused = false
	_change_screen("online")
	if online_in_room():
		lobby_chat.leave()
	else:
		lobby_chat.enter(relay_server(), profile.path)
	if online == null:
		# Returning from a room must not revive a previous visit's ping or list.
		if room_lister != null:
			room_lister.close()
			room_lister = null
		rooms = []
		rooms_state = ""
		server_rtt_ms = -1.0
	gui.online()
	if online == null and bot_room == null:
		refresh_rooms()

## Online: both machines are back on the room page (online_flow.gd), which says why when the peer
## took them there. A random match has no room page: both go back to the home screen, told why there.
## `walkover`: the peer left a match under way, which loses it if it counted.
func open_room(notice: String = "", error: bool = false, walkover: bool = false) -> void:
	if online != null and online.kind == "random":
		online_controller.cancel(Ranked.DESYNC)
		_end_random(notice, error)
		return
	online_controller.cancel(Ranked.LOST_PEER if walkover else Ranked.DESYNC)
	show_online()
	say(notice, error, Notices.NORMAL, "room")
	_say_pending_rank()
	ranked.look(online)

func confirming_forfeit() -> bool:
	return system != null and system.dialog != null and system.dialog.id == "forfeit"

## A pending registration may still count. Confirm the quit now so its real
## reason stays queued behind BEGIN, even if the player closes the window.
func confirm_forfeit(then: Callable) -> bool:
	if ranked.active.is_empty():
		return false
	var pending: bool = ranked.active.room and not ranked.active.begun
	system.open_dialog({"id": "forfeit", "heading": "确定离开对战？" if ranked.active.room else "确定离开天梯比赛？", "focus": 0,
		"body": "若本场计分，离开将判负、扣分并记一次逃跑。" if pending else "离开将判负，扣除天梯分，并记录一次逃跑。",
		"buttons": [["forfeit_cancel", "继续比赛", system.close_dialog],
			["forfeit_confirm", "确认离开", _forfeit.bind(then)]]})
	return true

func _forfeit(then: Callable) -> void:
	system.close_dialog(false)
	online_controller.cancel(Ranked.QUIT_MATCH)
	then.call()

## The server's word on a match. The result screen shows it there (rank_result.gd); a match that ended
## without one, or a word that comes after it, is news on the page the player went back to.
func _ranked_resolved(result: Dictionary, game: Dictionary = {}) -> void:
	if game.get("room", false):
		ranked.look(online)
		if result.state == "unranked" or Ranked.unheard(game):
			return
		if screen == "battle" and is_same(game, ranked.last_game):
			# Someone left this fight; the way back to the room page is still to come.
			_pending_rank_notice = result
		if not screen in ["online", "home"]:
			return
	elif screen != "home":
		if online != null and online.kind == "random" and screen in ["setup","order","battle"] and result.get("reason") in ["quit","drop"] and int(result.won) == 1:
			_pending_rank_notice = result
		return
	_say_ranked(result)

func _say_ranked(result: Dictionary) -> void:
	var text := "本场无效，未计入战绩" if result.state == "void" else "未能确认战绩，请稍后查看个人资料"
	if result.state == "settled":
		var won := int(result.won) == 1
		var reason := "对手逃跑，" if won and result.reason != "normal" else ""
		text = "%s天梯%s    %d 分（%+d）" % [reason, "胜利" if won else "失败", int(result.after), int(result.after) - int(result.before)]
	say(text, false, Notices.LONG, "room")

func show_profile() -> void:
	if system.dialog != null and system.dialog.id == "menu":
		system.close_dialog()
	ranked.bind(profile, relay_server())
	if profile.id == 0 or profile.legacy_key:
		if account == null:
			sync_profile()
	else:
		ranked.refresh()
	system.open_page("profile")

func show_leaderboard() -> void:
	system.open_page("leaderboard")
	refresh_leaderboard()

func refresh_leaderboard() -> void:
	if account != null or ranked.board_state == "loading":
		return
	ranked.bind(profile, relay_server())
	if _needs_sync():
		ranked.clear_boards()
		ranked.trial_state = "waiting"
		sync_profile()
	else:
		ranked.refresh_boards()
		send_trials(true)

## The server has to hear of the player (again) before it takes anything signed.
func _needs_sync() -> bool:
	return not relay_server().is_empty() and (profile.id == 0 or profile.legacy_key or account_state != "ok")

func refresh_trials() -> void:
	if relay_server().is_empty() or profile.nickname.is_empty():
		return
	ranked.bind(profile, relay_server())
	if account != null or _needs_sync():
		ranked.trial_state = "waiting"
		if account == null:
			sync_profile()
	else:
		send_trials(true)

## Sends each format's best score this server has not taken from this player yet; `ask`: the boards
## even when there is none to send.
func send_trials(ask: bool = false) -> void:
	var revision := int(ArcadeRun.ladder().get("revision", 1))
	ranked.trial_revision = revision
	for match_format: String in ArcadeRun.FORMATS:
		var best := ArcadeRun.best(records, match_format)
		if not best.is_empty() and best.sent != _trial_stamp():
			ranked.ask_trials(int(best.revision), match_format, best)
			# A score on an older ladder is answered with that one's boards.
			ask = ask and int(best.revision) != revision
	if ask:
		ranked.ask_trials(revision)

## A best score is still waiting for the server.
func _trials_unsent() -> bool:
	return ArcadeRun.FORMATS.any(func(match_format: String) -> bool:
		var best := ArcadeRun.best(records, match_format)
		return not best.is_empty() and best.sent != _trial_stamp())

## Who took a score: this server, from this player's number.
func _trial_stamp() -> String:
	return "%s/%d" % [relay_server(), profile.id]

func _trial_taken(sent: Dictionary) -> void:
	var best := ArcadeRun.best(records, sent.format)
	# A better run may have ended meanwhile: that one still has to go.
	if not best.is_empty() and best.stages == sent.stages and best.retries == sent.retries and best.ticks == sent.ticks:
		records.set_value(ArcadeRun.BEST + str(sent.format), "sent", _trial_stamp())
		save_records()

func online_back() -> void:
	if online != null and online.kind == "random":
		if confirm_forfeit(leave_random):
			return
		system.open_dialog({"id": "leave_match", "heading": "离开对战？", "focus": 1,
			"buttons": [["leave_match_confirm", "离开", leave_random], ["leave_match_cancel", "取消", system.close_dialog]]})
	elif online != null:
		net_flow.go_room("back")

## Online: 离开对战 in the battle menu (a random match ends: this machine goes back to the home screen).
func online_quit_match() -> void:
	if online == null or screen != "battle":
		return
	if online.kind == "random":
		if not confirm_forfeit(leave_random):
			leave_random()
	elif not confirm_forfeit(_quit_room_match):
		_quit_room_match()

func _quit_room_match() -> void:
	if online == null or screen != "battle":
		# The match ended while the question was up.
		return
	if not online.is_host() and online.syncing:
		# A guest cannot safely stay in a room without the host's to_room.
		# Use the regular terminal packet and close locally, even if a
		# request was already sent before recovery began.
		online.note("guest leaving room during recovery")
		_leave_room()
	else:
		net_flow.go_room("quit")

## Online: a screen change took this machine out of the match (if one ran): the session stops
## playing it and the physics steps come back.
func _end_online_match() -> void:
	online_controller.end_match()

## 创建房间: this machine hosts (P1) on Protocol.PORT, or the next free port after it; with a relay
## server the room also gets a room code.
func online_create() -> void:
	if online != null or bot_room != null or _asks_to_stop_matching(online_create):
		return
	var server := relay_server()
	if not server.is_empty() and settings.online_locked and room_password().is_empty():
		say("房间密码是 4–8 位数字", true)
		return
	var link := UdpLink.new()
	if link.open(Protocol.PORT) < 0:
		say("端口 %d–%d 都被占用，无法创建房间" % [Protocol.PORT, Protocol.PORT + Protocol.PORT_TRIES - 1], true)
		return
	var session := _new_session()
	session.rules = online_rules()
	var relay: RelayClient = null
	if not server.is_empty():
		session.room_name = settings.online_room_name
		relay = _relay_client(link, server)
		relay.title = session.room_name
		relay.set_room(session.rules, room_password())
	session.host(link, relay)
	begin_online(session)
	show_online()

## A relay client for a room this machine hosts or joins by code: it says who plays here (the
## profile's number, once the server has given one; a host waits a moment for a sign-up still
## running, so its room is listed), and a number the server does not know brings the profile in
## line again.
func _relay_client(link: UdpLink, server: String) -> RelayClient:
	var relay := RelayClient.new(link, server)
	relay.identity = profile
	relay.identity_pending = func() -> bool: return account != null
	relay.on_bad_auth = _identity_refused
	return relay

## A session for a room this machine opens or joins: every step of it in the log ("ONLINE: +N ms
## ...", for a join that fails), and who plays here.
func _new_session() -> OnlineSession:
	var session := OnlineSession.new()
	session.verbose = true
	session.local_id = profile.id
	session.local_name = profile.nickname
	session.local_avatar = profile.avatar_code()
	return session

## The relay server for room codes ("host:port", "" for none): --relay= on the command line, else
## settings.cfg's [online] relay ("off": none), else the game's own (RelayClient.SERVER), which
## tests and tools (a scripted SceneTree) never reach unless they name it.
func relay_server() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--relay="):
			var given := argument.trim_prefix("--relay=").strip_edges()
			return "" if given == "off" else given
	var saved := settings.online_relay.strip_edges()
	if saved == "off":
		return ""
	if not saved.is_empty():
		return saved
	return "" if get_tree().get_script() != null else RelayClient.SERVER

## 加入房间: a room code joins through the relay server; anything else is the host's address
## (Address.parse; it is kept for next time), a name looked up in the background first.
func online_join(text: String) -> void:
	if online != null or bot_room != null or _resolving >= 0 or _asks_to_stop_matching(online_join.bind(text)):
		return
	var code := Address.room_code(text)
	if code == -2:
		say("房间码是 6 位数字", true)
		return
	if code >= 0:
		_online_join_code(code)
		return
	var target := Address.parse(text)
	if target.is_empty():
		say("地址格式不对", true)
		return
	settings.online_address = text.strip_edges()
	settings.save_config()
	if str(target.host).is_valid_ip_address():
		_online_connect(target.host, target.port)
		return
	_resolving = IP.resolve_hostname_queue_item(target.host, IP.TYPE_ANY)
	_resolving_port = target.port
	_open_joining()

func _poll_resolve() -> void:
	var status := IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var address := IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if screen != "online" or online != null:
		return
	if address.is_empty():
		_joining_failed("找不到这个地址")
	else:
		_online_connect(address, _resolving_port)

func _online_connect(host: String, port: int) -> void:
	# A public IPv6 address from a machine without IPv6 (a phone's USB tethering often passes none on)
	# could only time out: say so at once.
	if Address.lacks_ipv6_for(host):
		_joining_failed("你的网络没有 IPv6，无法连接 IPv6 地址")
		return
	var link := UdpLink.new()
	if link.open() < 0:
		_joining_failed("无法打开网络连接")
		return
	var session := _new_session()
	if not session.join(link, host, port):
		link.close()
		_joining_failed(ONLINE_REASONS.address)
		return
	begin_online(session)
	_open_joining()

func _online_join_code(code: int, password: String = "", room_name: String = "") -> void:
	var server := relay_server()
	if server.is_empty():
		say("没有可用的服务器，请输入房主的地址", true)
		return
	var link := UdpLink.new()
	if link.open() < 0:
		_joining_failed("无法打开网络连接")
		return
	var session := _new_session()
	var relay := _relay_client(link, server)
	relay.password = password
	_joining_name = room_name
	session.join_room(link, relay, code)
	begin_online(session)
	_open_joining()

func online_in_room() -> bool:
	if bot_room != null:
		return bot_room.state != "joining"
	# A failed attempt and a disconnected guest both reach "closed" before
	# the deferred handler runs. Only a welcome gave the guest a session token.
	return online != null and (online.is_host() or online.token != 0)

func _open_joining() -> void:
	if system.dialog != null and system.dialog.id == "joining":
		return
	# What an earlier try came to is past.
	system.notices.hush("page")
	system.notices.hush("room")
	system.open_dialog({"id": "joining", "heading": "加入房间", "body": joining_line(), "guard": 0.25,
		"cancel": online_cancel_join, "buttons": [["joining_cancel", "取消", online_cancel_join]]})

func joining_line() -> String:
	if bot_room != null:
		return "正在加入 Bot自助房"
	if online == null:
		return "正在查找地址"
	if online.state == "locating":
		if online.relay != null and online.relay.recovering:
			return "正在重新连接服务器…"
		return "正在查找房间"
	if online.relay != null and online.relay.phase == "relayed":
		return "正在通过服务器连接"
	return "正在连接房主"

func online_cancel_join() -> void:
	if bot_room != null:
		_leave_room()
		return
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	if online != null and not online_in_room():
		leave_online()
	system.close_dialog()

func _joining_failed(text: String) -> void:
	if system.dialog != null and system.dialog.id == "joining":
		system.close_dialog()
	say("加入失败：" + text.trim_suffix("，无法加入"), true)
	if screen == "online" and online == null:
		refresh_rooms(true)

## The room list and the server's numbers: their requests ticked, and a new one when due (the list
## while the room page's way in is up; the numbers on every screen, more often there and on the home
## screen's 在线 tab, as asking for them is how the game counts online).
func _tick_server_lists() -> void:
	var now := float(Time.get_ticks_msec())
	if room_lister != null:
		room_lister.tick(now)
	if stats_counter != null:
		stats_counter.tick(now)
	var room_interval := ROOMS_EVERY_MS * 2 if now < _rooms_slow_until else ROOMS_EVERY_MS
	if screen == "online" and online == null and bot_room == null and room_lister == null and now - _rooms_ms >= room_interval:
		refresh_rooms()
	var numbers := showing_numbers()
	var every := STATS_EVERY_MS if numbers and now >= _stats_slow_until else CHECK_IN_EVERY_MS
	if stats_counter == null and (checks_in or numbers) and now - _stats_ms >= every:
		refresh_stats()
	_tick_lobby_activity(now)
	if screen in CHAT_SCREENS and checks_in:
		lobby_chat.tick(now)

## Drop a pre-event reply and coalesce changes into one request on the next tick.
func _refresh_lobby_activity() -> void:
	if _activity_counter != null:
		_activity_counter.close()
		_activity_counter = null
	lobby_activity.clear()
	_next_activity_ms = 0.0

func _tick_lobby_activity(now: float) -> void:
	if not _wants_activity():
		if _activity_counter != null or _next_activity_ms > 0.0:
			_refresh_lobby_activity()
		return
	if _activity_counter == null:
		if now < _next_activity_ms:
			return
		var slow := now < _activity_slow_until
		_next_activity_ms = now + ACTIVITY_EVERY_MS * (2 if slow else 1)
		var server := relay_server()
		if server.is_empty():
			lobby_activity.clear()
			return
		_activity_counter = LobbyClient.new(server)
		_activity_counter.timeout_ms = 1500.0
		_activity_counter.activity(_asker(), now)
	_activity_counter.tick(now)
	if _activity_counter.busy():
		return
	if _activity_counter.error == "too_many":
		_activity_slow_until = now + POLL_BACKOFF_MS
	lobby_activity = _activity_counter.stats.duplicate()
	_activity_counter = null
	if lobby_activity.is_empty():
		# Older relays ignore this request. Hide stale counts and try less often.
		_next_activity_ms = now + ACTIVITY_RETRY_MS

## Asks the relay server for its room list (刷新, the way in opening, and every ROOMS_EVERY_MS while
## it is up); the room page shows it as it comes. Nothing without a server or while one runs.
func refresh_rooms(restart := false) -> void:
	if restart and room_lister != null:
		room_lister.close()
		room_lister = null
	_rooms_ms = Time.get_ticks_msec()
	var server := relay_server()
	if server.is_empty() or room_lister != null:
		return
	room_lister = LobbyClient.new(server)
	# Deferred: the request may end inside list_rooms() or tick(), and the handler lets it go.
	room_lister.finished.connect(_on_rooms_listed.bind(room_lister.get_instance_id()), CONNECT_DEFERRED)
	room_lister.list_rooms(_asker(), Time.get_ticks_msec())
	if screen == "online" and online == null and gui.online_room != null:
		gui.online_room.rooms_changed()

func rooms_loading() -> bool:
	return room_lister != null

func _on_rooms_listed(ok: bool, reason: String, request_id: int) -> void:
	# A previous visit's completion may already be queued when its socket closes.
	var lister := room_lister
	if lister == null or lister.get_instance_id() != request_id:
		return
	room_lister = null
	_rooms_ms = Time.get_ticks_msec()
	if reason == "too_many":
		_rooms_slow_until = _rooms_ms + POLL_BACKOFF_MS
	rooms = lister.rooms.duplicate(true) if ok else []
	rooms_state = "ok" if ok else reason
	# The cookie alone can be timed even if the list itself never arrives.
	if ok and lister.rtt_ms >= 0.0:
		_server_timed(lister.rtt_ms)
	else:
		server_rtt_ms = -1.0
	if lister.unknown:
		_identity_refused()
	if screen == "online" and online == null and gui.online_room != null:
		gui.online_room.rooms_changed()

## The server's numbers: the games online and the rooms; asking counts this game online.
func refresh_stats() -> void:
	_stats_ms = Time.get_ticks_msec()
	var server := relay_server()
	if server.is_empty() or stats_counter != null:
		return
	stats_counter = LobbyClient.new(server)
	stats_counter.finished.connect(_on_stats_counted, CONNECT_DEFERRED)
	stats_counter.count(_asker(), Time.get_ticks_msec(), session_mark)

func _on_stats_counted(ok: bool, reason: String) -> void:
	var counter := stats_counter
	stats_counter = null
	_stats_ms = Time.get_ticks_msec()
	if counter == null:
		return
	if reason == "too_many":
		# A shared IP's budget: the last answer stays up, and the next comes later.
		_stats_slow_until = _stats_ms + POLL_BACKOFF_MS
	else:
		server_stats = counter.stats.duplicate() if ok else {}
	if ok and screen != "online":
		_server_timed(counter.rtt_ms)
	if counter.unknown:
		_identity_refused()
	elif ok and ranked.state in ["离线缓存", "同步失败"]:
		ranked.refresh()

func _server_timed(sample: float) -> void:
	if sample >= 0.0:
		server_rtt_ms = sample if server_rtt_ms < 0.0 else server_rtt_ms * 0.7 + sample * 0.3

func room_rtt(room: Dictionary) -> float:
	var host_rtt := float(room.get("rtt", -1))
	if host_rtt < 0.0 or server_rtt_ms < 0.0:
		return -1.0
	return server_rtt_ms + host_rtt

## Who asks for the list and the numbers: the profile once it has a number (it counts as online),
## else nobody in particular.
func _asker() -> RefCounted:
	return profile if profile.id > 0 else null

## The relay server did not know the profile's number (it lost its players, or it is another
## server): the profile is brought in line again.
func _identity_refused() -> void:
	account_state = ""
	sync_profile()

## A room of the list confirmed: joined by its code, a locked one after its password; one playing
## or of another version only says why not.
func online_pick_room(entry: Dictionary) -> void:
	if online != null or bot_room != null or _resolving >= 0 or _asks_to_stop_matching(online_pick_room.bind(entry)):
		return
	if entry.get("bot", false):
		if entry.get("held", false) or entry.get("playing", false):
			say("Bot自助房已被其他玩家占用", true)
		else:
			_join_bot(false)
	elif entry.get("other", false):
		say(ONLINE_REASONS.other_game, true)
	elif entry.get("playing", false):
		say("这个房间正在对战", true)
	elif entry.get("locked", false):
		ask_password(int(entry.code), RoomName.with_host(entry))
	else:
		_online_join_code(int(entry.code), "", RoomName.with_host(entry))

## A CPU fight has no OnlineSession. Only the signed seat and its room rules live here.
func _join_bot(replay: bool) -> void:
	if profile.id <= 0 or profile.key.size() != RelayPackets.USER_KEY:
		sync_profile()
		say("正在同步玩家资料，请稍后重试", true)
		return
	_bot_replay = replay
	if not replay:
		bot_room = BotRoom.new(relay_server())
	bot_room.join_room(profile, Time.get_ticks_msec())
	_open_joining()

func _tick_bot_room() -> void:
	if bot_room == null:
		return
	var event := bot_room.poll_room(Time.get_ticks_msec())
	match event:
		"joined":
			if _bot_replay:
				bot_room.begin_fight(Time.get_ticks_msec())
			else:
				mode = "cpu"
				show_online()
		"started":
			_take_menu_device()
			if _bot_replay:
				_bot_replay = false
				rematch()
			else:
				open_setup()
		"failed", "expired":
			var message := "Bot自助房已关闭"
			if event == "expired":
				message = "等待开战超时，已释放位置"
			elif bot_room.error == "full":
				message = "Bot自助房已被其他玩家占用"
			elif bot_room.error != "no_room":
				message = "无法连接 Bot自助房，请稍后重试"
				if bot_room.error == "bad_auth":
					_identity_refused()
			_leave_room()
			say(message, true)
			return
		"finished", "offline":
			if screen == "result":
				gui.refresh_bot_result()
			elif event == "offline":
				say("已断开服务器连接，本场仍可继续", true, Notices.NORMAL, "room")

func _leave_bot() -> void:
	if bot_room != null:
		bot_room.leave_room()
		bot_room = null
		_bot_replay = false

## The way out of the coming match, the same on the select, stage and order screens (the corner icon,
## the system menu): a Bot room's goes back to the room list, a room's takes both machines back to the
## room page, a ladder match's asks first, and any other goes to the home screen (a 无尽试炼 run under
## way waits there).
func selection_back() -> void:
	if bot_room != null:
		_leave_room()
	elif online != null:
		online_back()
	else:
		show_home()

## Where selection_back() leads, as its icon and the system menu say.
func selection_back_label() -> String:
	if bot_room != null:
		return "返回房间列表"
	return "返回房间" if online != null and online.kind == "room" else "返回主菜单"

func ask_password(code: int, room_name: String = "", warning: String = "") -> void:
	var which := room_name if not room_name.is_empty() else "房间 %03d %03d" % [code / 1000, code % 1000]
	var dialog: Control = system.open_dialog({"id": "password", "heading": "输入房间密码", "body": which,
		"field": {"id": "password_field", "text": "", "placeholder": "4–8 位数字", "max_length": RelayPackets.PASSWORD_MAX,
			"submit": _confirm_password.bind(code, room_name), "edit": not menu_device.begins_with("pad:")},
		"buttons": [["password_confirm", "加入", _confirm_password.bind(code, room_name)], ["password_cancel", "取消", system.close_dialog]]})
	if dialog != null and not warning.is_empty():
		dialog.warn(warning)

func _confirm_password(code: int, room_name: String) -> void:
	var dialog: Control = system.dialog
	if dialog == null or dialog.id != "password":
		return
	var digits := RelayPackets.password_digits(dialog.field.edit.text)
	if digits.is_empty():
		dialog.warn("密码是 4–8 位数字")
		return
	system.close_dialog()
	_online_join_code(code, digits, room_name)

## The password rooms this machine hosts are locked with ("" open to anyone): 房间类型 密码 with a
## password of 4 to 8 digits.
func room_password() -> String:
	return RelayPackets.password_digits(settings.online_password) if settings.online_locked else ""

## The host's password (its room's 修改, or 密码 chosen without one): kept, the room locked with it.
func ask_room_password() -> void:
	system.open_dialog({"id": "room_password", "heading": "设置房间密码", "body": "加入的人要输入这个密码",
		"field": {"id": "room_password_field", "text": settings.online_password, "placeholder": "4–8 位数字",
			"max_length": RelayPackets.PASSWORD_MAX, "submit": _confirm_room_password, "edit": not menu_device.begins_with("pad:")},
		"buttons": [["room_password_confirm", "确定", _confirm_room_password], ["room_password_cancel", "取消", _cancel_room_password]],
		"cancel": _cancel_room_password})

func _confirm_room_password() -> void:
	var dialog: Control = system.dialog
	if dialog == null or dialog.id != "room_password":
		return
	var digits := RelayPackets.password_digits(dialog.field.edit.text)
	if digits.is_empty():
		dialog.warn("密码是 4–8 位数字")
		return
	system.close_dialog()
	settings.online_password = digits
	settings.online_locked = true
	settings.save_config()
	online_room_changed()
	if screen == "online" and gui.online_room != null:
		gui.online_room.refresh_room_type()
		say("房间密码已设为 %s" % digits)

func _cancel_room_password() -> void:
	system.close_dialog()
	if screen == "online" and gui.online_room != null:
		gui.online_room.refresh_room_type()

## The host's 房间类型, password or rules changed: the relay server hears of it at once (the list
## shows the room as it is).
func online_room_changed() -> void:
	if online != null and online.is_host() and online.relay != null:
		online.relay.set_room(online.rules, room_password())

## 自定义房间 (天梯匹配 later): the room page, once the player has a nickname (asked for the first
## time). The relay server is brought in line in the background, once a run.
func enter_online() -> void:
	if profile.nickname.is_empty():
		ask_nickname(enter_online)
		return
	if account_state != "ok":
		sync_profile()
	show_online()
	_check_online_version()

func ask_nickname(then: Callable = Callable()) -> void:
	var start: String = profile.nickname if not profile.nickname.is_empty() else Profile.suggested()
	system.open_dialog({"id": "nickname", "heading": "设置昵称", "body": "其他玩家看到的名字，可在个人资料中修改",
		"field": {"id": "nickname_field", "text": start, "placeholder": "最多 %d 个字" % Profile.NAME_CHARS,
			"max_length": Profile.NAME_CHARS, "submit": _confirm_nickname.bind(then), "edit": not menu_device.begins_with("pad:")},
		"buttons": [["nickname_confirm", "确定", _confirm_nickname.bind(then)], ["nickname_cancel", "取消", system.close_dialog]]})

## 确定 (or Enter in the field): a nickname is kept and `then` runs; anything else is told in the line.
func _confirm_nickname(then: Callable) -> void:
	var dialog: Control = system.dialog
	if dialog == null or dialog.id != "nickname":
		return
	var text: String = dialog.field.edit.text
	var problem := Profile.name_problem(text)
	if not problem.is_empty():
		dialog.warn(problem)
		return
	system.close_dialog(not then.is_valid())
	set_nickname(Profile.clean_name(text))
	if then.is_valid():
		then.call()

## Keeps the player's new nickname (one Profile.clean_name() gave) and tells the server.
func set_nickname(nickname: String) -> void:
	profile.nickname = nickname
	profile.ensure_key()
	var saved := profile.save_profile()
	if saved != OK:
		account_state = "profile_storage"
		push_warning("the profile was not saved (%s)" % error_string(saved))
	if online != null:
		online.local_name = nickname
	sync_profile()

## Brings the relay server in line with the profile in the background: a sign-up for a number the
## first time, then the nickname (the same one checks in). Nothing without a server or a nickname;
## a change while a request runs goes after it.
func sync_profile() -> void:
	var server := relay_server()
	if server.is_empty() or profile.nickname.is_empty():
		return
	if account != null:
		_account_again = true
		return
	_account_again = false
	account = LobbyClient.new(server)
	# Deferred: the request may end inside sync() or tick(), and the handler lets it go.
	account.finished.connect(_on_account_finished, CONNECT_DEFERRED)
	account.sync(profile, Time.get_ticks_msec())

func _on_account_finished(ok: bool, reason: String) -> void:
	var renewed: bool = ok and account != null and account.started_over
	account = null
	account_state = "ok" if ok else reason
	if ok:
		profile.save_profile()
		if online != null:
			online.local_id = profile.id
			online.local_name = profile.nickname
			if online.is_host() and online.relay != null:
				online.relay.anonymous = false
	print("ONLINE: player %s%s" % ["synced" if ok else "not in line with the server (%s)" % reason,
		" (signed up again: the old key is no longer taken)" if renewed else ""])
	if _account_again:
		sync_profile()
	# A new number says so wherever the player is (the home screen's check-in may be what found the old key
	# refused); a failure only where a number matters: on 个人资料 and 在线对战.
	var notice: String = ACCOUNT_RENEWED if renewed else (ACCOUNT_REASONS.get(reason, "") if not ok else "")
	ranked.bind(profile, relay_server())
	if ok:
		ranked.refresh()
	if system.page == "profile" and system.menu.profile_panel != null:
		system.menu.profile_panel.account_changed()
	elif system.page == "leaderboard" and account == null:
		if ok:
			ranked.refresh_boards()
		else:
			ranked.board_state = "failed"
	if ok:
		send_trials(system.page == "leaderboard" or screen == "arcade_end")
	elif account == null and ranked.trial_state == "waiting":
		ranked.trial_state = "failed"
	if renewed or system.page == "profile" or (screen == "online" and system.page.is_empty()):
		say(notice, not ok, Notices.LONG, "account")

## Online: the nickname of the player on `slot` ("" offline, or when the other side gave none),
## and its number (0 without one).
func player_name(slot: int) -> String:
	if bot_room != null:
		return profile.nickname if slot == 0 else BotRoom.HOST
	if online == null:
		return ""
	return profile.nickname if slot == online.local_slot else online.peer_name

## This machine's player lost the match side `winner` won: to the AI, or online to the other player.
## Never in a local match, where a player won either way.
func lost_to(winner: int) -> bool:
	if online != null:
		return winner != online.local_slot
	return mode == "cpu" and winner != 0

func player_id(slot: int) -> int:
	if online == null:
		return 0
	return profile.id if slot == online.local_slot else online.peer_id

func ladder_ratings() -> Array:
	if online == null:
		return []
	var told: Array = ranked.last_game.get("ratings", []) if online.kind == "random" \
		else (ranked.standing.ratings if ranked.left(online) > 0 else [])
	return told if told.is_empty() or online.local_slot == 0 else [told[1], told[0]]

## One line of news at the top of the screen (scripts/ui/notices.gd), whatever screen is up: the
## answer to a press there ("page", gone with the screen), the online session's ("room"), 天梯匹配's
## ("match") or the player's number's ("account").
func say(text: String, error: bool = false, seconds: float = Notices.NORMAL, topic: String = "page") -> void:
	system.notices.say(text, error, seconds, topic)

## The pre-fight veil also uses this exit. Quick matches never expose a
## reserved room or put the player back in the queue automatically.
func online_leave_room() -> void:
	if online != null and online.kind == "random":
		if not confirm_forfeit(leave_random):
			leave_random()
	elif not confirm_forfeit(_leave_room):
		_leave_room()

func _leave_room() -> void:
	leave_online()
	show_online()

## The room's rules, from the host's settings: 对战形式, 场景选择 ("random" or a stage's id) and
## 输入延迟 (one for both sides, OnlineSession.chosen_delay()).
func online_rules() -> Dictionary:
	return {"match_format": settings.match_format, "stage_pick": settings.online_stage if catalog.stages.has(settings.online_stage) else "random",
		"online_delay": settings.online_delay}

## The stage the host set in the room, "" offline or while a room's is rolled for each match.
func room_stage() -> String:
	var picked: String = str(online.rules.get("stage_pick", "")) if online != null else ""
	return picked if catalog.stages.has(picked) else ""

## The host changed a rule on the room page: the guest's page follows.
func online_rules_changed() -> void:
	if online != null and online.is_host():
		online.set_rules(online_rules())
		online_room_changed()

## 开始对战 (the host, with the guest in the room): both machines go to the select screen.
func online_start() -> void:
	if bot_room != null:
		bot_room.begin_fight(Time.get_ticks_msec())
		return
	if online == null or not online.is_host() or online.state != "joined" or online.room_frozen():
		return
	net_flow.go_select()

## Leaves the online session, if any: the peer is told, the socket closes, offline play again.
func leave_online() -> void:
	_leave_bot()
	if online == null:
		return
	online_controller.leave()
	mode = "cpu"

## The match the host offers: line-ups, stage and the fighters' line timings (the model plans
## the openings with them, so both sides use the host's), loading the fighters they read.
func online_match_config(line_ups: Array, stage: String) -> Dictionary:
	var ids := _online_ids(line_ups)
	catalog.prepare_match(ids, stage)
	return {"format": "team" if line_ups[0].size() > 1 else "solo", "teams": line_ups, "stage": stage,
		"voice": sound.voice_timings(catalog.characters, ids), "curtain": false}

## Host: offers this match to the guest and starts it.
func host_online_match(line_ups: Array, stage: String, curtained: bool = false) -> void:
	var config := online_match_config(line_ups, stage)
	config.curtain = curtained
	start_online_match(online.offer_match(config))

## Both sides: the match of the host's config, set up from it alone (as on the other machine,
## OnlineSession.configure_model); frame 0 waits for the host's go.
func start_online_match(config: Dictionary) -> void:
	format = config.format
	var line_ups: Array = config.teams
	for side in range(2):
		teams[side].clear()
		if format == "team":
			teams[side].append_array(line_ups[side])
	characters.assign([line_ups[0][0], line_ups[1][0]])
	stage_id = config.stage
	var ids := lineup()
	net_flow.fresh()
	selection._end_hold(true)
	_load_battle(ids)
	OnlineSession.configure_model(combat, config)
	_enter_battle(ids)
	_presented_round = combat.round_number
	online_controller.ready_match(combat, config)
	online_controller.enter_ranked(true)

## Each fighter of two line-ups once, the first members first (as lineup() orders them).
static func _online_ids(line_ups: Array) -> Array:
	var ids: Array = []
	for index in range(line_ups[0].size()):
		for line_up: Array in line_ups:
			if index < line_up.size() and not line_up[index] in ids:
				ids.append(line_up[index])
	return ids

func _on_online_message(data: Dictionary) -> void:
	if online == null:
		return
	if data.t == "match_config":
		# The host's word for a match, a screen change like any other (newer than the last).
		if not online.is_host() and OnlineSession.valid_config(data, catalog) and int(data.get("flow", 0)) > online.flow:
			online.flow = int(data.flow)
			start_online_match(data)
	elif net_flow.receive(data):
		pass
	elif data.t == "rules" and screen == "online" and gui.online_room != null:
		gui.online_room.refresh_rules()

func _on_online_joined() -> void:
	if online != null and online.kind == "random":
		if online.is_host():
			var prompt: Control = system.dialog
			var wait: float = MatchPrompt.HOLD - prompt.since_matched() if prompt != null and prompt.id == "match_connect" else 0.0
			if wait > 0.0:
				get_tree().create_timer(wait).timeout.connect(_random_to_select.bind(online))
			else:
				net_flow.go_select()
		return
	if online == null or screen != "online":
		return
	sound.ui("ui.lock")
	if online.is_host():
		say("对手已加入", false, Notices.NORMAL, "room")
	else:
		show_online()
	ranked.look(online)

## The held moment of a random match's start is over: the host takes both to the select screen,
## unless the match ended meanwhile.
func _random_to_select(session: OnlineSession) -> void:
	if online == session and net_flow != null and screen == "home":
		net_flow.go_select()

func _on_online_closed(reason: String) -> void:
	print("ONLINE: closed (%s)" % reason)
	if online == null:
		return
	if online.kind == "random":
		_end_random(_random_reason(reason), reason != "left" or online.token == 0)
		return
	var text: String = ONLINE_REASONS.get(reason, "连接已断开")
	if reason in ["need_password", "wrong_password"] and not online.is_host() and online.relay != null:
		# A locked room: the way in again, and the password asked for (again).
		var code: int = online.relay.code
		leave_online()
		ask_password(code, _joining_name, "密码错误" if reason == "wrong_password" else "")
		refresh_rooms(true)
		return
	if online.is_host() and reason in ["left", "timeout"]:
		online.reopen()
		if screen != "online":
			show_online()
		say(PEER_LOST if reason == "timeout" else text, reason == "timeout", Notices.NORMAL, "room")
		return
	var joining := not online_in_room()
	leave_online()
	if joining and screen == "online":
		_joining_failed(text)
		return
	show_online()
	say(PEER_LOST if reason == "timeout" else text, reason != "left", Notices.NORMAL, "room")

## The two machines' matches parted: the host takes both back to the room page, which says so (the
## guest's match stands still until then; the host hears of it from the guest's report too).
func _on_online_desync(frame: int) -> void:
	print("ONLINE: machines differ from frame %d, report: %s" % [frame, online.log_path.get_file() if online != null else ""])
	if online != null and online.is_host():
		net_flow.go_room("desync")

## The online count is a shortcut, so ask before joining the queue from another page.
func confirm_start_matching() -> void:
	var confirm := func() -> void:
		system.close_dialog()
		start_matching()
	system.open_dialog({"id": "start_matching", "heading": "开始天梯匹配？",
		"buttons": [["start_matching_confirm", "确定", confirm], ["start_matching_cancel", "取消", system.close_dialog]]})

## 天梯匹配: this game queues in the background (the status bar says 正在搜索对手 and the time), once the
## player has a nickname (asked for the first time); the queue takes players only, so it waits for
## a sign-up still running. Nothing without a relay server, online or while matching already.
func start_matching() -> void:
	if matchmaker.queued() or online != null or bot_room != null:
		return
	var server := relay_server()
	if server.is_empty():
		return
	if profile.nickname.is_empty():
		ask_nickname(start_matching)
		return
	if account_state != "ok":
		sync_profile()
	matchmaker.rtt_hint = server_rtt_ms
	system.notices.hush("match")
	if not matchmaker.start(server):
		say("无法打开网络连接", true, Notices.NORMAL, "match")
	else:
		_check_online_version()

func stop_matching() -> void:
	matchmaker.stop()
	_close_match_prompt()

func _asks_to_stop_matching(then: Callable) -> bool:
	if not matchmaker.queued():
		return false
	system.open_dialog({"id": "stop_matching", "heading": "停止匹配？", "focus": 1,
		"buttons": [["stop_matching_confirm", "停止匹配", _stop_matching_then.bind(then)],
			["stop_matching_cancel", "取消", system.close_dialog]]})
	return true

func _stop_matching_then(then: Callable) -> void:
	system.close_dialog(false)
	stop_matching()
	then.call()

func _on_match_invited(opponent_id: int, opponent_name: String, seconds: int) -> void:
	if matchmaker.state != "invited":
		return
	if screen == "battle" and online == null and not paused:
		set_paused(true)
	sound.ui("ui.match_found")
	if DisplayServer.get_name() != "headless" and not get_window().has_focus():
		DisplayServer.window_request_attention()
	var avatar := matchmaker.relay.opponent_avatar if matchmaker.relay != null else 0
	system.open_dialog(_match_prompt_spec(opponent_id, opponent_name, float(seconds), avatar))

func _match_prompt_spec(opponent_id: int, opponent_name: String, seconds: float, avatar := 0) -> Dictionary:
	return {"prompt": "match", "id": "match", "opponent": opponent_name if not opponent_name.is_empty() else "玩家",
		"opponent_id": opponent_id, "avatar": Profile.avatar_id(avatar),
		"note": MATCH_RULES, "rtt": matchmaker.estimate_ms, "guard": 0.5, "countdown": seconds,
		"timeout": _match_timed_out, "cancel": _match_back,
		"buttons": [["match_accept", "接受", accept_match], ["match_decline", "拒绝对局", _match_back]]}

func accept_match() -> void:
	var prompt: Control = system.dialog
	if matchmaker.state != "invited" or prompt == null or prompt.id != "match":
		return
	matchmaker.accept()
	prompt.accept()

func _match_back() -> void:
	if matchmaker.state == "invited":
		decline_match()
	else:
		cancel_connecting()

## 拒绝 (Esc too, and 取消 after accepting): this game leaves the queue.
func decline_match() -> void:
	matchmaker.decline()
	_close_match_prompt()

func _match_timed_out() -> void:
	if matchmaker.state != "invited" or matchmaker.accepted():
		return
	matchmaker.decline("timeout")
	_close_match_prompt()
	say(MATCH_STOPPED.timeout, true, Notices.NORMAL, "match")

func _on_match_requeued(reason: String) -> void:
	_close_match_prompt()
	say("服务器繁忙，继续匹配" if reason == "busy" else "对手未接受，继续匹配", false, Notices.NORMAL, "match")

func _on_match_stopped(reason: String) -> void:
	_close_match_prompt()
	if reason == "server":
		say(MATCH_NETWORK.get(matchmaker.failure_stage, MATCH_STOPPED.server), true, Notices.LONG, "match")
	elif reason != "declined":
		say(MATCH_STOPPED.get(reason, MATCH_STOPPED.left), reason != "left", Notices.LONG, "match")
		if reason == "match_suspended":
			ranked.refresh(_escape_notice.bind(matchmaker.since_ms))

func _escape_notice(seconds: int, attempt: float) -> void:
	if matchmaker.since_ms != attempt or matchmaker.queued() or system.notices.said("match") != MATCH_STOPPED.match_suspended:
		return
	say("近期逃跑率过高，%d 分 %02d 秒后可匹配" % [seconds / 60, seconds % 60], true, Notices.LONG, "match")

func _close_match_prompt() -> void:
	_refresh_lobby_activity()
	if system.dialog != null and system.dialog.id in ["match", "match_wait"]:
		system.close_dialog()

func _on_matched() -> void:
	if matchmaker.state != "matched":
		return
	var invitation := matchmaker.relay
	var prompt: Control = system.lift_dialog() if system.dialog != null and system.dialog.id == "match_wait" else null
	abandon_offline()
	var handed: Array = matchmaker.take()
	var session := _new_session()
	_pending_rank_notice = {}
	session.adopt_match(handed[0], handed[1])
	begin_online(session)
	sound.ui("ui.match_join")
	if prompt != null:
		system.put_dialog(prompt)
		prompt.matched()
	else:
		var spec := _match_prompt_spec(invitation.opponent_id, invitation.opponent_name, -1.0, invitation.opponent_avatar)
		spec.phase = "both"
		system.open_dialog(spec)

## 取消 while the two find each other: the match is given up (the other player is told, or gives up
## when its time runs out), the home screen as it was.
func cancel_connecting() -> void:
	if online != null and online.kind == "random":
		leave_online()
	system.close_dialog()

func abandon_offline() -> void:
	# 1. Every page and dialog (a key being bound with it); a 无尽试炼 run waits where it was.
	system.close_all()
	_set_arcade_aside(true)
	# 2. A name being looked up; the select screen's holds, rolls, clocks and loading; the warming.
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	selection.reset()
	warmer.release()
	_result_warm = false
	# 3. The pause and a super's video; the effects, the practice marks, the AI and the inputs.
	paused = false
	view.cinematic.cancel()
	view.reset_effects()
	view.hud.training = null
	_reset_inputs()
	ai.reset()
	ai.level = 1
	ai.endless_awakening = false
	# 4. The model's head starts and practice; the line-ups; offline play.
	combat.practice = false
	combat.boosts.assign([{}, {}])
	for team: Array in teams:
		team.clear()
	mode = "cpu"
	flow_rules.clear()
	leave_online()
	show_home("online")

## A random match is over for this machine: back to the home screen, told why there ("" nothing); its
## points, once known, take those words' place.
func _end_random(text: String = "", error: bool = false) -> void:
	leave_online()
	show_home("online")
	say(text, error, Notices.NORMAL, "room")
	_say_pending_rank()

func _say_pending_rank() -> void:
	if not _pending_rank_notice.is_empty():
		_say_ranked(_pending_rank_notice)
		_pending_rank_notice = {}

## 离开 (the select screen's 返回, the pause menu's 离开对战, the result's 返回主菜单): this
## machine leaves the random match; the other player is told and goes back to the home screen too.
func leave_random() -> void:
	_end_random()

## 继续匹配 on a random match's result screen: this machine leaves the match and queues again.
func continue_matching() -> void:
	_end_random()
	start_matching()

## Why a random match ended, as the news says it: before the two met, they could not connect.
func _random_reason(reason: String) -> String:
	if online == null or online.token == 0:
		return "未能连接对手"
	if reason == "left":
		return "对手已离开"
	if reason == "timeout":
		return PEER_LOST
	return ONLINE_REASONS.get(reason, "连接已断开")

## The connection's state for the corner signal and the battle veil. During
## recovery we distinguish peer silence from catching up with a live peer.
## "unstable" (nothing from the peer for OnlineSession.UNSTABLE_MS, 连接不稳定), "waiting" (a fight
## that has played no frame for ONLINE_WAIT_MS, 等待对手…), else "" (the round trip).
func online_status() -> String:
	if online == null:
		return ""
	if online.syncing or online.room_frozen():
		return "recovering" if online.quiet_ms() > OnlineSession.RECOVER_MS else "syncing"
	if online.unstable():
		return "unstable"
	if screen == "battle" and online.now() - online_controller.last_moved_ms > ONLINE_WAIT_MS:
		return "waiting"
	return ""

func _device_hint(device: String) -> String:
	return router.device_hint(device)

## The HUD's key legends and awakening keys. Online this machine's player fights with devices[0]
## on its own side; the peer's keys are not known here.
func refresh_input_hints() -> void:
	var chat := chat_panel()
	if chat != null:
		chat.refresh_hint()
	_refresh_awakening_hints()
	view.input_hints.assign([_device_hint(devices[0]), _device_hint(devices[0] if online != null else devices[1])])
	view.hud.input_device=devices[0]

func _menu_keyboard(event: InputEvent) -> bool:
	if event is not InputEventKey or not (screen in ["home","online","result","arcade_end"] or system.blocking() or (screen=="battle" and paused)):
		return false
	# Typing (an address, a nickname): every key is the text's.
	var typing := get_viewport().gui_get_focus_owner() as LineEdit
	if typing != null and typing.is_editing():
		return false
	var key: int=event.physical_keycode if event.physical_keycode else event.keycode
	for player in range(2):
		var index:=router.current_keys(player).find(key)
		if index not in [0,1,2,3,4,5]:continue
		var action:=InputEventAction.new()
		action.action=["ui_left","ui_right","ui_down","ui_up","ui_accept","ui_cancel"][index]
		action.pressed=event.pressed
		get_viewport().push_input(action)
		return true
	return false

func _page_tabs(event: InputEvent) -> bool:
	var home: bool = system.under_bar()
	if (system.page.is_empty() and not home) or system.dialog != null or not event.is_pressed() or event.is_echo():
		return false
	# Typing a nickname: Q and E are letters.
	var typing := get_viewport().gui_get_focus_owner() as LineEdit
	if typing != null and typing.is_editing() and event is InputEventKey:
		return false
	var step := 0
	if event is InputEventJoypadButton:
		step = -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0)
	elif event is InputEventKey:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		var bound: bool = router.current_keys(0).has(key) or router.current_keys(1).has(key)
		step = 0 if bound else (-1 if key == KEY_Q else (1 if key == KEY_E else 0))
	if step != 0 and system.page == "profile":
		system.menu.profile_panel.turn(step)
		return true
	if step != 0 and home:
		turn_home(step)
		return true
	return step != 0 and system.menu.cycle_tab(step)

func toggle_audio() -> void:
	sound.toggle()
	settings.muted=sound.muted
	Buses.apply(settings)
	settings.save_config()
	# Only the sound tab has the checkbox; the keys tab just takes the new state.
	if system.page == "settings" and system.menu.actions.has("audio_mute"):
		system.menu.actions.audio_mute.set_pressed_no_signal(settings.muted)

## The settings, over the current screen (the system layer). A lost controller is fixed on the keys
## tab, so it opens there.
func show_settings() -> void:
	system.open_page("settings", "" if _devices_ready() else "keys")

func close_settings() -> void:
	_reset_inputs()
	system.close_page()

func _reset_inputs() -> void:
	var held: Array = [router.sample(devices[0]), router.sample(devices[1])]
	router.reset(devices)
	if online != null:
		return
	combat.clear_inputs(held)
	ai.queue.clear()

func set_paused(value: bool, reason: String = "") -> void:
	if screen != "battle":
		return
	if not value and not _devices_ready():
		return
	if value != paused:
		sound.ui("ui.pause_open" if value else "ui.pause_close")
	paused = value
	view.paused = value and online == null
	sound.set_paused(value and online == null)
	_reset_inputs()
	pause_reason = reason
	gui.clear()
	gui.visible = value or not view.cinematic.is_video_visible()
	if not paused:
		gui.battle()
	else:
		gui.pause(reason)

## Scripted trees (tests, captures) only record the request instead of closing. A game in the
## queue leaves it first.
func _close_requested() -> void:
	if not confirm_leave(quit_game):
		quit_game()

func _exit_tree() -> void:
	_leave_bot()
	lobby_chat.leave()
	online_controller.shutdown()

## Optional local branding, included by the release preset's JSON filter.
static func site_url(config: Variant) -> String:
	if config is not Dictionary or config.get("url") is not String:
		return ""
	var url: String = config.url
	var pattern := RegEx.create_from_string("^https://[a-zA-Z0-9][a-zA-Z0-9.-]*/?$")
	return url if pattern.search(url) != null and not url.contains("..") else ""

func open_site() -> void:
	site_requested = true
	var url := ""
	if FileAccess.file_exists(SITE_CONFIG):
		url = site_url(JSON.parse_string(FileAccess.get_file_as_string(SITE_CONFIG)))
	if url.is_empty():
		say("此版本未配置游戏网站", false, Notices.BRIEF)
	elif get_tree().get_script() != null or OS.shell_open(url) == OK:
		say("已在浏览器中打开「更多游戏」", false, Notices.BRIEF)
	else:
		say("无法打开浏览器", true)

func quit_game() -> void:
	_leave_bot()
	matchmaker.stop()
	_set_arcade_aside()
	quit_requested = true
	if get_tree().get_script() == null:
		if ranked.reporting():
			leave_online()
			_quitting_at = Time.get_ticks_msec() + Ranked.EXIT_GRACE_MS
		else:
			get_tree().quit()

func show_result() -> void:
	if bot_room != null:
		bot_room.complete(Time.get_ticks_msec())
	online_controller.finish(combat.match_winner)
	paused = false
	if arcade_on():
		# 无尽试炼: a won stage counts down to the next one, loading it meanwhile, a lost one costs
		# a life; the last stage won or the last life lost opens the run's end page instead.
		arcade.finish(combat.match_winner == 0)
		if arcade.over():
			show_arcade_end()
			return
		_save_arcade()
		if arcade.advance_left > 0.0:
			_arcade_warm(arcade.stage + 1)
	_change_screen("result")
	gui.result()
	if net_flow != null:
		net_flow.result_ready()
	if online != null or bot_room != null:
		_count_online_match()
	# The announcer names the winner as the result screen opens (after the screen change
	# has cleared the battle sounds).
	if combat.match_winner >= 0:
		sound.cue("announce.winner")

## The guide, over the current screen (the system layer); closing it goes back to that screen as
## it was (a fight's pause menu included).
func show_help() -> void:
	system.open_page("help")

func close_help() -> void:
	system.close_page()

func show_practice_options() -> void:
	if mode != "practice" or screen != "battle":
		return
	set_paused(true)
	gui.clear()
	gui.training_options()

func reset_practice() -> void:
	practice_controller.reset(combat)
	_reset_inputs()
	view.reset_effects()
	sound.reset_audio()

## Online nothing waits for a controller: a lost one only plays neutral (the match goes on there).
func _devices_ready() -> bool:
	if online != null:
		return true
	return router.connected(devices[0]) and (mode != "local" or router.connected(devices[1]))

func _on_joy_connection(_device: int, _connected: bool) -> void:
	if system.page == "settings":
		system.menu.settings_panel.refresh_controllers()
	if system.blocking():
		# The screen under the page or dialog reacts once that closes.
		system.joy_pending = true
		return
	if online != null:
		if screen in ["setup", "stage", "order"]:
			_validate_setup()
		return
	if screen in ["setup", "stage", "order"]:
		if not _devices_ready():
			# Back from the stage and order screens both sides pick again anyway.
			if screen in ["stage", "order"]: show_setup()
			else: selection.unlock_all()
		if screen == "setup": gui.refresh_setup()
		_validate_setup()
	elif screen == "battle":
		if not _devices_ready():
			set_paused(true, "手柄已断开，请重新连接；\n也可在游戏设置中切换为键盘。")
		elif paused:
			set_paused(true, "设备已连接，可以继续对战。")

func _refresh_awakening_hints() -> void:
	for slot in range(2):
		var device: String = devices[slot]
		if online != null:
			# Online only this machine's player's keys are known.
			if slot != online.local_slot:
				view.hud.awakening_hints[slot] = ""
				continue
			device = devices[0]
		if device.begins_with("keyboard"):
			var keyboard := int(device.get_slice(":", 1))
			var keys: Array = router.current_keys(keyboard)
			view.hud.awakening_hints[slot] = router.key_name(keys[5]) + "+" + router.key_name(keys[6])
		else:
			view.hud.awakening_hints[slot] = "A+Y"
