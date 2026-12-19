extends RefCounted
const Arena = preload("res://scripts/arena_rules.gd")
const FloorShader = preload("res://scripts/presentation/stage_floor.gdshader")
const FarShader = preload("res://scripts/presentation/stage_far.gdshader")
const FLOOR_LAYERS := 6
## The floor reaches this far past the screen, to cover an 11 px shake.
const MARGIN := 16.0
## A river's tuning in stage.json, passed to stage_far.gdshader as is (band, dash, drop_cell and drop_near are pairs).
const RIVER_FLOATS := ["unit_row", "wiggle", "heave", "roll", "shimmer", "sparkle", "flow", "flow_period", "rain", "drop_ring"]
var nodes: Array[Node2D] = []
var sprites: Array[Sprite2D] = []
var homes: Array[Vector2] = []
var sizes: Array[Vector2] = []
var speeds := PackedFloat32Array()
var ground: Polygon2D
var horizon: float
var back_edge: float
var _reflected: Array[int] = []
## Materials that follow the stage clock: rivers and the floor.
var _animated: Array[ShaderMaterial] = []
## Layers whose painted river moves (stage_far.gdshader); their waves follow the camera.
var _rivers: Array[int] = []
## The floor row the far layer's reflection folds about.
var far_axis: float = 0.0

## The speed of a floor row relative to the row the fighters stand on.
static func row_speed(depth: Dictionary, y: float) -> float:
	var top := float(depth.horizon)
	return (y - top) / (Arena.FLOOR_SCREEN_Y - top)

static func layer_speed(depth: Dictionary, layer: Dictionary) -> float:
	return row_speed(depth, float(depth.back_edge)) if str(layer.speed) == "back" else float(layer.speed)

## The floor row at the depth that moves at `speed`: where things at that depth stand.
static func plane_row(depth: Dictionary, speed: float) -> float:
	var top := float(depth.horizon)
	return top + speed * (Arena.FLOOR_SCREEN_Y - top)

