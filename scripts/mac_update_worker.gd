extends RefCounted
## Runs in a separate headless copy of the signed game. The renderer and profile never start.
## Only the installed program supplies the origin, public key and destination.
const Client = preload("res://scripts/update_client.gd")
const Delta = preload("res://scripts/mac_delta.gd")
var plan := Delta.new()
var parent := -1
var session := ""
var base := ""
var target: Dictionary
var server := ""
var smoke := false
var received := 0
var start_time := 0
var last_tick := 0
var error := "network"
var body := PackedByteArray()
var keep_stage := false
var transport := HTTPClient.new()
var origin := ""
var prefix := ""

func run(args: PackedStringArray) -> int:
	if not OS.has_feature("macos") or DisplayServer.get_name() != "headless" or args.size() != 4:
		return 2
	if not Client.valid_token(args[1]) or not FileAccess.file_exists(Client.CONFIG):
		return 2
	base = Client.mac_root(OS.get_executable_path())
	if base.is_empty():
		return 2
	parent = int(args[2])
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Client.CONFIG))
	session = base.path_join(".kof-update").path_join(args[1])
	if parent <= 1 or not _flag("manifest"):
		return 2
	var lock := session.get_base_dir().path_join("mac.lock")
	if not _lock(lock):
		_state("error", "files")
		return 2
	target = Client.verified(FileAccess.get_file_as_bytes(session.path_join("manifest")), config)
	smoke = args[3] == "smoke" and config.channel == "preview"
	var ok := false
	if target.has("mac") and int(target.build) > int(config.build) and Client.has_mac_delta(target.mac):
		server = config.server
		ok = upgrade()
	else:
		error = "verify"
	transport.close()
	if not ok and not _flag("cancel"):
		_state("error", error)
	if not keep_stage and not plan.stage.is_empty():
		plan.discard_stage()
	DirAccess.remove_absolute(lock.path_join("pid"))
	DirAccess.remove_absolute(lock)
	return 0 if ok else 2

## Only purge known scratch files outside the active session. Never descend into a backup.
func trim_cache(active: String) -> void:
	var root := DirAccess.open(session.get_base_dir())
	if root == null:
		return
	var parts := RegEx.create_from_string("^(zip|parts)-[0-9]+-[0-9]+\\.part$")
	var cutoff := int(Time.get_unix_time_from_system()) - 86400
	for name: String in root.get_directories():
		if root.is_link(name) or name == active or name == session.get_file():
			continue
		var folder := root.get_current_dir().path_join(name)
		var partial := name.length() == 64 and name.is_valid_hex_number(false)
		if not partial and not Client.valid_token(name):
			continue
		var dir := DirAccess.open(folder)
		if dir == null or not dir.get_directories().is_empty():
			continue
		for file: String in dir.get_files():
			if dir.is_link(file) or FileAccess.get_modified_time(folder.path_join(file)) > cutoff:
				continue
			if partial and parts.search(file) != null:
				dir.remove(file)
			elif not partial and file in ["manifest", "state.json", "state.tmp", "cancel", "download", "install", "started", "signature.log"]:
				dir.remove(file)
		if dir.get_files().is_empty():
			root.remove(name)

func _lock(lock: String) -> bool:
	var marker := lock.path_join("pid")
	if DirAccess.dir_exists_absolute(lock) and FileAccess.file_exists(marker):
		var previous := int(FileAccess.get_file_as_string(marker))
		if previous > 1 and OS.execute("/bin/ps", ["-p", str(previous), "-o", "pid="], []) == 1:
			DirAccess.remove_absolute(marker)
			DirAccess.remove_absolute(lock)
	if DirAccess.make_dir_absolute(lock) != OK:
		return false
	if Client._write(marker, str(OS.get_process_id())):
		return true
	DirAccess.remove_absolute(lock)
	return false

func _flag(name: String) -> bool:
	return FileAccess.file_exists(session.path_join(name))

func _state(status: String, reason := "") -> bool:
	var snap := {"state": status, "error": reason, "total": plan.download_bytes, "received": received,
		"speed": int(received * 1000.0 / maxi(1, Time.get_ticks_msec() - start_time))}
	var temp := session.path_join("state.tmp")
	return Client._write(temp, JSON.stringify(snap)) and DirAccess.rename_absolute(temp, session.path_join("state.json")) == OK

func _parent_alive() -> bool:
	return OS.execute("/bin/ps", ["-p", str(parent), "-o", "pid="], []) == 0

