extends Node2D
## Inosuke's 兽之呼吸 effects after the Hinokami Chronicles look: thick cyan
## crescents painted with black ink along their outer edge and tail, a main cut and a
## lighter second one for his two blades; white speed streaks behind his dashes; yellow-white cross flashes with orange sparks; white manga impact
## stars ringed with black ink spikes; white pressure arcs; khaki dust, grey rock
## and craters where he strikes the floor. In 漆之型·空间识觉 the blade light turns a
## paler ice cyan and pale sense ripples run along the floor (vfx/inosuke/sense.gd).
## Each technique lives in vfx/inosuke/; this node owns the layers, particle pools,
## contact bursts and the shared drawing helpers. Shapes follow the move clock;
## particles are emitted from `consume`, which runs after every combat step, so each
## tick sees the fighters exactly where combat put them; particles and bursts advance
## only with the presentation time EffectsView passes in, so hitstop, super freeze,
## pause and KO freezes hold the whole picture. Combat state is only ever read.
const Kit = preload("res://scripts/presentation/vfx/inosuke/kit.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const Pool = preload("res://scripts/presentation/vfx/vfx_pool.gd")
const Arena = preload("res://scripts/arena_rules.gd")
const Sense = preload("res://scripts/presentation/vfx/inosuke/sense.gd")
const GroundImpact = preload("res://scripts/presentation/vfx/ground_impact.gd")
## Centrelines shared with Tanjiro's effects (a straight Sweep for the thrusts' ink hairs).
const Paths = preload("res://scripts/presentation/vfx/tanjiro/paths.gd")
const ART := "res://art/effects/inosuke/"
const ROCKS := "res://art/effects/akaza/rocks.png"
## Rows of fang-strip.png: 3 cyan variants, then the same 3 in ice; max-wave-strip.png has 2.
const FANG_VARIANTS := 3
const FANG_ROWS := 6.0
const WAVE_ROWS := 2.0
## Tanjiro's white dry-brush band, for the white pressure arcs and speed streaks.
const WHITE_BRUSH := "res://art/effects/tanjiro/white-brush-strands.png"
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
## A comet (`comet`): how many of its widths its nose takes to close, how quickly its body
## swells from the tail (below 1 is quicker) and how pointed the nose is (1 is a straight
## cone, less is rounder).
const COMET_NOSE := 2.2
const COMET_BODY := 0.6
const COMET_POINT := 0.85
## How tightly a comet's sample points pack toward its head (`comet_at`).
const COMET_PACK := 1.8
## How much of the arcs' white the additive light layer adds again: kept low, so
## stacked shapes never burn out to a white blob.
const LIGHT_SHARE := 0.16
## Blade arcs are this much thicker than their paths' `thick` (the cuts were sized on the
## drawn blades; the reference's arcs are much heavier than the steel).
const FANG_WIDTH := 1.35
## The black ink of an arc as long thin hairs along its path (`hairs`): how many, their width
## (local units) before scaling with the arc, and how far past the arc's tail they trail.
const HAIRS := 5
const HAIR_WIDTH := Vector2(0.4, 0.9)
const HAIR_TRAIL := Vector2(0.08, 0.4)
const TECHNIQUES := {
	"fang": preload("res://scripts/presentation/vfx/inosuke/fang.gd"),
	"kick": preload("res://scripts/presentation/vfx/inosuke/kick.gd"),
	"slice": preload("res://scripts/presentation/vfx/inosuke/slice.gd"),
	"pounce": preload("res://scripts/presentation/vfx/inosuke/pounce.gd"),
	"stretch": preload("res://scripts/presentation/vfx/inosuke/stretch.gd"),
	"pierce": preload("res://scripts/presentation/vfx/inosuke/pierce.gd"),
	"mad_fang": preload("res://scripts/presentation/vfx/inosuke/mad_fang.gd"),
	"boar_rush": preload("res://scripts/presentation/vfx/inosuke/boar_rush.gd"),
	"dive": preload("res://scripts/presentation/vfx/inosuke/dive.gd"),
	"air_rush": preload("res://scripts/presentation/vfx/inosuke/air_rush.gd"),
	"devour": preload("res://scripts/presentation/vfx/inosuke/devour.gd"),
	"palisade": preload("res://scripts/presentation/vfx/inosuke/palisade.gd"),
	"grapple": preload("res://scripts/presentation/vfx/inosuke/grapple.gd"),
}
## Every Inosuke move and the technique drawing it.
const MOVES := {
	"inosuke_5A": "fang", "inosuke_2A": "fang", "inosuke_jA": "fang", "inosuke_5C": "fang", "inosuke_2C": "fang", "inosuke_jC": "fang",
	"inosuke_5B": "kick", "inosuke_2B": "kick", "inosuke_jB": "kick", "inosuke_5D": "kick", "inosuke_2D": "kick", "inosuke_jD": "kick",
	"inosuke_5AA": "slice", "inosuke_5AAC": "slice",
	"inosuke_6B": "pounce",
	"inosuke_3C": "stretch",
	"inosuke_236A": "pierce", "inosuke_236C": "pierce",
	"inosuke_623A": "mad_fang", "inosuke_623C": "mad_fang",
	"inosuke_214B": "boar_rush", "inosuke_214D": "boar_rush",
	"inosuke_j236A": "dive", "inosuke_j236C": "dive",
	"inosuke_j214B": "air_rush", "inosuke_j214D": "air_rush",
	"inosuke_super": "devour",
	"inosuke_max": "palisade",
	"inosuke_throw": "grapple",
}
var combat: RefCounted
var camera: RefCounted
var actors: Array = []
var glow: Texture2D
## Kept for parity with the other rebuilt effects (Inosuke's cuts are his own, per clip).
var cut_curves: Dictionary = {}
## Sub-tick reveal for smooth high refresh rates; captures and tests turn it off.
var interpolate: bool = true
var frac: float = 0.0
var time: float = 0.0
var dot: Texture2D
var blob: Texture2D
var fang_strip: Texture2D
## The MAX: its giant wave strip, spark showers (2 x 2) and start-up dome of light.
var wave_strip: Texture2D
var spark_sheet: Texture2D
var flash_art: Texture2D
var white_brush: Texture2D
var impact_sheet: Texture2D
var ink_sheet: Texture2D
var rocks: Texture2D
## Craters in the floor (shared with Akaza and Nezuko).
var ground := GroundImpact.new()
var band: GradientTexture2D
## Orange and gold sparks thrown off strikes (stretched along their flight).
var sparks := Pool.new(1, 1, 360)
## Cyan-white glints: start-ups, dashes, blade edges.
var glints := Pool.new(1, 1, 240)
## Black ink flecks (ink.png, 4 x 4) thrown off heavy blows.
var ink := Pool.new(4, 4, 200)
## Rock chunks (Akaza's rocks.png).
var debris := Pool.new(4, 4, 120)
## Khaki dust rolling along the floor.
var dust := Pool.new(1, 1, 120)
var bursts: Array[Dictionary] = []
var layers: Array[Node2D] = []
var techniques: Dictionary = {}
## 漆之型·空间识觉: its start-up and the sense ripples.
var sense: RefCounted
## The slot whose drawing scale `body_scale` reports while a technique runs.
var focus: int = -1
## Local-to-canvas transform of the shape being drawn.
var base := Transform2D.IDENTITY

func _ready() -> void:
	dot = _spark_texture()
	blob = _blob_texture()
	fang_strip = load(ART + "fang-strip.png")
	wave_strip = load(ART + "max-wave-strip.png")
	spark_sheet = load(ART + "max-sparks.png")
	flash_art = load(ART + "max-flash.png")
	white_brush = load(WHITE_BRUSH)
	impact_sheet = load(ART + "impact.png")
	ink_sheet = load(ART + "ink.png")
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
	ink.fade_in = 0.0
	ink.fade_out = 0.35
	debris.fade_in = 0.0
	debris.fade_out = 0.3
	dust.fade_in = 0.15
	dust.fade_out = 0.6
	for spec in [["InosukeFloor", -9, false], ["InosukeSigil", -9, true], ["InosukeGlow", -1, true], ["InosukeFront", 0, false], ["InosukeLight", 0, true]]:
		layers.append(_layer(spec[0], spec[1], spec[2]))
	for key: String in TECHNIQUES:
		var technique: RefCounted = TECHNIQUES[key].new()
		technique.vfx = self
		techniques[key] = technique
	sense = Sense.new()
	sense.vfx = self

## A hot spark: white core, gold rim (stretched along its flight by the pool).
static func _spark_texture() -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length() / 14.0
			var alpha := clampf((1.0 - d) * 4.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 0.86, 0.5).lerp(Color.WHITE, clampf((0.6 - d) * 3.0, 0.0, 1.0)) * Color(1, 1, 1, alpha))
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
	for pool in [sparks, glints, ink, debris, dust]:
		pool.clear()
	bursts.clear()
	_ticks.clear()
	for each: RefCounted in techniques.values():
		each.reset()
	sense.reset()
	time = 0.0
	redraw()

