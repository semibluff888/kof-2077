extends Node2D
## Lucy's 网络行者 effects: the monowire out of her wrist (a hair-thin white core in an
## iridescent glow from cyan at her hand to magenta at its head), lavender-silver crescents
## under her kicks, electric sparks and hexagonal glitch shards where she strikes, the hack's
## data pulses and glitched victims, the full moon of 月面之约, holographic hex rings, and
## 网络行者·深潜 (vfx/lucy/deep_dive.gd). Her optical camouflage (214 / j.214) is drawn by
## FighterView (camo_cloak.gd, camo.gdshader); its techniques add the shimmer and the reveal.
## Each technique lives in vfx/lucy/; this node owns the layers, particle pools, contact
## bursts, the wire's head in flight and the shared drawing helpers. Shapes follow the move
## clock; particles are emitted from `consume`, which runs after every combat step; particles
## and bursts advance only with the presentation time EffectsView passes in, so hitstop, super
## freeze, pause and KO freezes hold the whole picture. Combat state is only read.
const Kit = preload("res://scripts/presentation/vfx/lucy/kit.gd")
const Wire = preload("res://scripts/presentation/vfx/lucy/wire.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const Pool = preload("res://scripts/presentation/vfx/vfx_pool.gd")
const Arena = preload("res://scripts/arena_rules.gd")
const HandTrack = preload("res://scripts/presentation/vfx/hand_track.gd")
const CamoCloak = preload("res://scripts/presentation/camo_cloak.gd")
const DeepDive = preload("res://scripts/presentation/vfx/lucy/deep_dive.gd")
const SILHOUETTE_SHADER = preload("res://scripts/presentation/vfx/shaders/silhouette_add.gdshader")
const ART := "res://art/effects/lucy/"
const TRACKS := "res://art/characters/lucy/"
## Rows of wire-strip, data-strip and kick-strip: 3 variants, then the same 3 for 深潜.
const VARIANTS := 3
const STRIP_ROWS := 6.0
## Share of a wire-strip row cut off at both edges: the white core and the inner glow.
const WIRE_CORE := 0.26
## The wire: width of its colour (FRONT), its white core (LIGHT) and its soft glow (GLOW), local
## units (1 unit is 3 screen pixels at the default zoom), and how strong each pass is.
const WIRE_WIDTH := 1.5
const WIRE_CORE_WIDTH := 0.42
const WIRE_GLOW_WIDTH := 4.0
const WIRE_SOLID := 0.8
const WIRE_LIGHT := 0.75
const WIRE_GLOW := 0.2
const KICK_SOLID := 0.6
const KICK_GLOW := 0.18
const LIGHT_SHARE := 0.1
## Trail profile (as Yor's and Nezuko's): where the swell peaks, how full, the fullest width
## against the path's `thick`, how many `thick` a trail must show before it is that wide, and
## where along its erosion it starts to lose strength.
const TAPER_BIAS := 1.5
const TAPER_FULLNESS := 0.8
const TRAIL_PEAK := 0.85
const TRAIL_SLIM := 3.0
const TRAIL_FADE := 0.35
## The MAX's night over the stage at full strength.
const WASH := 0.62
const ZAP_LIGHT := 0.72
const MOON_TINT := Color(0.8, 0.81, 0.95, 0.92)
const MOON_GLOW := 0.16
const TECHNIQUES := {
	"lash": preload("res://scripts/presentation/vfx/lucy/lash.gd"),
	"kick": preload("res://scripts/presentation/vfx/lucy/kick.gd"),
	"chain": preload("res://scripts/presentation/vfx/lucy/chain.gd"),
	"heel": preload("res://scripts/presentation/vfx/lucy/heel.gd"),
	"floor_lash": preload("res://scripts/presentation/vfx/lucy/floor_lash.gd"),
	"lance": preload("res://scripts/presentation/vfx/lucy/lance.gd"),
	"rising_moon": preload("res://scripts/presentation/vfx/lucy/rising_moon.gd"),
	"camo": preload("res://scripts/presentation/vfx/lucy/camo.gd"),
	"camo_dive": preload("res://scripts/presentation/vfx/lucy/camo_dive.gd"),
	"overload": preload("res://scripts/presentation/vfx/lucy/overload.gd"),
	"moon_promise": preload("res://scripts/presentation/vfx/lucy/moon_promise.gd"),
	"bind": preload("res://scripts/presentation/vfx/lucy/bind.gd"),
}
## Every Lucy move and the technique drawing it.
const MOVES := {
	"lucy_5A": "lash", "lucy_2A": "lash", "lucy_jA": "lash", "lucy_5C": "lash", "lucy_2C": "lash", "lucy_jC": "lash",
	"lucy_5B": "kick", "lucy_2B": "kick", "lucy_jB": "kick", "lucy_5D": "kick", "lucy_2D": "kick", "lucy_jD": "kick",
	"lucy_5AA": "chain", "lucy_5AAC": "chain",
	"lucy_6B": "heel",
	"lucy_3C": "floor_lash",
	"lucy_236A": "lance", "lucy_236C": "lance", "lucy_j236A": "lance", "lucy_j236C": "lance",
	"lucy_623A": "rising_moon", "lucy_623C": "rising_moon",
	"lucy_214B": "camo", "lucy_214D": "camo",
	"lucy_j214B": "camo_dive", "lucy_j214D": "camo_dive",
	"lucy_super": "overload",
	"lucy_max": "moon_promise",
	"lucy_throw": "bind",
}
var combat: RefCounted
var camera: RefCounted
var actors: Array = []
var glow: Texture2D
## Kept for parity with the other rebuilt effects.
var cut_curves: Dictionary = {}
## Sub-tick reveal for smooth high refresh rates; captures and tests turn it off.
var interpolate: bool = true
var frac: float = 0.0
var time: float = 0.0
var dot: Texture2D
var blob: Texture2D
var wire_strip: Texture2D
var data_strip: Texture2D
var kick_strip: Texture2D
var spark_sheet: Texture2D
var shard_sheet: Texture2D
var hex_art: Texture2D
var moon_art: Texture2D
var band: GradientTexture2D
## Electric sparks (stretched along their flight).
var sparks := Pool.new(1, 1, 320)
## Hexagonal glitch shards (shards.png, 4 x 4).
var shards := Pool.new(4, 4, 160)
## Data motes: start-ups, the hack's upload, 深潜.
var motes := Pool.new(1, 1, 240)
## Dust along the floor.
var dust := Pool.new(1, 1, 120)
var bursts: Array[Dictionary] = []
var layers: Array[Node2D] = []
var techniques: Dictionary = {}
## 网络行者·深潜 and the round intro's scan.
var deep_dive: RefCounted
## The slot whose drawing scale `body_scale` reports while a technique runs.
var focus: int = -1
## Local-to-canvas transform of the shape being drawn.
var base := Transform2D.IDENTITY
var _ticks: Dictionary = {}
var _shots: Dictionary = {}

func _ready() -> void:
	dot = _dot_texture()
	blob = _blob_texture()
	wire_strip = load(ART + "wire-strip.png")
	data_strip = load(ART + "data-strip.png")
	kick_strip = load(ART + "kick-strip.png")
	spark_sheet = load(ART + "sparks.png")
	shard_sheet = load(ART + "shards.png")
	hex_art = load(ART + "hex-ring.png")
	moon_art = load(ART + "moon.png")
	var falloff := Gradient.new()
	falloff.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	falloff.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	band = GradientTexture2D.new()
	band.gradient = falloff
	band.fill_from = Vector2(0, 0)
	band.fill_to = Vector2(0, 1)
	band.width = 4
	band.height = 64
	sparks.fade_in = 0.0
	sparks.fade_out = 0.4
	shards.fade_in = 0.04
	shards.fade_out = 0.5
	motes.fade_in = 0.1
	motes.fade_out = 0.5
	dust.fade_in = 0.15
	dust.fade_out = 0.6
	for spec in [["LucyFloor", -9, "mix"], ["LucyAura", -9, "silhouette"], ["LucySigil", -9, "add"], ["LucyGlow", -1, "add"], ["LucyFront", 0, "mix"],
			["LucyLight", 0, "add"]]:
		layers.append(_layer(spec[0], spec[1], spec[2]))
	for key: String in TECHNIQUES:
		var technique: RefCounted = TECHNIQUES[key].new()
		technique.vfx = self
		techniques[key] = technique
	deep_dive = DeepDive.new()
	deep_dive.vfx = self

## A soft white dot (tinted per particle).
static func _dot_texture() -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length() / 14.0
			var alpha := clampf((1.0 - d) * 3.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha * alpha))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## A soft round puff for dust.
