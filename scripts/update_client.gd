extends Node
## Manual title-screen update and a manifest-only reminder when entering online play.
## A versioned copy of the helper can replace both the original helper and the engine.
const CONFIG := "res://resources/update.json"
const ERRORS := {
	"network": "下载中断，请重试。已下载的部分会保留。",
	"space": "磁盘空间不足，请清理空间后重试。",
	"verify": "文件校验失败，已停止更新。",
	"files": "无法写入文件，请检查目录权限并关闭其他实例。",
	"full": "当前版本需要下载完整包。",
	"location": "请先用访达将游戏移到可写文件夹，再打开游戏更新。",
}
var app: Node
var cfg: Dictionary
var latest: Dictionary
var http: HTTPRequest
var hint_checked := false
var hint_version := ""
var session := ""
var pid := -1
var last_state := ""
var poll_time := 0.0
var automatic_test := false
var probe := false
var platform := ""

static func valid_token(token: String) -> bool:
	return token.length() == 32 and token == token.to_lower() and token.is_valid_hex_number(false) and not token.contains("-") and not token.contains("+")

static func mac_root(exe: String) -> String:
	const SUFFIX := "/KOF2077.app/Contents/MacOS/KOF2077"
	if not exe.ends_with(SUFFIX) or exe.contains("/AppTranslocation/"):
		return ""
	return exe.trim_suffix(SUFFIX)

static func has_mac_delta(mac: Dictionary) -> bool:
	for field in ["index_sha", "parts_sha", "sha"]:
		var value := str(mac.get(field, ""))
		if value.length() != 64 or not value.is_valid_hex_number(false):
			return false
	return int(mac.get("parts_size", 0)) > 0

## update.3 and update.4 passed the marker to open --args without Godot's "--".
## Recover only the updater marker. Never treat engine arguments as general user input.
static func mac_args(user: PackedStringArray, engine: PackedStringArray) -> PackedStringArray:
	for arg in user:
		if arg == "--update-rollback" or arg.begins_with("--update-started="):
			return user
	for arg in engine:
		if arg == "--update-rollback" or (arg.begins_with("--update-started=") and valid_token(arg.trim_prefix("--update-started="))):
			var result := user.duplicate()
			result.append(arg)
			return result
	return user

## Launch Services (or a quick manual reopen) may supply no arguments at all. Only
## acknowledge one recent, still pending swap of this exact signed release.
static func mac_pending(root: String, cfg: Dictionary, token := "") -> String:
	var dir := DirAccess.open(root)
	if dir == null or dir.is_link(".kof-update") or dir.change_dir(".kof-update") != OK:
		return ""
	var work := dir.get_current_dir()
	if dir.is_link("mac.lock") or not FileAccess.file_exists(work.path_join("mac.lock/pid")):
		return ""
	var found := ""
	var now := int(Time.get_unix_time_from_system())
	for name in (dir.get_directories() if token.is_empty() else PackedStringArray([token])):
		if not valid_token(name) or dir.is_link(name):
			continue
		var path := work.path_join(name)
		var session_dir := DirAccess.open(path)
		if session_dir == null or not session_dir.file_exists("install") or session_dir.file_exists("cancel") or session_dir.file_exists("started"):
			continue
		if session_dir.is_link("install") or session_dir.is_link("manifest") or session_dir.is_link("state.json") or session_dir.is_link("started"):
			continue
		if absi(now - FileAccess.get_modified_time(path.path_join("install"))) > 150 or not session_dir.dir_exists("old/KOF2077.app"):
			continue
		var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("state.json")))
		if not state is Dictionary or state.get("state") != "ready":
			continue
		var release := verified(FileAccess.get_file_as_bytes(path.path_join("manifest")), cfg)
		if release.get("version") != cfg.version or int(release.get("build", 0)) != int(cfg.build):
			continue
		if not found.is_empty():
			return ""
		found = path
	return found