func redraw() -> void:
	for layer in layers:
		layer.queue_redraw()

# --- Simulation -------------------------------------------------------------------

var _ticks: Dictionary = {}

func advance(delta: float) -> void:
	time += delta
	for pool in [sparks, glints, ink, debris, dust]:
		pool.advance(delta)
	for burst: Dictionary in bursts:
		burst.age += delta
	bursts = bursts.filter(func(b: Dictionary) -> bool: return b.age < b.life)
	redraw()

func consume(events: Array) -> void:
	for f in combat.fighters:
		_emit_fighter(f)
	for each: RefCounted in techniques.values():
		each.linger(combat.fighters, actors)
	sense.consume(events, combat.fighters, actors)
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

# --- Particle bursts --------------------------------------------------------------

## Orange and gold sparks flung from `at`, stretched along their flight; `bias` leans
## them one way.
func spark_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint := Kit.GOLD.lerp(Kit.EMBER, rand(seed, n + 30))
		sparks.spawn(at, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.14, 0.32, rand(seed, n + 100)), lerpf(1.6, 2.8, rand(seed, n + 150)), 0, tint,
			260.0, 1.6, 0.0, 0.0, 0.6, 2.6)

## Cyan-white glints thrown from `at` (start-ups, dashes, blade edges).
func glint_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, awakened_form: bool) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		var tint := Kit.WHITE.lerp(Kit.tone(awakened_form), 0.35 + 0.5 * rand(seed, n + 20))
		glints.spawn(at + direction * 3.0, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.2, 0.45, rand(seed, n + 100)), lerpf(1.2, 2.4, rand(seed, n + 150)), 0,
			tint, 60.0, 2.4, 0.0, 0.0, 0.5)

