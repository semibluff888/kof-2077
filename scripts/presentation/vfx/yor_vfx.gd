extends Node2D
## Yor's 荆棘公主 effects: thin gold-white needles of light along her stiletto thrusts
## (a white-hot point, a faint wine haze), crimson-to-wine crescents in a bowl under her
## kicks, gold four-pointed needle stars with crimson rose petals where she strikes, the
## thrown stiletto itself with a thin gold trail, roses of light on the supers' finishes
## and thorn vines for 血蔷薇 (vfx/yor/rose_blood.gd) and the MAX. In 血蔷薇 the needles
## turn a crimson gold and the crescents a brighter blood red.
## Each technique lives in vfx/yor/; this node owns the layers, particle pools, contact
## bursts, the thrown stilettos and the shared drawing helpers. Shapes follow the move
## clock; particles are emitted from `consume`, which runs after every combat step, so
## each tick sees the fighters and stilettos exactly where combat put them; particles
## and bursts advance only with the presentation time EffectsView passes in, so hitstop,
## super freeze, pause and KO freezes hold the whole picture. Combat state is only read.
const Kit = preload("res://scripts/presentation/vfx/yor/kit.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const Pool = preload("res://scripts/presentation/vfx/vfx_pool.gd")
const Arena = preload("res://scripts/arena_rules.gd")
const RoseBlood = preload("res://scripts/presentation/vfx/yor/rose_blood.gd")
const GroundImpact = preload("res://scripts/presentation/vfx/ground_impact.gd")
const ART := "res://art/effects/yor/"
const ROCKS := "res://art/effects/akaza/rocks.png"
## Rows of needle-strip.png and kick-strip.png: 3 variants, then the same 3 for 血蔷薇;
## thorn-strip.png has 2 vines.
const VARIANTS := 3
const STRIP_ROWS := 6.0
const THORN_ROWS := 2.0
const NEEDLE_CORE := 0.27
const NEEDLE_SOLID := 0.85
const NEEDLE_LIGHT := 0.3
const NEEDLE_GLOW := 0.2
const NEEDLE_POINT := 0.6
const KICK_SOLID := 0.6
const KICK_GLOW := 0.18
## The trail profile (`taper`): how far toward the head its fullest point lies, and how
## full the swell is (1 is a plain sine, less is fuller).
const TAPER_BIAS := 1.5
const TAPER_FULLNESS := 0.8
## A trail's fullest width against its path's `thick`.
const TRAIL_PEAK := 0.85
## How many of its path's `thick` a trail must have grown to before it reaches that width,
## so that a stretch just appearing or nearly gone is a sliver, not a leaf.
const TRAIL_SLIM := 3.0
## Where along its erosion a trail starts to lose strength (`trail_strength`).
const TRAIL_FADE := 0.35
## A needle (`comet`): how many of its widths its point takes to close, how quickly its body
## swells from the tail (below 1 is quicker) and how sharp the point is (1 is a straight
## cone, less is rounder).
const COMET_NOSE := 3.0
const COMET_BODY := 0.7
const COMET_POINT := 1.0
## How tightly a needle's sample points pack toward its point (`comet_at`).
const COMET_PACK := 1.8
## How much of a crescent's colour the additive light layer adds again: kept low, so
## stacked shapes never burn out to a white blob.
const LIGHT_SHARE := 0.1
const TECHNIQUES := {
	"stab": preload("res://scripts/presentation/vfx/yor/stab.gd"),
	"kick": preload("res://scripts/presentation/vfx/yor/kick.gd"),
	"flurry": preload("res://scripts/presentation/vfx/yor/flurry.gd"),
	"heel": preload("res://scripts/presentation/vfx/yor/heel.gd"),
	"low_stab": preload("res://scripts/presentation/vfx/yor/low_stab.gd"),
	"stiletto": preload("res://scripts/presentation/vfx/yor/stiletto.gd"),
	"rose_rise": preload("res://scripts/presentation/vfx/yor/rose_rise.gd"),
	"spin": preload("res://scripts/presentation/vfx/yor/spin.gd"),
	"dive": preload("res://scripts/presentation/vfx/yor/dive.gd"),
	"night_rose": preload("res://scripts/presentation/vfx/yor/night_rose.gd"),
	"funeral": preload("res://scripts/presentation/vfx/yor/funeral.gd"),
	"grapple": preload("res://scripts/presentation/vfx/yor/grapple.gd"),
}
## Every Yor move and the technique drawing it.
const MOVES := {
	"yor_5A": "stab", "yor_2A": "stab", "yor_jA": "stab", "yor_5C": "stab", "yor_2C": "stab", "yor_jC": "stab",
	"yor_5B": "kick", "yor_2B": "kick", "yor_jB": "kick", "yor_5D": "kick", "yor_2D": "kick", "yor_jD": "kick",
	"yor_5AA": "flurry", "yor_5AAC": "flurry",
	"yor_6B": "heel",
	"yor_3C": "low_stab",
	"yor_236A": "stiletto", "yor_236C": "stiletto", "yor_j236A": "stiletto", "yor_j236C": "stiletto",
	"yor_623A": "rose_rise", "yor_623C": "rose_rise",
	"yor_214B": "spin", "yor_214D": "spin",
	"yor_j214B": "dive", "yor_j214D": "dive",
	"yor_super": "night_rose",
	"yor_max": "funeral",
	"yor_throw": "grapple",
}
var combat: RefCounted
var camera: RefCounted
var actors: Array = []
var glow: Texture2D
## Kept for parity with the other rebuilt effects (Yor's strokes are her own, per clip).
var cut_curves: Dictionary = {}
## Sub-tick reveal for smooth high refresh rates; captures and tests turn it off.
var interpolate: bool = true
var frac: float = 0.0
var time: float = 0.0
var dot: Texture2D
var blob: Texture2D
var needle_strip: Texture2D
var kick_strip: Texture2D
var thorn_strip: Texture2D
var petal_sheet: Texture2D
var bloom_sheet: Texture2D
var stiletto_art: Texture2D
var rocks: Texture2D
## Craters in the floor (shared with Akaza, Nezuko and Inosuke).
var ground := GroundImpact.new()
var band: GradientTexture2D
## Gold sparks thrown off strikes (stretched along their flight).
var sparks := Pool.new(1, 1, 320)
## Gold-white glints: start-ups, stiletto points, the high kicks.
var glints := Pool.new(1, 1, 220)
## Crimson rose petals (petals.png, 4 x 4).
var petals := Pool.new(4, 4, 260)
## Rock chunks (Akaza's rocks.png).
var debris := Pool.new(4, 4, 100)
## Dust rolling along the floor.
var dust := Pool.new(1, 1, 120)
var bursts: Array[Dictionary] = []
var layers: Array[Node2D] = []
var techniques: Dictionary = {}
## 血蔷薇: its start-up, outline, falling petals and floor ring.
var rose_blood: RefCounted
## The slot whose drawing scale `body_scale` reports while a technique runs.
var focus: int = -1
## Local-to-canvas transform of the shape being drawn.
var base := Transform2D.IDENTITY
var _ticks: Dictionary = {}
var _shots: Dictionary = {}

func _ready() -> void:
	dot = _spark_texture()
	blob = _blob_texture()
	needle_strip = load(ART + "needle-strip.png")
	kick_strip = load(ART + "kick-strip.png")
	thorn_strip = load(ART + "thorn-strip.png")
	petal_sheet = load(ART + "petals.png")
	bloom_sheet = load(ART + "rose-bloom.png")
	stiletto_art = load(ART + "stiletto.png")
	rocks = load(ROCKS)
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
	glints.fade_in = 0.05
	glints.fade_out = 0.5
	petals.fade_in = 0.06
	petals.fade_out = 0.45
	debris.fade_in = 0.0
	debris.fade_out = 0.3
	dust.fade_in = 0.15
	dust.fade_out = 0.6
	for spec in [["YorFloor", -9, false], ["YorSigil", -9, true], ["YorGlow", -1, true], ["YorFront", 0, false], ["YorLight", 0, true]]:
		layers.append(_layer(spec[0], spec[1], spec[2]))
	for key: String in TECHNIQUES:
		var technique: RefCounted = TECHNIQUES[key].new()
		technique.vfx = self
		techniques[key] = technique
	rose_blood = RoseBlood.new()
	rose_blood.vfx = self

## A hot spark: white core, gold rim (stretched along its flight by the pool).
static func _spark_texture() -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length() / 14.0
			var alpha := clampf((1.0 - d) * 4.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 0.84, 0.46).lerp(Color.WHITE, clampf((0.6 - d) * 3.0, 0.0, 1.0)) * Color(1, 1, 1, alpha))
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