func _init(visual: Resource) -> void:
	var depth: Dictionary = visual.depth
	horizon = float(depth.horizon)
	back_edge = float(depth.back_edge)
	var entries: Array = depth.layers
	var axes := PackedFloat32Array()
	var repeats := PackedFloat32Array()
	var textures: Array = []
	for i in range(entries.size()):
		var layer: Dictionary = entries[i]
		var texture: Texture2D = visual.layers[i]
		var size := Vector2(layer.size[0], layer.size[1])
		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if layer.has("river"):
			var river: Dictionary = layer.river
			var water := ShaderMaterial.new()
			water.shader = FarShader
			water.set_shader_parameter("waterline", float(river.line))
			water.set_shader_parameter("edge", back_edge)
			water.set_shader_parameter("speed", layer_speed(depth, layer))
			for key: String in RIVER_FLOATS:
				if river.has(key):
					water.set_shader_parameter(key, float(river[key]))
			for key: String in ["band", "dash", "drop_cell", "drop_near"]:
				if river.has(key):
					water.set_shader_parameter(key, Vector2(river[key][0], river[key][1]))
			sprite.material = water
			_animated.append(water)
			_rivers.append(i)
		var span := size.x
		if layer.get("repeat", false):
			span = float(layer.span)
			sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			sprite.region_enabled = true
			sprite.region_rect = Rect2(0, 0, texture.get_width() * span / size.x, texture.get_height())
		sprite.scale = size / texture.get_size()
		sprites.append(sprite)
		nodes.append(sprite)
		homes.append(Vector2(layer.position[0], layer.position[1]))
		sizes.append(Vector2(span, size.y))
		speeds.append(layer_speed(depth, layer))
		if layer.get("floor", false) and _reflected.size() < FLOOR_LAYERS:
			_reflected.append(i)
			textures.append(texture)
			axes.append(plane_row(depth, speeds[i]))
			repeats.append(size.x if layer.get("repeat", false) else 0.0)
	far_axis = plane_row(depth, speeds[0])
	axes.resize(FLOOR_LAYERS)
	repeats.resize(FLOOR_LAYERS)
	var surface: Dictionary = depth.floor
	var paint := ShaderMaterial.new()
	paint.shader = FloorShader
	paint.set_shader_parameter("albedo", visual.layers[entries.size()])
	paint.set_shader_parameter("layers", textures)
	paint.set_shader_parameter("axes", axes)
	paint.set_shader_parameter("repeats", repeats)
	paint.set_shader_parameter("count", _reflected.size())
	paint.set_shader_parameter("horizon", horizon)
	paint.set_shader_parameter("feet", Arena.FLOOR_SCREEN_Y)
	paint.set_shader_parameter("back_edge", back_edge)
	paint.set_shader_parameter("focal", float(depth.focal))
	paint.set_shader_parameter("tile", Vector2(surface.tile[0], surface.tile[1]))
	var shift: Array = surface.get("shift", [0, 0])
	paint.set_shader_parameter("shift", Vector2(shift[0], shift[1]))
	for key: String in ["reflection", "near_reflection", "dry_reflection", "streak", "ripple", "bounce", "wet_darkening", "contrast", "puddle_blur", "damp_blur", "roughness"]:
		if surface.has(key):
			paint.set_shader_parameter(key, float(surface[key]))
	if surface.has("tint"):
		paint.set_shader_parameter("tint", Color(surface.tint[0], surface.tint[1], surface.tint[2]))
	paint.set_shader_parameter("rain", float(surface.get("rain", 0.0)))
	_animated.append(paint)
	ground = Polygon2D.new()
	ground.polygon = PackedVector2Array([Vector2(-MARGIN, back_edge), Vector2(1280 + MARGIN, back_edge),
		Vector2(1280 + MARGIN, 720 + MARGIN), Vector2(-MARGIN, 720 + MARGIN)])
	ground.material = paint
	nodes.append(ground)

## Where layer `index` sits for a camera `offset` (feet-row pixels from the arena's centre).
func layer_position(index: int, offset: float) -> Vector2:
	return homes[index] - Vector2(offset * speeds[index], 0)

func sync(offset: float, shake: Vector2) -> void:
	for i in range(sprites.size()):
		sprites[i].position = layer_position(i, offset) + shake
	# The shader works in unshaken screen coordinates; the polygon carries the shake.
	ground.position = shake
	var rects: Array = []
	for i in _reflected:
		var at := layer_position(i, offset)
		rects.append(Vector4(at.x, at.y, sizes[i].x, sizes[i].y))
	while rects.size() < FLOOR_LAYERS:
		rects.append(Vector4(0, 0, 1, 1))
	ground.material.set_shader_parameter("rects", rects)
	ground.material.set_shader_parameter("camera", offset)
	for i in _rivers:
		# The water works in unshaken screen coordinates too; the sprite carries the shake.
		var at := layer_position(i, offset)
		var water: ShaderMaterial = sprites[i].material
		water.set_shader_parameter("rect", Vector4(at.x, at.y, sizes[i].x, sizes[i].y))
		water.set_shader_parameter("camera", offset)

## Moves the rivers and the floor's raindrops to stage time `t` (the stage clock, which a freeze stops).
func animate(t: float) -> void:
	for material in _animated:
		material.set_shader_parameter("time", t)

## Lets the floor reflect `light`: the far layer's background life drawn additively into a buffer
## that covers `rect` of the unshaken screen. It folds about the far layer's row, like the layer.
func reflect_life(light: Texture2D, rect: Rect2) -> void:
	var paint: ShaderMaterial = ground.material
	paint.set_shader_parameter("life", light)
	paint.set_shader_parameter("life_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	paint.set_shader_parameter("life_axis", far_axis)
	paint.set_shader_parameter("life_gain", 1.0 if light != null else 0.0)