## Black ink flecks thrown from `at`, leaning `bias`.
func ink_burst(at: Vector2, count: int, bias: Vector2, speed: float, seed: int, size: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias).normalized()
		ink.spawn(at + direction * 4.0, direction * speed * lerpf(0.35, 1.0, rand(seed, n + 20)), lerpf(0.25, 0.5, rand(seed, n + 40)),
			lerpf(2.6, 5.2, rand(seed, n + 50)) * size, int(rand(seed, n + 80) * 16.0), Color(1, 1, 1, lerpf(0.75, 1.0, rand(seed, n + 90))),
			220.0, 1.2, rand(seed, n + 60) * TAU, rand(seed, n + 70) * 8.0 - 4.0, 0.7)

## Rock chunks thrown up where a blow breaks the floor; `scale` grows them.
func debris_burst(at: Vector2, count: int, bias: Vector2, seed: int, scale: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2(rand(seed, n) * 2.0 - 1.0, -lerpf(0.5, 1.0, rand(seed, n + 10))) + bias).normalized()
		var tint := Kit.ROCK.lerp(Kit.ROCK_LIGHT, 0.4 * rand(seed, n + 15))
		debris.spawn(at, direction * lerpf(90.0, 230.0, rand(seed, n + 20)), lerpf(0.45, 0.8, rand(seed, n + 30)), lerpf(4.5, 9.0, rand(seed, n + 40)) * scale,
			int(rand(seed, n + 70) * 16.0), tint, 420.0, 0.4, rand(seed, n + 50) * TAU, rand(seed, n + 60) * 14.0 - 7.0)

## Khaki dust rolling out along the floor from `at`, leaning `bias.x`.
func dust_burst(at: Vector2, count: int, bias: Vector2, seed: int, size: float = 1.0) -> void:
	for n in range(count):
		var side := rand(seed, n) * 2.0 - 1.0
		var velocity := Vector2(side * 60.0 + bias.x * 90.0, -lerpf(6.0, 26.0, rand(seed, n + 10)) + bias.y * 40.0) * lerpf(0.5, 1.0, rand(seed, n + 20))
		dust.spawn(at + Vector2(side * 6.0, -2.0), velocity, lerpf(0.4, 0.65, rand(seed, n + 30)), lerpf(10.0, 18.0, rand(seed, n + 40)) * size, 0,
			Color(Kit.DUST, lerpf(0.3, 0.5, rand(seed, n + 50))), -10.0, 2.6, 0.0, 0.0, 2.2)

## Contact: the yellow-white cross flash whose first frame is already full size
## (hitstop holds it there), a white pressure ring, orange sparks and cyan glints;
## specials add gold rays and a few ink flecks. `scale` grows everything (light 0.5,
## heavy 0.75, special 1, supers more).
func strike(event: Dictionary, attacker: RefCounted, scale: float, awakened_form: bool, rays_too: bool = false) -> void:
	var at: Vector2 = event.position
	var facing := float(attacker.facing)
	var seed: int = attacker.attack_instance * 977 + int(event.get("segment", 0)) * 31 + attacker.slot * 13
	if event.type == "block":
		bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.16, "size": 12.0, "squash": 1.4, "facing": facing, "seed": seed, "awake": awakened_form})
		bursts.append({"kind": "cross", "at": at, "age": 0.0, "life": 0.1, "size": 16.0, "facing": facing, "seed": seed, "awake": awakened_form, "pale": true})
		spark_burst(at, 6, Vector2(-facing, -0.5), 60.0, 140.0, seed)
		return
	bursts.append({"kind": "cross", "at": at, "age": 0.0, "life": 0.14 + 0.05 * minf(scale, 1.5), "size": 22.0 + 26.0 * scale, "facing": facing, "seed": seed,
		"awake": awakened_form})
	bursts.append({"kind": "ring", "at": at, "age": 0.0, "life": 0.18, "size": 10.0 + 12.0 * scale, "squash": 1.5, "facing": facing, "seed": seed + 1, "awake": awakened_form})
	spark_burst(at, int(8 + 14 * scale), Vector2(facing, -0.3), 100.0, 260.0, seed)
	glint_burst(at, int(4 + 6 * scale), Vector2(facing, -0.2), 50.0, 150.0, seed + 3, awakened_form)
	if scale >= 1.0:
		ink_burst(at, int(2 + 2 * scale), Vector2(facing * 0.6, -0.4), 120.0, seed + 4, 0.8)
	if scale >= 1.0 or rays_too:
		bursts.append({"kind": "rays", "at": at, "age": 0.0, "life": 0.2, "size": 60.0 * scale, "facing": facing, "seed": seed + 2, "awake": awakened_form})

# --- Drawing ---------------------------------------------------------------------