func _layer(id: String, z: int, additive: bool) -> Node2D:
	var node := Node2D.new()
	node.name = id
	node.z_index = z
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if additive else CanvasItemMaterial.BLEND_MODE_MIX
	node.material = blend
	node.draw.connect(_paint.bind(node, layers.size()))
	add_child(node)
	return node

func handles(move: Resource) -> bool:
	return move != null and MOVES.has(move.id)

func technique(move: Resource) -> RefCounted:
	return techniques[MOVES[move.id]]

func reset() -> void:
	for pool in [sparks, glints, petals, debris, dust]:
		pool.clear()
	bursts.clear()
	_ticks.clear()
	_shots.clear()
	for each: RefCounted in techniques.values():
		each.reset()
	rose_blood.reset()
	time = 0.0
	redraw()

func redraw() -> void:
	for layer in layers:
		layer.queue_redraw()

# --- Simulation -------------------------------------------------------------------

func advance(delta: float) -> void:
	time += delta
	for pool in [sparks, glints, petals, debris, dust]:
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
	rose_blood.consume(events, combat.fighters, actors)
	for event: Dictionary in events:
		if event.type == "round_end":
			break
		if event.type == "throw" and event.has("attacker"):
			var thrower = combat.fighters[event.attacker]
			var throw_move: Resource = combat.definition(thrower).throw_move
			if handles(throw_move):
				focus = int(event.attacker)
				techniques.grapple.slam(event, thrower, awakened(event.attacker))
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

