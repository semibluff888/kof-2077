extends RefCounted
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const ART := "res://art/effects/ground/"
## Layer ids: the same enum in akaza/, nezuko/ and inosuke/kit.gd.
enum {FLOOR, SIGIL, GLOW, FRONT, LIGHT}
const FLOOR_SQUASH := 0.26
## A texture cell spans -2r..2r across and -0.5r..0.5r down (r = crater radius).
const SPAN := Vector2(4.0, 1.0)
## Size at the moment of impact, and seconds to burst open to full size.
const OPEN_FROM := 0.6
const OPEN := 0.07
## Fractions of the crater's life over which the dent, then the cracks fade.
const DENT_FADE := Vector2(0.45, 0.85)
const CRACK_FADE := Vector2(0.6, 1.0)
## Seconds the rim slabs take to tip up, and how far they then settle back.
const POP := 0.08
const SETTLE := 0.3
## Freshly broken stone is paler than the debris flying off (the kits' ROCK tints
## alone read as black blots on the pale courtyard sand).
const BROKEN := Color(0.78, 0.76, 0.73)

var floor_art: Texture2D
var cracks_art: Texture2D
var glow_art: Texture2D
var trench_art: Texture2D

func _init() -> void:
	floor_art = _load("crater-floor")
	cracks_art = _load("crater-cracks")
	glow_art = _load("crater-glow")
	trench_art = _load("trench-strip")

static func _load(id: String) -> Texture2D:
	var path := ART + id + ".png"
	return load(path) if ResourceLoader.exists(path) else null

## Whether every texture loaded (tests).
func ready() -> bool:
	return floor_art != null and cracks_art != null and glow_art != null and trench_art != null

## Scale of a crater `age` seconds after the blow (bursts open within OPEN).
static func opening(age: float) -> float:
	var t := clampf(age / OPEN, 0.0, 1.0)
	return lerpf(OPEN_FROM, 1.0, 1.0 - pow(1.0 - t, 3.0))

## A crater of radius `radius` (local units) at `at` (local, y = floor), `age`
## seconds into its `life`. `base` is the canvas transform of the local frame.
## `style`: "rocks" (Texture2D, 4 x 4 cells), "rock" and "rock_lit" (slab tints),
## "glow" (Color; alpha 0 = no light) and "glow_time" (seconds the light lasts).
## FLOOR: dent, cracks, the far half of the rim slabs and the pebbles; SIGIL: the
## light through the cracks; FRONT: the near half of the rim slabs.
func crater(canvas: Node2D, layer: int, base: Transform2D, at: Vector2, radius: float, age: float, life: float, seed: int, style: Dictionary) -> void:
	if life <= 0.0 or radius <= 0.0:
		return
	var k := clampf(age / life, 0.0, 1.0)
	var dent := 1.0 - smoothstep(DENT_FADE.x, DENT_FADE.y, k)
	var crack := 1.0 - smoothstep(CRACK_FADE.x, CRACK_FADE.y, k)
	if crack <= 0.01:
		return
	var grow := opening(age)
	var glow_time: float = style.get("glow_time", 0.0)
	var light := 0.0
	if glow_time > 0.0:
		light = 1.0 - smoothstep(0.0, glow_time, age)
	match layer:
		FLOOR:
			_decal(canvas, base, floor_art, at, radius * grow, seed, Color(1, 1, 1, dent))
			_decal(canvas, base, cracks_art, at, radius * grow, seed, Color(1, 1, 1, crack))
			_pebbles(canvas, base, at, radius, age, seed, style, crack)
			_slabs(canvas, base, at, radius * grow, age, seed, style, dent, light, true)
		SIGIL:
			var tint: Color = style.get("glow", Color(0, 0, 0, 0))
			if light > 0.01 and tint.a > 0.0:
				_decal(canvas, base, glow_art, at, radius * grow, seed, Color(tint, tint.a * light))
		FRONT:
			_slabs(canvas, base, at, radius * grow, age, seed, style, dent, light, false)
	canvas.draw_set_transform_matrix(base)

## Cracks alone, growing out round `at` (an attack charging into the floor), FLOOR layer.
func cracks(canvas: Node2D, base: Transform2D, at: Vector2, radius: float, alpha: float, seed: int) -> void:
	if alpha > 0.01 and radius > 0.5:
		_decal(canvas, base, cracks_art, at, radius, seed, Color(1, 1, 1, alpha))
		canvas.draw_set_transform_matrix(base)

## A furrow torn along the floor from `from_x` to `to_x` (local, y = floor), FLOOR layer.
func trench(canvas: Node2D, from_x: float, to_x: float, width: float, alpha: float, tint: Color = Color.WHITE) -> void:
	if trench_art == null or absf(to_x - from_x) < 4.0 or alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var colors := PackedColorArray()
	for n in range(12):
		points.append(Vector2(lerpf(from_x, to_x, n / 11.0), -0.5))
		widths.append(width)
		colors.append(Color(tint, tint.a * alpha))
	Ribbon.draw(canvas, points, widths, colors, trench_art)