func _paint(canvas: Node2D, layer: int) -> void:
	if camera == null or combat == null:
		return
	if combat.phase in ["fight", "round_end"]:
		sense.draw_all(canvas, layer, combat.fighters, actors)
		for f in combat.fighters:
			if handles(f.move) and combat.presents_attack(f.slot) and f.slot < actors.size():
				focus = f.slot
				set_base(canvas, frame_transform(f.x, f.y, f.facing))
				technique(f.move).draw(canvas, layer, f, actors[f.slot])
		focus = -1
	for burst: Dictionary in bursts:
		_draw_burst(canvas, layer, burst)
	canvas.draw_set_transform(Vector2.ZERO)
	var to_screen := Callable(camera, "point")
	match layer:
		Kit.FRONT:
			dust.draw(canvas, blob, to_screen, camera.zoom)
			debris.draw(canvas, rocks, to_screen, camera.zoom)
			ink.draw(canvas, ink_sheet, to_screen, camera.zoom)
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
		"cross":
			cross(canvas, layer, Vector2.ZERO, float(burst.size) * (0.85 + 0.3 * k), 1.0 - smoothstep(0.35, 1.0, k), seed, burst.get("pale", false))
		"ring":
			var grow := 1.0 - pow(1.0 - k, 2.0)
			var radius: float = float(burst.size) * (0.6 + 0.8 * grow)
			ring(canvas, layer, Vector2.ZERO, Vector2(radius, radius * float(burst.squash) * 0.62), 0.0, 1.0 - k, 2.2, awake)
		"rays":
			if layer == Kit.LIGHT:
				rays(canvas, Vector2.ZERO, seed, 9, float(burst.size) * (0.55 + 0.35 * k), 0.75 * (1.0 - k), Kit.GOLD)
		"impact":
			impact(canvas, layer, Vector2.ZERO, float(burst.size) * (0.8 + 0.35 * k), 1.0 - smoothstep(0.5, 1.0, k), seed)
		_:
			var owner: RefCounted = burst.get("technique")
			if owner != null:
				owner.draw_burst(canvas, layer, burst, k)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Inosuke's drawing scale: CharacterDefinition.model_scale (his awakening only
## grades the atlas, it does not resize him). The fighter-local points of the
## technique scripts were measured on his drawing at 1.0, so fighter-local frames,
## floor decals and `world` grow with it; points taken from the world (the opponent,
## a dash origin) are divided back (Technique.target_local, origin_local, local_of).
## Contact bursts and particles stay world-sized. Uses the fighter a technique is
## running for (`focus`), read from combat state and his definition, so emission
## never depends on the render loop.
func body_scale() -> float:
	if combat == null:
		return 1.0
	var slots: Array = [focus] if focus >= 0 else range(combat.fighters.size())
	for slot: int in slots:
		var f = combat.fighters[slot] if slot < combat.fighters.size() else null
		if f == null or str(f.character) != "inosuke":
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
## with the visible stretch instead of being pinned to the path, so every frame of a trail,
## however little of the path has been revealed or is left, is a crescent with a long thin
## tail and a sharp head.
static func taper(s: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(s, 0.0, 1.0), TAPER_BIAS)), 0.0), TAPER_FULLNESS)

## How strong a trail still is as its tail runs from 0 to 1: full at first and exactly
## nothing at 1, so it thins away instead of holding a bright stub and popping off.
static func trail_strength(tail: float) -> float:
	return 1.0 - smoothstep(TRAIL_FADE, 1.0, tail)

## The width of a comet (a long stroke from where he set off to a head out in front of him)
## at `s` from its tail (0) to its head (1), as a share of its fullest: it swells out of
## nothing behind and closes to a point ahead in COMET_NOSE of its widths, however long it
## has grown. `length` and `thick` are the stroke's own.
static func comet(s: float, length: float, thick: float) -> float:
	var nose := clampf(thick * COMET_NOSE / maxf(length, 1.0), 0.04, 0.5)
	return pow(clampf(s, 0.0, 1.0), COMET_BODY) * pow(clampf((1.0 - s) / nose, 0.0, 1.0), COMET_POINT)

## The `n`th of `count` sample positions along a comet, packed toward the head, where its
## shape changes fastest.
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

## A blade arc along `path` (Paths.Sweep and the like), revealed to `head` and eroding
## behind `tail`: the painted fang strip (cyan brush hairs, a white-hot inner edge) on FRONT
## with black ink hairs running along it (`hairs`), a little of its light again on LIGHT and
## a wide soft glow on GLOW. `width` scales the path's thickness; `hair_count` 0 leaves
## the ink out.
func fang(canvas: Node2D, layer: int, path: RefCounted, head: float, tail: float, alpha: float, awakened_form: bool, variant: int, width: float = 1.0,
		count: int = 26, hair_count: int = HAIRS) -> void:
	if head <= 0.02 or tail >= 1.0 or alpha <= 0.01 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var from := clampf(tail, 0.0, head)
	var strength := alpha * trail_strength(tail)
	var full := trail_width(path, head - from) * width * FANG_WIDTH
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := n / (count - 1.0)
		points.append(path.point(lerpf(from, head, s), 0.0))
		widths.append(full * taper(s))
		tint.append(Color(1, 1, 1, strength * smoothstep(0.0, 0.25, s)))
	stroke(canvas, layer, points, widths, tint, awakened_form, variant)
	if layer == Kit.FRONT and hair_count > 0:
		hairs(canvas, path, from, head, strength, full, 1.0 if bends_right(points) else -1.0, variant * 131 + 7, hair_count)

