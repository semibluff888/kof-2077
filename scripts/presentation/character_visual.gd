class_name CharacterVisual
extends Resource
## Display-only resource. Images share a feet anchor and canonical model height.
@export var character_id: String = "tanjiro"
## The portrait card a teaser borrows (VisualCatalog.teasers; art/ui/cards/<look>/<card_id>.png).
@export var card_id: String = ""
## The part of a teaser's `portrait` (0..1) its select-screen panel shows, as wide as the panel.
@export var bust_region: Rect2 = Rect2()
@export var display_name: String = "灶门炭治郎"
@export var epithet: String = "心怀温柔，挥刀向前"
## The result screen's line (CharacterDefinition.win_quote).
var win_quote: String = ""
@export var element_name: String = "水之呼吸"
@export var accent: Color = Color("65cbd4")
@export var portrait: Texture2D
@export var avatar: Texture2D
@export var battle_portrait: Texture2D
@export var portrait_faces_right: bool = false
@export_range(0, 1) var menu_focus_x: float = 0.5
@export var portrait_focus: Vector2 = Vector2(0.5, 0.25)
@export var frames: SpriteFrames
@export var feet_anchor: Vector2 = Vector2(384, 704)
@export var source_height: float = 600.0
@export var canonical_height: float = 70.0
var model_scale: float = 1.0
var awakening: Resource
var awakening_frames: SpriteFrames
var awakening_metadata: Dictionary = {}
var awakened_portrait: Texture2D
var select_video: VideoStream
var select_poster: Texture2D
var select_layout: Dictionary = {}
## CharacterDefinition.select_video_lift: how much higher the showcase draws this clip.
var select_video_lift: float = 0.0
var hit_reaction_frames: PackedInt32Array = []
@export var phases: Dictionary = {}
var clip_metadata: Dictionary = {}
var state_animations: Dictionary = {}
var drawing_sources: Dictionary = {}
var _sequences: Dictionary = {}
var asset_directory: String = ""
var required_move_clips: Array[String] = []
var art_ready: bool = false
var _asset_paths := PackedStringArray()

const REQUIRED_CLIPS: Array[String] = ["idle", "walk", "walk_back", "crouch", "jump",
	"guard", "guard_low", "hit", "knockdown", "throw", "victory", "stand_light", "stand_heavy",
	"crouch_light", "crouch_heavy", "air_light", "air_heavy",
	"dash_forward", "dash_back", "jump_forward", "jump_back", "throw_success", "thrown"]