## Thrown stilettos: trail sparks every tick they move, and an ending where one is spent
## or meets the floor (it vanishes there without a contact event).
func _track_shots(events: Array) -> void:
	var live := {}
	for p: Dictionary in combat.projectiles:
		var move: Resource = combat.moves.get(str(p.move))
		if not handles(move):
			continue
		var key := "%d:%d" % [int(p.owner), int(p.instance)]
		live[key] = {"x": float(p.x), "y": float(p.y), "vx": float(p.vx), "vy": float(p.get("vy", 0.0)), "move": str(p.move),
			"facing": int(p.facing), "owner": int(p.owner), "instance": int(p.instance), "life": int(p.life)}
		# Only a tick that moved the stiletto sheds a trail (freezes call this too).
		var seen: Dictionary = _shots.get(key, {})
		if seen.is_empty() or int(seen.life) != int(p.life):
			technique(move).emit_shot(live[key], awakened(int(p.owner)))
	for key: String in _shots:
		if live.has(key):
			continue
		var shot: Dictionary = _shots[key]
		var struck := events.any(func(e: Dictionary) -> bool: return e.type in ["hit", "block"] and int(e.get("instance", -1)) == int(shot.instance))
		if not struck:
			technique(combat.moves[shot.move]).shot_ended(shot, awakened(int(shot.owner)))
	_shots = live

## Stilettos in flight right now (tests).
func shots() -> int:
	return _shots.size()

# --- Particle bursts --------------------------------------------------------------

## Gold sparks flung from `at`, stretched along their flight; `bias` leans them one way.
func spark_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, awakened_form: bool = false) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint := Kit.HOT.lerp(Kit.tone(awakened_form), 0.4 + 0.6 * rand(seed, n + 30))
		sparks.spawn(at, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.14, 0.3, rand(seed, n + 100)), lerpf(1.4, 2.4, rand(seed, n + 150)), 0, tint,
			240.0, 1.6, 0.0, 0.0, 0.6, 2.8)

## Gold-white glints thrown from `at` (start-ups, stiletto points, kicks).
func glint_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, awakened_form: bool) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint := Kit.WHITE.lerp(Kit.tone(awakened_form), 0.3 + 0.5 * rand(seed, n + 20))
		glints.spawn(at + direction * 3.0, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.18, 0.4, rand(seed, n + 100)), lerpf(1.1, 2.2, rand(seed, n + 150)), 0,
			tint, 60.0, 2.4, 0.0, 0.0, 0.5)

## Crimson rose petals flung from `at`, leaning `bias`, tumbling and drifting down.
## `size` grows them.
func petal_burst(at: Vector2, count: int, bias: Vector2, speed: float, seed: int, awakened_form: bool, size: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias).normalized()
		var tint := Color.WHITE.lerp(Kit.ROSE, 0.25 * rand(seed, n + 10))
		if awakened_form:
			tint = tint.lerp(Color(1.0, 0.78, 0.8), 0.35)
		petals.spawn(at + direction * 3.0, direction * speed * lerpf(0.35, 1.0, rand(seed, n + 20)), lerpf(0.55, 0.95, rand(seed, n + 40)),
			lerpf(4.0, 7.0, rand(seed, n + 50)) * size, int(rand(seed, n + 80) * 16.0), tint, 46.0, 1.8, rand(seed, n + 60) * TAU, rand(seed, n + 70) * 9.0 - 4.5, 0.85)

## Rock chunks thrown up where a blow breaks the floor; `scale` grows them.
func debris_burst(at: Vector2, count: int, bias: Vector2, seed: int, scale: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2(rand(seed, n) * 2.0 - 1.0, -lerpf(0.5, 1.0, rand(seed, n + 10))) + bias).normalized()
		var tint := Kit.ROCK.lerp(Kit.ROCK_LIGHT, 0.4 * rand(seed, n + 15))
		debris.spawn(at, direction * lerpf(90.0, 220.0, rand(seed, n + 20)), lerpf(0.45, 0.75, rand(seed, n + 30)), lerpf(4.0, 8.0, rand(seed, n + 40)) * scale,
			int(rand(seed, n + 70) * 16.0), tint, 420.0, 0.4, rand(seed, n + 50) * TAU, rand(seed, n + 60) * 14.0 - 7.0)

## Dust rolling out along the floor from `at`, leaning `bias.x`.
func dust_burst(at: Vector2, count: int, bias: Vector2, seed: int, size: float = 1.0) -> void:
	for n in range(count):
		var side := rand(seed, n) * 2.0 - 1.0
		var velocity := Vector2(side * 60.0 + bias.x * 90.0, -lerpf(6.0, 26.0, rand(seed, n + 10)) + bias.y * 40.0) * lerpf(0.5, 1.0, rand(seed, n + 20))
		dust.spawn(at + Vector2(side * 6.0, -2.0), velocity, lerpf(0.4, 0.65, rand(seed, n + 30)), lerpf(10.0, 18.0, rand(seed, n + 40)) * size, 0,
			Color(Kit.DUST, lerpf(0.3, 0.5, rand(seed, n + 50))), -10.0, 2.6, 0.0, 0.0, 2.2)