## The fang strip laid through `points` (tail first) with `widths` and per-point `tint`.
func stroke(canvas: Node2D, layer: int, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, awakened_form: bool, variant: int,
		outer_left: Variant = null) -> void:
	if points.size() < 2:
		return
	var left: bool = bends_right(points) if outer_left == null else bool(outer_left)
	var v := rows(float(posmod(variant, FANG_VARIANTS) + (FANG_VARIANTS if awakened_form else 0)), FANG_ROWS, left)
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, _scaled(widths, 2.4), _tinted(tint, Color(Kit.tone(awakened_form), 0.3)), band)
		Kit.FRONT:
			Ribbon.draw(canvas, points, widths, tint, fang_strip, 0.0, 0.0, v.x, v.y)
		Kit.LIGHT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, LIGHT_SHARE)), fang_strip, 0.0, 0.0, v.x, v.y)

func hairs(canvas: Node2D, path: RefCounted, from: float, head: float, alpha: float, full: float, side: float, seed: int, count: int = HAIRS) -> void:
	var span := head - from
	if alpha <= 0.01 or span <= 0.03 or full < 0.5:
		return
	var grow := clampf(full / 14.0, 0.7, 2.0)
	for k in range(count):
		var lane := rand(seed, k)
		var across: float = (lerpf(0.12, 0.6, lane) if k % 3 != 2 else lerpf(-0.35, 0.2, lane)) * full * side
		var start := from - span * lerpf(HAIR_TRAIL.x, HAIR_TRAIL.y, rand(seed, k + 10))
		var end := head - span * lerpf(0.04, 0.4, rand(seed, k + 20))
		if end - start < 0.06:
			continue
		var thick := lerpf(HAIR_WIDTH.x, HAIR_WIDTH.y, rand(seed, k + 30)) * grow
		var wave := lerpf(0.3, 1.2, rand(seed, k + 40)) * grow
		var phase := rand(seed, k + 50) * TAU
		var ink := alpha * lerpf(0.8, 1.0, rand(seed, k + 60))
		var points := PackedVector2Array()
		var widths := PackedFloat32Array()
		var tint := PackedColorArray()
		for n in range(16):
			var s := n / 15.0
			points.append(path.point(lerpf(start, end, s), across + sin(s * PI * 1.6 + phase) * wave))
			# Twice as wide as it reads: the soft band texture shows about half of it.
			widths.append(thick * 2.0 * pow(sin(PI * s), 0.6))
			tint.append(Color(Kit.INK, ink * smoothstep(0.0, 0.25, s)))
		Ribbon.draw(canvas, points, widths, tint, band)

## A straight thrust from `tail` to `head` (fighter-local): the fang strip as a comet that
## swells out of the tail and closes to a sharp point at the head, a few ink hairs along its
## upper side. `thick` is its fullest width.
func lance(canvas: Node2D, layer: int, tail: Vector2, head: Vector2, thick: float, alpha: float, awakened_form: bool, variant: int, count: int = 18) -> void:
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
	# The upper side is the outer one: travelling forward (+x), the left of travel is up.
	var upper := (head - tail).x >= 0.0
	stroke(canvas, layer, points, widths, tint, awakened_form, variant, upper)
	if layer == Kit.FRONT:
		var line: RefCounted = Paths.Sweep.new(tail, tail.lerp(head, 0.5), head, thick)
		hairs(canvas, line, 0.35, 1.0, alpha, thick, 1.0 if upper else -1.0, variant * 131 + 11, 3)

func speed_lines(canvas: Node2D, layer: int, from: Vector2, to: Vector2, spread: float, alpha: float, seed: int, awakened_form: bool, count: int = 6) -> void:
	if alpha <= 0.01 or from.distance_to(to) < 8.0 or (layer != Kit.FRONT and layer != Kit.LIGHT):
		return
	var across := (to - from).normalized().orthogonal()
	for n in range(count):
		var lane := (float(n) + 0.5) / count * 2.0 - 1.0 + (rand(seed, n) - 0.5) * 0.3
		var start := from.lerp(to, lerpf(0.0, 0.45, rand(seed, n + 10)))
		var end := from.lerp(to, lerpf(0.75, 1.0, rand(seed, n + 20)))
		var offset := across * lane * spread
		var points := PackedVector2Array([start + offset, start.lerp(end, 0.6) + offset, end + offset])
		var thick := lerpf(2.2, 4.4, rand(seed, n + 30))
		var widths := PackedFloat32Array([0.0, thick, thick * 0.4])
		var strength := alpha * lerpf(0.55, 1.0, rand(seed, n + 40))
		if layer == Kit.FRONT:
			Ribbon.draw(canvas, points, widths, PackedColorArray([Color(Kit.WHITE, 0.0), Color(Kit.WHITE, 0.85 * strength), Color(Kit.WHITE, 0.4 * strength)]), white_brush if white_brush != null else band)
		else:
			Ribbon.draw(canvas, points, _scaled(widths, 1.8), PackedColorArray([Color(Kit.tone(awakened_form), 0.0), Color(Kit.tone(awakened_form), 0.35 * strength),
				Color(Kit.tone(awakened_form), 0.0)]), band)