static func _blob_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var d := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 30.0
			var alpha := clampf(1.0 - d, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha * alpha * (3.0 - 2.0 * alpha)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _layer(id: String, z: int, blend_mode: String) -> Node2D:
	var node := Node2D.new()
	node.name = id
	node.z_index = z
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if blend_mode == "silhouette":
		var paint := ShaderMaterial.new()
		paint.shader = SILHOUETTE_SHADER
		node.material = paint
	else:
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if blend_mode == "add" else CanvasItemMaterial.BLEND_MODE_MIX
		node.material = blend
	node.draw.connect(_paint.bind(node, layers.size()))
	add_child(node)
	return node

func handles(move: Resource) -> bool:
	return move != null and MOVES.has(move.id)

func technique(move: Resource) -> RefCounted:
	return techniques[MOVES[move.id]]

func reset() -> void:
	for pool in [sparks, shards, motes, dust]:
		pool.clear()
	bursts.clear()
	_ticks.clear()
	_shots.clear()
	for each: RefCounted in techniques.values():
		each.reset()
	deep_dive.reset()
	time = 0.0
	redraw()

func redraw() -> void:
	for layer in layers:
		layer.queue_redraw()

# --- Simulation -------------------------------------------------------------------

func advance(delta: float) -> void:
	time += delta
	for pool in [sparks, shards, motes, dust]:
		pool.advance(delta)
	for burst: Dictionary in bursts:
		burst.age += delta
	bursts = bursts.filter(func(b: Dictionary) -> bool: return b.age < b.life)
	redraw()

func consume(events: Array) -> void:
	for f in combat.fighters:
		_emit_fighter(f)
	_track_shots(events)
	for each: RefCounted in techniques.values():
		each.linger(combat.fighters, actors)
	deep_dive.consume(events, combat.fighters, actors)
	for event: Dictionary in events:
		if event.type == "round_end":
			break
		if event.type == "throw" and event.has("attacker"):
			var thrower = combat.fighters[event.attacker]
			var throw_move: Resource = combat.definition(thrower).throw_move
			if handles(throw_move):
				focus = int(event.attacker)
				techniques.bind.release(event, thrower, awakened(event.attacker))
			continue
		if event.type not in ["hit", "block"] or not event.has("attacker"):
			continue
		var move: Resource = combat.moves.get(event.get("move", ""))
		if not handles(move):
			continue
		focus = int(event.attacker)
		technique(move).contact(event, move, combat.fighters[event.attacker], awakened(event.attacker))
	focus = -1
	redraw()

func _emit_fighter(f: RefCounted) -> void:
	if not handles(f.move) or not combat.presents_attack(f.slot) or f.slot >= actors.size():
		_ticks.erase(f.slot)
		return
	var last: Array = _ticks.get(f.slot, [-1, -1])
	var from: int = int(last[1]) + 1 if int(last[0]) == f.attack_instance else 0
	var drawing: RefCounted = technique(f.move)
	focus = f.slot
	for tick in range(from, f.move_frame + 1):
		drawing.emit(f, actors[f.slot], tick)
	focus = -1
	_ticks[f.slot] = [f.attack_instance, f.move_frame]

## Wire heads in flight (236 / j.236): a trail every tick they move, and an ending where one is
## spent or meets the floor (it vanishes there without a contact event).
func _track_shots(events: Array) -> void:
	var live := {}
	for p: Dictionary in combat.projectiles:
		var move: Resource = combat.moves.get(str(p.move))
		if not handles(move):
			continue
		var key := "%d:%d" % [int(p.owner), int(p.instance)]
		live[key] = {"x": float(p.x), "y": float(p.y), "vx": float(p.vx), "vy": float(p.get("vy", 0.0)), "move": str(p.move),
			"facing": int(p.facing), "owner": int(p.owner), "instance": int(p.instance), "life": int(p.life)}
		var seen: Dictionary = _shots.get(key, {})
		if seen.is_empty() or int(seen.life) != int(p.life):
			technique(move).emit_shot(live[key], awakened(int(p.owner)))
	for key: String in _shots:
		if live.has(key):
			continue
		var shot: Dictionary = _shots[key]
		var struck := events.any(func(e: Dictionary) -> bool: return e.type in ["hit", "block"] and int(e.get("instance", -1)) == int(shot.instance))
		technique(combat.moves[shot.move]).shot_ended(shot, awakened(int(shot.owner)), struck)
	_shots = live

## Wire heads in flight right now (tests).
func shots() -> int:
	return _shots.size()

## The live wire head of `slot`'s attack `instance`, or {}.
func shot_of(slot: int, instance: int) -> Dictionary:
	return _shots.get("%d:%d" % [slot, instance], {})

# --- Particle bursts --------------------------------------------------------------

## Electric sparks flung from `at` (world), stretched along their flight, cyan and magenta.
func spark_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, awakened_form: bool = false) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint: Color = (Kit.accent(awakened_form) if n % 2 == 0 else Kit.tone(awakened_form)).lerp(Kit.WHITE, 0.35 * rand(seed, n + 30))
		sparks.spawn(at, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.12, 0.26, rand(seed, n + 100)), lerpf(1.2, 2.2, rand(seed, n + 150)), 0, tint,
			160.0, 1.8, 0.0, 0.0, 0.6, 2.6)