## Contact: the gold needle star whose first frame is already full size (hitstop holds
## it there), a white ring, gold sparks and a few crimson petals; heavy blows add a wider
## white shock ring, specials gold rays. A guarded blow flashes small and pale and its
## sparks glance back. `scale` grows everything (light 0.5, heavy 0.75, special 1, supers
## more).
func strike(event: Dictionary, attacker: RefCounted, scale: float, awakened_form: bool, rays_too: bool = false) -> void:
	var at: Vector2 = event.position
	var facing := float(attacker.facing)
	var seed: int = attacker.attack_instance * 977 + int(event.get("segment", 0)) * 31 + attacker.slot * 13
	if event.type == "block":
		bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.16, "size": 11.0, "squash": 1.4, "facing": facing, "seed": seed, "awake": awakened_form})
		bursts.append({"kind": "star", "at": at, "age": 0.0, "life": 0.1, "size": 15.0, "facing": facing, "seed": seed, "awake": awakened_form, "pale": true})
		spark_burst(at, 7, Vector2(-facing, -0.6), 70.0, 160.0, seed, awakened_form)
		return
	bursts.append({"kind": "star", "at": at, "age": 0.0, "life": 0.13 + 0.05 * minf(scale, 1.5), "size": 20.0 + 24.0 * scale, "facing": facing, "seed": seed,
		"awake": awakened_form})
	bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.17, "size": 9.0 + 11.0 * scale, "squash": 1.5, "facing": facing, "seed": seed + 1, "awake": awakened_form})
	spark_burst(at, int(6 + 12 * scale), Vector2(facing, -0.3), 90.0, 240.0, seed, awakened_form)
	glint_burst(at, int(3 + 5 * scale), Vector2(facing, -0.2), 40.0, 130.0, seed + 3, awakened_form)
	petal_burst(at, int(2 + 4 * scale), Vector2(facing * 0.8, -0.4), 90.0 + 50.0 * scale, seed + 5, awakened_form, 0.8 + 0.3 * minf(scale, 1.2))
	if scale >= 0.75:
		bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.22, "size": 16.0 + 14.0 * scale, "squash": 0.95, "facing": facing, "seed": seed + 4,
			"awake": awakened_form})
	if scale >= 1.0 or rays_too:
		bursts.append({"kind": "rays", "at": at, "age": 0.0, "life": 0.2, "size": 60.0 * scale, "facing": facing, "seed": seed + 2, "awake": awakened_form})

# --- Drawing ---------------------------------------------------------------------

func _paint(canvas: Node2D, layer: int) -> void:
	if camera == null or combat == null:
		return
	if combat.phase in ["fight", "round_end"]:
		rose_blood.draw_all(canvas, layer, combat.fighters, actors)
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
			debris.draw(canvas, rocks, to_screen, camera.zoom)
			petals.draw(canvas, petal_sheet, to_screen, camera.zoom)
		Kit.LIGHT:
			sparks.draw(canvas, dot, to_screen, camera.zoom)
			glints.draw(canvas, dot, to_screen, camera.zoom, 0.8)

func _draw_burst(canvas: Node2D, layer: int, burst: Dictionary) -> void:
	var k: float = burst.age / burst.life
	var scale: float = float(burst.get("scale", 1.0))
	set_base(canvas, Transform2D(0.0, Vector2(camera.zoom * float(burst.facing) * scale, camera.zoom * scale), 0.0, camera.point(burst.at)))
	var seed: int = burst.seed
	var awake: bool = burst.get("awake", false)
	match burst.kind:
		"star":
			star(canvas, layer, Vector2.ZERO, float(burst.size) * (0.85 + 0.3 * k), 1.0 - smoothstep(0.35, 1.0, k), seed, awake, burst.get("pale", false))
		"ring":
			var grow := 1.0 - pow(1.0 - k, 2.0)
			var radius: float = float(burst.size) * (0.6 + 0.8 * grow)
			ring(canvas, layer, Vector2.ZERO, Vector2(radius, radius * float(burst.squash) * 0.62), 0.0, 1.0 - k, 2.0, awake)
		"rays":
			if layer == Kit.LIGHT:
				rays(canvas, Vector2.ZERO, seed, 9, float(burst.size) * (0.55 + 0.35 * k), 0.75 * (1.0 - k), Kit.tone(awake))
		"bloom":
			var wanted: Array = [Kit.FLOOR, Kit.SIGIL] if burst.get("behind", false) else [Kit.GLOW, Kit.FRONT, Kit.LIGHT]
			if layer in wanted:
				var open := lerpf(0.55, 1.0, 1.0 - pow(1.0 - clampf(k / 0.25, 0.0, 1.0), 3.0)) * (1.0 + 0.12 * k)
				bloom(canvas, layer, Vector2.ZERO, float(burst.size) * open, 1.0 - smoothstep(0.45, 1.0, k), int(burst.get("cell", 0)), rand(seed, 1) * 0.6 - 0.3 + 0.25 * k, awake)
		_:
			var owner: RefCounted = burst.get("technique")
			if owner != null:
				owner.draw_burst(canvas, layer, burst, k)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Yor's drawing scale: CharacterDefinition.model_scale (血蔷薇 only grades the atlas, it does
