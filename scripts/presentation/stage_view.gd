extends Node2D
const Arena = preload("res://scripts/arena_rules.gd")
const Depth = preload("res://scripts/presentation/stage_depth.gd")
## One continuous painting: moon, reflections, architecture and floor stay registered.
## A stage with a "depth" block is layered scenery over a perspective floor instead.
var visual: Resource
var camera: RefCounted
var time: float = 0.0
var menu_mode: bool = false
var freeze: bool = false
var playback_speed: float = 1.0
var layers: Array[Sprite2D] = []
## The layers and floor of a depth stage (stage_depth.gd); null for a panorama.
var depth: RefCounted
var atmosphere: Node2D
## Background life (stage_ambient.gd): the light of the holograms on the painting (additive actors
## on layer 0, so the actors in front cover it), sprites, lines and weather, then the other light.
var ambient_back_glow: Node2D
var ambient_layer: Node2D
var ambient_glow: Node2D
## On a depth stage the life sits on the far layer: drawn between that layer and the railing, with
## its weather on this layer in front of the floor, and its light drawn again into `life_light`, a
## half-size buffer of the screen above the floor that the floor reflects (stage_floor.gdshader).
var ambient_weather: Node2D
var life_light: SubViewport
var life_canvas: Node2D
## The screen area life_light covers (unshaken); the floor reflects the rows above the railing.
const LIFE_RECT := Rect2(0, 0, 1280, 544)
var particles: Array[Dictionary] = []
var glow: GradientTexture2D