## Hexagonal glitch shards flung from `at`, tumbling and fading.
func shard_burst(at: Vector2, count: int, bias: Vector2, speed: float, seed: int, awakened_form: bool, size: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias).normalized()
		var tint := Color(1, 1, 1, lerpf(0.7, 1.0, rand(seed, n + 5)))
		if awakened_form:
			tint = Color(1.0, 0.75, 0.95, tint.a)
		shards.spawn(at + direction * 2.0, direction * speed * lerpf(0.35, 1.0, rand(seed, n + 20)), lerpf(0.3, 0.55, rand(seed, n + 40)),
			lerpf(3.0, 6.0, rand(seed, n + 50)) * size, int(rand(seed, n + 80) * 16.0), tint, 40.0, 2.2, rand(seed, n + 60) * TAU, rand(seed, n + 70) * 8.0 - 4.0, 0.7)

## Data motes drifting off `at`, leaning `bias`.
func mote_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, awakened_form: bool) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint: Color = Kit.iris(awakened_form, rand(seed, n + 20)).lerp(Kit.WHITE, 0.3)
		motes.spawn(at + direction * 3.0, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.25, 0.5, rand(seed, n + 100)), lerpf(0.9, 1.8, rand(seed, n + 150)), 0,
			tint, -20.0, 2.4, 0.0, 0.0, 0.4)

## Dust rolling out along the floor from `at`, leaning `bias.x`.
func dust_burst(at: Vector2, count: int, bias: Vector2, seed: int, size: float = 1.0) -> void:
	for n in range(count):
		var side := rand(seed, n) * 2.0 - 1.0
		var velocity := Vector2(side * 60.0 + bias.x * 90.0, -lerpf(6.0, 26.0, rand(seed, n + 10)) + bias.y * 40.0) * lerpf(0.5, 1.0, rand(seed, n + 20))
		dust.spawn(at + Vector2(side * 6.0, -2.0), velocity, lerpf(0.4, 0.65, rand(seed, n + 30)), lerpf(10.0, 18.0, rand(seed, n + 40)) * size, 0,
			Color(Kit.DUST, lerpf(0.3, 0.5, rand(seed, n + 50))), -10.0, 2.6, 0.0, 0.0, 2.2)

## A holographic hex ring opening on the floor round `at` (world, on the floor) from `from` to
## `to` units across over `life` seconds.
func hex_pulse(at: Vector2, from: float, to: float, life: float, alpha: float, awakened_form: bool) -> void:
	bursts.append({"kind": "hexring", "at": at, "age": 0.0, "life": life, "size": from, "to": to, "alpha": alpha, "facing": 1.0, "seed": 0, "awake": awakened_form})