## not resize her). The fighter-local points of the technique scripts were measured on her
## drawing at 1.0, so fighter-local frames, floor decals and `world` grow with it; points
## taken from the world (the opponent, a dash origin) are divided back (Technique.target_local,
## origin_local, local_of). Contact bursts and particles stay world-sized. Uses the fighter a
## technique is running for (`focus`), read from combat state and her definition, so emission
## never depends on the render loop.
func body_scale() -> float:
	if combat == null:
		return 1.0
	var slots: Array = [focus] if focus >= 0 else range(combat.fighters.size())
	for slot: int in slots:
		var f = combat.fighters[slot] if slot < combat.fighters.size() else null
		if f == null or str(f.character) != "yor":
			continue
		return float(combat.definition(f).model_scale)
	return 1.0

## Canvas transform of a fighter-local frame at world (x, y) facing `facing`.
func frame_transform(x: float, y: float, facing: float) -> Transform2D:
	var size: float = camera.zoom * body_scale()
	return Transform2D(0.0, Vector2(size * facing, size), 0.0, camera.point(Vector2(x, y)))

## A canvas transform at a world point without mirroring, for floor decals.
func world_transform(at: Vector2, facing: float = 1.0) -> Transform2D:
	var size: float = camera.zoom * body_scale()
	return Transform2D(0.0, Vector2(size * facing, size), 0.0, camera.point(at))

func set_base(canvas: Node2D, transform: Transform2D) -> void:
	base = transform
	canvas.draw_set_transform_matrix(base)

## The width of a trail along the stretch that is showing, `s` from its tail (0) to its
## head (1): nothing at either end and fullest about two thirds of the way along. It rides
## with the visible stretch instead of being pinned to the path, so every frame of a trail
## is a crescent with a long thin tail and a sharp head.
static func taper(s: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(s, 0.0, 1.0), TAPER_BIAS)), 0.0), TAPER_FULLNESS)

## How strong a trail still is as its tail runs from 0 to 1: full at first and exactly
## nothing at 1, so it thins away instead of holding a bright stub and popping off.
static func trail_strength(tail: float) -> float:
	return 1.0 - smoothstep(TRAIL_FADE, 1.0, tail)

## The width of a needle (a thrust from behind her hand to a point out in front) at `s` from
## its tail (0) to its point (1), as a share of its fullest: it swells out of nothing behind
## and closes to a sharp point in COMET_NOSE of its widths, however long it has grown.
static func comet(s: float, length: float, thick: float) -> float:
	var nose := clampf(thick * COMET_NOSE / maxf(length, 1.0), 0.04, 0.5)
	return pow(clampf(s, 0.0, 1.0), COMET_BODY) * pow(clampf((1.0 - s) / nose, 0.0, 1.0), COMET_POINT)

## The `n`th of `count` sample positions along a needle, packed toward its point.
static func comet_at(n: int, count: int) -> float:
	return 1.0 - pow(1.0 - float(n) / (count - 1), COMET_PACK)

## A trail's fullest width for how much of its path is showing (0..1 of `path.length`):
## very short stretches are slim, so the first and last frames are slivers, not blobs.
func trail_width(path: RefCounted, span: float) -> float:
	var thick: float = path.thick
	var length: float = path.length
	return thick * TRAIL_PEAK * clampf(span * length / (thick * TRAIL_SLIM), 0.0, 1.0)

## True when a stroke through `points` turns clockwise on screen (local y points down),
## so its outer side is on the left of travel.
static func bends_right(points: PackedVector2Array) -> bool:
	var turn := 0.0
	for n in range(1, points.size() - 1):
		var a := points[n] - points[n - 1]
		var b := points[n + 1] - points[n]
		turn += a.x * b.y - a.y * b.x
	return turn >= 0.0

## Texture rows [from, to] of a strip row laid across a stroke: row top (the outer edge)
## on the left of travel, or flipped onto the right.
static func rows(row: float, count: float, outer_left: bool) -> Vector2:
	var top := (row + 0.02) / count
	var bottom := (row + 0.98) / count
	return Vector2(top, bottom) if outer_left else Vector2(bottom, top)

## A curved stroke along `path`, revealed to `head` and eroding behind `tail`: a kick
## crescent (`strip` "kick": crimson brush hairs, the rose-white inner edge inside the curve,
## the wine-black outer edge outside it) or a curved stiletto cut ("needle": gold light).
## `width` scales the path's thickness.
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