func load_local_assets(load_frames: bool = true) -> void:
	var directory := asset_directory if not asset_directory.is_empty() else "res://art/characters/%s/" % character_id
	if ResourceLoader.exists(directory + "portrait.png"):
		portrait = load(directory + "portrait.png")
	if ResourceLoader.exists(directory + "avatar.png"):
		avatar = load(directory + "avatar.png")
	if ResourceLoader.exists(directory + "battle-portrait.png"):
		battle_portrait = load(directory + "battle-portrait.png")
	if ResourceLoader.exists(directory + "awakened-portrait.png"):
		awakened_portrait = load(directory + "awakened-portrait.png")
	if ResourceLoader.exists(directory + "awakening/portrait.png"):
		awakened_portrait = load(directory + "awakening/portrait.png")
	_load_select_assets(directory)
	if not load_frames:
		return
	var manifest_path := directory + "atlas.json"
	if not FileAccess.file_exists(manifest_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary:
		return
	frames = SpriteFrames.new()
	frames.remove_animation("default")
	clip_metadata.clear()
	_load_atlas(directory, parsed)
	var round_path := directory + "round-atlas.json"
	if FileAccess.file_exists(round_path):
		var selected: Variant = JSON.parse_string(FileAccess.get_file_as_string(round_path))
		if selected is Dictionary:
			_load_atlas(directory, selected)
	_load_sequences(directory)
	_load_awakening_assets()
	art_ready = missing_clips().is_empty() and portrait != null

func victory_art() -> Texture2D:
	var path := (asset_directory if not asset_directory.is_empty() else "res://art/characters/%s/" % character_id) + "victory.png"
	return load(path) if ResourceLoader.exists(path) else null

func asset_paths() -> PackedStringArray:
	if not _asset_paths.is_empty():
		return _asset_paths
	var directory := asset_directory if not asset_directory.is_empty() else "res://art/characters/%s/" % character_id
	var found := {}
	for file in ["portrait.png", "avatar.png", "battle-portrait.png", "awakened-portrait.png", "awakening/portrait.png"]:
		found[directory + file] = true
	var manifests := [directory + "atlas.json", directory + "round-atlas.json"]
	if awakening != null:
		manifests.append(str(awakening.form_atlas))
	for manifest: String in manifests:
		if not FileAccess.file_exists(manifest):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
		if not parsed is Dictionary:
			continue
		var base := manifest.get_base_dir() + "/"
		for clip: String in parsed.get("clips", {}):
			for entry: Variant in parsed.clips[clip].get("frames", []):
				found[base + (entry if entry is String else str(entry.get("texture", "")))] = true
	for path: String in found:
		if ResourceLoader.exists(path):
			_asset_paths.append(path)
	return _asset_paths

func _load_select_assets(directory: String) -> void:
	var layout_path := directory + "select.json"
	if not (ResourceLoader.exists(directory + "select.ogv") and ResourceLoader.exists(directory + "select-poster.png")
			and FileAccess.file_exists(layout_path)):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(layout_path))
	if not parsed is Dictionary:
		return
	select_video = load(directory + "select.ogv") as VideoStream
	select_poster = load(directory + "select-poster.png")
	select_layout = parsed

func _load_atlas(directory: String, parsed: Dictionary) -> void:
	feet_anchor = Vector2(parsed.get("feet_anchor", [384, 704])[0], parsed.get("feet_anchor", [384, 704])[1])
	source_height = float(parsed.get("source_height", 600))
	canonical_height = float(parsed.get("canonical_height", 70))
	for clip: String in parsed.get("clips", {}):
		var info: Dictionary = parsed.clips[clip]
		clip_metadata[clip] = info
		frames.add_animation(clip)
		frames.set_animation_loop(clip, info.get("loop", false))
		frames.set_animation_speed(clip, float(info.get("fps", 12)))
		for entry: Variant in info.get("frames", []):
			if entry is String and ResourceLoader.exists(directory + entry):
				frames.add_frame(clip, load(directory + entry))
			elif entry is Dictionary and ResourceLoader.exists(directory + str(entry.get("texture", ""))):
				var packed := AtlasTexture.new()
				packed.atlas = load(directory + entry.texture)
				var region: Array = entry.region
				packed.region = Rect2(region[0], region[1], region[2], region[3])
				var canvas: Array = parsed.get("canvas_size", [768, 768])
				packed.margin = Rect2(entry.offset[0], entry.offset[1], canvas[0] - region[2], canvas[1] - region[3])
				packed.filter_clip = true
				frames.add_frame(clip, packed)
		phases[clip] = info.get("phase_breaks", [2, 4])

## Adds the composed clips of sequences.json to the normal frames. Their metadata carries
## the timeline (the move frame each drawing starts on) and, as "frames", the drawing list.
func _load_sequences(directory: String) -> void:
	drawing_sources.clear()
	_sequences.clear()
	var path := directory + "sequences.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	_sequences = parsed.get("clips", {})
	for clip: String in _sequences:
		var info: Dictionary = _sequences[clip].duplicate()
		info["frames"] = info.get("drawings", [])
		drawing_sources[clip] = info.frames
		clip_metadata[clip] = info
		phases[clip] = info.get("phase_breaks", [2, 4])
		_compose(frames, clip, info)