## Contact: an electric spark (sparks.png) whose first frame is already full size (hitstop
## holds it there), a thin ring, sparks and a few glitch shards; heavy blows add a wider ring,
## specials data rays. A guarded blow flashes small and pale, its sparks glance back. `scale`
## grows everything (light 0.5, heavy 0.75, special 1, supers more).
func strike(event: Dictionary, attacker: RefCounted, scale: float, awakened_form: bool, rays_too: bool = false) -> void:
	var at: Vector2 = event.position
	var facing := float(attacker.facing)
	var seed: int = attacker.attack_instance * 977 + int(event.get("segment", 0)) * 31 + attacker.slot * 13
	if event.type == "block":
		bursts.append({"kind": "zap", "at": at, "age": 0.0, "life": 0.1, "size": 16.0, "facing": facing, "seed": seed, "awake": awakened_form, "pale": true})
		bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.16, "size": 10.0, "squash": 1.4, "facing": facing, "seed": seed, "awake": awakened_form})
		spark_burst(at, 7, Vector2(-facing, -0.6), 70.0, 160.0, seed, awakened_form)
		shard_burst(at, 2, Vector2(-facing, -0.5), 70.0, seed + 7, awakened_form, 0.8)
		return
	bursts.append({"kind": "zap", "at": at, "age": 0.0, "life": 0.13 + 0.05 * minf(scale, 1.5), "size": 18.0 + 17.0 * minf(scale, 1.4), "facing": facing, "seed": seed,
		"awake": awakened_form})
	bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.17, "size": 9.0 + 10.0 * scale, "squash": 1.5, "facing": facing, "seed": seed + 1, "awake": awakened_form})
	spark_burst(at, int(6 + 10 * scale), Vector2(facing, -0.3), 90.0, 230.0, seed, awakened_form)
	shard_burst(at, int(2 + 4 * scale), Vector2(facing * 0.8, -0.5), 80.0 + 50.0 * scale, seed + 5, awakened_form, 0.8 + 0.3 * minf(scale, 1.2))
	if scale >= 0.75:
		bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.22, "size": 16.0 + 13.0 * scale, "squash": 0.95, "facing": facing, "seed": seed + 4,
			"awake": awakened_form})
	if scale >= 1.0 or rays_too:
		bursts.append({"kind": "rays", "at": at, "age": 0.0, "life": 0.2, "size": 56.0 * scale, "facing": facing, "seed": seed + 2, "awake": awakened_form})

## A glitch on a fighter's drawing for `life` seconds (the hack's victim, 深潜's own flickers).
func glitch_burst(slot: int, life: float, strength: float, seed: int, awakened_form: bool) -> void:
	bursts.append({"kind": "glitch", "at": Vector2.ZERO, "slot": slot, "age": 0.0, "life": life, "size": strength, "facing": 1.0, "seed": seed, "awake": awakened_form})

# --- Drawing ---------------------------------------------------------------------

func _paint(canvas: Node2D, layer: int) -> void:
	if camera == null or combat == null:
		return
	if combat.phase in ["intro", "fight", "round_end"]:
		deep_dive.draw_all(canvas, layer, combat.fighters, actors)
	if combat.phase in ["fight", "round_end"]:
		for f in combat.fighters:
			if handles(f.move) and combat.presents_attack(f.slot) and f.slot < actors.size():
				focus = f.slot
				set_base(canvas, frame_transform(f.x, f.y, f.facing))
				technique(f.move).draw(canvas, layer, f, actors[f.slot])
		for p: Dictionary in combat.projectiles:
			var move: Resource = combat.moves.get(str(p.move))
			if handles(move):
				focus = int(p.owner)
				var x: float = float(p.x) + float(p.vx) * frac
				var y: float = float(p.y) + float(p.get("vy", 0.0)) * frac
				set_base(canvas, frame_transform(x, y, float(p.facing)))
				technique(move).draw_shot(canvas, layer, p, awakened(int(p.owner)))
		focus = -1
		for each: RefCounted in techniques.values():
			each.draw_lingering(canvas, layer)
	for burst: Dictionary in bursts:
		_draw_burst(canvas, layer, burst)
	canvas.draw_set_transform(Vector2.ZERO)
	var to_screen := Callable(camera, "point")
	match layer:
		Kit.FRONT:
			dust.draw(canvas, blob, to_screen, camera.zoom)
		Kit.LIGHT:
			sparks.draw(canvas, dot, to_screen, camera.zoom)
			shards.draw(canvas, shard_sheet, to_screen, camera.zoom)
			motes.draw(canvas, dot, to_screen, camera.zoom, 0.9)