## A white pressure arc along `path`, revealed to `head` and eroding behind `tail`, lying a
## little outside the path: a stroke of white dry brush (FRONT) with a faint cyan rim (LIGHT).
func crescent(canvas: Node2D, layer: int, path: RefCounted, head: float, tail: float, alpha: float, awakened_form: bool, count: int = 22) -> void:
	if head <= 0.02 or tail >= 1.0 or alpha <= 0.01 or (layer != Kit.FRONT and layer != Kit.LIGHT):
		return
	var from := clampf(tail, 0.0, head)
	var strength := alpha * trail_strength(tail)
	var full := trail_width(path, head - from)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := n / (count - 1.0)
		var w := full * taper(s)
		points.append(path.point(lerpf(from, head, s), w * 0.3))
		widths.append(w)
		tint.append(Color(1, 1, 1, strength * smoothstep(0.0, 0.5, s)))
	if layer == Kit.FRONT:
		# Tanjiro's white dry-brush band: a painted stroke rather than a smooth gradient tube.
		Ribbon.draw(canvas, points, _scaled(widths, 1.6), _tinted(tint, Color(Kit.WHITE, 0.9)), white_brush if white_brush != null else band)
	else:
		Ribbon.draw(canvas, points, _scaled(widths, 1.5), _tinted(tint, Color(Kit.tone(awakened_form), 0.35)), band)

## A white air-pressure ring (an ellipse round `center`, rotated), thicker on its
## leading side, with a faint cyan rim.
func ring(canvas: Node2D, layer: int, center: Vector2, radii: Vector2, rotation: float, alpha: float, thickness: float, awakened_form: bool) -> void:
	if alpha <= 0.01 or radii.x < 0.5 or (layer != Kit.FRONT and layer != Kit.LIGHT):
		return
	var points := Ribbon.arc(center, radii, -PI, PI, 33, rotation)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var lead := 0.5 + 0.5 * cos(-PI + TAU * n / 32.0)
		widths.append(thickness * lerpf(0.35, 1.0, lead) * (1.6 if layer == Kit.LIGHT else 1.0))
		tint.append(Color(Kit.WHITE if layer == Kit.FRONT else Kit.tone(awakened_form), (0.6 if layer == Kit.FRONT else 0.3) * alpha * lerpf(0.4, 1.0, lead)))
	Ribbon.draw(canvas, points, widths, tint, band)

## Long thin rays radiating from `at` (additive layers only).
func rays(canvas: Node2D, at: Vector2, seed: int, count: int, length: float, alpha: float, tint: Color, spread: float = TAU, heading: float = 0.0) -> void:
	for n in range(count):
		var direction := Vector2.from_angle(heading - spread * 0.5 + spread * (n + rand(seed, n + 90) * 0.6) / count)
		var reach := length * lerpf(0.5, 1.0, rand(seed, n + 110))
		Ribbon.draw(canvas, PackedVector2Array([at + direction * reach * 0.15, at + direction * reach * 0.55, at + direction * reach]),
			PackedFloat32Array([2.0, 1.2, 0.0]), PackedColorArray([Color(Kit.FLASH, 0.8 * alpha), Color(tint, 0.55 * alpha), Color(tint, 0.0)]), band)

## The yellow-white cross flash of a hit, after the reference: a four-pointed star with a
## long upright spike and a shorter level one, gold toward the tips, round a white core,
## turned a little by `seed` (LIGHT), over a soft gold glow (GLOW). `pale` keeps a guarded
## blow small and cool.
func cross(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, seed: int, pale: bool = false) -> void:
	if alpha <= 0.01:
		return
	var tilt := lerpf(-0.3, 0.3, rand(seed, 1))
	var tip := Kit.WHITE if pale else Kit.GOLD
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.6, Vector2.ONE * size * 1.2), false, Color(tip, 0.3 * alpha))
		Kit.LIGHT:
			for spike: Array in [[Vector2.UP, 1.0, 3.2], [Vector2.DOWN, 0.75, 3.2], [Vector2.LEFT, 0.55, 2.6], [Vector2.RIGHT, 0.65, 2.6]]:
				var axis: Vector2 = Vector2(spike[0]).rotated(tilt)
				var reach: float = size * float(spike[1]) * lerpf(0.85, 1.1, rand(seed, int(spike[1] * 10.0)))
				Ribbon.draw(canvas, PackedVector2Array([at, at + axis * reach * 0.35, at + axis * reach]), PackedFloat32Array([float(spike[2]), float(spike[2]) * 0.6, 0.0]),
					PackedColorArray([Color(Kit.FLASH, alpha), Color(tip, 0.9 * alpha), Color(tip, 0.0)]), band)
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.18, Vector2.ONE * size * 0.36), false, Color(Kit.FLASH, 0.55 * alpha))

## A white manga impact star over long black ink spikes (impact.png, FRONT).
func impact(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, seed: int) -> void:
	if layer != Kit.FRONT or impact_sheet == null or alpha <= 0.01:
		return
	var cell := impact_sheet.get_width() / 2.0
	var column := float(int(rand(seed, 3) * 2.0) % 2) * cell
	canvas.draw_set_transform_matrix(base * Transform2D(rand(seed, 4) * TAU, Vector2.ONE, 0.0, at))
	canvas.draw_texture_rect_region(impact_sheet, Rect2(-Vector2.ONE * size, Vector2.ONE * size * 2.0), Rect2(column, 0.0, cell, cell), Color(1, 1, 1, alpha))
	canvas.draw_set_transform_matrix(base)

