extends RefCounted
## A recoverable compare-and-swap for profile.cfg. Each writer prepares one complete file
## off to the side, then publishes its nonempty directory by renaming it to the same .pending
## path. A nonempty directory cannot replace another nonempty directory on Windows or POSIX.
## Any process can finish the published write, including after its creator has exited.

static func read(path: String, result: ConfigFile) -> Error:
	var pending := path + ".pending"
	var dir := DirAccess.open(pending)
	if dir != null:
		var candidates := dir.get_files()
		if candidates.size() > 1:
			return ERR_FILE_CORRUPT
		if candidates.is_empty():
			DirAccess.remove_absolute(pending) # A previous rename consumed the file.
		else:
			var err := _finish(path, candidates[0])
			if err != OK and err != ERR_BUSY:
				return err
	return _read_current(path, result)

static func replace_if_current(path: String, previous: ConfigFile, updated: ConfigFile) -> Error:
	var before := previous.encode_to_text()
	if before == updated.encode_to_text():
		return OK
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var name := before.sha256_text() + "-" + token + ".cfg"
	var stage := path + ".tmp." + token
	var err := DirAccess.make_dir_absolute(stage)
	if err != OK:
		return err
	var source := stage.path_join(name)
	err = updated.save(source)
	if err == OK:
		var pending := path + ".pending"
		err = DirAccess.rename_absolute(stage, pending)
		if err == OK:
			return _finish(path, name)
		# Another writer may have already consumed its file and removed the directory.
		# Reload the profile before proposing the change again.
		err = ERR_BUSY
	if FileAccess.file_exists(source):
		DirAccess.remove_absolute(source)
	DirAccess.remove_absolute(stage)
	return err

static func _read_current(path: String, result: ConfigFile) -> Error:
	return result.load(path) if FileAccess.file_exists(path) else OK

static func _finish(path: String, name: String) -> Error:
	var digest := name.left(64)
	if name.length() != 101 or name[64] != "-" or not name.ends_with(".cfg") \
			or not digest.is_valid_hex_number() or not name.substr(65, 32).is_valid_hex_number():
		return ERR_FILE_CORRUPT
	var pending := path + ".pending"
	var source := pending.path_join(name)
	var current := ConfigFile.new()
	var err := _read_current(path, current)
	if err != OK:
		return err
	if current.encode_to_text().sha256_text() != digest:
		DirAccess.remove_absolute(source)
		err = ERR_BUSY
	else:
		err = DirAccess.rename_absolute(source, path)
		if err != OK and not FileAccess.file_exists(source):
			err = ERR_BUSY
	DirAccess.remove_absolute(pending) # Succeeds only while empty.
	return err
