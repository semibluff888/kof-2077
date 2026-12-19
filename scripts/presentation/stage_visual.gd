class_name StageVisual
extends Resource
const Ambient = preload("res://scripts/presentation/stage_ambient.gd")
@export var id: String = ""
@export var roster_order: int = 0
@export var asset_directory: String = ""
@export var atmosphere_preset: String = ""
## The practice mode's own stage: practice is fought on it with no stage screen, and it is
## never offered on the stage screen or rolled (VisualCatalog.practice_stage).
@export var practice: bool = false
var thumbnail: Texture2D
@export var display_name: String = ""
@export var layers: Array[Texture2D] = []
@export var parallax_factors: PackedFloat32Array = PackedFloat32Array([1.0])
@export var render_size: Vector2 = Vector2(3168,792)
@export var floor_screen_y: float = 594.0
var canvas_size: Vector2 = Vector2(4608,1152)
## Screen y of the panorama's top edge (stage.json "origin_y"); a stage painted with its far
## railing close to the fighters' feet sits higher, its tiles carrying the extra floor.
var origin_y: float = -36.0
var tile_origins: Array[Vector2] = []
var art_ready: bool = false
## Background life (stage_ambient.gd) when the stage ships an ambient.json; null otherwise.
var ambient: RefCounted
## Layered scenery with a perspective floor (stage.json "depth", drawn by stage_depth.gd);
## empty for a stage that is one continuous panorama.
var depth: Dictionary = {}

func load_local_assets() -> void:
	layers.clear()
	tile_origins.clear()
	parallax_factors.clear()
	var manifest_path := asset_directory + "stage.json"
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path)) if FileAccess.file_exists(manifest_path) else {}
	var dimensions: Array = info.get("size",[4608,1152])
	canvas_size = Vector2(dimensions[0],dimensions[1])
	var display: Array = info.get("render_size", [3168,792])
	render_size = Vector2(display[0],display[1])
	origin_y = float(info.get("origin_y", -36.0))
	depth = info.get("depth", {})
	if not depth.is_empty():
		# One texture per layer, back to front, then the floor material.
		for path: String in _depth_paths(depth):
			layers.append(load(path) if ResourceLoader.exists(path) else null)
			tile_origins.append(Vector2.ZERO)
			parallax_factors.append(1.0)
		art_ready = not layers.has(null)
		ambient = null
		# Background life sits on the far layer: its fractions are of that picture and its pixels
		# are the layer's drawn pixels.
		var far: Array = depth.layers[0].size
		render_size = Vector2(far[0], far[1])
		if not Ambient.manifest(asset_directory).is_empty():
			ambient = Ambient.new()
			if not ambient.load_from(asset_directory, render_size):
				art_ready = false
		return
	for tile: Dictionary in info.get("tiles",[]):
		var path: String = asset_directory + str(tile.texture)
		tile_origins.append(Vector2(tile.rect[0],tile.rect[1]))
		parallax_factors.append(1.0)
		if not ResourceLoader.exists(path):
			layers.append(null)
			continue
		var texture := AtlasTexture.new()
		texture.atlas = load(path)
		var region: Array = tile.region
		texture.region = Rect2(region[0],region[1],region[2],region[3])
		texture.filter_clip = true
		layers.append(texture)
	if layers.is_empty():
		var path := asset_directory + "panorama.png"
		layers.append(load(path) if ResourceLoader.exists(path) else null)
		tile_origins.append(Vector2.ZERO)
		parallax_factors.append(1.0)
	art_ready = not layers.has(null) and tile_origins.size()==layers.size()
	ambient = null
	if not Ambient.manifest(asset_directory).is_empty():
		ambient = Ambient.new()
		if not ambient.load_from(asset_directory, render_size):
			art_ready = false

## The textures load_local_assets() loads (tiles, the single panorama or depth layers), without loading
## them; the stage screen warms these on background threads (asset_warmer.gd).
func asset_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	var manifest_path := asset_directory + "stage.json"
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path)) if FileAccess.file_exists(manifest_path) else {}
	if not info.get("depth", {}).is_empty():
		for path: String in _depth_paths(info.depth):
			if ResourceLoader.exists(path) and not paths.has(path):
				paths.append(path)
	else:
		for tile: Dictionary in info.get("tiles", []):
			var path: String = asset_directory + str(tile.texture)
			if ResourceLoader.exists(path) and not paths.has(path):
				paths.append(path)
		if paths.is_empty() and ResourceLoader.exists(asset_directory + "panorama.png"):
			paths.append(asset_directory + "panorama.png")
	var life := Ambient.manifest(asset_directory)
	if not life.is_empty() and ResourceLoader.exists(asset_directory + str(life.get("atlas", "ambient.png"))):
		paths.append(asset_directory + str(life.get("atlas", "ambient.png")))
	return paths

func _depth_paths(block: Dictionary) -> PackedStringArray:
	var paths := PackedStringArray()
	for layer: Dictionary in block.layers:
		paths.append(asset_directory + str(layer.texture))
	paths.append(asset_directory + str(block.floor.texture))
	return paths

func load_thumbnail() -> void:
	for file in ["thumbnail-life.jpg", "thumbnail.jpg", "menu.jpg"]:
		if ResourceLoader.exists(asset_directory + file):
			thumbnail = load(asset_directory + file)
			return

func release_assets() -> void:
	layers.clear()
	tile_origins.clear()
	ambient = null
	depth = {}
	art_ready = false