## A strip laid through `points` (tail first) with `widths` and per-point `tint`: "kick" (the
## crimson crescent, its outer edge on the convex side unless `outer_left` says otherwise) or
## "needle" (gold thrust light over a wine haze).
func stroke(canvas: Node2D, layer: int, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, awakened_form: bool, variant: int,
		strip: String = "kick", outer_left: Variant = null) -> void:
	if points.size() < 2:
		return
	var row := float(posmod(variant, VARIANTS) + (VARIANTS if awakened_form else 0))
	if strip == "needle":
		var core := Vector2((row + NEEDLE_CORE) / STRIP_ROWS, (row + 1.0 - NEEDLE_CORE) / STRIP_ROWS)
		match layer:
			Kit.GLOW:
				Ribbon.draw(canvas, points, _scaled(widths, 2.2), _tinted(tint, Color(Kit.AMBER.lerp(Kit.red(awakened_form), 0.3 if awakened_form else 0.0), NEEDLE_GLOW)), band)
			Kit.FRONT:
				Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, NEEDLE_SOLID)), needle_strip, 0.0, 0.0, core.x, core.y)
			Kit.LIGHT:
				Ribbon.draw(canvas, points, _scaled(widths, 1.2), _tinted(tint, Color(1, 1, 1, NEEDLE_LIGHT)), needle_strip, 0.0, 0.0, core.x, core.y)
		return
	var left: bool = bends_right(points) if outer_left == null else bool(outer_left)
	var w := rows(row, STRIP_ROWS, left)
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, _scaled(widths, 2.2), _tinted(tint, Color(Kit.red(awakened_form), KICK_GLOW)), band)
		Kit.FRONT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, KICK_SOLID)), kick_strip, 0.0, 0.0, w.x, w.y)
		Kit.LIGHT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, LIGHT_SHARE)), kick_strip, 0.0, 0.0, w.x, w.y)

## A straight stiletto thrust from `tail` to `head` (fighter-local): gold light swelling out
## of the tail and closing to a sharp point at the head, with a white-hot point there.
## `thick` is its fullest width.
func needle(canvas: Node2D, layer: int, tail: Vector2, head: Vector2, thick: float, alpha: float, awakened_form: bool, variant: int, count: int = 16) -> void:
	if alpha <= 0.01 or tail.distance_to(head) < 2.0 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var length := tail.distance_to(head)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := comet_at(n, count)
		points.append(tail.lerp(head, s))
		widths.append(thick * comet(s, length, thick))
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.3, s)))
	stroke(canvas, layer, points, widths, tint, awakened_form, variant, "needle")
	if layer == Kit.LIGHT and glow != null:
		# The white-hot point.
		var point: Vector2 = head - (head - tail).normalized() * thick * 0.6
		canvas.draw_texture_rect(glow, Rect2(point - Vector2.ONE * thick * 0.9, Vector2.ONE * thick * 1.8), false, Color(Kit.HOT, NEEDLE_POINT * alpha))

func thorn_vine(canvas: Node2D, layer: int, solid: int, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, row: int,
		u_scale: float = 0.0) -> void:
	if layer == solid:
		vine(canvas, points, widths, tint, row, u_scale)
	elif layer == (Kit.SIGIL if solid == Kit.FLOOR else Kit.GLOW):
		Ribbon.draw(canvas, points, _scaled(widths, 2.4), _tinted(tint, Color(Kit.BLOOD, 0.5)), band)

## The layers do not repeat textures, so a vine longer than one texture length is drawn in
## pieces, each starting where the last one's texture ran out.
func vine(canvas: Node2D, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, row: int, u_scale: float = 0.0) -> void:
	if thorn_strip == null or points.size() < 2:
		return
	var v := rows(float(posmod(row, 2)), THORN_ROWS, true)
	if u_scale <= 0.0:
		Ribbon.draw(canvas, points, widths, tint, thorn_strip, 0.0, 0.0, v.x, v.y)
		return
	var piece := PackedVector2Array([points[0]])
	var piece_widths := PackedFloat32Array([widths[0]])
	var piece_tint := PackedColorArray([tint[0]])
	var travelled := 0.0
	var piece_from := 0.0
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var span := a.distance_to(b)
		var cut := (floorf(travelled / u_scale) + 1.0) * u_scale
		while span > 0.0001 and travelled + span >= cut:
			var k := (cut - travelled) / span
			var at := a.lerp(b, k)
			var w := lerpf(widths[i - 1], widths[i], k)
			var c := tint[i - 1].lerp(tint[i], k)
			piece.append(at)
			piece_widths.append(w)
			piece_tint.append(c)
			Ribbon.draw(canvas, piece, piece_widths, piece_tint, thorn_strip, u_scale, piece_from, v.x, v.y)
			piece = PackedVector2Array([at])
			piece_widths = PackedFloat32Array([w])
			piece_tint = PackedColorArray([c])
			piece_from = 0.0
			span -= cut - travelled
			travelled = cut
			a = at
			cut += u_scale
		travelled += span
		piece.append(b)
		piece_widths.append(widths[i])
		piece_tint.append(tint[i])
	Ribbon.draw(canvas, piece, piece_widths, piece_tint, thorn_strip, u_scale, piece_from, v.x, v.y)