func _ready() -> void:
	_rebuild_layers()
	var light := Gradient.new()
	light.colors = PackedColorArray([Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	light.offsets = PackedFloat32Array([0, 0.35, 1])
	glow = GradientTexture2D.new()
	glow.gradient = light
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1, 0.5)
	glow.width = 128
	glow.height = 128
	# Background life sits on the painting, under the atmosphere and the fighters.
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ambient_back_glow = Node2D.new()
	ambient_back_glow.name = "AmbientBackGlow"
	ambient_back_glow.z_index = 1
	ambient_back_glow.material = additive
	ambient_back_glow.draw.connect(_draw_ambient_back_glow)
	add_child(ambient_back_glow)
	ambient_layer = Node2D.new()
	ambient_layer.name = "Ambient"
	ambient_layer.z_index = 1
	ambient_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ambient_layer.draw.connect(_draw_ambient)
	add_child(ambient_layer)
	ambient_glow = Node2D.new()
	ambient_glow.name = "AmbientGlow"
	ambient_glow.z_index = 1
	ambient_glow.material = additive
	ambient_glow.draw.connect(_draw_ambient_glow)
	add_child(ambient_glow)
	ambient_weather = Node2D.new()
	ambient_weather.name = "AmbientWeather"
	ambient_weather.z_index = 1
	ambient_weather.draw.connect(_draw_ambient_weather)
	add_child(ambient_weather)
	atmosphere = Node2D.new()
	# Keep atmosphere above newly rebuilt tiles, but below fighters and their shadows.
	atmosphere.z_index = 1
	atmosphere.draw.connect(_draw_atmosphere)
	add_child(atmosphere)
	var rng := RandomNumberGenerator.new()
	rng.seed = 709
	for i in range(30):
		particles.append({"x": rng.randf_range(0, 1280), "y": rng.randf_range(30, 720), "speed": rng.randf_range(9, 23), "phase": rng.randf_range(0, TAU), "size": rng.randf_range(1.2, 3)})
	_place_life()

func _process(delta: float) -> void:
	delta *= playback_speed
	if freeze:
		return
	time += delta
	sync_camera()
	atmosphere.queue_redraw()

func _draw_atmosphere() -> void:
	if visual == null or visual.atmosphere_preset in ["", "ambient"]:
		return
	if visual.atmosphere_preset == "spider_forest":
		_draw_forest()
		return
	var daylight: bool = visual.atmosphere_preset == "daylight"
	for index in range(12 if daylight else particles.size()):
		var particle: Dictionary = particles[index]
		var x: float = fposmod(particle.x + time * particle.speed, 1320) - 20
		var y: float = fposmod(particle.y + time * particle.speed * 0.24, 750) - 15
		var angle: float = sin(time * 0.7 + particle.phase)
		atmosphere.draw_set_transform(Vector2(x, y), angle * 2)
		atmosphere.draw_colored_polygon(PackedVector2Array([Vector2(-particle.size, 0), Vector2(0, -particle.size * 0.55), Vector2(particle.size, 0), Vector2(0, particle.size * 0.65)]), Color(1.0, 0.92, 0.72, 0.10) if daylight else Color(1.0, 0.73, 0.37, 0.13 + (angle + 1) * 0.08))
	atmosphere.draw_set_transform(Vector2.ZERO)
	# Three low-opacity soft bands; no expensive full-screen postprocessing. The castle's haze is
	# lantern-lit, so its bands are warm.
	var band := Color(0.52, 0.62, 0.85, 0.085)
	if daylight:
		band = Color(1.0, 0.93, 0.77, 0.025)
	elif visual.atmosphere_preset == "dust":
		band = Color(1.0, 0.74, 0.46, 0.06)
	for i in range(3):
		var drift := sin(time * 0.06 + i * 2.1) * 112
		atmosphere.draw_texture_rect(glow, Rect2(-140 + i * 502 + drift, 482 + i % 2 * 61, 802, 134), false, band)

func _draw_forest() -> void:
	for i in range(6):
		var center := panorama_point(Vector2(0.08 + i * 0.17, 0.69))
		center += Vector2(sin(time * 0.09 + i * 1.6) * 90.0, sin(time * 0.12 + i) * 8.0)
		atmosphere.draw_texture_rect(glow, Rect2(center - Vector2(300,35), Vector2(600,70)), false, Color(0.43, 0.65, 0.78, 0.13))
	for i in range(18):
		var particle: Dictionary = particles[i]
		var age := fposmod(time / (16.0 + i * 0.7) + particle.phase / TAU, 1.0)
		var point := panorama_point(Vector2((i + 0.5) / 18.0, 0.18 + age * 0.52))
		point += Vector2(sin(time * 0.6 + particle.phase) * 19.0 + age * 50.0, 0)
		atmosphere.draw_set_transform(point, sin(time * 0.8 + i) * 1.5)
		atmosphere.draw_colored_polygon(PackedVector2Array([Vector2(-3,0),Vector2(0,-1.3),Vector2(3,0),Vector2(0,1.3)]), Color(0.43,0.54,0.48,sin(age * PI) * 0.4))
	atmosphere.draw_set_transform(Vector2.ZERO)
	# The glints on the silk run along the painted strands (ambient.json movers), not here.

func _panorama_origin() -> Vector2:
	var center: float = Arena.CENTER if menu_mode or camera == null else camera.center_x
	var shake: Vector2 = Vector2.ZERO if menu_mode or camera == null else camera.shake
	return Vector2(640 - visual.render_size.x * 0.5 - (center - Arena.CENTER) * Arena.ZOOM, visual.origin_y) + shake

func panorama_point(uv: Vector2) -> Vector2:
	return _panorama_origin() + uv * visual.render_size

func draw_foreground(_canvas: Node2D) -> void:
	pass

## A depth stage's camera offset on the fighters' row (0 in menus) and the camera shake.
func _depth_offset() -> float:
	return 0.0 if menu_mode or camera == null else (camera.center_x - Arena.CENTER) * Arena.ZOOM

func _shake() -> Vector2:
	return Vector2.ZERO if menu_mode or camera == null else camera.shake

func sync_camera() -> void:
	if visual == null:
		return
	if depth != null:
		depth.sync(_depth_offset(), _shake())
		depth.animate(time)
	else:
		for i in range(layers.size()):
			layers[i].position = _panorama_origin() + visual.tile_origins[i] * visual.render_size / visual.canvas_size
	if atmosphere != null:
		atmosphere.queue_redraw()
	_refresh_ambient()

## Recomputes the background life for the current clock and camera (also while frozen, so a
## camera move during hit-stop keeps it registered to the painting).
func _refresh_ambient() -> void:
	if ambient_layer == null:
		return
	var life: RefCounted = visual.ambient if visual != null else null
	if life != null:
		# On a depth stage the life is placed on the far layer, which moves at its own speed.
		life.frame(time, depth.layer_position(0, _depth_offset()) + _shake() if depth != null else _panorama_origin())
	ambient_back_glow.queue_redraw()
	ambient_layer.queue_redraw()
	ambient_glow.queue_redraw()
	if ambient_weather != null:
		ambient_weather.queue_redraw()
	if life_canvas != null:
		# The buffer is of the unshaken screen, as the floor's reflection is.
		life_canvas.position = -_shake() * life_canvas.scale
		life_canvas.queue_redraw()

func _draw_ambient_back_glow() -> void:
	if visual != null and visual.ambient != null:
		visual.ambient.draw_back_glow(ambient_back_glow, glow)

func _draw_ambient() -> void:
	if visual != null and visual.ambient != null:
		visual.ambient.draw(ambient_layer, glow)

func _draw_ambient_glow() -> void:
	if visual != null and visual.ambient != null:
		visual.ambient.draw_glow(ambient_glow, glow)

func _draw_ambient_weather() -> void:
	if visual != null and visual.ambient != null and visual.ambient.separate_weather:
		visual.ambient.draw_weather(ambient_weather, glow)

func _draw_life_light() -> void:
	if visual != null and visual.ambient != null:
		visual.ambient.draw_back_glow(life_canvas, glow)
		visual.ambient.draw_glow(life_canvas, glow)

## Puts the background life where the stage needs it: over a panorama (z above the tiles), or on a
## depth stage's far layer (between it and the railing, by tree order) with its weather in front of
## the floor and its light reflected by the floor.
func _place_life() -> void:
	if ambient_layer == null:
		return
	if life_light != null:
		remove_child(life_light)
		life_light.queue_free()
		life_light = null
		life_canvas = null
	var layered: bool = depth != null
	for node in [ambient_back_glow, ambient_layer, ambient_glow]:
		node.z_index = 0 if layered else 1
	var life: RefCounted = visual.ambient if visual != null else null
	if life != null:
		life.separate_weather = layered
	if not layered:
		# A depth stage before this one left the life after the atmosphere: back under it.
		for node in [ambient_back_glow, ambient_layer, ambient_glow, ambient_weather, atmosphere]:
			move_child(node, -1)
		return
	# Tree order decides among the scenery (all z 0): the far layer, its life, then the railing and
	# the floor, which go to the end after the life.
	for node in [ambient_back_glow, ambient_layer, ambient_glow]:
		move_child(node, -1)
	for i in range(1, depth.nodes.size()):
		move_child(depth.nodes[i], -1)
	if life == null:
		depth.reflect_life(null, LIFE_RECT)
		return
	life_light = SubViewport.new()
	life_light.name = "LifeLight"
	life_light.size = Vector2i(LIFE_RECT.size * 0.5)
	life_light.transparent_bg = true
	life_light.disable_3d = true
	life_light.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	life_canvas = Node2D.new()
	life_canvas.scale = Vector2(0.5, 0.5)
	life_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	life_canvas.material = ambient_glow.material
	life_canvas.draw.connect(_draw_life_light)
	life_light.add_child(life_canvas)
	add_child(life_light)
	depth.reflect_life(life_light.get_texture(), LIFE_RECT)

func set_visual(next: Resource) -> void:
	visual = next
	time = 0
	freeze = false
	playback_speed = 1.0
	_rebuild_layers()
	_place_life()
	sync_camera()

func _rebuild_layers() -> void:
	for layer in layers:
		remove_child(layer)
		layer.queue_free()
	layers.clear()
	if depth != null:
		# The sprites left with `layers` above; the floor is still here.
		remove_child(depth.ground)
		depth.ground.queue_free()
		depth = null
	if visual != null and not visual.depth.is_empty() and visual.art_ready:
		depth = Depth.new(visual)
		for node: Node2D in depth.nodes:
			add_child(node)
		layers.assign(depth.sprites)
		return
	for i in range(visual.layers.size()):
		var layer := Sprite2D.new()
		layer.centered = false
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if visual != null and i < visual.layers.size():
			layer.texture = visual.layers[i]
		if layer.texture != null:
			layer.scale = visual.render_size / visual.canvas_size
		layer.position = Vector2(640 - visual.render_size.x * 0.5, visual.origin_y) + visual.tile_origins[i] * visual.render_size / visual.canvas_size
		add_child(layer)
		layers.append(layer)