## One cell of a 2 x 2 sheet (picked and mirrored by `seed`), centred on `at`.
func _decal(canvas: Node2D, base: Transform2D, texture: Texture2D, at: Vector2, radius: float, seed: int, tint: Color) -> void:
	if texture == null or tint.a <= 0.01:
		return
	var variant := absi(seed) % 4
	var cell := texture.get_size() * 0.5
	var region := Rect2(float(variant % 2) * cell.x, float(variant / 2) * cell.y, cell.x, cell.y)
	var flip := -1.0 if rand(seed, 7) < 0.5 else 1.0
	var size := SPAN * radius
	canvas.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(flip, 1.0), 0.0, at))
	canvas.draw_texture_rect_region(texture, Rect2(-size * 0.5, size), region, tint)

## Broken slabs of the rim, tipped up away from the blow: the far half (`back`)
## under the fighters, the near half over them. They pop up at once and settle
## back a little, then fade with the dent.
func _slabs(canvas: Node2D, base: Transform2D, at: Vector2, radius: float, age: float, seed: int, style: Dictionary, alpha: float, light: float, back: bool) -> void:
	var rocks: Texture2D = style.get("rocks")
	if rocks == null or alpha <= 0.01:
		return
	var cell := rocks.get_width() / 4.0
	var count := 6 + int(radius / 10.0)
	var pop := 1.0 - pow(1.0 - clampf(age / POP, 0.0, 1.0), 3.0)
	var stand := pop * (1.0 - SETTLE * smoothstep(POP, POP + 0.35, age))
	var rock: Color = style.get("rock", Color(0.35, 0.35, 0.38))
	var lit: Color = style.get("rock_lit", rock)
	for n in range(count):
		var a := TAU * (n + rand(seed, n + 300) * 0.6) / count
		if (sin(a) < 0.0) != back:
			continue
		var rim := Vector2(cos(a), sin(a) * FLOOR_SQUASH) * radius * lerpf(0.92, 1.08, rand(seed, n + 310))
		var w := radius * lerpf(0.24, 0.38, rand(seed, n + 320))
		var h := w * lerpf(0.45, 0.7, rand(seed, n + 330))
		# Leaning out, away from the middle of the blow.
		var lean := cos(a) * 0.55 + (rand(seed, n + 340) - 0.5) * 0.4
		var tile := int(rand(seed, n + 350) * 16.0)
		var region := Rect2(float(tile % 4) * cell, float(tile / 4) * cell, cell, cell)
		var tint := rock.lerp(BROKEN, 0.5).lerp(lit, 0.45 * light * rand(seed, n + 360)).darkened(0.15 * rand(seed, n + 370))
		canvas.draw_set_transform_matrix(base * Transform2D(lean * stand, Vector2(1.0, lerpf(0.3, 1.0, stand)), 0.0, at + rim))
		canvas.draw_texture_rect_region(rocks, Rect2(-w * 0.5, -h * 0.8, w, h), region, Color(tint, alpha))

## Small stones lying round the crater once the flying debris has come down.
func _pebbles(canvas: Node2D, base: Transform2D, at: Vector2, radius: float, age: float, seed: int, style: Dictionary, alpha: float) -> void:
	var rocks: Texture2D = style.get("rocks")
	if rocks == null:
		return
	var cell := rocks.get_width() / 4.0
	var rock: Color = style.get("rock", Color(0.35, 0.35, 0.38))
	for n in range(3 + int(radius / 12.0)):
		var land := lerpf(0.22, 0.42, rand(seed, n + 400))
		var shown := clampf((age - land) / 0.06, 0.0, 1.0) * alpha
		if shown <= 0.01:
			continue
		var a := rand(seed, n + 410) * TAU
		var spot := Vector2(cos(a), sin(a) * FLOOR_SQUASH) * radius * lerpf(1.15, 2.0, rand(seed, n + 420))
		var size := radius * lerpf(0.08, 0.15, rand(seed, n + 430))
		var tile := int(rand(seed, n + 440) * 16.0)
		var region := Rect2(float(tile % 4) * cell, float(tile / 4) * cell, cell, cell)
		canvas.draw_set_transform_matrix(base * Transform2D(rand(seed, n + 450) * TAU, Vector2(1.0, 0.7), 0.0, at + spot))
		canvas.draw_texture_rect_region(rocks, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), region, Color(rock.lerp(BROKEN, 0.3).darkened(0.15 * rand(seed, n + 460)), shown))

## Deterministic 0..1 noise (the same hash as the rebuilt effects).
static func rand(seed: int, n: int) -> float:
	var h := (seed * 73856093) ^ (n * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0
