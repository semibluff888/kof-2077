extends RefCounted
const Store = preload("res://scripts/profile_store.gd")
const KEY_BYTES := 32
const NAME_CHARS := 12
const NAME_BYTES := 48
## The spaces taken off a nickname's ends (Python's str.strip() takes these too).
const SPACES := [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x1F, 0x20, 0x85, 0xA0, 0x1680, 0x2000, 0x2001,
	0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000]

var path: String = "user://profile.cfg"
var id: int = 0
var key := PackedByteArray()
## Older files kept a credential used for UDP registration. Upgrade it on the next sync.
var legacy_key := false
var nickname: String = ""
var avatar: String = ""

## Append only. Network codes start at 1, leaving 0 for older clients without a choice.
static var avatars: Array = JSON.parse_string(FileAccess.get_file_as_string("res://art/ui/avatars/avatars.json"))

func avatar_code() -> int:
	return maxi(1, avatars.find(avatar) + 1)

static func avatar_id(code: Variant) -> String:
	if typeof(code) in [TYPE_INT, TYPE_FLOAT] and code >= 1 and code <= avatars.size() and int(code) == code:
		return avatars[int(code) - 1]
	return avatars[0]

func load_profile() -> void:
	avatar = ""
	id = 0
	key = PackedByteArray()
	legacy_key = false
	nickname = ""
	if path.is_empty():
		return
	var file := ConfigFile.new()
	if Store.read(path, file) != OK:
		return
	_merge_identity(file)
	avatar = str(file.get_value("player", "avatar", ""))
	var saved_name: Variant = file.get_value("player", "nickname", "")
	nickname = clean_name(saved_name) if saved_name is String else ""

## Only a caller exchanging this exact credential may supersede a valid key already on disk.
func save_profile(replacing := PackedByteArray()) -> Error:
	if path.is_empty():
		return OK
	for attempt in range(8):
		var saved := ConfigFile.new()
		var err := Store.read(path, saved)
		if err != OK:
			return err
		_merge_identity(saved, replacing)
		var file := ConfigFile.new()
		file.set_value("player", "id", id)
		file.set_value("player", "key" if legacy_key else "auth_key", key.hex_encode())
		file.set_value("player", "nickname", nickname)
		file.set_value("player", "avatar", avatar)
		err = Store.replace_if_current(path, saved, file)
		if err != ERR_BUSY:
			return err
	return ERR_BUSY

## A second running copy can finish the upgrade first. Keep its saved credential and our edit.
func use_saved_upgrade() -> bool:
	if not legacy_key or path.is_empty():
		return false
	var saved := ConfigFile.new()
	if Store.read(path, saved) != OK or not saved.has_section_key("player", "auth_key"):
		return false
	_merge_identity(saved)
	return not legacy_key

func _merge_identity(saved: ConfigFile, replacing := PackedByteArray()) -> void:
	var field := "auth_key" if saved.has_section_key("player", "auth_key") else "key"
	var encoded: Variant = saved.get_value("player", field, "")
	if not encoded is String or encoded.length() != KEY_BYTES * 2 or not encoded.is_valid_hex_number():
		return
	var stored: PackedByteArray = encoded.hex_decode()
	if stored == replacing:
		return
	var number: Variant = saved.get_value("player", "id", 0)
	# An id of zero is a durable key awaiting its first reply. Every copy must enroll that key.
	if stored != key or id == 0:
		id = number if number is int and number > 0 and number <= 0x7FFFFFFF else 0
	key = stored
	legacy_key = field == "key"

## Persist the server's offer before proving possession of it on a second TLS connection.
func keep_replacement(replacement: PackedByteArray, number: int) -> Error:
	var previous := key
	var previous_id := id
	var was_legacy := legacy_key
	key = replacement
	id = number
	legacy_key = false
	var err := save_profile(previous)
	if err != OK:
		key = previous
		id = previous_id
		legacy_key = was_legacy
	return err

## Makes this machine's key, once (a new key is a new player: the number goes with the old one).
func ensure_key() -> void:
	if key.size() != KEY_BYTES:
		key = Crypto.new().generate_random_bytes(KEY_BYTES)
		legacy_key = false
		id = 0

## The nickname and the number after it ("阿新 #100001"; the nickname alone until it has one).
func label() -> String:
	return nickname + (" #%d" % id if id > 0 else "")

## The nickname `text` makes (the spaces at its ends taken off), or "" when it is not one.
static func clean_name(text: String) -> String:
	return trimmed(text) if name_problem(text).is_empty() else ""

static func name_problem(text: String) -> String:
	var name := trimmed(text)
	if name.is_empty():
		return "昵称不能为空"
	if name.length() > NAME_CHARS or name.to_utf8_buffer().size() > NAME_BYTES:
		return "昵称最多 %d 个字" % NAME_CHARS
	if name.contains("#") or name.contains("＃"):
		return "昵称不能含 #"
	return "昵称含有不能用的字符" if hides(name) else ""

## `text` without the spaces at its ends.
static func trimmed(text: String) -> String:
	var start := _start(text)
	return text.substr(start, maxi(0, _end(text) - start))

## Whether `text` has a character that shows nothing or steers the text (_hidden()).
static func hides(text: String) -> bool:
	for i in range(text.length()):
		if _hidden(text.unicode_at(i)):
			return true
	return false

## Whether `text` is nothing but spaces (or nothing at all).
static func blank(text: String) -> bool:
	return _start(text) >= text.length()

## A nickname to start from: 玩家 and four digits.
static func suggested() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "玩家%04d" % rng.randi_range(0, 9999)

static func _start(text: String) -> int:
	var at := 0
	while at < text.length() and SPACES.has(text.unicode_at(at)):
		at += 1
	return at

static func _end(text: String) -> int:
	var at := text.length()
	while at > 0 and SPACES.has(text.unicode_at(at - 1)):
		at -= 1
	return at

## Characters that show nothing or steer the text (control, format, private use, surrogates):
## the server takes none.
static func _hidden(code: int) -> bool:
	return code < 0x20 or (code >= 0x7F and code <= 0x9F) or code == 0xAD or (code >= 0x600 and code <= 0x605) \
		or code == 0x61C or code == 0x6DD or code == 0x70F or code == 0x180E or (code >= 0x200B and code <= 0x200F) \
		or (code >= 0x2028 and code <= 0x202E) or (code >= 0x2060 and code <= 0x206F) or code == 0xFEFF \
		or (code >= 0xFFF9 and code <= 0xFFFB) or (code >= 0xD800 and code <= 0xF8FF) or code == 0x110BD or code == 0x110CD \
		or (code >= 0x1BCA0 and code <= 0x1BCA3) or (code >= 0x1D173 and code <= 0x1D17A) or code >= 0xE0000