func _draw_burst(canvas: Node2D, layer: int, burst: Dictionary) -> void:
	var k: float = burst.age / burst.life
	var scale: float = float(burst.get("scale", 1.0))
	set_base(canvas, Transform2D(0.0, Vector2(camera.zoom * float(burst.facing) * scale, camera.zoom * scale), 0.0, camera.point(burst.at)))
	var seed: int = burst.seed
	var awake: bool = burst.get("awake", false)
	match burst.kind:
		"zap":
			zap(canvas, layer, Vector2.ZERO, float(burst.size) * (0.85 + 0.3 * k), 1.0 - smoothstep(0.3, 1.0, k), seed, awake, burst.get("pale", false))
		"ring":
			var grow := 1.0 - pow(1.0 - k, 2.0)
			var radius: float = float(burst.size) * (0.6 + 0.8 * grow)
			ring(canvas, layer, Vector2.ZERO, Vector2(radius, radius * float(burst.squash) * 0.62), 0.0, 1.0 - k, 1.6, awake)
		"rays":
			if layer == Kit.LIGHT:
				rays(canvas, Vector2.ZERO, seed, 9, float(burst.size) * (0.55 + 0.35 * k), 0.7 * (1.0 - k), Kit.tone(awake))
		"hexring":
			var open := 1.0 - pow(1.0 - k, 2.5)
			hex_ring(canvas, layer, Vector2.ZERO, lerpf(float(burst.size), float(burst.to), open), float(burst.alpha) * (1.0 - smoothstep(0.45, 1.0, k)), awake)
		"glitch":
			if layer == Kit.LIGHT:
				var slot: int = burst.slot
				if slot < combat.fighters.size() and slot < actors.size() and actors[slot] != null:
					glitch(canvas, combat.fighters[slot], actors[slot], float(burst.size) * (1.0 - k * 0.5), seed + int(burst.age * 30.0), awake)
		_:
			var owner: RefCounted = burst.get("technique")
			if owner != null:
				owner.draw_burst(canvas, layer, burst, k)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Lucy's drawing scale: CharacterDefinition.model_scale (深潜 only grades the atlas). The
## fighter-local points of the technique scripts were measured on her drawing at 1.0, so
## fighter-local frames, floor decals and `world` grow with it; points taken from the world are
## divided back (Technique.target_local, origin_local, local_of). Uses the fighter a technique
## is running for (`focus`), read from combat state and her definition.
func body_scale() -> float:
	if combat == null:
		return 1.0
	var slots: Array = [focus] if focus >= 0 else range(combat.fighters.size())
	for slot: int in slots:
		var f = combat.fighters[slot] if slot < combat.fighters.size() else null
		if f == null or str(f.character) != "lucy":
			continue
		return float(combat.definition(f).model_scale)
	return 1.0

## Canvas transform of a fighter-local frame at world (x, y) facing `facing`.
func frame_transform(x: float, y: float, facing: float) -> Transform2D:
	var size: float = camera.zoom * body_scale()
	return Transform2D(0.0, Vector2(size * facing, size), 0.0, camera.point(Vector2(x, y)))

## A canvas transform at a world point without mirroring, in world units (floor decals, the moon).
func world_transform(at: Vector2, facing: float = 1.0) -> Transform2D:
	return Transform2D(0.0, Vector2(camera.zoom * facing, camera.zoom), 0.0, camera.point(at))

func set_base(canvas: Node2D, transform: Transform2D) -> void:
	base = transform
	canvas.draw_set_transform_matrix(base)

# --- Tracks -------------------------------------------------------------------------

## [wrist, fingertips] of her wire hand on drawing `index` of `clip`, fighter-local (a composed
## clip's drawing is measured on the drawing it comes from); empty when not known.
func hand(actor: Node2D, clip: String, index: int) -> PackedVector2Array:
	if actor == null or actor.visual == null:
		return PackedVector2Array()
	var source: Array = actor.visual.drawing_source(clip, index)
	var pose := HandTrack.pose(_tracks(actor), source[0], source[1])
	if pose.size() != 2:
		return PackedVector2Array()
	return PackedVector2Array([actor.canvas_to_local(pose[0]), actor.canvas_to_local(pose[1])])

## Her eye on drawing `index` of `clip` (or a neighbour's within two drawings), fighter-local,
## or Vector2.INF when it is not seen.
func eye(actor: Node2D, clip: String, index: int) -> Vector2:
	if actor == null or actor.visual == null:
		return Vector2.INF
	var source: Array = actor.visual.drawing_source(clip, index)
	var point := HandTrack.eye(_tracks(actor), source[0], source[1])
	return point if point == Vector2.INF else actor.canvas_to_local(point)

func _tracks(actor: Node2D) -> String:
	return TRACKS + ("awakening/" if actor.uses_awakened_frames() else "")

## How cloaked `slot` is (optical camouflage, FighterView's own value), 0..1.
func cloak(slot: int) -> float:
	if slot < actors.size() and actors[slot] != null:
		return float(actors[slot].camo)
	return 0.0

# --- Strokes ------------------------------------------------------------------------

## A trail's width along its visible stretch, `s` from its tail (0) to its head (1).
static func taper(s: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(s, 0.0, 1.0), TAPER_BIAS)), 0.0), TAPER_FULLNESS)

## How strong a trail still is as its tail runs from 0 to 1 (exactly nothing at 1).
static func trail_strength(tail: float) -> float:
	return 1.0 - smoothstep(TRAIL_FADE, 1.0, tail)

## A trail's fullest width for how much of its path is showing (0..1 of `path.length`).
func trail_width(path: RefCounted, span: float) -> float:
	var thick: float = path.thick
	var length: float = path.length
	return thick * TRAIL_PEAK * clampf(span * length / (thick * TRAIL_SLIM), 0.0, 1.0)

## True when a stroke through `points` turns clockwise on screen (its outer side on the left).
static func bends_right(points: PackedVector2Array) -> bool:
	var turn := 0.0
	for n in range(1, points.size() - 1):
		var a := points[n] - points[n - 1]
		var b := points[n + 1] - points[n]
		turn += a.x * b.y - a.y * b.x
	return turn >= 0.0

## Texture rows [from, to] of a strip row laid across a stroke: row top on the left of travel,
## or flipped onto the right.
static func rows(row: float, count: float, outer_left: bool) -> Vector2:
	var top := (row + 0.02) / count
	var bottom := (row + 0.98) / count
	return Vector2(top, bottom) if outer_left else Vector2(bottom, top)

