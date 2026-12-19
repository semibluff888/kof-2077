extends RefCounted
const GroundImpact = preload("res://scripts/presentation/vfx/ground_impact.gd")
const Pool = preload("res://scripts/presentation/vfx/vfx_pool.gd")
const Arena = preload("res://scripts/arena_rules.gd")
## Rock chunks (4 x 4 cells), the sheet every other kit's debris uses.
const ROCKS := "res://art/effects/akaza/rocks.png"
## Canvases, as GroundImpact draws them.
const FLOOR := GroundImpact.FLOOR
const SIGIL := GroundImpact.SIGIL
const FRONT := GroundImpact.FRONT
## Neutral stone and dust, so the break reads on the sand, the wood and the stone of
## every stage.
const ROCK := Color(0.36, 0.35, 0.34)
const ROCK_LIGHT := Color(0.62, 0.6, 0.56)
const DUST := Color(0.58, 0.55, 0.5)
## Seconds the slabs take to tip up out of the floor and sink back.
const ERUPTION := 0.5

var ground := GroundImpact.new()
var rocks: Texture2D
var puff: Texture2D
## Rock chunks thrown up from the break.
var debris := Pool.new(4, 4, 90)
## Dust rolling out along the floor.
var dust := Pool.new(1, 1, 90)
## {at, radius, age, life, seed, glow, glow_time, slabs}
var craters: Array[Dictionary] = []

func _init() -> void:
	rocks = load(ROCKS) if ResourceLoader.exists(ROCKS) else null
	puff = _soft_puff()
	debris.fade_in = 0.0
	debris.fade_out = 0.3
	dust.fade_in = 0.15
	dust.fade_out = 0.6

## Whether the textures loaded (tests).
func ready() -> bool:
	return rocks != null and ground.ready()

## The floor breaks under `at` (world; only its x is used, the break sits on the floor).
## `radius`: crater radius in local units; `life`: seconds until its last crack fades;
## `glow`: the light through the cracks (alpha 0 for none) for `glow_time` seconds;
## `slabs`: how many slabs tip up out of the floor (0 for none, as for a throw);
## `scale` grows the chunks and the dust.
func strike(at: Vector2, radius: float, life: float, seed: int, glow: Color = Color(0, 0, 0, 0), glow_time: float = 0.0,
		slabs: int = 0, scale: float = 1.0) -> void:
	var floor_at := Vector2(at.x, Arena.FLOOR_Y)
	craters.append({"at": floor_at, "radius": radius, "age": 0.0, "life": life, "seed": seed, "glow": glow, "glow_time": glow_time,
		"slabs": slabs})
	for n in range(int(4 + radius / 4.0)):
		var direction := (Vector2(rand(seed, n) * 2.0 - 1.0, -lerpf(0.5, 1.0, rand(seed, n + 10)))).normalized()
		var tint := ROCK.lerp(ROCK_LIGHT, 0.4 * rand(seed, n + 15))
		debris.spawn(floor_at + Vector2((rand(seed, n + 5) - 0.5) * radius * 0.8, -2.0), direction * lerpf(90.0, 230.0, rand(seed, n + 20)),
			lerpf(0.45, 0.8, rand(seed, n + 30)), lerpf(4.5, 9.0, rand(seed, n + 40)) * scale, int(rand(seed, n + 70) * 16.0), tint, 420.0, 0.4,
			rand(seed, n + 50) * TAU, rand(seed, n + 60) * 14.0 - 7.0)
	for n in range(int(4 + radius / 5.0)):
		var side := rand(seed, n + 100) * 2.0 - 1.0
		var velocity := Vector2(side * 60.0, -lerpf(6.0, 26.0, rand(seed, n + 110))) * lerpf(0.5, 1.0, rand(seed, n + 120))
		dust.spawn(floor_at + Vector2(side * 6.0, -2.0), velocity, lerpf(0.4, 0.65, rand(seed, n + 130)), lerpf(10.0, 18.0, rand(seed, n + 140)) * scale, 0,
			Color(DUST, lerpf(0.3, 0.5, rand(seed, n + 150))), -10.0, 2.6, 0.0, 0.0, 2.2)

