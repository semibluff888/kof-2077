extends RefCounted
const Flow = preload("res://scripts/round_flow.gd")
const CLIPS := {"intro": "round_intro", "win": "round_victory"}
const DEFAULT_LENGTH := {"intro": Flow.ACTOR_INTRO, "win": Flow.VICTORY_CLIP}

## character id -> {"intro": {"anim", "at", "ticks"[, "timeline", "wait"]}, "win": {...}} for
## the given fighters.
## `visuals` maps ids to their CharacterVisual (the round clips' lengths; a clip without a
## "length" entry keeps the fixed timing the view plays it with). A line whose cue has no
## file is left out, so that fighter stays silent.
static func timings(bank: RefCounted, visuals: Dictionary, characters: Array) -> Dictionary:
	var result := {}
	for id in characters:
		var character := str(id)
		var lines := {}
		for line: String in CLIPS:
			var paths: Array = bank.file_paths("voice.%s.%s" % [character, line])
			if paths.is_empty():
				continue
			var stream: AudioStream = bank.stream(paths[0])
			if stream == null:
				continue
			var config: Dictionary = bank.character(character).get("voice", {}).get(line, {})
			var staged := {"anim": clip_length(visuals.get(character), line),
				"at": roundi(float(config.get("at", 0.0)) * 60.0), "ticks": ceili(stream.get_length() * 60.0)}
			if config.has("length"):
				staged.anim = roundi(float(config.length) * 60.0)
			if config.has("timeline"):
				staged.timeline = config.timeline.map(func(seconds: Variant) -> int: return roundi(float(seconds) * 60.0))
			if config.has("wait"):
				staged.wait = [int(config.wait[0]), int(config.wait[1])]
			lines[line] = staged
		if not lines.is_empty():
			result[character] = lines
	return result

## Length in ticks of the round clip a line is spoken in, as FighterView plays it.
static func clip_length(visual: Variant, line: String) -> int:
	var fallback: int = DEFAULT_LENGTH[line]
	if visual == null:
		return fallback
	var info: Dictionary = visual.clip_metadata.get(CLIPS[line], {})
	return int(info.get("length", fallback))