## A curved stroke along `path`, revealed to `head` and eroding behind `tail`: a kick crescent
## (`strip` "kick") or the thin cut left by the wire's head ("wire").
func arc_stroke(canvas: Node2D, layer: int, path: RefCounted, head: float, tail: float, alpha: float, awakened_form: bool, variant: int, width: float = 1.0,
		strip: String = "kick", count: int = 24) -> void:
	if head <= 0.02 or tail >= 1.0 or alpha <= 0.01 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var from := clampf(tail, 0.0, head)
	var strength := alpha * trail_strength(tail)
	var full := trail_width(path, head - from) * width
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := n / (count - 1.0)
		points.append(path.point(lerpf(from, head, s), 0.0))
		widths.append(full * taper(s))
		tint.append(Color(1, 1, 1, strength * smoothstep(0.0, 0.25, s)))
	stroke(canvas, layer, points, widths, tint, awakened_form, variant, strip)

## A strip laid through `points` (tail first): "kick" (the lavender-silver crescent, its dusky
## outer edge on the convex side unless `outer_left` says otherwise) or "wire" (the iridescent
## light of a cut).
func stroke(canvas: Node2D, layer: int, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, awakened_form: bool, variant: int,
		strip: String = "kick", outer_left: Variant = null) -> void:
	if points.size() < 2:
		return
	var row := float(posmod(variant, VARIANTS) + (VARIANTS if awakened_form else 0))
	if strip == "wire":
		var core := Vector2((row + WIRE_CORE) / STRIP_ROWS, (row + 1.0 - WIRE_CORE) / STRIP_ROWS)
		match layer:
			Kit.GLOW:
				Ribbon.draw(canvas, points, _scaled(widths, 2.4), _tinted(tint, Color(Kit.tone(awakened_form), 0.22)), band)
			Kit.FRONT:
				Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, 0.75)), wire_strip, 0.0, 0.0, core.x, core.y)
			Kit.LIGHT:
				Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, 0.3)), wire_strip, 0.0, 0.0, core.x, core.y)
				Ribbon.draw(canvas, points, _scaled(widths, 0.28), _tinted(tint, Color(Kit.WHITE, 0.55)), band)
		return
	var left: bool = bends_right(points) if outer_left == null else bool(outer_left)
	var w := rows(row, STRIP_ROWS, left)
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, _scaled(widths, 2.2), _tinted(tint, Color(Kit.LAVENDER if not awakened_form else Kit.HOT, KICK_GLOW)), band)
		Kit.FRONT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, KICK_SOLID)), kick_strip, 0.0, 0.0, w.x, w.y)
		Kit.LIGHT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, LIGHT_SHARE)), kick_strip, 0.0, 0.0, w.x, w.y)

## The monowire through `line` (her hand first, its head last, fighter-local or world, whatever
## the base is): its colour on FRONT (wire-strip, cyan at the hand to magenta at the head), a
## hair-thin white core and its head's light on LIGHT, a soft glow on GLOW. `pulse` >= 0 runs a
## bead of light along it (0 at the hand, 1 at the head); `head` scales the head's light.
func wire(canvas: Node2D, layer: int, line: PackedVector2Array, alpha: float, awakened_form: bool, variant: int, pulse: float = -1.0, head: float = 1.0,
		width: float = 1.0) -> void:
	if line.size() < 2 or alpha <= 0.01 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var count := line.size()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := float(n) / (count - 1)
		# Slightly finer where it leaves the wrist and toward its head.
		widths.append(width * lerpf(0.75, 1.0, smoothstep(0.0, 0.12, s)) * lerpf(1.0, 0.7, smoothstep(0.85, 1.0, s)))
		tint.append(Color(1, 1, 1, alpha))
	var row := float(posmod(variant, VARIANTS) + (VARIANTS if awakened_form else 0))
	match layer:
		Kit.GLOW:
			var glow_tint := PackedColorArray()
			for n in range(count):
				glow_tint.append(Color(Kit.iris(awakened_form, float(n) / (count - 1)), WIRE_GLOW * alpha))
			Ribbon.draw(canvas, line, _scaled(widths, WIRE_GLOW_WIDTH), glow_tint, band)
		Kit.FRONT:
			var core := Vector2((row + WIRE_CORE) / STRIP_ROWS, (row + 1.0 - WIRE_CORE) / STRIP_ROWS)
			Ribbon.draw(canvas, line, _scaled(widths, WIRE_WIDTH), _tinted(tint, Color(1, 1, 1, WIRE_SOLID)), wire_strip, 0.0, 0.0, core.x, core.y)
		Kit.LIGHT:
			Ribbon.draw(canvas, line, _scaled(widths, WIRE_CORE_WIDTH), _tinted(tint, Color(Kit.WHITE, WIRE_LIGHT)), band)
			if glow != null and head > 0.01:
				var tip := line[count - 1]
				canvas.draw_texture_rect(glow, Rect2(tip - Vector2.ONE * 2.6 * width, Vector2.ONE * 5.2 * width), false, Color(Kit.WHITE, 0.85 * alpha * head))
				canvas.draw_texture_rect(glow, Rect2(tip - Vector2.ONE * 6.0 * width, Vector2.ONE * 12.0 * width), false, Color(Kit.iris(awakened_form, 1.0), 0.4 * alpha * head))
			if glow != null and pulse >= 0.0 and pulse <= 1.0:
				var at := Wire.along(line, pulse)
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * 3.0, Vector2.ONE * 6.0), false, Color(Kit.WHITE, 0.9 * alpha))
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * 7.0, Vector2.ONE * 14.0), false, Color(Kit.iris(awakened_form, pulse), 0.5 * alpha))