func _await_flag(name: String, seconds: int) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	var check := 0
	while not _flag(name):
		if _flag("cancel") or Time.get_ticks_msec() > deadline:
			return false
		if Time.get_ticks_msec() >= check:
			check = Time.get_ticks_msec() + 2000
			if not _parent_alive() and not _flag(name):
				return false
		OS.delay_msec(100)
	return not _flag("cancel")

func _connect() -> bool:
	var match_url := RegEx.create_from_string("^https://([a-zA-Z0-9.-]+)(?::([0-9]+))?(/.*/|/)$").search(server)
	if match_url == null:
		return false
	var port := int(match_url.get_string(2)) if not match_url.get_string(2).is_empty() else 443
	origin = match_url.get_string(1)
	prefix = match_url.get_string(3) + "releases/%d/KOF2077-%s-" % [int(target.build), target.version]
	transport.close()
	transport.read_chunk_size = 131072
	return transport.connect_to_host(origin, port, TLSOptions.client()) == OK

## Read only the ranges from the signed plan. Never follow redirects, or accept a full ZIP
## in place of a small partial response. Completed and interrupted ranges persist on disk.
func request(suffix: String, req: Dictionary = {}, full_size := 0) -> bool:
	error = "network"
	var ranged := not req.is_empty()
	var headers := PackedStringArray(["Accept-Encoding: identity"])
	var first := 0
	var expected := 0
	var out: FileAccess
	if ranged:
		first = req.start + req.have
		expected = req.end - first
		if expected == 0:
			return true
		headers.append("Range: bytes=%d-%d" % [first, req.end - 1])
	else:
		body.clear()
	if transport.get_status() != HTTPClient.STATUS_CONNECTED and not _connect():
		return false
	var sent := false
	var checked := false
	var count := 0
	var activity := Time.get_ticks_msec()
	while not _flag("cancel") and Time.get_ticks_msec() - activity < 20000:
		if transport.poll() != OK:
			return false
		var status := transport.get_status()
		if status == HTTPClient.STATUS_CONNECTED and not sent:
			if transport.request(HTTPClient.METHOD_GET, prefix + suffix, headers) != OK:
				return false
			sent = true
		elif status == HTTPClient.STATUS_BODY:
			if not checked:
				var code := transport.get_response_code()
				var length := transport.get_response_body_length()
				var response := {}
				for h: String in transport.get_response_headers():
					var fields := h.split(":", true, 1)
					if fields.size() == 2:
						response[fields[0].to_lower()] = fields[1].strip_edges()
				if ranged:
					var wanted := "bytes %d-%d/%d" % [first, req.end - 1, full_size]
					if code != 206 or length != expected or response.get("content-range") != wanted or response.has("content-encoding"):
						return false
					out = FileAccess.open(req.path, FileAccess.READ_WRITE if req.have else FileAccess.WRITE)
					if out == null or out.get_length() != req.have:
						error = "files"
						return false
					out.seek_end()
				else:
					if code != 200 or length <= 0 or length > 2097152:
						return false
					expected = length
				checked = true
			var bytes := transport.read_response_body_chunk()
			if not bytes.is_empty():
				activity = Time.get_ticks_msec()
				count += bytes.size()
				if count > expected:
					return false
				if not ranged:
					body.append_array(bytes)
				else:
					if not out.store_buffer(bytes):
						error = "files"
						return false
					received += bytes.size()
					if activity - last_tick >= 180:
						last_tick = activity
						_state("download")
				if count == expected:
					if out != null:
						out.close()
					return true
				continue
		elif status not in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING]:
			return false
		OS.delay_msec(8)
	return false

func upgrade() -> bool:
	if not request("macos-universal.index.json"):
		return false
	plan.cancelled = _flag.bind("cancel")
	var cache := session.get_base_dir().path_join(target.mac.index_sha)
	var work := DirAccess.open(session.get_base_dir())
	if work == null or work.is_link(target.mac.index_sha) or work.is_link(session.get_file()):
		error = "files"
		return false
	trim_cache(target.mac.index_sha)
	if not plan.prepare(base, session.path_join("new"), cache, target, body):
		error = "verify"
		return false
	if plan.download_bytes >= target.mac.size:
		error = "full"
		return false
	var folder := DirAccess.open(session)
	if folder == null or folder.get_space_left() < plan.stage_bytes + plan.download_bytes + (32 << 20):
		error = "space"
		return false
	error = "files"
	if not _state("offer") or not _await_flag("download", 3600) or DirAccess.make_dir_recursive_absolute(cache) != OK:
		return false
	# The server may have closed the connection while the player read the release notes.
	transport.close()
	start_time = Time.get_ticks_msec()
	_state("download")
	for req in plan.ranges:
		var windows: bool = req.kind == "zip"
		var resource := "windows-x86_64.zip" if windows else "macos-universal.parts"
		var length := int(target.windows.size if windows else target.mac.parts_size)
		if not request(resource, req, length):
			return false
	_state("verify")
	error = "verify"
	if not plan.rebuild() or not validate_app(plan.stage):
		return false
	# Do not hand off a different bundle from the one that passed validation.
	if not _same_bundle():
		return false
	error = "files"
	if _flag("cancel") or not _state("ready") or not _await_flag("install", 60):
		return false
	for i in range(150):
		if not _parent_alive():
			return install()
		OS.delay_msec(200)
	return false

