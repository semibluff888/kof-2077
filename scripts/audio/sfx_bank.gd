extends RefCounted
## Loads resources/sfx/bank.json: cue definitions (variation files, pool, priority, jitter,
## limits), per-character material/element rules and mix constants. Resolves a cue id through
## the fallback table; a cue that still has no files is silent. Variation picks are keyed
## (the same move always plays the same variation) or, without a key, a shuffle bag on the
## caller's cosmetic RNG, never the combat model's.
const PATH := "res://resources/sfx/bank.json"
var data: Dictionary = {}
var cues: Dictionary = {}
var characters: Dictionary = {}
var mix: Dictionary = {}
var defaults: Dictionary = {}
var fallbacks: Dictionary = {}
var aliases: Dictionary = {}
## Cue ids requested but unavailable (no files or fallback); a debugging aid only.
var missing: Dictionary = {}
var _streams: Dictionary = {}
var _bags: Dictionary = {}
var _last: Dictionary = {}
var _resolved: Dictionary = {}
## Cue id -> its existing files; the bank never changes at runtime, so each cue is checked once.
var _paths: Dictionary = {}

func _init(path: String = PATH) -> void:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		data = parsed
	cues = data.get("cues", {})
	characters = data.get("characters", {})
	mix = data.get("mix", {})
	defaults = mix.get("defaults", {})
	fallbacks = data.get("fallbacks", {})
	aliases = data.get("aliases", {})

func mix_value(key: String, fallback: Variant = 0.0) -> Variant:
	return mix.get(key, fallback)

func field(cue_id: String, key: String, fallback: Variant = null) -> Variant:
	var entry: Dictionary = cues.get(cue_id, {})
	if entry.has(key):
		return entry[key]
	return defaults.get(key, fallback)

func character(id: String) -> Dictionary:
	return characters.get(id, {})

func file_paths(cue_id: String) -> Array:
	if _paths.has(cue_id):
		return _paths[cue_id]
	var root: String = data.get("root", "res://art/sfx/")
	var paths: Array = []
	for file in cues.get(cue_id, {}).get("files", []):
		var path := root + str(file)
		if ResourceLoader.exists(path):
			paths.append(path)
	_paths[cue_id] = paths
	return paths

## The cue that will actually sound for `cue_id`: itself when it has files, otherwise the
## first fallback (by exact id or by prefix) that has files, otherwise "" (silence).
func resolve(cue_id: String) -> String:
	if _resolved.has(cue_id):
		return _resolved[cue_id]
	var current := cue_id
	var seen := {}
	var found := ""
	while not current.is_empty() and not seen.has(current):
		seen[current] = true
		if not file_paths(current).is_empty():
			found = current
			break
		current = _fallback(current)
	_resolved[cue_id] = found
	return found

func _fallback(cue_id: String) -> String:
	if fallbacks.has(cue_id):
		return fallbacks[cue_id]
	# "impact.claw." -> "impact.blade." swaps the prefix; "awaken.start." -> "awaken.start"
	# (no trailing dot) sends every cue under the prefix to that one cue.
	for prefix: String in fallbacks:
		if prefix.ends_with(".") and cue_id.begins_with(prefix):
			var target: String = fallbacks[prefix]
			return target + cue_id.substr(prefix.length()) if target.ends_with(".") else target
	return ""

func has_sound(cue_id: String) -> bool:
	return not resolve(cue_id).is_empty()

## Picks a variation of `cue_id`. With a `key` (e.g. the move id) the choice is fixed per key,
## so one move always sounds the same; without one it is the next draw of a shuffle bag (no
## immediate repeats). Returns {stream, file, cue} or {} when nothing can sound.
func pick(cue_id: String, rng: RandomNumberGenerator, key: String = "") -> Dictionary:
	var actual := resolve(cue_id)
	if actual.is_empty():
		missing[cue_id] = true
		return {}
	var paths := file_paths(actual)
	if not key.is_empty():
		var fixed: String = paths[posmod(hash(key), paths.size())]
		return {"stream": stream(fixed), "file": fixed, "cue": actual}
	var bag: Array = _bags.get(actual, [])
	if bag.is_empty():
		bag = range(paths.size())
		# Fisher-Yates on the cosmetic RNG so a seed reproduces the sequence.
		for i in range(bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap: int = bag[i]
			bag[i] = bag[j]
			bag[j] = swap
		if bag.size() > 1 and bag[0] == int(_last.get(actual, -1)):
			bag.push_back(bag.pop_front())
	var index: int = bag.pop_front()
	_bags[actual] = bag
	_last[actual] = index
	var path: String = paths[index]
	return {"stream": stream(path), "file": path, "cue": actual}

func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path)
	return _streams[path]

## Loads every variation of the given cues now, so the first hit of a match never stalls.
func preload_cues(ids: Array) -> void:
	for cue_id: String in ids:
		var actual := resolve(cue_id)
		if not actual.is_empty():
			for path: String in file_paths(actual):
				stream(path)

func reset_bags() -> void:
	_bags.clear()
	_last.clear()