## A ribbon of data packets through `points` (tail first), flowing toward the head as `flow`
## grows (additive layers).
func data(canvas: Node2D, layer: int, points: PackedVector2Array, widths: PackedFloat32Array, alpha: float, awakened_form: bool, variant: int, flow: float) -> void:
	if points.size() < 2 or alpha <= 0.01 or data_strip == null or not layer in [Kit.SIGIL, Kit.GLOW, Kit.LIGHT]:
		return
	var row := float(posmod(variant, VARIANTS) + (VARIANTS if awakened_form else 0))
	var tint := PackedColorArray()
	for n in range(points.size()):
		var s := float(n) / (points.size() - 1)
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.8, 1.0, s))))
	var v := Vector2((row + 0.1) / STRIP_ROWS, (row + 0.9) / STRIP_ROWS)
	Ribbon.draw(canvas, points, widths, tint, data_strip, 0.0, -fposmod(flow, 1.0) * 0.5, v.x, v.y)

## An electric hit spark (a cell of sparks.png) at `at`, `size` across, turned by `seed`
## (LIGHT), over a soft glow (GLOW). `pale` keeps a guarded blow small and white.
func zap(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, seed: int, awakened_form: bool = false, pale: bool = false) -> void:
	if alpha <= 0.01:
		return
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, Color(Kit.WHITE if pale else Kit.tone(awakened_form), 0.2 * alpha))
		Kit.LIGHT:
			if spark_sheet == null:
				return
			var cell := int(rand(seed, 3) * 16.0)
			var side := spark_sheet.get_width() / 4.0
			var region := Rect2(float(cell % 4) * side, float(cell / 4) * side, side, side)
			var tint := Color(0.85, 0.95, 1.0, 0.6 * alpha) if pale else Color(1, 1, 1, ZAP_LIGHT * alpha)
			if awakened_form and not pale:
				tint = Color(1.0, 0.8, 0.95, ZAP_LIGHT * alpha)
			canvas.draw_set_transform_matrix(base * Transform2D(rand(seed, 5) * TAU, Vector2.ONE, 0.0, at))
			canvas.draw_texture_rect_region(spark_sheet, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), region, tint)
			canvas.draw_set_transform_matrix(base)
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.12, Vector2.ONE * size * 0.24), false, Color(Kit.WHITE, 0.45 * alpha))

## A thin impact ring (an ellipse round `center`), thicker on its leading side, white with an
## iridescent rim.
func ring(canvas: Node2D, layer: int, center: Vector2, radii: Vector2, rotation: float, alpha: float, thickness: float, awakened_form: bool) -> void:
	if alpha <= 0.01 or radii.x < 0.5 or (layer != Kit.FRONT and layer != Kit.LIGHT):
		return
	var points := Ribbon.arc(center, radii, -PI, PI, 33, rotation)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var lead := 0.5 + 0.5 * cos(-PI + TAU * n / 32.0)
		widths.append(thickness * lerpf(0.35, 1.0, lead) * (1.6 if layer == Kit.LIGHT else 1.0))
		tint.append(Color(Kit.WHITE if layer == Kit.FRONT else Kit.iris(awakened_form, float(n) / 32.0), (0.5 if layer == Kit.FRONT else 0.35) * alpha * lerpf(0.4, 1.0, lead)))
	Ribbon.draw(canvas, points, widths, tint, band)

## Long thin data rays radiating from `at` (additive layers only).
func rays(canvas: Node2D, at: Vector2, seed: int, count: int, length: float, alpha: float, tint: Color, spread: float = TAU, heading: float = 0.0) -> void:
	for n in range(count):
		var direction := Vector2.from_angle(heading - spread * 0.5 + spread * (n + rand(seed, n + 90) * 0.6) / count)
		var reach := length * lerpf(0.5, 1.0, rand(seed, n + 110))
		var colour: Color = Kit.CYAN if n % 2 == 0 else tint
		Ribbon.draw(canvas, PackedVector2Array([at + direction * reach * 0.15, at + direction * reach * 0.55, at + direction * reach]),
			PackedFloat32Array([1.4, 0.9, 0.0]), PackedColorArray([Color(Kit.WHITE, 0.8 * alpha), Color(colour, 0.55 * alpha), Color(colour, 0.0)]), band)

## A holographic hex ring lying on the floor round `at` (base on the floor), `radius` across:
## dark ink lines on FLOOR so it reads on a light floor, its light on SIGIL.
func hex_ring(canvas: Node2D, layer: int, at: Vector2, radius: float, alpha: float, awakened_form: bool) -> void:
	if hex_art == null or alpha <= 0.01 or radius < 0.5:
		return
	var rect := Rect2(at - Vector2(radius, radius * Kit.FLOOR_SQUASH), Vector2(radius * 2.0, radius * 2.0 * Kit.FLOOR_SQUASH))
	match layer:
		Kit.FLOOR:
			canvas.draw_texture_rect(hex_art, rect, false, Color(Kit.INK, 0.45 * alpha))
		Kit.SIGIL:
			canvas.draw_texture_rect(hex_art, rect, false, Color(Color.WHITE.lerp(Kit.HOT, 0.4) if awakened_form else Color.WHITE, 0.9 * alpha))