func validate_app(root: String) -> bool:
	var exe := Delta.path(root, Delta.BINARY)
	if (FileAccess.get_unix_permissions(exe) & FileAccess.UNIX_EXECUTE_OWNER) == 0:
		return false
	var logs: Array = []
	var result := OS.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", root.path_join(Delta.APP)], logs, true)
	if result != 0:
		Client._write(session.path_join("signature.log"), "\n".join(logs))
	return result == 0

func _same_bundle() -> bool:
	for file in plan.files:
		if FileAccess.get_sha256(Delta.path(plan.stage, file.name)) != file.sha:
			return false
	return true

func _open_args(flag: String) -> PackedStringArray:
	# open consumes --args. Godot needs its own separator to populate user args.
	return PackedStringArray(["-n", base.path_join(Delta.APP), "--args", "--", flag])

func _launch(rollback: bool) -> bool:
	var flag := "--update-rollback" if rollback else "--update-started=" + session.get_file()
	if smoke:
		return OS.create_process(Delta.path(base, Delta.BINARY), ["--headless", "--", flag]) > 0
	return OS.execute("/usr/bin/open", _open_args(flag)) == 0

## Never move files out from under a running game. On macOS comm may be a
## basename or a full path. Treat an inconclusive process listing as busy.
static func _only_worker(output: String, worker_pid: int) -> bool:
	var seen := false
	for row in output.split("\n", false):
		var fields := row.strip_edges().split(" ", false, 1)
		if fields.size() != 2 or not fields[0].is_valid_int():
			return false
		var process := fields[1].strip_edges().get_file()
		if process == "KOF2077":
			if int(fields[0]) != worker_pid:
				return false
			seen = true
	return seen

func _safe_to_restore() -> bool:
	var output: Array = []
	return OS.execute("/bin/ps", ["-axww", "-o", "pid=,comm="], output) == 0 and _only_worker("".join(output), OS.get_process_id())

func _started() -> bool:
	for i in range(450):
		if _flag("started") and FileAccess.get_file_as_string(session.path_join("started")) == target.version:
			return true
		OS.delay_msec(200)
	return false

## The worker is a different process from the game. macOS keeps its open executable mapped
## while the app directory is renamed. No file of the original bundle is edited in place.
func install() -> bool:
	var old := session.path_join("old")
	var paths: Array[String] = [Delta.APP]
	if plan.portable:
		paths.append(Delta.BASELINE)
	var saved: Array[String] = []
	var installed: Array[String] = []
	if DirAccess.make_dir_absolute(old) == OK:
		for name in paths:
			var current := base.path_join(name)
			if DirAccess.open(base).is_link(name):
				break
			if DirAccess.rename_absolute(current, old.path_join(name)) != OK:
				break
			saved.append(name)
			if DirAccess.rename_absolute(plan.stage.path_join(name), current) != OK:
				break
			installed.append(name)
	var launched := installed.size() == paths.size() and validate_app(base) and _launch(false)
	if launched and _started():
		_state("installed")
		for req in plan.ranges:
			DirAccess.remove_absolute(req.path)
		DirAccess.remove_absolute(plan.cache)
		# Remove only the known files. Never recursively remove a player's modified directory.
		DirAccess.remove_absolute(plan.stage)
		plan.stage = old
		return true
	if launched and not _safe_to_restore():
		# An absent receipt is not proof of a failed launch. Preserve both the
		# running bundle and old/ for recovery, without starting a second game.
		error = "unconfirmed"
		keep_stage = true
		return false
	installed.reverse()
	saved.reverse()
	for name in installed:
		if DirAccess.rename_absolute(base.path_join(name), plan.stage.path_join(name)) != OK:
			keep_stage = true
			return false
	for name in saved:
		if DirAccess.rename_absolute(old.path_join(name), base.path_join(name)) != OK:
			keep_stage = true
			return false
	_launch(true)
	return false