static func on_start(game: Node, args: PackedStringArray) -> void:
	var headless := DisplayServer.get_name() == "headless"
	var mac := OS.has_feature("macos")
	if mac:
		args = mac_args(args, OS.get_cmdline_args())
	for arg in args:
		# A CLI probe can exit in the middle of starting a menu track. Keep both audio
		# streaming and the unrelated server counters out of automated update runs.
		if headless and (arg in ["--check-update", "--update-rehearsal", "--update-rollback"] or arg.begins_with("--update-started=")):
			game.music.enabled = false
			game.checks_in = false
		if arg.begins_with("--update-started="):
			var token := arg.trim_prefix("--update-started=")
			if not valid_token(token):
				return
			if mac:
				_mac_start(game, headless, token)
				return
			var folder := OS.get_executable_path().get_base_dir().path_join(".kof-update").path_join(token)
			if FileAccess.file_exists(folder.path_join("install")):
				_acknowledge.call_deferred(game, folder, headless)
			return
		if arg == "--update-rollback":
			if headless:
				game.get_tree().quit(2)
			else:
				game.system.open_dialog({"id": "update", "heading": "更新未完成", "body": "已恢复原版本，请关闭其他游戏实例后重试。",
					"buttons": [["ok", "知道了", game.system.close_dialog]]})
			return
	if headless and (args.has("--check-update") or args.has("--update-rehearsal")):
		game.check_updates.call_deferred()
	elif mac and not headless:
		_mac_start(game, false, "")

static func _mac_start(game: Node, headless: bool, token: String) -> void:
	var root := mac_root(OS.get_executable_path())
	if root.is_empty() or not FileAccess.file_exists(root.path_join(".kof-update/mac.lock/pid")) or not FileAccess.file_exists(CONFIG):
		return
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	var pending := mac_pending(root, config, token)
	if not pending.is_empty():
		_acknowledge.call_deferred(game, pending, headless)
	elif not token.is_empty():
		push_warning("UPDATE: no matching pending Mac installation")

static func _acknowledge(game: Node, folder: String, headless: bool) -> void:
	await game.get_tree().process_frame
	if game.screen == "home" and game.gui.home_screen != null:
		var version := str(ProjectSettings.get_setting("application/config/version"))
		var success := _write(folder.path_join("started"), version)
		if success:
			print("UPDATE STARTED: ", version)
		else:
			push_warning("UPDATE: failed to confirm the home screen")
		if headless:
			game.get_tree().quit(0 if success else 2)

static func _write(path: String, text: String = "") -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var success := file.store_string(text)
	file.close()
	return success

static func verified(raw: PackedByteArray, config: Dictionary) -> Dictionary:
	var envelope: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not envelope is Dictionary or not envelope.get("payload") is String or not envelope.get("signature") is String:
		return {}
	var bytes := Marshalls.base64_to_raw(envelope.payload)
	var signature := Marshalls.base64_to_raw(envelope.signature)
	var key := CryptoKey.new()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if key.load_from_string(config.public, true) != OK or not Crypto.new().verify(HashingContext.HASH_SHA256, hash.finish(), signature, key):
		return {}
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not data is Dictionary or data.get("schema") != 1 or data.get("channel") != config.channel:
		return {}
	if not data.get("notes") is Array or data.notes.size() > 4:
		return {}
	for line: Variant in data.notes:
		if not line is String or line.length() > 32 or line.contains("\n"):
			return {}
	if not data.has("windows") or not data.get("build") is float:
		return {}
	for target in ["windows", "mac"]:
		if data.has(target) and (not data[target] is Dictionary or int(data[target].get("size", 0)) <= 0):
			return {}
	var pattern := RegEx.create_from_string("^[0-9]+\\.[0-9]+\\.[0-9]+(-[a-zA-Z0-9.-]+)?$")
	var version := str(data.get("version", ""))
	if version.length() > 28 or pattern.search(version) == null or version.contains("-") != (config.channel == "preview"):
		return {}
	if int(data.get("build", 0)) < int(config.build) or (int(data.build) == int(config.build) and version != config.version):
		return {}
	return data

## Never wait for the update site before joining the queue or browsing rooms.
## Only the explicit 检查更新 may start a helper, index or download.
func online_hint(game: Node) -> void:
	if hint_checked:
		_show_hint()
		return
	if not FileAccess.file_exists(CONFIG) or http != null or pid >= 0:
		return
	hint_checked = true
	app = game
	platform = "mac" if OS.has_feature("macos") else "windows"
	cfg = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if not _request_manifest(_hint_result, 8):
		_stop()

func _hint_result(result: int, code: int, _headers: PackedStringArray, raw: PackedByteArray) -> void:
	http.queue_free()
	http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var release := verified(raw, cfg)
	if not release.has(platform) or int(release.build) <= int(cfg.build):
		return
	hint_version = release.version
	_show_hint()

## Keep a late result for the next explicit online action. Do not interrupt a
## nickname, text entry, invitation, active connection, settings page or fight.
func _can_show_hint() -> bool:
	if app.online != null or app._resolving >= 0 or app.system.blocking():
		return false
	if app.get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	if app.matchmaker.state not in ["idle", "queueing"]:
		return false
	return app.screen == "online" or (app.screen == "home" and app.matchmaker.queued())