func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	debris.advance(delta)
	dust.advance(delta)
	for crater: Dictionary in craters:
		crater.age += delta
	craters = craters.filter(func(c: Dictionary) -> bool: return c.age < c.life)

func clear() -> void:
	debris.clear()
	dust.clear()
	craters.clear()

## Anything still showing (tests).
func busy() -> bool:
	return not craters.is_empty() or debris.count() > 0 or dust.count() > 0

## One canvas (FLOOR, SIGIL or FRONT); `camera` maps world points onto the canvas.
func draw(canvas: Node2D, layer: int, camera: RefCounted) -> void:
	if camera == null:
		return
	for crater: Dictionary in craters:
		var base := Transform2D(0.0, Vector2.ONE * camera.zoom, 0.0, camera.point(crater.at))
		canvas.draw_set_transform_matrix(base)
		var glow: Color = crater.glow
		var style := {"rocks": rocks, "rock": ROCK, "rock_lit": ROCK_LIGHT.lerp(Color(glow, 1.0), 0.6) if glow.a > 0.0 else ROCK_LIGHT,
			"glow": glow, "glow_time": crater.glow_time}
		var age: float = crater.age
		ground.crater(canvas, layer, base, Vector2.ZERO, float(crater.radius), age, float(crater.life), int(crater.seed), style)
		if int(crater.slabs) > 0 and layer != SIGIL:
			var rise := 1.0 - pow(1.0 - clampf(age / (ERUPTION * 0.14), 0.0, 1.0), 3.0)
			var sink := 1.0 - smoothstep(ERUPTION * 0.55, ERUPTION, age)
			_rubble(canvas, layer, base, float(crater.radius) * 1.2, rise * sink, int(crater.seed) + 7, int(crater.slabs))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	if layer == FRONT:
		var to_screen := Callable(camera, "point")
		dust.draw(canvas, puff, to_screen, camera.zoom)
		debris.draw(canvas, rocks, to_screen, camera.zoom)

## Broken slabs of stone tipping up out of the floor round the blow and sinking back
## (`grow` 0..1..0): the back row under the fighters (FLOOR), the front row over them.
## They fade as they sink: squashed flat at full strength they read as black lozenges.
func _rubble(canvas: Node2D, layer: int, base: Transform2D, size: float, grow: float, seed: int, count: int) -> void:
	if grow <= 0.01 or rocks == null:
		return
	var cell := rocks.get_width() / 4.0
	for n in range(count):
		var back := n % 2 == 0
		if back != (layer == FLOOR):
			continue
		var u := (n + 0.5) / count
		var x := lerpf(-size, size, u) + (rand(seed, n + 5) - 0.5) * size * 0.2
		var w := size * lerpf(0.55, 0.85, rand(seed, n + 10)) * (1.0 - 0.4 * absf(u - 0.5) * 2.0)
		var h := w * lerpf(0.7, 1.05, rand(seed, n + 20))
		var lean := (u - 0.5) * 1.3 + (rand(seed, n + 30) - 0.5) * 0.5
		var lift := h * lerpf(0.15, 0.55, rand(seed, n + 40)) * grow
		var pivot := Vector2(x, (-1.0 if back else 2.0) - lift)
		var tile := int(rand(seed, n + 50) * 16.0)
		var region := Rect2(float(tile % 4) * cell, float(tile / 4) * cell, cell, cell)
		var tint := ROCK.lerp(ROCK_LIGHT, 0.5 if back else 0.25).darkened(0.15 * rand(seed, n + 60))
		canvas.draw_set_transform_matrix(base * Transform2D(lean * grow, Vector2(1.0, grow), 0.0, pivot))
		canvas.draw_texture_rect_region(rocks, Rect2(-w * 0.5, -h * 0.85, w, h), region, Color(tint, smoothstep(0.0, 0.45, grow)))
	canvas.draw_set_transform_matrix(base)

## A soft round puff for the dust.
static func _soft_puff() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var d := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 30.0
			var alpha := clampf(1.0 - d, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha * alpha * (3.0 - 2.0 * alpha)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## Deterministic 0..1 noise (the same hash as the rebuilt effects).
static func rand(seed: int, n: int) -> float:
	return GroundImpact.rand(seed, n)