## The gold four-pointed needle star of a hit: long thin spikes (the upright one longest)
## and four short ones between them, round a white-hot core, turned a little by `seed`
## (LIGHT), over a soft glow (GLOW). `pale` keeps a guarded blow small and white.
func star(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, seed: int, awakened_form: bool = false, pale: bool = false) -> void:
	if alpha <= 0.01:
		return
	var tilt := lerpf(-0.25, 0.25, rand(seed, 1))
	var tip := Kit.WHITE if pale else Kit.tone(awakened_form)
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.55, Vector2.ONE * size * 1.1), false, Color(tip if pale else Kit.red(awakened_form), 0.3 * alpha))
		Kit.LIGHT:
			for spike: Array in [[Vector2.UP, 1.0, 2.6], [Vector2.DOWN, 0.8, 2.6], [Vector2.LEFT, 0.6, 2.2], [Vector2.RIGHT, 0.7, 2.2],
					[Vector2(1, 1).normalized(), 0.28, 1.4], [Vector2(-1, 1).normalized(), 0.24, 1.4], [Vector2(1, -1).normalized(), 0.3, 1.4], [Vector2(-1, -1).normalized(), 0.26, 1.4]]:
				var axis: Vector2 = Vector2(spike[0]).rotated(tilt)
				var reach: float = size * float(spike[1]) * lerpf(0.85, 1.1, rand(seed, int(spike[1] * 100.0)))
				Ribbon.draw(canvas, PackedVector2Array([at, at + axis * reach * 0.3, at + axis * reach]), PackedFloat32Array([float(spike[2]), float(spike[2]) * 0.5, 0.0]),
					PackedColorArray([Color(Kit.HOT, alpha), Color(tip, 0.9 * alpha), Color(tip, 0.0)]), band)
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.16, Vector2.ONE * size * 0.32), false, Color(Kit.HOT, 0.6 * alpha))

## A white impact ring (an ellipse round `center`, rotated), thicker on its leading side,
## with a faint gold rim.
func ring(canvas: Node2D, layer: int, center: Vector2, radii: Vector2, rotation: float, alpha: float, thickness: float, awakened_form: bool) -> void:
	if alpha <= 0.01 or radii.x < 0.5 or (layer != Kit.FRONT and layer != Kit.LIGHT):
		return
	var points := Ribbon.arc(center, radii, -PI, PI, 33, rotation)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var lead := 0.5 + 0.5 * cos(-PI + TAU * n / 32.0)
		widths.append(thickness * lerpf(0.35, 1.0, lead) * (1.6 if layer == Kit.LIGHT else 1.0))
		tint.append(Color(Kit.WHITE if layer == Kit.FRONT else Kit.tone(awakened_form), (0.55 if layer == Kit.FRONT else 0.3) * alpha * lerpf(0.4, 1.0, lead)))
	Ribbon.draw(canvas, points, widths, tint, band)

## Long thin rays radiating from `at` (additive layers only).
func rays(canvas: Node2D, at: Vector2, seed: int, count: int, length: float, alpha: float, tint: Color, spread: float = TAU, heading: float = 0.0) -> void:
	for n in range(count):
		var direction := Vector2.from_angle(heading - spread * 0.5 + spread * (n + rand(seed, n + 90) * 0.6) / count)
		var reach := length * lerpf(0.5, 1.0, rand(seed, n + 110))
		Ribbon.draw(canvas, PackedVector2Array([at + direction * reach * 0.15, at + direction * reach * 0.55, at + direction * reach]),
			PackedFloat32Array([1.8, 1.1, 0.0]), PackedColorArray([Color(Kit.HOT, 0.8 * alpha), Color(tint, 0.55 * alpha), Color(tint, 0.0)]), band)

## How strongly a rose of light draws on each layer: its body (FRONT over the fighters, FLOOR
## behind them) and its light (LIGHT over them, SIGIL behind them).
const BLOOM_SHARE := {Kit.FLOOR: 0.45, Kit.SIGIL: 0.45, Kit.FRONT: 0.5, Kit.LIGHT: 0.6}

## A crimson rose of light (rose-bloom.png cell `cell`) centred on `at`, `size` across,
## turned by `turn`, on the layer it is called for (BLOOM_SHARE), with a crimson glow on GLOW.
func bloom(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, cell: int, turn: float, awakened_form: bool = false) -> void:
	if alpha <= 0.01 or bloom_sheet == null:
		return
	if layer == Kit.GLOW:
		if glow != null:
			canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, Color(Kit.red(awakened_form), 0.35 * alpha))
		return
	var share: float = BLOOM_SHARE.get(layer, 0.0)
	if share <= 0.0:
		return
	var half := bloom_sheet.get_width() / 2.0
	var region := Rect2(float(posmod(cell, 2)) * half, 0.0, half, float(bloom_sheet.get_height()))
	canvas.draw_set_transform_matrix(base * Transform2D(turn, Vector2.ONE, 0.0, at))
	canvas.draw_texture_rect_region(bloom_sheet, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), region, Color(1, 1, 1, share * alpha))
	canvas.draw_set_transform_matrix(base)

