extends RefCounted

## How many drawings away a drawing without a seen eye borrows a neighbour's.
const EYE_REACH := 2

static var _cache: Dictionary = {}

static func _data(directory: String) -> Dictionary:
	if not _cache.has(directory):
		var data: Dictionary = {}
		var path := directory.path_join("hand-tracks.json")
		if FileAccess.file_exists(path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				data = parsed
		_cache[directory] = data
	return _cache[directory]

static func clips(directory: String) -> Dictionary:
	return _data(directory).get("clips", {})

## [wrist, fingertips] of the wire hand in canvas pixels, or an empty array when no hand is known.
static func pose(directory: String, clip: String, index: int) -> PackedVector2Array:
	var frames: Array = clips(directory).get(clip, [])
	if index < 0 or index >= frames.size() or not frames[index] is Dictionary:
		return PackedVector2Array()
	var entry: Dictionary = frames[index]
	return PackedVector2Array([Vector2(entry.hilt[0], entry.hilt[1]), Vector2(entry.tip[0], entry.tip[1])])

## Her eye on drawing `index` of `clip` in canvas pixels; a drawing where it is not seen borrows
## the nearest one within EYE_REACH drawings (the earlier on a tie); Vector2.INF when none.
static func eye(directory: String, clip: String, index: int) -> Vector2:
	var eyes: Array = _data(directory).get("eyes", {}).get(clip, [])
	for step in range(EYE_REACH + 1):
		for at in ([index] if step == 0 else [index - step, index + step]):
			if at >= 0 and at < eyes.size() and eyes[at] is Array:
				return Vector2(eyes[at][0], eyes[at][1])
	return Vector2.INF
