class_name GameSettings
extends RefCounted
const Router = preload("res://scripts/input_router.gd")
const MusicLibrary = preload("res://scripts/music/library.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
const KEYMAP_VERSION := 2
const MUSIC_VOLUME := 0.7
const MUSIC_VERSION := 3
const OLD_MUSIC := [[2, "select", "hashira_infinity_castle"], [3, "title", "homura_movie"]]
const FORMATS := ["team", "solo"]
const CPU_PICKS := ["random", "manual"]
const STAGE_PICKS := ["random", "manual"]
## Select-screen and portrait looks (scripts/ui/select_style.gd), the first the default.
const UI_STYLES := ["kinbyobu", "hakuboku"]
## The home screen's posters (home_screen.gd POSTERS), the first the default.
const HOME_POSTERS := ["snow", "dawn"]
## 显示模式: the window (the default) or borderless full screen.
const DISPLAY_MODES := ["windowed", "fullscreen"]
const LEGACY_KEYS := [
	[KEY_A, KEY_D, KEY_S, KEY_W, KEY_T, KEY_Y, KEY_G, KEY_H],
	[KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_KP_4, KEY_KP_5, KEY_KP_1, KEY_KP_2]]
const RESERVED := [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_BACKSPACE, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT]
var path: String = "user://settings.cfg"
var muted: bool = false
## Master volume; music and effects buses sit under it.
var volume: float = 1.0
var music_volume: float = MUSIC_VOLUME
var sfx_volume: float = 1.0
## Announcer (and, later, character voices): the Voice bus.
var voice_volume: float = 1.0
## Music choice per scene (title, select, battle): a track id, "random" or "follow_title".
var music: Dictionary = MusicLibrary.new().defaults()
var cinematic_enabled: bool = false
var match_format: String = "team"
## Who picks the CPU's fighters in a single-player match: "random", the CPU rolls its own once
## the player has finished picking (the default), or "manual", the player picks them too.
## Practice's dummy is always the player's pick.
var cpu_pick: String = "random"
## How the stage is chosen offline: "random", rolled for each match (the default), or "manual", the
## player picks it on the stage screen. A room has its own (`online_stage`).
var stage_pick: String = "random"
## The look of the character select screen, its portrait cards and the battle HUD portraits:
## "kinbyobu" (金屏雪月, the default) or "hakuboku" (破墨宿命). See select_style.gd.
var ui_style: String = "kinbyobu"
var home_poster: String = "snow"
## "windowed" (the default, the 1280x720 window) or "fullscreen"; main.apply_display_mode().
var display_mode: String = "windowed"
## 显示帧率: how many frames a second the game draws, small in the top-left corner (fps_meter.gd).
var show_fps: bool = false
var keymaps: Array = Router.KEYS.duplicate(true)
var online_address: String = ""
var online_delay: int = -1
var online_stage: String = "random"
const ONLINE_DELAYS := [-1, 0, 1, 2, 3, 4]
var online_locked: bool = false
var online_password: String = ""
## What those rooms are called, "" for 对战房 (room_name.gd).
var online_room_name: String = ""
## The relay server for room codes ("host:port"; "off" for none), only ever set by hand in
## settings.cfg ([online] relay): "" uses the game's own (main.relay_server()).
var online_relay: String = ""
var last_error: String = ""

func load_config() -> void:
	muted = false
	volume = 1.0
	music_volume = MUSIC_VOLUME
	sfx_volume = 1.0
	voice_volume = 1.0
	var library := MusicLibrary.new()
	music = library.defaults()
	cinematic_enabled = false
	match_format = "team"
	cpu_pick = "random"
	stage_pick = "random"
	ui_style = "kinbyobu"
	home_poster = HOME_POSTERS[0]
	display_mode = "windowed"
	show_fps = false
	online_address = ""
	online_delay = -1
	online_stage = "random"
	online_locked = false
	online_password = ""
	online_room_name = ""
	online_relay = ""
	keymaps = Router.KEYS.duplicate(true)
	var file := ConfigFile.new()
	if file.load(path) != OK: return
	var saved_cinematic = file.get_value("presentation", "cinematic_enabled", false)
	cinematic_enabled = saved_cinematic if saved_cinematic is bool else false
	var saved_style = file.get_value("presentation", "ui_style", "kinbyobu")
	ui_style = saved_style if saved_style in UI_STYLES else "kinbyobu"
	# Settings saved before the poster was a choice of its own keep the one their look had.
	var saved_poster = file.get_value("presentation", "home_poster", "dawn" if ui_style == "hakuboku" else HOME_POSTERS[0])
	home_poster = saved_poster if saved_poster in HOME_POSTERS else HOME_POSTERS[0]
	var saved_display = file.get_value("display", "mode", "windowed")
	display_mode = saved_display if saved_display in DISPLAY_MODES else "windowed"
	var saved_fps = file.get_value("display", "show_fps", false)
	show_fps = saved_fps if saved_fps is bool else false
	var saved_format = file.get_value("battle", "format", "team")
	match_format = saved_format if saved_format in FORMATS else "team"
	var saved_pick = file.get_value("battle", "cpu_pick", "random")
	cpu_pick = saved_pick if saved_pick in CPU_PICKS else "random"
	var saved_stage = file.get_value("battle", "stage_pick", "random")
	stage_pick = saved_stage if saved_stage in STAGE_PICKS else "random"
	var saved_address = file.get_value("online", "address", "")
	online_address = saved_address.strip_edges().left(80) if saved_address is String else ""
	var saved_delay = file.get_value("online", "input_delay", -1)
	online_delay = saved_delay if saved_delay is int and saved_delay in ONLINE_DELAYS else -1
	# Whether the game has that stage is for main.online_rules() to say.
	var saved_arena = file.get_value("online", "stage", "random")
	online_stage = saved_arena if saved_arena is String and saved_arena.is_valid_ascii_identifier() else "random"
	var saved_locked = file.get_value("online", "locked", false)
	online_locked = saved_locked if saved_locked is bool else false
	var saved_password = file.get_value("online", "password", "")
	online_password = saved_password if saved_password is String and _digits(saved_password) else ""
	var saved_room = file.get_value("online", "room_name", "")
	online_room_name = RoomName.clean(saved_room) if saved_room is String else ""
	var saved_relay = file.get_value("online", "relay", "")
	online_relay = saved_relay.strip_edges().left(120) if saved_relay is String else ""
	muted = bool(file.get_value("audio", "muted", false))
	volume = _level(file.get_value("audio", "volume", 1.0), 1.0)
	music_volume = _level(file.get_value("audio", "music_volume", MUSIC_VOLUME), MUSIC_VOLUME)
	sfx_volume = _level(file.get_value("audio", "sfx_volume", 1.0), 1.0)
	voice_volume = _level(file.get_value("audio", "voice_volume", 1.0), 1.0)
	for scene: String in MusicLibrary.SCENES:
		music[scene] = library.valid_choice(scene, str(file.get_value("music", scene, "")))
	# Every save writes the choices out, so an old file's defaults move on with the game's.
	var saved_version = file.get_value("music", "version", 1)
	for moved: Array in OLD_MUSIC:
		if saved_version is int and saved_version < moved[0] and music[moved[1]] == moved[2]:
			music[moved[1]] = library.default_choice(moved[1])
	var candidate: Array = []
	for player in range(2):
		var keys = file.get_value("keyboard", "p%d" % [player+1], Router.KEYS[player])
		if keys is not Array and keys is not PackedInt32Array and keys is not PackedInt64Array: return
		candidate.append(Array(keys))
	# Only migrate the complete old default layout; preserve any custom mapping.
	if file.get_value("keyboard", "version", 1) == 1 and candidate == LEGACY_KEYS:
		candidate = Router.KEYS.duplicate(true)
	if _valid_maps(candidate): keymaps = candidate

func _level(saved: Variant, fallback: float) -> float:
	if (saved is float or saved is int) and is_finite(float(saved)):
		return clampf(float(saved), 0, 1)
	return fallback

func _valid_maps(maps: Array) -> bool:
	if maps.size() != 2: return false
	var used: Array = []
	for keys in maps:
		if keys.size() != 8: return false
		for key in keys:
			if key is not int or key <= 0 or key in RESERVED or key in used: return false
			used.append(key)
	return true

func bind(player: int, action: int, key: int) -> bool:
	last_error = ""
	if key <= 0 or key in RESERVED:
		last_error = "此键保留给系统操作，请换一个按键。"
		return false
	for p in range(2):
		for a in range(8):
			if keymaps[p][a] == key and (p != player or a != action):
				last_error = "%s 已用于 P%d · %s" % [Router.key_name(key), p+1, ["左", "右", "下", "上", "A", "B", "C", "D"][a]]
				return false
	keymaps[player][action] = key
	return true

## 游戏设置 → 对战 → 恢复默认: the versus rules and the super cinematics back to their defaults.
func restore_battle() -> void:
	match_format = FORMATS[0]
	cpu_pick = CPU_PICKS[0]
	stage_pick = STAGE_PICKS[0]
	cinematic_enabled = false

func restore_keyboard(player: int) -> bool:
	var candidate := keymaps.duplicate(true)
	candidate[player] = Router.KEYS[player].duplicate()
	if not _valid_maps(candidate):
		last_error = "默认按键被另一方占用，请先恢复双方默认。"
		return false
	keymaps = candidate
	last_error = ""
	return true

## A room password as kept: 4 to 8 ASCII digits.
static func _digits(value: String) -> bool:
	if value.length() < 4 or value.length() > 8:
		return false
	for character in value:
		if not character in "0123456789":
			return false
	return true

func save_config() -> Error:
	var file := ConfigFile.new()
	file.set_value("presentation", "cinematic_enabled", cinematic_enabled)
	file.set_value("presentation", "ui_style", ui_style)
	file.set_value("presentation", "home_poster", home_poster)
	file.set_value("display", "mode", display_mode)
	file.set_value("display", "show_fps", show_fps)
	file.set_value("battle", "format", match_format)
	file.set_value("battle", "cpu_pick", cpu_pick)
	file.set_value("battle", "stage_pick", stage_pick)
	file.set_value("online", "address", online_address)
	file.set_value("online", "input_delay", online_delay)
	file.set_value("online", "stage", online_stage)
	file.set_value("online", "locked", online_locked)
	file.set_value("online", "password", online_password)
	file.set_value("online", "room_name", online_room_name)
	if not online_relay.is_empty():
		file.set_value("online", "relay", online_relay)
	file.set_value("audio", "muted", muted)
	file.set_value("audio", "volume", volume)
	file.set_value("audio", "music_volume", music_volume)
	file.set_value("audio", "sfx_volume", sfx_volume)
	file.set_value("audio", "voice_volume", voice_volume)
	file.set_value("music", "version", MUSIC_VERSION)
	for scene: String in MusicLibrary.SCENES: file.set_value("music", scene, music.get(scene, ""))
	file.set_value("keyboard", "version", KEYMAP_VERSION)
	for player in range(2): file.set_value("keyboard", "p%d" % [player+1], keymaps[player])
	var result := file.save(path)
	last_error = "" if result == OK else "设置暂未保存，请检查本地存储权限。"
	return result
