extends RefCounted
const BINARY := "MacOS/KOF2077"
const PCK := "Resources/KOF2077.pck"
const BASELINE := "windows-baseline.txt"
const APP := "KOF2077.app"
const NAMES := [BINARY, "Info.plist", "PkgInfo", "Resources/icon.icns",
	"Resources/PrivacyInfo.xcprivacy", "_CodeSignature/CodeResources", BASELINE]
const BLOCK := 65536
const GAP := 32768
var base: String
var stage: String
var cache: String
var files: Array[Dictionary] = []
var ranges: Array[Dictionary] = []
var download_bytes := 0
var stage_bytes := 0
var portable := false
var cancelled: Callable

static func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

static func path(root: String, name: String) -> String:
	return root.path_join(BASELINE) if name == BASELINE else root.path_join(APP + "/Contents/" + name)

func stopped() -> bool:
	return cancelled.is_valid() and cancelled.call()

func prepare(root: String, target: String, store: String, release: Dictionary, raw: PackedByteArray) -> bool:
	base = root
	stage = target
	cache = store
	portable = FileAccess.file_exists(base.path_join(BASELINE)) and FileAccess.file_exists(base.path_join("一键自检.command"))
	if digest(raw) != release.mac.index_sha:
		return false
	var index: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not index is Dictionary or index.get("schema") != 1 or index.get("build") != release.build \
			or index.get("channel") != release.channel or index.get("version") != release.version \
			or index.get("zip_sha") != release.mac.sha or index.get("windows_sha") != release.windows.sha \
			or index.get("parts_sha") != release.mac.parts_sha or index.get("parts_size") != release.mac.parts_size:
		return false
	if not _pck(index.pck, int(release.windows.size)):
		return false
	var seen := {}
	for f: Dictionary in index.files:
		if not NAMES.has(f.name) or seen.has(f.name):
			return false
		seen[f.name] = true
		if f.name == BASELINE and not portable:
			continue
		if not _component(f, int(index.parts_size)):
			return false
	if seen.size() != NAMES.size():
		return false
	for req: Dictionary in ranges:
		var key := "%s-%d-%d.part" % [req.kind, req.start, req.end]
		req.path = cache.path_join(key)
		var dir := DirAccess.open(cache)
		if dir != null and dir.is_link(key):
			return false
		var part := FileAccess.open(req.path, FileAccess.READ)
		req.have = part.get_length() if part != null else 0
		if req.have > req.end - req.start:
			return false
		download_bytes += req.end - req.start - req.have
	return true

## The current PCK directory is used only to locate candidate bytes. Match by actual SHA-256.
func _local_resources() -> Dictionary:
	var src := FileAccess.open(path(base, PCK), FileAccess.READ)
	if src == null or src.get_32() != 0x43504447 or src.get_32() != 4:
		return {}
	src.seek(20)
	if src.get_32() != 2:
		return {}
	var start := src.get_64()
	var directory := src.get_64()
	if start < 40 or directory < start or directory > src.get_length() - 4:
		return {}
	src.seek(directory)
	var count := src.get_32()
	if count < 1 or count > 100000:
		return {}
	var spans: Array[Vector2i] = []
	for i in range(count):
		var length := src.get_32()
		if length > 65536 or src.get_position() + length + 36 > src.get_length():
			return {}
		src.seek(src.get_position() + length)
		var offset := src.get_64()
		var size := src.get_64()
		src.seek(src.get_position() + 20)
		if offset < 0 or size < 0 or size > 128 * 1024 * 1024 or offset > directory - start - size:
			return {}
		if size > 0:
			spans.append(Vector2i(start + offset, size))
	spans.sort()
	var result := {}
	var cursor := start
	for span in spans:
		if span.x < cursor or stopped():
			return {}
		src.seek(span.x)
		result[digest(src.get_buffer(span.y))] = span.x
		cursor = span.x + span.y
	return result

func _pck(f: Dictionary, zip_size: int) -> bool:
	if f.name != "KOF2077.pck" or f.method != 0 or f.size != f.packed or f.at < 0 or f.at + f.size > zip_size:
		return false
	var local := _local_resources()
	if local.is_empty():
		return false
	var spans: Array[Dictionary] = []
	var cursor := 0
	for b: Dictionary in f.blocks:
		var at := int(b.at)
		var size := int(b.size)
		if at < cursor or size <= 0 or at + size > f.size:
			return false
		cursor = at + size
		var span := {"at": at, "size": size, "local": int(local.get(b.sha, -1))}
		if span.local < 0:
			_request(span, "zip", int(f.at) + at, size)
		spans.append(span)
	_file(PCK, f, spans)
	return cursor == int(f.size)