func _show_hint() -> void:
	if hint_version.is_empty() or not _can_show_hint():
		return
	var note := "联机双方需使用相同版本。查看更新将返回主菜单。"
	if app.matchmaker.queued():
		note = "联机双方需使用相同版本。查看更新将停止匹配并返回主菜单。"
	app.system.open_dialog({"id": "update", "heading": "发现新版本", "focus": 1, "guard": 0.35,
		"body": "当前版本  %s      最新版本  %s" % [cfg.version, hint_version], "note": note,
		"buttons": [["online_update", "查看更新", _view_update], ["online_continue", "继续联机", app.system.close_dialog]],
		"cancel": app.system.close_dialog})
	hint_version = ""

func _view_update() -> void:
	app.system.close_dialog()
	if not _can_show_hint():
		return
	if app.matchmaker.queued():
		app.stop_matching()
	app.show_home()
	app.check_updates()

func _request_manifest(callback: Callable, seconds: int) -> bool:
	http = HTTPRequest.new()
	add_child(http)
	http.timeout = seconds
	http.max_redirects = 0
	http.body_size_limit = 65536
	http.request_completed.connect(callback)
	return http.request(cfg.server + cfg.channel + "/latest.json") == OK

func check(game: Node) -> void:
	# A manual check supersedes the background reminder, including a late response.
	_stop()
	hint_checked = true
	hint_version = ""
	app = game
	platform = "mac" if OS.has_feature("macos") else "windows"
	probe = DisplayServer.get_name() == "headless" and OS.get_cmdline_user_args().has("--check-update")
	latest.clear()
	if not FileAccess.file_exists(CONFIG):
		_message("检查更新", "此构建未配置更新站，请使用带更新功能的发行包。")
		return
	cfg = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	automatic_test = DisplayServer.get_name() == "headless" and cfg.channel == "preview" \
		and OS.get_cmdline_user_args().has("--update-rehearsal")
	_wait("正在检查更新", "正在获取最新版本信息…")
	if not _request_manifest(_manifest, 18):
		_message("检查失败", "无法连接更新站，请稍后重试。")

func _manifest(result: int, code: int, _headers: PackedStringArray, raw: PackedByteArray) -> void:
	http.queue_free()
	http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("UPDATE HTTP: result=%d status=%d" % [result, code])
		_message("检查失败", "无法连接更新站，请稍后重试。")
		return
	latest = verified(raw, cfg)
	if latest.is_empty():
		_message("检查失败", "更新信息未通过安全校验。")
		return
	if int(latest.build) == int(cfg.build):
		_message("已是最新版本", "当前版本  " + str(cfg.version), true)
		return
	if not latest.has(platform):
		_message("检查更新", "本次更新尚未提供此平台的版本。", true)
		return
	if platform == "mac" and not has_mac_delta(latest.mac):
		_offer(int(latest.mac.size), true)
		return
	var exe := OS.get_executable_path()
	var base := mac_root(exe) if platform == "mac" else exe.get_base_dir()
	if base.is_empty():
		_fallback("location")
		return
	var helper := base.path_join("KOF2077Updater.exe")
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	session = base.path_join(".kof-update").path_join(token)
	if platform == "mac":
		var dir := DirAccess.open(base)
		if dir == null or dir.is_link(".kof-update") or dir.is_link("KOF2077.app") or dir.is_link("windows-baseline.txt"):
			_fallback("location")
			return
	var runner := session.path_join("runner.exe")
	if DirAccess.make_dir_recursive_absolute(session) != OK or not _write(session.path_join("manifest"), raw.get_string_from_utf8()):
		_fallback("location" if platform == "mac" else "files")
		return
	var args := PackedStringArray([str(OS.get_process_id()), "smoke" if automatic_test else "game"])
	if platform == "mac":
		var worker_args := PackedStringArray(["--headless", "--", "--mac-update-worker", token])
		worker_args.append_array(args)
		pid = OS.create_process(exe, worker_args)
	else:
		if not FileAccess.file_exists(helper) or DirAccess.copy_absolute(helper, runner) != OK or FileAccess.get_sha256(runner) != cfg.helper:
			_fallback("files")
			return
		pid = OS.create_process(runner, args)
	if pid < 0:
		_fallback("files")
		return
	last_state = ""
	_wait("正在检查更新", "正在比对本地资源…")