## The thrown stiletto (stiletto.png) centred on `at`, `length` long, pointing along
## `heading` (radians, 0 = forward), FRONT.
func stiletto(canvas: Node2D, at: Vector2, heading: float, length: float, alpha: float) -> void:
	if stiletto_art == null or alpha <= 0.01:
		return
	var height := length * stiletto_art.get_height() / float(stiletto_art.get_width())
	canvas.draw_set_transform_matrix(base * Transform2D(heading, Vector2.ONE, 0.0, at))
	canvas.draw_texture_rect(stiletto_art, Rect2(-length * 0.5, -height * 0.5, length, height), false, Color(1, 1, 1, alpha))
	canvas.draw_set_transform_matrix(base)

## The gold start-up light of a special, strength `k` (fighter-local): a crimson glow round
## her body with a gold core, two thin level lines of gold light drawn out to either side
## and her drawing flashed gold.
func activation(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, k: float, awakened_form: bool, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if k <= 0.01:
		return
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 40.0, Vector2.ONE * 80.0), false, Color(Kit.red(awakened_form), 0.45 * k))
		Kit.LIGHT:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 12.0, Vector2.ONE * 24.0), false, Color(Kit.HOT, 0.5 * k))
			for side: float in [-1.0, 1.0]:
				var reach := lerpf(34.0, 100.0, k)
				Ribbon.draw(canvas, PackedVector2Array([centre, centre + Vector2(side * reach * 0.4, 0.0), centre + Vector2(side * reach, 0.0)]),
					PackedFloat32Array([2.2, 1.2, 0.0]), PackedColorArray([Color(Kit.HOT, 0.75 * k), Color(Kit.tone(awakened_form), 0.5 * k), Color(Kit.tone(awakened_form), 0.0)]), band)
			body_flash(canvas, f, actor, Color(Kit.tone(awakened_form), 0.3 * k))

## The fighter's own drawing flashed in `color` (additive layers only).
func body_flash(canvas: Node2D, f: RefCounted, actor: Node2D, color: Color) -> void:
	if actor.texture == null or color.a <= 0.01:
		return
	canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)), 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
	canvas.draw_texture_rect(actor.texture, actor.sprite_rect(), false, color)
	canvas.draw_set_transform_matrix(base)

## A flickering outline: the fighter's drawing repeated round itself in `color`, so only a
## rim shows past the body (SIGIL layer, under the fighters).
func aura(canvas: Node2D, f: RefCounted, actor: Node2D, color: Color, seed: int, spread: float = 1.8) -> void:
	if actor.texture == null or color.a <= 0.01:
		return
	var rect: Rect2 = actor.sprite_rect()
	for n in range(8):
		var a := TAU * n / 8.0
		var offset := Vector2(cos(a) * spread, sin(a) * spread * 0.8 - lerpf(0.4, 1.6, rand(seed, n)))
		canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)) + offset * camera.zoom, 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
		canvas.draw_texture_rect(actor.texture, rect, false, Color(color, color.a * lerpf(0.55, 1.0, rand(seed, n + 20))))
	canvas.draw_set_transform_matrix(base)

## The floor broken round `at` (local, y = floor) by a blow, `age` seconds into its
## `life` (vfx/ground_impact.gd, FLOOR and FRONT).
func crater(canvas: Node2D, layer: int, at: Vector2, radius: float, age: float, life: float, seed: int) -> void:
	ground.crater(canvas, layer, base, at, radius, age, life, seed, {"rocks": rocks, "rock": Kit.ROCK, "rock_lit": Kit.ROCK_LIGHT})

## Cracks alone round `at` (local, y = floor), FLOOR.
func cracks(canvas: Node2D, layer: int, at: Vector2, radius: float, alpha: float, seed: int) -> void:
	if layer == Kit.FLOOR:
		ground.cracks(canvas, base, at, radius, alpha, seed)

static func _scaled(widths: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for w in widths:
		result.append(w * factor)
	return result

static func _tinted(alphas: PackedColorArray, tone: Color) -> PackedColorArray:
	var result := PackedColorArray()
	for c in alphas:
		result.append(Color(tone, tone.a * c.a))
	return result

func awakened(slot: int) -> bool:
	return slot < actors.size() and actors[slot] != null and actors[slot].form_active()

## Fighter-local point or direction to world, for anything with x, y, facing
## (points scale with her drawing, see `body_scale`).
func world(frame: Variant, local: Vector2) -> Vector2:
	var size := body_scale()
	return Vector2(frame.x + local.x * size * frame.facing, frame.y + local.y * size)

static func world_dir(frame: Variant, local: Vector2) -> Vector2:
	return Vector2(local.x * frame.facing, local.y)

## Deterministic 0..1 noise (the same hash as the other rebuilt effects).
static func rand(seed: int, n: int) -> float:
	var h := (seed * 73856093) ^ (n * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0