## Builds `clip` in `target` from the textures of the drawings it lists.
func _compose(target: SpriteFrames, clip: String, info: Dictionary) -> void:
	if target.has_animation(clip):
		target.remove_animation(clip)
	target.add_animation(clip)
	target.set_animation_loop(clip, info.get("loop", false))
	target.set_animation_speed(clip, float(info.get("fps", 12)))
	for drawing: Array in info.get("drawings", []):
		var source := str(drawing[0])
		var index := int(drawing[1])
		if not target.has_animation(source) or index < 0 or index >= target.get_frame_count(source):
			push_error("Composed clip %s/%s lacks drawing %s/%d" % [character_id, clip, source, index])
			continue
		target.add_frame(clip, target.get_frame_texture(source, index))

## The atlas clip and drawing that drawing `index` of `clip` comes from: the listed source
## for a composed clip, the drawing itself for any other.
func drawing_source(clip: String, index: int) -> Array:
	var drawings: Array = drawing_sources.get(clip, [])
	if index >= 0 and index < drawings.size():
		return [str(drawings[index][0]), int(drawings[index][1])]
	return [clip, index]

func drawing_scale() -> float:
	return canonical_height / source_height * model_scale

func missing_clips() -> Array[String]:
	var required := REQUIRED_CLIPS.duplicate()
	required.append_array(required_move_clips)
	var missing: Array[String] = []
	for clip: String in required:
		if frames == null or not frames.has_animation(clip) or frames.get_frame_count(clip) == 0:
			missing.append(clip)
	if awakening != null:
		var alternate := required.duplicate()
		alternate.append(awakening.start_clip)
		for clip: String in alternate:
			if awakening_frames == null or not awakening_frames.has_animation(clip) or awakening_frames.get_frame_count(clip) == 0:
				missing.append("awakening/" + clip)
	return missing

func release_combat_assets() -> void:
	frames = null
	awakening_frames = null
	awakening_metadata.clear()
	phases.clear()
	clip_metadata.clear()
	drawing_sources.clear()
	_sequences.clear()
	art_ready = false

func _load_awakening_assets() -> void:
	awakening_frames = null
	awakening_metadata.clear()
	if awakening == null or not FileAccess.file_exists(awakening.form_atlas):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(awakening.form_atlas))
	if not parsed is Dictionary:
		return
	awakening_frames = SpriteFrames.new()
	awakening_frames.remove_animation("default")
	var directory: String = str(awakening.form_atlas).get_base_dir() + "/"
	for clip: String in parsed.get("clips", {}):
		var info: Dictionary = parsed.clips[clip]
		awakening_metadata[clip] = info
		awakening_frames.add_animation(clip)
		awakening_frames.set_animation_loop(clip, info.get("loop", false))
		awakening_frames.set_animation_speed(clip, float(info.get("fps", 12)))
		for entry: Dictionary in info.frames:
			var packed := AtlasTexture.new()
			if not ResourceLoader.exists(directory + entry.texture):
				push_error("Missing awakening texture: " + directory + entry.texture)
				continue
			packed.atlas = load(directory + entry.texture)
			var region: Array = entry.region
			packed.region = Rect2(region[0], region[1], region[2], region[3])
			var canvas: Array = parsed.canvas_size
			packed.margin = Rect2(entry.offset[0], entry.offset[1], canvas[0] - region[2], canvas[1] - region[3])
			packed.filter_clip = true
			awakening_frames.add_frame(clip, packed)
	# Composed clips take the form's own drawings of the same sources.
	for clip: String in _sequences:
		_compose(awakening_frames, clip, clip_metadata[clip])
		awakening_metadata[clip] = clip_metadata[clip]
	_reuse_form_clip("round_victory", awakening.victory_source_clip)
	_reuse_form_clip("round_defeat", awakening.defeat_source_clip)

## Fills every frame of the form clip `target` from the form clip `source`, spread
## over the same number of frames. An empty or unknown name leaves `target` as drawn.
func _reuse_form_clip(target: String, source: String) -> void:
	if source.is_empty() or not awakening_frames.has_animation(source) or not awakening_frames.has_animation(target):
		return
	var count := awakening_frames.get_frame_count(target)
	var source_count := awakening_frames.get_frame_count(source)
	for i in range(count):
		var index := mini(source_count - 1, int(float(i) * source_count / count))
		awakening_frames.set_frame(target, i, awakening_frames.get_frame_texture(source, index))