func _process(delta: float) -> void:
	if pid < 0:
		return
	poll_time -= delta
	if poll_time > 0:
		return
	poll_time = 0.15
	var path := session.path_join("state.json")
	if not FileAccess.file_exists(path):
		if not OS.is_process_running(pid):
			_fallback("files")
		return
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not info is Dictionary:
		return
	var state: String = info.state
	if state != "error" and not OS.is_process_running(pid):
		_fallback("files")
		return
	if state == last_state and state != "download":
		return
	last_state = state
	match state:
		"offer":
			_offer(int(info.total), false)
		"download":
			if int(info.total) == 0:
				_wait("正在校验", "正在重建并校验游戏文件…")
				return
			var ratio := float(info.received) / maxf(1.0, float(info.total))
			var dialog: Control = app.system.dialog
			if dialog == null or dialog.id != "update":
				_stop()
				return
			dialog.heading = "正在下载  %d%%" % int(ratio * 100)
			dialog.body = "%s / %s" % [_size(info.received), _size(info.total)]
			dialog.note = "速度 %s/s     剩余 %s" % [_size(info.speed), _size(info.total - info.received)]
			dialog.progress = ratio
			dialog.queue_redraw()
		"verify":
			_wait("正在校验", "正在重建并校验游戏文件…")
		"ready":
			if _write(session.path_join("install")):
				pid = -1
				print("UPDATE INSTALL: ", latest.version)
				app.quit_game()
			else:
				_fallback("files")
		"error":
			_fallback(info.error)

static func _size(n: float) -> String:
	if n < 1048576:
		return "%.1f KiB" % (n / 1024)
	return "%.2f MiB" % (n / 1048576)

func _offer(amount: int, full: bool, reason: String = "") -> void:
	print("UPDATE OFFER: %s bytes=%d full=%s" % [latest.version, amount, full])
	if probe:
		_stop()
		get_tree().quit(0 if reason.is_empty() else 2)
		return
	if automatic_test:
		if full:
			_message("更新失败", reason)
		else:
			_download()
		return
	var details: Array = latest.notes.duplicate()
	if not reason.is_empty():
		details.push_front(reason)
	var action := ["update_full", "下载完整包", _open_zip] if full else ["update_install", "立即更新", _download]
	var note := "下载大小  %s     %s" % [_size(amount), "使用浏览器下载，解压后运行" if full else "下载完成后自动重启游戏"]
	if amount == 0 and not full:
		note = "文件已下载，校验后自动重启游戏"
	app.system.open_dialog({"id": "update", "heading": "发现新版本", "focus": 1, "guard": 0.18,
		"body": "当前版本  %s      最新版本  %s" % [cfg.version, latest.version],
		"note": note,
		"details": details, "buttons": [action, ["cancel_update", "稍后再说", _close]], "cancel": _close})

func _open_zip() -> void:
	var suffix := "macos-universal" if platform == "mac" else "windows-x86_64"
	var url := "%sreleases/%d/KOF2077-%s-%s.zip" % [cfg.server, int(latest.build), latest.version, suffix]
	if OS.shell_open(url) != OK:
		_message("无法打开浏览器", "请检查浏览器设置后重试。")
	else:
		_close()

func _download() -> void:
	if not _write(session.path_join("download")):
		_fallback("files")
		return
	_wait("正在下载", "正在连接更新站…", true)

func _wait(heading: String, body: String, progress := false) -> void:
	app.system.open_dialog({"id": "update", "heading": heading, "body": body,
		"progress": 0.0 if progress else -1.0, "note": "准备中…" if progress else "",
		"buttons": [["cancel_update", "取消", _close]], "cancel": _close})

func _fallback(reason: String) -> void:
	_stop()
	_offer(int(latest[platform].size), true, ERRORS.get(reason, ERRORS.files))

func _message(heading: String, text: String, ok := false) -> void:
	_stop()
	if probe or automatic_test:
		print("UPDATE CHECK: ", heading, " ", text)
		get_tree().quit(0 if ok and not automatic_test else 2)
		return
	app.system.open_dialog({"id": "update", "heading": heading, "body": text,
		"buttons": [["update_close", "确定", _close]], "cancel": _close})

func _stop() -> void:
	if pid >= 0:
		_write(session.path_join("cancel"))
		pid = -1
	if http != null:
		for connection in http.request_completed.get_connections():
			http.request_completed.disconnect(connection.callable)
		http.cancel_request()
		http.queue_free()
		http = null

func _close() -> void:
	_stop()
	app.system.close_dialog()

func _exit_tree() -> void:
	_stop()