## The full moon (moon.png) centred on `at`, `radius` its disc's radius: its body on FLOOR
## (behind the fighters), its halo again on SIGIL.
func moon(canvas: Node2D, layer: int, at: Vector2, radius: float, alpha: float) -> void:
	if moon_art == null or alpha <= 0.01:
		return
	# The sprite holds the disc with its halo: the disc spans about 0.74 of its width.
	var size := Vector2(moon_art.get_width(), moon_art.get_height()) * (radius * 2.0 / (moon_art.get_width() * 0.74))
	var rect := Rect2(at - size * 0.5, size)
	match layer:
		Kit.FLOOR:
			canvas.draw_texture_rect(moon_art, rect, false, Color(MOON_TINT, MOON_TINT.a * alpha))
		Kit.SIGIL:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * radius * 1.5, Vector2.ONE * radius * 3.0), false, Color(0.7, 0.72, 1.0, MOON_GLOW * alpha))

## The MAX's night over the stage (FLOOR, screen space, under the fighters and the moon).
func wash(canvas: Node2D, layer: int, alpha: float) -> void:
	if layer != Kit.FLOOR or alpha <= 0.01:
		return
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	canvas.draw_rect(Rect2(-40, -40, 1360, 800), Color(Kit.NIGHT, WASH * alpha))
	canvas.draw_set_transform_matrix(base)

## The start-up light of a special, strength `k` (fighter-local): a soft iridescent glow round
## her body and her drawing flashed.
func activation(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, k: float, awakened_form: bool, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if k <= 0.01:
		return
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 38.0, Vector2.ONE * 76.0), false, Color(Kit.tone(awakened_form), 0.35 * k))
		Kit.LIGHT:
			body_flash(canvas, f, actor, Color(Kit.accent(awakened_form), 0.22 * k * (1.0 - cloak(f.slot))))

## The fighter's own drawing flashed in `color` (additive layers only).
func body_flash(canvas: Node2D, f: RefCounted, actor: Node2D, color: Color) -> void:
	if actor.texture == null or color.a <= 0.01:
		return
	canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)), 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
	canvas.draw_texture_rect(actor.texture, actor.sprite_rect(), false, color)
	canvas.draw_set_transform_matrix(base)

## A flickering outline: the fighter's drawing repeated round itself in `color` on AURA (a flat
## silhouette under the fighters), so only a rim shows past the body.
func aura(canvas: Node2D, f: RefCounted, actor: Node2D, color: Color, seed: int, spread: float = 1.6) -> void:
	if actor.texture == null or color.a <= 0.01:
		return
	var rect: Rect2 = actor.sprite_rect()
	for n in range(8):
		var a := TAU * n / 8.0
		var offset := Vector2(cos(a) * spread, sin(a) * spread * 0.8 - lerpf(0.3, 1.2, rand(seed, n)))
		canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)) + offset * camera.zoom, 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
		canvas.draw_texture_rect(actor.texture, rect, false, Color(color, color.a * lerpf(0.55, 1.0, rand(seed, n + 20))))
	canvas.draw_set_transform_matrix(base)

func glitch(canvas: Node2D, f: RefCounted, actor: Node2D, k: float, seed: int, awakened_form: bool) -> void:
	if actor.texture == null or k <= 0.01:
		return
	var texture: Texture2D = actor.texture
	var rect: Rect2 = actor.sprite_rect()
	var size := texture.get_size()
	var per_pixel := rect.size.x / maxf(size.x, 1.0)
	var bounds := Rect2(Vector2.ZERO, size)
	if texture is AtlasTexture:
		bounds = Rect2(texture.margin.position, texture.region.size)
	canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)), 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
	for n in range(4):
		var height := lerpf(6.0, 22.0, rand(seed, n))
		var top := bounds.position.y + rand(seed, n + 10) * maxf(bounds.size.y - height, 1.0)
		var shift := (lerpf(5.0, 14.0, rand(seed, n + 20)) * (1.0 if rand(seed, n + 30) > 0.5 else -1.0)) * per_pixel
		var source := Rect2(0.0, top, size.x, height)
		var target := Rect2(rect.position.x, rect.position.y + top * per_pixel, rect.size.x, height * per_pixel)
		canvas.draw_texture_rect_region(texture, Rect2(target.position + Vector2(shift, 0.0), target.size), source, Color(Kit.accent(awakened_form), 0.55 * k))
		canvas.draw_texture_rect_region(texture, Rect2(target.position - Vector2(shift * 0.6, 0.0), target.size), source, Color(Kit.tone(awakened_form), 0.45 * k))
	canvas.draw_set_transform_matrix(base)

static func _scaled(widths: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for w in widths:
		result.append(w * factor)
	return result

static func _tinted(alphas: PackedColorArray, tone: Color) -> PackedColorArray:
	var result := PackedColorArray()
	for c in alphas:
		result.append(Color(tone.r * c.r, tone.g * c.g, tone.b * c.b, tone.a * c.a))
	return result

func awakened(slot: int) -> bool:
	return slot < actors.size() and actors[slot] != null and actors[slot].form_active()

## Fighter-local point or direction to world, for anything with x, y, facing.
func world(frame: Variant, local: Vector2) -> Vector2:
	var scale := body_scale()
	return Vector2(frame.x + local.x * scale * frame.facing, frame.y + local.y * scale)

static func world_dir(frame: Variant, local: Vector2) -> Vector2:
	return Vector2(local.x * frame.facing, local.y)

## Deterministic 0..1 noise so a replayed move always sheds the same particles.
static func rand(seed: int, n: int) -> float:
	var h := (seed * 73856093) ^ (n * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0
