extends RefCounted
const Profile = preload("res://scripts/profile.gd")
const DEFAULT := "对战房"
## BYTES is the longest name's UTF-8.
const CHARS := 16
const BYTES := 64

## The name shown: the one given, else DEFAULT.
static func of(given: String) -> String:
	return DEFAULT if given.is_empty() else given

## The name of a room of the list (relay_protocol.gd's LISTED).
static func listed(entry: Dictionary) -> String:
	return of(str(entry.get("room", "")))

## The same with its host, where one room has to be told from others of the same name.
static func with_host(entry: Dictionary) -> String:
	return "%s · %s" % [listed(entry), entry.get("name", "")]

## `text` as a room's name (the spaces at its ends taken off), "" when it is none or cannot be one.
static func clean(text: String) -> String:
	var name := Profile.trimmed(text)
	return name if name.length() <= CHARS and name.to_utf8_buffer().size() <= BYTES and not Profile.hides(name) else ""