## The floor broken round `at` (local, y = floor) by a blow, `age` seconds into its
## `life`: a shallow broken dent with cracks and tipped-up slabs (vfx/ground_impact.gd,
## FLOOR and FRONT; no light shines up through it).
func crater(canvas: Node2D, layer: int, at: Vector2, radius: float, age: float, life: float, seed: int) -> void:
	ground.crater(canvas, layer, base, at, radius, age, life, seed, {"rocks": rocks, "rock": Kit.ROCK, "rock_lit": Kit.ROCK_LIGHT})

## The floor breaking round `at` (local, y = floor): broken slabs of stone (rocks.png
## cells) tip up out of the ground away from the blow and settle back. `grow` (0..1..0)
## raises and lowers them; `arc` > 0 stands them in a half ring opening away from the
## viewer (the 猪突猛进 wall); the back row draws under the fighters (FLOOR), the front
## row over them (FRONT).
func rubble(canvas: Node2D, layer: int, at: Vector2, size: float, grow: float, seed: int, count: int = 8, arc: float = 0.0) -> void:
	if grow <= 0.01 or (layer != Kit.FLOOR and layer != Kit.FRONT) or rocks == null:
		return
	var cell := rocks.get_width() / 4.0
	for n in range(count):
		var back := n % 2 == 0
		if back != (layer == Kit.FLOOR):
			continue
		var u := (n + 0.5) / count
		var x := at.x + lerpf(-size, size, u) + (rand(seed, n + 5) - 0.5) * size * 0.2
		var lift_row := -sin(u * PI) * size * Kit.FLOOR_SQUASH * arc
		var w := size * lerpf(0.55, 0.85, rand(seed, n + 10)) * (1.0 - 0.4 * absf(u - 0.5) * 2.0) * (1.0 + 0.5 * arc)
		var h := w * lerpf(0.7, 1.05, rand(seed, n + 20)) * (1.0 + 0.6 * arc)
		var lean := (u - 0.5) * 1.3 + (rand(seed, n + 30) - 0.5) * 0.5
		var lift := h * lerpf(0.15, 0.55, rand(seed, n + 40)) * grow
		var pivot := Vector2(x, at.y + lift_row + (-1.0 if back else 2.0) - lift)
		var tile := int(rand(seed, n + 50) * 16.0)
		var region := Rect2(float(tile % 4) * cell, float(tile / 4) * cell, cell, cell)
		var tint := Kit.ROCK.lerp(Kit.ROCK_LIGHT, 0.5 if back else 0.25).darkened(0.15 * rand(seed, n + 60))
		canvas.draw_set_transform_matrix(base * Transform2D(lean * grow, Vector2(1.0, grow), 0.0, pivot))
		# Fading as they sink: squashed flat at full strength they read as black lozenges.
		canvas.draw_texture_rect_region(rocks, Rect2(-w * 0.5, -h * 0.85, w, h), region, Color(tint, smoothstep(0.0, 0.45, grow)))
	canvas.draw_set_transform_matrix(base)

## The pale start-up light of a special, strength `k` (fighter-local): a soft blue-white
## ball round his body with a white core, two long level lines of light drawn out to
## either side (the reference's start-up), and his drawing flashed pale.
func activation(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, k: float, awakened_form: bool, centre: Vector2 = Vector2(0.0, -32.0)) -> void:
	if k <= 0.01:
		return
	match layer:
		Kit.GLOW:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 44.0, Vector2.ONE * 88.0), false, Color(Kit.tone(awakened_form), 0.5 * k))
		Kit.LIGHT:
			if glow != null:
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 16.0, Vector2.ONE * 32.0), false, Color(Kit.WHITE, 0.55 * k))
				canvas.draw_texture_rect(glow, Rect2(centre - Vector2.ONE * 30.0, Vector2.ONE * 60.0), false, Color(Kit.DAWN, 0.4 * k))
			for side: float in [-1.0, 1.0]:
				var reach := lerpf(40.0, 120.0, k)
				Ribbon.draw(canvas, PackedVector2Array([centre, centre + Vector2(side * reach * 0.4, 0.0), centre + Vector2(side * reach, 0.0)]),
					PackedFloat32Array([3.0, 1.6, 0.0]), PackedColorArray([Color(Kit.WHITE, 0.8 * k), Color(Kit.DAWN, 0.5 * k), Color(Kit.DAWN, 0.0)]), band)
			body_flash(canvas, f, actor, Color(Kit.DAWN, 0.35 * k))

## The fighter's own drawing flashed in `color` (additive layers only).
func body_flash(canvas: Node2D, f: RefCounted, actor: Node2D, color: Color) -> void:
	if actor.texture == null or color.a <= 0.01:
		return
	canvas.draw_set_transform(camera.point(Vector2(f.x, f.y)), 0, Vector2(camera.zoom * actor.pose_facing(), camera.zoom))
	canvas.draw_texture_rect(actor.texture, actor.sprite_rect(), false, color)
	canvas.draw_set_transform_matrix(base)