func _component(f: Dictionary, parts_size: int) -> bool:
	var src := FileAccess.open(path(base, f.name), FileAccess.READ)
	var spans: Array[Dictionary] = []
	var at := 0
	for block: Array in f.blocks:
		var size := mini(BLOCK, int(f.size) - at)
		var packed := int(block[1])
		if stopped() or size <= 0 or block[0] < 0 or packed <= 0 or packed > BLOCK + 1024 or block[0] + packed > parts_size:
			return false
		var span := {"at": at, "size": size, "local": -1}
		if src != null and at + size <= src.get_length() and digest(src.get_buffer(size)) == block[2]:
			span.local = at
		else:
			_request(span, "parts", int(block[0]), packed)
		spans.append(span)
		at += size
	_file(f.name, f, spans)
	return at == int(f.size) and at > 0

func _file(name: String, meta: Dictionary, spans: Array[Dictionary]) -> void:
	files.append({"name": name, "sha": meta.sha, "size": int(meta.size), "spans": spans})
	stage_bytes += int(meta.size)

func _request(span: Dictionary, kind: String, start: int, length: int) -> void:
	var req: Dictionary = ranges.back() if not ranges.is_empty() else {}
	if req.is_empty() or req.kind != kind or start < req.end or start - req.end >= GAP:
		req = {"kind": kind, "start": start}
		ranges.append(req)
	req.end = start + length
	span.req = req
	span.offset = start - req.start
	span.packed = length

func rebuild() -> bool:
	for f in files:
		if not _assemble(f):
			if not stopped():
				for span: Dictionary in f.spans:
					if span.has("req") and FileAccess.file_exists(span.req.path):
						DirAccess.remove_absolute(span.req.path)
			return false
	return true

func _assemble(f: Dictionary) -> bool:
	var output := path(stage, f.name)
	if DirAccess.make_dir_recursive_absolute(output.get_base_dir()) != OK:
		return false
	var dst := FileAccess.open(output, FileAccess.WRITE)
	if dst == null or dst.resize(f.size) != OK:
		return false
	var src := FileAccess.open(path(base, f.name), FileAccess.READ)
	var downloaded: FileAccess
	var current := ""
	for span: Dictionary in f.spans:
		if stopped():
			return false
		var data: PackedByteArray
		if span.local >= 0:
			if src == null:
				return false
			src.seek(span.local)
			data = src.get_buffer(span.size)
		else:
			if current != span.req.path:
				current = span.req.path
				downloaded = FileAccess.open(current, FileAccess.READ)
			if downloaded == null:
				return false
			downloaded.seek(span.offset)
			data = downloaded.get_buffer(span.packed)
			if span.req.kind == "parts":
				data = data.decompress(span.size, FileAccess.COMPRESSION_GZIP)
		if data.size() != span.size:
			return false
		dst.seek(span.at)
		if not dst.store_buffer(data):
			return false
	dst.close()
	if OS.has_feature("macos"):
		# Match the signed ZIP's normal 0644 files and 0755 universal executable.
		var mode := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_READ_GROUP | FileAccess.UNIX_READ_OTHER
		if f.name == BINARY:
			mode |= FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_EXECUTE_GROUP | FileAccess.UNIX_EXECUTE_OTHER
		if FileAccess.set_unix_permissions(output, mode) != OK or (FileAccess.get_unix_permissions(output) & 511) != mode:
			return false
	return FileAccess.get_sha256(output) == f.sha

func discard_stage() -> void:
	for folder in ["", APP, APP + "/Contents", APP + "/Contents/MacOS", APP + "/Contents/Resources", APP + "/Contents/_CodeSignature"]:
		var dir := stage.path_join(folder) if not folder.is_empty() else stage
		var parent := DirAccess.open(dir.get_base_dir())
		if parent != null and parent.is_link(dir.get_file()):
			return
	for name: String in NAMES + [PCK]:
		var file := path(stage, name)
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	for folder in ["Contents/MacOS", "Contents/Resources", "Contents/_CodeSignature", "Contents", ""]:
		DirAccess.remove_absolute(stage.path_join(APP).path_join(folder))
	DirAccess.remove_absolute(stage)
