extends RefCounted

const WINDOW := 3
## Frames of shown events kept: further back than this no rollback reaches.
const KEEP := 40
## The discrete fields of each event type's key, besides "type" and "attacker".
const KEY_FIELDS := {
	"hit": ["defender", "move", "segment", "projectile"],
	"block": ["defender", "move", "segment", "projectile"],
	"strike": ["move", "segment"],
	"swing": ["move"], "super": ["move"], "projectile": ["move"], "projectile_end": ["move"],
	"recover": ["move"], "cinematic_start": ["move"],
	"throw": ["move", "defender"],
	"page": ["move"], "page_end": ["why"], "page_call": ["why"], "focus": ["move"],
	"land": ["kind"], "jump": ["dash", "back"], "dash": ["back"],
	"awakening_start": ["quick"],
	"voice": ["line"], "voice_skip": ["line"],
	"intro": ["round"], "round_call": ["round"], "timer": ["seconds"],
	"ko_announce": ["double"],
	"victory": ["winner", "match_over"], "round_end": ["winner", "knockout"]}

## Shown events: {"frame", "key", "event"}, oldest first.
var records: Array[Dictionary] = []

static func key_of(event: Dictionary) -> String:
	var key := "%s|%s" % [event.get("type", ""), event.get("attacker", "")]
	if event.get("type") == "meter":
		return key + "|" + ("+" if int(event.get("amount", 0)) > 0 else "-")
	for field: String in KEY_FIELDS.get(event.get("type", ""), []):
		key += "|" + str(event.get(field, ""))
	return key

## Takes a RollbackSession.tick() result; returns {"frames": the same entries with only the
## events still to show, "vanished": shown events the replay dropped}.
func process(played: Array) -> Dictionary:
	var result := {"frames": [], "vanished": []}
	if played.is_empty():
		return result
	var first_replay := -1
	for entry: Dictionary in played:
		if entry.replay:
			first_replay = int(entry.frame)
			break
	# The shown events the replay may give back: those of the frames it plays again.
	var candidates: Array[Dictionary] = []
	if first_replay >= 0:
		var kept: Array[Dictionary] = []
		for record in records:
			if int(record.frame) >= first_replay:
				candidates.append(record)
			else:
				kept.append(record)
		records = kept
	for entry: Dictionary in played:
		var fresh: Array[Dictionary] = []
		for event: Dictionary in entry.events:
			var key := key_of(event)
			var found := -1
			var best := WINDOW + 1
			for i in range(candidates.size()):
				var distance := absi(int(candidates[i].frame) - int(entry.frame))
				if candidates[i].key == key and distance < best and not candidates[i].get("matched", false):
					found = i
					best = distance
			if found >= 0:
				candidates[found].matched = true
				records.append({"frame": entry.frame, "key": key, "event": event})
			else:
				fresh.append(event)
				records.append({"frame": entry.frame, "key": key, "event": event})
		var shown := entry.duplicate()
		shown.events = fresh
		result.frames.append(shown)
	for record in candidates:
		if not record.get("matched", false):
			result.vanished.append(record.event)
	var newest := int(played.back().frame)
	while not records.is_empty() and int(records[0].frame) < newest - KEEP:
		records.pop_front()
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.frame) < int(b.frame))
	return result