## A sense ripple on the floor round `at` (local, y = floor): a flat ellipse `radius` wide,
## a bright cyan-white line thicker on the near side over a soft glow band, and a fainter
## second line just inside it (SIGIL, additive under the fighters).
func ripple(canvas: Node2D, layer: int, at: Vector2, radius: float, alpha: float, awakened_form: bool = true) -> void:
	if layer != Kit.SIGIL or alpha <= 0.01 or radius < 1.0:
		return
	for pass_index in range(3):
		var r := radius * (0.86 if pass_index == 2 else 1.0)
		var points := Ribbon.arc(at, Vector2(r, r * Kit.FLOOR_SQUASH), 0.0, TAU, 49)
		var widths := PackedFloat32Array()
		var tint := PackedColorArray()
		for n in range(points.size()):
			var near := 0.5 + 0.5 * sin(TAU * n / 48.0)
			match pass_index:
				0:
					widths.append(lerpf(10.0, 18.0, near))
					tint.append(Color(Kit.tone(awakened_form), 0.3 * alpha * lerpf(0.5, 1.0, near)))
				1:
					widths.append(lerpf(2.6, 5.2, near))
					tint.append(Color(Kit.WHITE.lerp(Kit.tone(awakened_form), 0.35), alpha * lerpf(0.55, 1.0, near)))
				_:
					widths.append(lerpf(1.4, 2.6, near))
					tint.append(Color(Kit.tone(awakened_form), 0.5 * alpha * lerpf(0.5, 1.0, near)))
		Ribbon.draw(canvas, points, widths, tint, band)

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

## The MAX's giant wave of blade light along `path` (the generated wave strip, white core
## on its inner side), revealed to `head` and eroding behind `tail`, on FRONT with its light
## again on LIGHT and a wide cyan glow on GLOW. `variant` picks one of the two strips.
func wave(canvas: Node2D, layer: int, path: RefCounted, head: float, tail: float, alpha: float, awakened_form: bool, variant: int, count: int = 32) -> void:
	if head <= 0.02 or tail >= 1.0 or alpha <= 0.01 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT] or wave_strip == null:
		return
	var from := clampf(tail, 0.0, head)
	var strength := alpha * trail_strength(tail)
	var full := trail_width(path, head - from)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := n / (count - 1.0)
		points.append(path.point(lerpf(from, head, s), 0.0))
		widths.append(full * taper(s))
		tint.append(Color(1, 1, 1, strength * smoothstep(0.0, 0.2, s)))
	var v := rows(float(posmod(variant, 2)), WAVE_ROWS, bends_right(points))
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, _scaled(widths, 2.0), _tinted(tint, Color(Kit.tone(awakened_form), 0.35)), band)
		Kit.FRONT:
			Ribbon.draw(canvas, points, widths, tint, wave_strip, 0.0, 0.0, v.x, v.y)
		Kit.LIGHT:
			Ribbon.draw(canvas, points, widths, _tinted(tint, Color(1, 1, 1, 0.22)), wave_strip, 0.0, 0.0, v.x, v.y)

## One spark shower from max-sparks.png (its core at the lower left of the cell) with its
## core on `at`, spraying along `heading` (radians, 0 = forward), `size` local units across;
## additive (LIGHT), with a hot glow under it on GLOW.
func shower(canvas: Node2D, layer: int, at: Vector2, heading: float, size: float, alpha: float, cell: int) -> void:
	if alpha <= 0.01 or spark_sheet == null or (layer != Kit.LIGHT and layer != Kit.GLOW):
		return
	if layer == Kit.GLOW:
		if glow != null:
			canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * size * 0.35, Vector2.ONE * size * 0.7), false, Color(Kit.EMBER, 0.4 * alpha))
		return
	var half := spark_sheet.get_width() / 2.0
	var region := Rect2(float(cell % 2) * half, float(posmod(cell, 4) / 2) * half, half, half)
	# The core sits about 12% in from the cell's lower left corner; the spray runs at about
	# 35 degrees above level, so the cell is turned by the rest of `heading`.
	var core := Vector2(-0.38, 0.38) * size
	canvas.draw_set_transform_matrix(base * Transform2D(heading + 0.6, Vector2.ONE, 0.0, at))
	canvas.draw_texture_rect_region(spark_sheet, Rect2(-core - Vector2.ONE * size * 0.5, Vector2.ONE * size), region, Color(1, 1, 1, alpha))
	canvas.draw_set_transform_matrix(base)

func dome_flash(canvas: Node2D, layer: int, foot: Vector2, width: float, alpha: float) -> void:
	if alpha <= 0.01 or flash_art == null or (layer != Kit.LIGHT and layer != Kit.GLOW):
		return
	if layer == Kit.GLOW:
		if glow != null:
			canvas.draw_texture_rect(glow, Rect2(foot + Vector2(-width * 0.6, -width * 0.55), Vector2(width * 1.2, width * 0.7)), false, Color(Kit.GOLD, 0.5 * alpha))
		return
	var size := Vector2(width, width * flash_art.get_height() / float(flash_art.get_width()))
	# The dome's ground line is 86% of the way down the sprite.
	canvas.draw_texture_rect(flash_art, Rect2(foot - Vector2(size.x * 0.5, size.y * 0.86), size), false, Color(1, 1, 1, alpha))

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
## (points scale with his drawing, see `body_scale`).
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
