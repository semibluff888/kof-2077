extends Node2D
## Claude's 言灵 effects: strokes of terracotta ink that run dry into fine hairs, white-gold
## light where her quill writes, lines of glowing handwriting, sheets of old parchment in
## flight, at rest, called home and set off, folded cranes, ivory crescents under her kicks,
## the fourteen lines of 十四行诗, the stage-high book of 鸿篇巨著 and 言灵·长思.
## Each technique lives in vfx/claude/; this node owns the layers, particle pools, contact
## bursts, her pages and the shared drawing helpers, vfx/claude/quill.gd the quill. Shapes
## follow the move clock; particles are emitted from `consume`, which runs after every combat
## step; particles, bursts and the quill advance only with the presentation time EffectsView
## passes in, so hitstop, super freeze, pause and KO freezes hold the whole picture. Combat
## state is only read.
const Kit = preload("res://scripts/presentation/vfx/claude/kit.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const Pool = preload("res://scripts/presentation/vfx/vfx_pool.gd")
const HandTrack = preload("res://scripts/presentation/vfx/hand_track.gd")
const Quill = preload("res://scripts/presentation/vfx/claude/quill.gd")
const LongThought = preload("res://scripts/presentation/vfx/claude/long_thought.gd")
const SILHOUETTE_SHADER = preload("res://scripts/presentation/vfx/shaders/silhouette_add.gdshader")
const ID := "claude"
## Baked textures and writing hand tracks.
const ART := "res://art/effects/claude/"
const TRACKS := "res://art/characters/claude"
## Rows of a strip: painted variants, then the same ones for 言灵·长思 where there are any.
const VARIANTS := 3
const STRIP_ROWS := {"ink": 6.0, "kick": 6.0, "light": 3.0, "script": 3.0}
## How strong each strip is: solid (FRONT), a share of it again as light, its glow (GLOW).
const SOLID := {"ink": 0.94, "kick": 0.62}
const SHARE := {"ink": 0.1, "kick": 0.12}
const HALO := {"ink": 0.16, "kick": 0.16}
## Trail profile (as Lucy's, Yor's and Nezuko's): where the swell peaks, how full, the fullest
## width against the path's `thick`, how many `thick` a trail must show before it is that wide,
## and where along its erosion it starts to lose strength.
const TAPER_BIAS := 1.5
const TAPER_FULLNESS := 0.7
const TRAIL_SLIM := 2.6
const TRAIL_FADE := 0.4
## The dusk of her supers over the stage at full strength.
const WASH := 0.66
## A page drifts this many ticks from where its shot ended to where it hangs, and flickers over
## its last ones.
const PAGE_HEIGHT := 21.0
const SETTLE := 12.0
const FADING := 90.0
## A standing 236 leaves her fingertips at shoulder height: the drawn page starts this far from
## its shot (facing right) and joins it over the first ticks. The shot itself flies level.
const LAUNCH := Vector2(-2.0, -18.6)
const LAUNCH_TICKS := 8.0
## Ticks of a shot's way its trail keeps, and the farthest one can move in a tick.
const TRAIL_POINTS := 9
const SHOT_STEP := 24.0
## The part of a cell the sheet of pages and the cranes fill.
const PAGE_CELL := 192.0 / 135.0
const CRANE_CELL := 256.0 / 210.0
const TECHNIQUES := {
	"stroke": preload("res://scripts/presentation/vfx/claude/stroke.gd"),
	"kick": preload("res://scripts/presentation/vfx/claude/kick.gd"),
	"footnote": preload("res://scripts/presentation/vfx/claude/footnote.gd"),
	"leaf": preload("res://scripts/presentation/vfx/claude/leaf.gd"),
	"crane": preload("res://scripts/presentation/vfx/claude/crane.gd"),
	"call": preload("res://scripts/presentation/vfx/claude/call.gd"),
	"sonnet": preload("res://scripts/presentation/vfx/claude/sonnet.gd"),
	"opus": preload("res://scripts/presentation/vfx/claude/opus.gd"),
	"refusal": preload("res://scripts/presentation/vfx/claude/refusal.gd"),
}
## Every Claude move and the technique drawing it.
const MOVES := {
	"claude_5A": "stroke", "claude_2A": "stroke", "claude_jA": "stroke", "claude_5C": "stroke", "claude_2C": "stroke", "claude_jC": "stroke",
	"claude_5AA": "stroke", "claude_5AAC": "stroke", "claude_6B": "stroke",
	"claude_5B": "kick", "claude_2B": "kick", "claude_jB": "kick", "claude_5D": "kick", "claude_2D": "kick", "claude_jD": "kick",
	"claude_3C": "footnote",
	"claude_236A": "leaf", "claude_236C": "leaf", "claude_236A_held": "leaf", "claude_236C_held": "leaf", "claude_j236A": "leaf", "claude_j236C": "leaf",
	"claude_623A": "crane", "claude_623C": "crane",
	"claude_214B": "call", "claude_214D": "call", "claude_j214B": "call", "claude_j214D": "call", "claude_recall": "call", "claude_burst": "call",
	"claude_super": "sonnet", "claude_max": "opus", "claude_throw": "refusal",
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
var strips: Dictionary = {}
var page_sheet: Texture2D
var crane_sheet: Texture2D
var splash_sheet: Texture2D
var glint_sheet: Texture2D
var book_art: Texture2D
var book_text: Texture2D
var quill_art: Texture2D
var brush: Font
var band: GradientTexture2D
## Ink thrown off a stroke (stretched along its flight), torn paper (pages.png), gold dust.
var drops := Pool.new(1, 1, 260)
var scraps := Pool.new(4, 4, 120)
var motes := Pool.new(1, 1, 260)
var dust := Pool.new(1, 1, 120)
var bursts: Array[Dictionary] = []
var layers: Array[Node2D] = []
var techniques: Dictionary = {}
var quill: RefCounted
var long_thought: RefCounted
## Local-to-canvas transform of the shape being drawn.
var base := Transform2D.IDENTITY
var _ticks: Dictionary = {}
## Her pages in flight as last seen by `consume`: {"owner", "instance", "move", "raw" (the
## shot's own place), "now" (where it is drawn), "points" (its way, oldest first)}.
var _tracks: Array[Dictionary] = []

func _ready() -> void:
	dot = _soft_disc(32, 3.0)
	blob = _soft_disc(64, 1.0)
	for id in ["ink", "light", "script", "kick"]:
		strips[id] = load(ART + id + "-strip.png")
	page_sheet = load(ART + "pages.png")
	crane_sheet = load(ART + "cranes.png")
	splash_sheet = load(ART + "splashes.png")
	glint_sheet = load(ART + "glints.png")
	book_art = load(ART + "book.png")
	book_text = load(ART + "book-text.png")
	quill_art = load(ART + "quill.png")
	brush = load("res://art/fonts/MaShanZheng-display.ttf")
	var falloff := Gradient.new()
	falloff.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	falloff.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	band = GradientTexture2D.new()
	band.gradient = falloff
	band.fill_from = Vector2(0, 0)
	band.fill_to = Vector2(0, 1)
	band.width = 4
	band.height = 64
	drops.fade_in = 0.0
	drops.fade_out = 0.35
	scraps.fade_in = 0.0
	scraps.fade_out = 0.45
	motes.fade_in = 0.1
	motes.fade_out = 0.5
	dust.fade_in = 0.15
	dust.fade_out = 0.6
	for spec in [["ClaudeFloor", -9, "mix"], ["ClaudeAura", -9, "silhouette"], ["ClaudeSigil", -9, "add"], ["ClaudeGlow", -1, "add"], ["ClaudeFront", 0, "mix"],
			["ClaudeLight", 0, "add"]]:
		layers.append(_layer(spec[0], spec[1], spec[2]))
	for key: String in TECHNIQUES:
		techniques[key] = TECHNIQUES[key].new()
		techniques[key].vfx = self
	quill = Quill.new()
	quill.vfx = self
	long_thought = LongThought.new()
	long_thought.vfx = self

## A soft white disc (tinted per particle), its edge `hard` times as steep as a cone's.
static func _soft_disc(size: int, hard: float) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var middle := size * 0.5
	for y in range(size):
		for x in range(size):
			var alpha := clampf((1.0 - Vector2(x + 0.5 - middle, y + 0.5 - middle).length() / (middle - 2.0)) * hard, 0.0, 1.0)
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
	if blend_mode != "silhouette":
		# Writing and streams run round their strip.
		node.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	node.draw.connect(_paint.bind(node, layers.size()))
	add_child(node)
	return node

func handles(move: Resource) -> bool:
	return move != null and MOVES.has(move.id)

func technique(move: Resource) -> RefCounted:
	return techniques[MOVES[move.id]]

func key(move: Resource) -> String:
	return str(move.id).trim_prefix(ID + "_")

func reset() -> void:
	for pool in [drops, scraps, motes, dust]:
		pool.clear()
	bursts.clear()
	_ticks.clear()
	_tracks.clear()
	for each: RefCounted in techniques.values():
		each.reset()
	quill.reset()
	long_thought.reset()
	time = 0.0
	redraw()

func redraw() -> void:
	for layer in layers:
		layer.queue_redraw()

# --- Simulation -------------------------------------------------------------------

func advance(delta: float) -> void:
	time += delta
	for pool in [drops, scraps, motes, dust]:
		pool.advance(delta)
	for burst: Dictionary in bursts:
		burst.age += delta
	bursts = bursts.filter(func(b: Dictionary) -> bool: return b.age < b.life)
	quill.advance(delta)
	redraw()

func consume(events: Array) -> void:
	for f in combat.fighters:
		_emit_fighter(f)
	_track_shots()
	long_thought.consume(events, combat.fighters, actors)
	for event: Dictionary in events:
		match event.type:
			"round_end":
				break
			"page", "page_home", "page_call", "page_end", "focus":
				_page_event(event)
			"throw":
				var thrower = combat.fighters[event.attacker]
				if str(thrower.character) == ID:
					techniques.refusal.release(event, thrower, awakened(event.attacker))
			"hit", "block":
				var move: Resource = combat.moves.get(event.get("move", ""))
				if handles(move) and event.has("attacker"):
					technique(move).contact(event, move, combat.fighters[event.attacker], awakened(event.attacker))
	redraw()

func _emit_fighter(f: RefCounted) -> void:
	if not handles(f.move) or not combat.presents_attack(f.slot) or f.slot >= actors.size():
		_ticks.erase(f.slot)
		return
	var last: Array = _ticks.get(f.slot, [-1, -1])
	var from: int = int(last[1]) + 1 if int(last[0]) == f.attack_instance else 0
	var drawing: RefCounted = technique(f.move)
	for tick in range(from, f.move_frame + 1):
		drawing.emit(f, actors[f.slot], tick)
	_ticks[f.slot] = [f.attack_instance, f.move_frame]

## What becomes of her pages: a glint where one comes to rest, reaches her hand or is called,
## one set off blooms, one that ends comes down (torn when she was hit).
func _page_event(event: Dictionary) -> void:
	var f = combat.fighters[event.attacker]
	var at: Vector2 = event.get("position", Vector2(f.x + f.facing * 22.0, f.y - 55.0))
	var seed: int = int(absf(at.x) * 7.0) + int(f.slot) * 131
	match event.type:
		"page":
			glint_burst(at, 22.0, 1, 0.22, seed)
		"page_home":
			glint_burst(at, 26.0, 1, 0.2, seed)
			mote_burst(at, 5, Vector2(0.0, -0.4), 20.0, 80.0, seed)
		"focus":
			glint_burst(at, 60.0, 0, 0.26, seed)
			mote_burst(at, 14, Vector2.ZERO, 40.0, 140.0, seed)
		"page_call":
			if event.why == "burst":
				bursts.append({"kind": "bloom", "at": at, "age": 0.0, "life": 0.42, "facing": 1.0, "seed": seed})
				scrap_burst(at, 9, Vector2(0.0, -0.2), 125.0, seed, 1.25)
				drop_burst(at, 9, Vector2.ZERO, 50.0, 150.0, seed + 1, true)
			else:
				glint_burst(at, 24.0, 1, 0.16, seed)
		"page_end":
			if event.why == "scatter":
				scrap_burst(at, 5, Vector2(0.0, -0.4), 60.0, seed, 1.0)
			else:
				page_fall(at, seed)

## Where a shot is drawn: level shots of a standing 236 leave her fingertips and join their own
## line over the first ticks.
func _shot_place(p: Dictionary, move: Resource, ahead: float) -> Vector2:
	var at := Vector2(p.x, p.y)
	var moving: bool = int(p.get("pause", 0)) == 0
	if moving:
		at += Vector2(p.vx, p.get("vy", 0.0)) * ahead
	if key(move).begins_with("236"):
		var flown := clampf((float(move.projectile_lifetime - int(p.life)) + (ahead if moving else 0.0)) / LAUNCH_TICKS, 0.0, 1.0)
		at += Vector2(LAUNCH.x * p.facing, LAUNCH.y) * (1.0 - smoothstep(0.0, 1.0, flown))
	return at

## Follows her pages in flight. Several called home share one attack, so each is matched to the
## nearest one it can have been.
func _track_shots() -> void:
	var next: Array[Dictionary] = []
	for p: Dictionary in combat.projectiles:
		var move: Resource = combat.moves.get(str(p.move))
		if not handles(move):
			continue
		var raw := Vector2(p.x, p.y)
		var known := -1
		for n in range(_tracks.size()):
			var track: Dictionary = _tracks[n]
			if track.owner == p.owner and track.instance == p.instance and track.move == str(p.move) and raw.distance_to(track.raw) <= SHOT_STEP \
					and (known < 0 or raw.distance_to(track.raw) < raw.distance_to(_tracks[known].raw)):
				known = n
		var kept: Dictionary = {"owner": p.owner, "instance": p.instance, "move": str(p.move), "points": PackedVector2Array()}
		if known >= 0:
			kept = _tracks[known]
			_tracks.remove_at(known)
		var points: PackedVector2Array = kept.points
		var place := _shot_place(p, move, 0.0)
		if points.is_empty() or points[-1].distance_to(place) > 0.2:
			points.append(place)
			if points.size() > 1 and int(p.life) % 2 == 0:
				mote_burst(place, 1, Vector2(-signf(float(p.vx)), -0.2), 10.0, 40.0, int(p.instance) * 97 + points.size() + int(p.life) * 7, 0.8)
		while points.size() > TRAIL_POINTS:
			points.remove_at(0)
		kept.points = points
		kept.raw = raw
		kept.now = place
		next.append(kept)
	_tracks = next

## Her pages in flight right now (tests).
func shots() -> int:
	return _tracks.size()

func _track_of(p: Dictionary, move: Resource) -> Dictionary:
	var raw := Vector2(p.x, p.y)
	for track: Dictionary in _tracks:
		if track.owner == p.owner and track.instance == p.instance and track.move == str(p.move) and raw.distance_to(track.raw) < 0.5:
			return track
	return {"owner": p.owner, "instance": p.instance, "move": str(p.move), "points": PackedVector2Array([_shot_place(p, move, 0.0)]), "raw": raw, "now": raw}

# --- Particles and bursts ------------------------------------------------------------

## Drops of ink flung from `at` along `way`.
func drop_burst(at: Vector2, count: int, way: Vector2, slow: float, fast: float, seed: int, awakened_form: bool) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) * 0.75 + way).normalized()
		var tint: Color = Kit.ink(awakened_form).lerp(Kit.GOLD, 0.7 if n % 4 == 3 else 0.12 * rand(seed, n + 30))
		drops.spawn(at + direction * 2.0, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.2, 0.42, rand(seed, n + 100)), lerpf(1.3, 3.0, pow(rand(seed, n + 150), 1.6)), 0,
			Color(tint, 0.96), 260.0, 1.5, 0.0, 0.0, 0.55, 1.1)

## Torn sheets tumbling from `at`, already `spread` round it on their first frame.
func scrap_burst(at: Vector2, count: int, bias: Vector2, speed: float, seed: int, size: float, spread: float = 3.0) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias).normalized()
		scraps.spawn(at + direction * spread * lerpf(0.4, 1.0, rand(seed, n + 90)), direction * speed * lerpf(0.4, 1.0, rand(seed, n + 20)), lerpf(0.42, 0.8, rand(seed, n + 40)), lerpf(6.0, 10.5, rand(seed, n + 50)) * size,
			int(rand(seed, n + 80) * 16.0), Color.WHITE, 95.0, 2.4, rand(seed, n + 60) * TAU, rand(seed, n + 70) * 12.0 - 6.0, 0.85)

## Gold dust drifting off `at`, leaning `bias`.
func mote_burst(at: Vector2, count: int, bias: Vector2, slow: float, fast: float, seed: int, size: float = 1.0) -> void:
	for n in range(count):
		var direction := (Vector2.from_angle(rand(seed, n) * TAU) + bias * 0.9).normalized()
		motes.spawn(at + direction * 2.0, direction * lerpf(slow, fast, rand(seed, n + 50)), lerpf(0.28, 0.6, rand(seed, n + 100)), lerpf(0.9, 2.0, rand(seed, n + 150)) * size, 0,
			Kit.GOLD.lerp(Kit.WHITE, 0.5 * rand(seed, n + 20)), -14.0, 2.4, 0.0, 0.0, 0.4)

## Dust rolling out along the floor from `at`, leaning `bias.x`, raised over `spread` to either side.
func dust_burst(at: Vector2, count: int, bias: Vector2, seed: int, size: float = 1.0, spread: float = 6.0) -> void:
	for n in range(count):
		var side := rand(seed, n) * 2.0 - 1.0
		var velocity := Vector2(side * 60.0 + bias.x * 90.0, -lerpf(6.0, 26.0, rand(seed, n + 10)) + bias.y * 40.0) * lerpf(0.5, 1.0, rand(seed, n + 20))
		dust.spawn(at + Vector2(side * spread, -2.0), velocity, lerpf(0.4, 0.65, rand(seed, n + 30)), lerpf(10.0, 18.0, rand(seed, n + 40)) * size, 0,
			Color(Kit.DUST, lerpf(0.28, 0.46, rand(seed, n + 50))), -10.0, 2.6, 0.0, 0.0, 2.2)

func glint_burst(at: Vector2, size: float, cell: int, life: float, seed: int, strength: float = 1.0, behind: bool = false) -> void:
	_add_burst({"kind": "glint", "at": at, "behind": behind, "age": 0.0, "life": life, "size": size, "cell": cell, "facing": 1.0, "seed": seed, "strength": strength})

func splash_burst(at: Vector2, size: float, facing: float, seed: int, life: float = 0.26, awakened_form: bool = false, angle: float = 0.0) -> void:
	_add_burst({"kind": "splash", "at": at, "age": 0.0, "life": life, "size": size, "facing": facing, "seed": seed, "awake": awakened_form, "angle": angle})

## A ring of writing running out across the floor from `at` (world, on the floor).
func floor_burst(at: Vector2, from: float, to: float, life: float, alpha: float, awakened_form: bool) -> void:
	_add_burst({"kind": "floor", "at": at, "age": 0.0, "life": life, "size": from, "to": to, "alpha": alpha, "facing": 1.0, "seed": 0, "awake": awakened_form})

## A sheet let go: it sways down to the floor and fades.
func page_fall(at: Vector2, seed: int, height: float = PAGE_HEIGHT * 0.92) -> void:
	_add_burst({"kind": "fall", "size": height, "at": at, "age": 0.0, "life": 0.95, "facing": 1.0, "seed": seed})

func _add_burst(burst: Dictionary) -> void:
	bursts.append(burst)
	while bursts.size() > 60:
		bursts.pop_front()

## Contact: a flick of ink through the point of impact and a small star of light, whose first
## frame is already full size (hitstop holds it there), and drops thrown on. A guarded blow
## only glances: a pale star, a few drops back. `scale` grows it all (light 0.5, heavy 0.75,
## special 1, a super's last blow more, with rays).
func strike(event: Dictionary, attacker: RefCounted, scale: float, awakened_form: bool) -> void:
	var at: Vector2 = event.position
	var facing := float(attacker.facing)
	var seed: int = attacker.attack_instance * 977 + int(event.get("segment", 0)) * 31 + attacker.slot * 13
	if event.type == "block":
		glint_burst(at, 19.0, 1, 0.12, seed, 0.75)
		drop_burst(at, 5, Vector2(-facing, -0.7), 50.0, 120.0, seed, awakened_form)
		return
	splash_burst(at + Vector2(facing * 3.0, 0.0), 34.0 + 24.0 * minf(scale, 1.6), facing, seed, 0.18 + 0.08 * minf(scale, 1.6), awakened_form)
	glint_burst(at, 20.0 + 18.0 * minf(scale, 1.8), 4 if scale >= 1.5 else [0, 1, 6, 8][int(rand(seed, 7) * 4.0)], 0.13 + 0.05 * minf(scale, 1.6), seed, 0.85)
	drop_burst(at, int(4 + 8 * scale), Vector2(facing, -0.35), 70.0, 210.0, seed, awakened_form)
	if scale >= 1.5:
		_add_burst({"kind": "rays", "at": at, "age": 0.0, "life": 0.24, "size": 50.0 * scale, "facing": facing, "seed": seed + 2})
		mote_burst(at, 16, Vector2(facing * 0.4, -0.3), 80.0, 260.0, seed + 3, 1.3)

## A page goes through them: one long brush cut along its way (`way` 1 the way she faces, -1
## back toward her), ink and torn paper thrown out with it.
func page_strike(event: Dictionary, attacker: RefCounted, awakened_form: bool, way: float, scale: float) -> void:
	var at: Vector2 = event.position
	var facing := float(attacker.facing) * way
	var seed: int = attacker.attack_instance * 977 + int(event.get("segment", 0)) * 31 + int(absf(at.x)) % 53
	if event.type == "block":
		strike(event, attacker, 1.0, awakened_form)
		scrap_burst(at, 3, Vector2(-facing, -0.6), 70.0, seed + 4, 0.8)
		return
	_add_burst({"kind": "cut", "at": at, "age": 0.0, "life": 0.4, "size": scale, "facing": facing, "seed": seed, "awake": awakened_form})
	splash_burst(at + Vector2(facing * 6.0, -2.0), 62.0 * scale, facing, seed + 1, 0.32, awakened_form)
	glint_burst(at, 46.0 * scale, 0, 0.2, seed + 2)
	drop_burst(at, int(16 * scale), Vector2(facing, -0.35), 80.0, 260.0, seed + 3, awakened_form)
	scrap_burst(at, int(6 * scale), Vector2(facing * 0.9, -0.5), 120.0, seed + 4, 0.95)

# --- Drawing ---------------------------------------------------------------------------

func _paint(canvas: Node2D, layer: int) -> void:
	if camera == null or combat == null:
		return
	if combat.phase in ["intro", "fight", "round_end"]:
		long_thought.draw_all(canvas, layer, combat.fighters, actors)
	if combat.phase in ["fight", "round_end"]:
		_draw_pages(canvas, layer)
		for f in combat.fighters:
			if handles(f.move) and combat.presents_attack(f.slot) and f.slot < actors.size():
				set_base(canvas, frame_transform(f.x, f.y, f.facing))
				technique(f.move).draw(canvas, layer, f, actors[f.slot])
		for p: Dictionary in combat.projectiles:
			var move: Resource = combat.moves.get(str(p.move))
			if handles(move):
				var track := _track_of(p, move).duplicate()
				track.now = _shot_place(p, move, frac)
				set_base(canvas, world_transform(track.now))
				technique(move).draw_shot(canvas, layer, p, track, awakened(int(p.owner)))
		for each: RefCounted in techniques.values():
			each.draw_lingering(canvas, layer)
	for burst: Dictionary in bursts:
		_draw_burst(canvas, layer, burst)
	canvas.draw_set_transform(Vector2.ZERO)
	var to_screen := Callable(camera, "point")
	match layer:
		Kit.FRONT:
			dust.draw(canvas, blob, to_screen, camera.zoom)
			scraps.draw(canvas, page_sheet, to_screen, camera.zoom)
			drops.draw(canvas, dot, to_screen, camera.zoom)
		Kit.LIGHT:
			motes.draw(canvas, dot, to_screen, camera.zoom, 0.95)
	quill.draw(canvas, layer)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Her pages at rest: a sheet turning slowly in the air over a soft light.
func _draw_pages(canvas: Node2D, layer: int) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	for page_state: Dictionary in combat.pages:
		var age: float = float(page_state.age) + frac
		var k := clampf(age / SETTLE, 0.0, 1.0)
		var phase := float(int(absf(float(page_state.from)) * 13.0) % 628) * 0.01
		var at := Vector2(lerpf(page_state.from, page_state.x, 1.0 - (1.0 - k) * (1.0 - k)), float(page_state.y) + sin(age * 0.06 + phase) * 2.2)
		var alpha := 1.0 if page_state.life >= FADING else 0.55 + 0.45 * sin(age * 0.45)
		set_base(canvas, world_transform(at))
		match layer:
			Kit.GLOW:
				light(canvas, Vector2.ZERO, 25.0, Color(Kit.AMBER, 0.42 * alpha))
			Kit.FRONT:
				var turn: float = 1.5 + 1.5 * sin(age * 0.05 + phase)
				page(canvas, Vector2.ZERO, clampi(int(roundf(turn)), 0, 3), PAGE_HEIGHT, sin(age * 0.043 + phase) * 0.14, alpha)
			Kit.LIGHT:
				light(canvas, Vector2.ZERO, 15.0, Color(Kit.GOLD, 0.14 * alpha))
				# Now and then a glint runs over it.
				var shine := fposmod(age + phase * 20.0, 96.0) / 14.0
				if shine < 1.0:
					glint(canvas, layer, Vector2(lerpf(-6.0, 6.0, shine), lerpf(7.0, -8.0, shine)), 15.0, sin(PI * shine) * 0.8 * alpha, 1, 0.0)

func _draw_burst(canvas: Node2D, layer: int, burst: Dictionary) -> void:
	var k: float = burst.age / burst.life
	var seed: int = burst.seed
	set_base(canvas, world_transform(burst.at, burst.facing))
	match burst.kind:
		"glint":
			# One behind the fighters keeps its light off them.
			if burst.behind and layer != Kit.SIGIL:
				return
			glint(canvas, Kit.LIGHT if burst.behind else layer, Vector2.ZERO, float(burst.size) * (0.92 + 0.22 * k), (1.0 - smoothstep(0.25, 1.0, k)) * float(burst.strength), int(burst.cell), 0.0)
		"splash":
			if layer == Kit.FRONT:
				var cell := int(rand(seed, 3) * 9.0)
				var side := splash_sheet.get_width() / 3.0
				var size := float(burst.size) * (0.95 + 0.25 * k)
				var tint := Color(1.0, 0.95, 0.72) if burst.awake else Color.WHITE
				canvas.draw_set_transform_matrix(base * Transform2D(float(burst.angle) + (rand(seed, 5) - 0.5) * 0.5, Vector2.ZERO))
				canvas.draw_texture_rect_region(splash_sheet, Rect2(-size * 0.42, -size * 0.55, size, size), Rect2((cell % 3) * side, (cell / 3) * side, side, side),
					Color(tint, 1.0 - smoothstep(0.35, 1.0, k)))
		"cut":
			_draw_cut(canvas, layer, burst, k)
		"rays":
			if layer == Kit.LIGHT:
				rays(canvas, seed, 11, float(burst.size) * (0.6 + 0.4 * k), 0.75 * (1.0 - k))
		"floor":
			var open := 1.0 - pow(1.0 - k, 2.5)
			floor_ring(canvas, layer, Vector2.ZERO, lerpf(float(burst.size), float(burst.to), open), float(burst.alpha) * (1.0 - smoothstep(0.45, 1.0, k)), k * 0.35, burst.awake)
		"fall":
			if layer == Kit.FRONT:
				var sway: float = float(burst.age) * 7.0 + seed
				var down: float = minf(26.0 * burst.age + 16.0 * burst.age * burst.age, maxf(0.0, combat.FLOOR_Y - 2.0 - burst.at.y))
				page(canvas, Vector2(sin(sway) * 6.0, down), posmod(int(sway * 1.6), 16), float(burst.size), sin(sway) * 0.4, 1.0 - smoothstep(0.55, 1.0, k))
		"bloom":
			_draw_bloom(canvas, layer, burst, k)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## The brush cut of a page that struck: wet at the head, its hairs drying out behind.
func _draw_cut(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var scale: float = burst.size
	var head := minf(1.0, 0.72 + k * 3.0)
	var gone := smoothstep(0.25, 1.0, k)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(25):
		var s := n / 24.0
		var u := lerpf(gone * 0.8, head, s)
		points.append(Vector2(lerpf(-40.0, 66.0, u), 7.0 - 14.0 * u - sin(u * PI) * 5.0) * scale)
		widths.append(12.0 * scale * taper(s) * (1.0 - 0.5 * gone))
		tint.append(Color(1, 1, 1, (1.0 - gone) * smoothstep(0.0, 0.2, s)))
	match layer:
		Kit.GLOW:
			band_glow(canvas, points, 26.0 * scale, Color(Kit.tone(burst.awake), 0.3 * (1.0 - gone)))
		Kit.FRONT:
			strip(canvas, points, widths, tint, "ink", int(burst.seed), burst.awake)
			for side: float in [-1.0, 1.0]:
				var beside := PackedVector2Array()
				for n in range(points.size()):
					beside.append(points[n] * Vector2(0.86, 1.0) + Vector2(6.0 * side, side * (6.5 + 2.0 * n / 24.0)) * scale)
				strip(canvas, beside, scaled(widths, 0.24), tint, "ink", int(burst.seed) + 1, burst.awake)
		Kit.LIGHT:
			strip(canvas, points, scaled(widths, 0.95), tint, "light", int(burst.seed))

## A page set off: light, a ring of its own writing running out, the sheet itself going up.
func _draw_bloom(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	var out := 1.0 - pow(1.0 - k, 3.0)
	match layer:
		Kit.GLOW:
			light(canvas, Vector2.ZERO, 52.0, Color(Kit.AMBER, 0.42 * (1.0 - k)))
		Kit.FRONT:
			if k < 0.4:
				page(canvas, Vector2.ZERO, 0, PAGE_HEIGHT * (1.1 + 1.6 * k), 0.0, 1.0 - k / 0.4)
		Kit.LIGHT:
			glint(canvas, layer, Vector2.ZERO, 78.0 * (0.9 + 0.3 * k), 0.72 * (1.0 - smoothstep(0.1, 0.75, k)), 4, 0.0)
			var radius := lerpf(15.0, 39.0, out)
			ring_of_writing(canvas, Vector2.ZERO, Vector2(radius, radius), lerpf(11.0, 7.0, out), 1.0 - smoothstep(0.3, 1.0, k), k * 0.25, int(burst.seed), -PI, PI)

## Canvas transform of a fighter-local frame at world (x, y) facing `facing`.
func frame_transform(x: float, y: float, facing: float) -> Transform2D:
	return Transform2D(0.0, Vector2(camera.zoom * facing, camera.zoom), 0.0, camera.point(Vector2(x, y)))

## A canvas transform at a world point, in world units, mirrored only when asked.
func world_transform(at: Vector2, facing: float = 1.0) -> Transform2D:
	return Transform2D(0.0, Vector2(camera.zoom * facing, camera.zoom), 0.0, camera.point(at))

func set_base(canvas: Node2D, transform: Transform2D) -> void:
	base = transform
	canvas.draw_set_transform_matrix(base)

## Her drawing scale is 1 (CharacterDefinition.model_scale); the shared technique helpers ask.
func body_scale() -> float:
	return 1.0

## The fingertips of her writing hand on drawing `index` of `clip`, fighter-local, or Vector2.INF.
func hand(actor: Node2D, clip: String, index: int) -> Vector2:
	if actor == null or actor.visual == null:
		return Vector2.INF
	var source: Array = actor.visual.drawing_source(clip, index)
	var pose := HandTrack.pose(TRACKS, source[0], source[1])
	return actor.canvas_to_local(pose[1]) if pose.size() == 2 else Vector2.INF

# --- Strips ------------------------------------------------------------------------------

## A trail's width along its visible stretch, `s` from its tail (0) to its head (1).
static func taper(s: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(s, 0.0, 1.0), TAPER_BIAS)), 0.0), TAPER_FULLNESS)

## How strong a trail still is as its tail runs from 0 to 1 (exactly nothing at 1).
static func trail_strength(tail: float) -> float:
	return 1.0 - smoothstep(TRAIL_FADE, 1.0, tail)

## True when a stroke through `points` turns clockwise on screen (its outer side on the left).
static func bends_right(points: PackedVector2Array) -> bool:
	var turn := 0.0
	for n in range(1, points.size() - 1):
		var a := points[n] - points[n - 1]
		var b := points[n + 1] - points[n]
		turn += a.x * b.y - a.y * b.x
	return turn >= 0.0

## One row of strip `id` laid through `points` (tail first), as it was painted.
func strip(canvas: Node2D, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, id: String, variant: int, awakened_form: bool = false,
		outer_left: bool = true) -> void:
	var rows: float = STRIP_ROWS[id]
	var row := float(posmod(variant, VARIANTS) + (VARIANTS if awakened_form and rows > VARIANTS else 0))
	var top := (row + 0.02) / rows
	var bottom := (row + 0.98) / rows
	Ribbon.draw(canvas, points, widths, tint, strips[id], 0.0, 0.0, top if outer_left else bottom, bottom if outer_left else top)

## A stroke of ink or a kick's crescent through `points` on all its layers.
func stroke(canvas: Node2D, layer: int, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, awakened_form: bool, variant: int, id: String) -> void:
	if points.size() < 2:
		return
	var left := bends_right(points)
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, scaled(widths, 2.4), tinted(tint, Color(Kit.tone(awakened_form), HALO[id])), band)
		Kit.FRONT:
			strip(canvas, points, widths, tinted(tint, Color(1, 1, 1, SOLID[id])), id, variant, awakened_form, left)
		Kit.LIGHT:
			strip(canvas, points, widths, tinted(tint, Color(1, 1, 1, SHARE[id])), id, variant, awakened_form, left)

## Points, widths (1 at the fullest) and strengths of `path` between its eroding tail and head.
func _along(path: RefCounted, head: float, tail: float, alpha: float, count: int = 26) -> Array:
	var from := clampf(tail, 0.0, head)
	var strength := alpha * trail_strength(tail)
	var full := clampf((head - from) * float(path.length) / (float(path.thick) * TRAIL_SLIM), 0.0, 1.0)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(count):
		var s := n / (count - 1.0)
		points.append(path.point(lerpf(from, head, s), 0.0))
		widths.append(full * taper(s))
		tint.append(Color(1, 1, 1, strength * smoothstep(0.0, 0.16, s)))
	return [points, widths, tint]

## A stroke along `path`, drawn out to `head` and eroding behind `tail`.
func arc_stroke(canvas: Node2D, layer: int, path: RefCounted, head: float, tail: float, alpha: float, awakened_form: bool, variant: int, width: float = 1.0, id: String = "ink") -> void:
	if head <= 0.02 or tail >= 1.0 or alpha <= 0.01 or not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var line := _along(path, head, tail, alpha)
	stroke(canvas, layer, line[0], scaled(line[1], float(path.thick) * width), line[2], awakened_form, variant, id)

## A line of light along `path` (LIGHT).
func arc_light(canvas: Node2D, path: RefCounted, head: float, tail: float, width: float, alpha: float, variant: int) -> void:
	if head <= 0.02 or tail >= 1.0:
		return
	var line := _along(path, head, tail, alpha)
	strip(canvas, line[0], scaled(line[1], width), line[2], "light", variant)

## A line of writing standing on `path` (LIGHT).
func arc_writing(canvas: Node2D, path: RefCounted, head: float, tail: float, height: float, alpha: float, variant: int) -> void:
	if head <= 0.05 or tail >= 1.0:
		return
	var line := _along(path, head, tail, alpha)
	var widths := PackedFloat32Array()
	for n in range(line[1].size()):
		widths.append(height)
	writing(canvas, line[0], widths, line[2], Color.WHITE, variant, 0.0, minf(1.0, float(path.length) / (height * 9.0)) * head)

## A loose hair of ink beside `path`, `offset` across it.
func hair(canvas: Node2D, path: RefCounted, head: float, tail: float, offset: float, width: float, awakened_form: bool, variant: int) -> void:
	if head <= 0.05 or tail >= 1.0:
		return
	var from := clampf(tail, 0.0, head)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(22):
		var s := n / 21.0
		var u := lerpf(from, head, s)
		points.append(path.point(u, offset * (0.7 + 0.5 * sin(u * PI))))
		widths.append(width * taper(s))
		tint.append(Color(1, 1, 1, trail_strength(tail) * smoothstep(0.0, 0.2, s)))
	strip(canvas, points, widths, tint, "ink", variant + 1, awakened_form)

## A line of her handwriting through `points`, as light (additive layers) or, tinted dark, as
## ink. `share` is how much of the painted line it shows from `offset` on, so that a line being
## written does not stretch.
func writing(canvas: Node2D, points: PackedVector2Array, widths: PackedFloat32Array, tint: PackedColorArray, tone: Color, variant: int, offset: float, share: float) -> void:
	if points.size() < 2 or share <= 0.01:
		return
	var length := 0.0
	for n in range(1, points.size()):
		length += points[n].distance_to(points[n - 1])
	if length < 0.5:
		return
	var row := float(posmod(variant, VARIANTS))
	Ribbon.draw(canvas, points, widths, tinted(tint, tone), strips.script, length / share, offset, (row + 0.03) / 3.0, (row + 0.97) / 3.0)

## An ellipse of writing round `centre` between two angles (0 at its right, PI / 2 nearest the
## viewer), turned on by `spin` (texture lengths).
func ring_of_writing(canvas: Node2D, centre: Vector2, radii: Vector2, height: float, alpha: float, spin: float, variant: int, from: float, to: float, tone: Color = Color.WHITE) -> void:
	if alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var count := maxi(12, int(44.0 * (to - from) / TAU))
	for n in range(count + 1):
		# From the left over the near side to the right the writing stands upright.
		var angle := lerpf(to, from, n / float(count))
		points.append(centre + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
		widths.append(height)
		tint.append(Color(1, 1, 1, alpha))
	writing(canvas, points, widths, tint, tone, variant, fposmod(spin, 1.0) - (to / TAU), (to - from) / TAU)

## A ring of writing round something: its far half behind the fighters (SIGIL), its near half in
## front (LIGHT). `tilt` leans it.
func writing_ring(canvas: Node2D, layer: int, centre: Vector2, radii: Vector2, height: float, tilt: float, alpha: float, spin: float, variant: int) -> void:
	if alpha <= 0.01 or not layer in [Kit.SIGIL, Kit.LIGHT]:
		return
	var here := base
	canvas.draw_set_transform_matrix(here * Transform2D(tilt, centre))
	if layer == Kit.SIGIL:
		ring_of_writing(canvas, Vector2.ZERO, radii, height * 0.86, alpha * 0.6, spin, variant, -PI, 0.0)
	else:
		ring_of_writing(canvas, Vector2.ZERO, radii, height, alpha, spin, variant, 0.0, PI)
	canvas.draw_set_transform_matrix(here)

## A ring of writing lying on the floor round `at` (base on the floor): dark on FLOOR so it
## reads on a light floor, its light on SIGIL.
func floor_ring(canvas: Node2D, layer: int, at: Vector2, radius: float, alpha: float, spin: float, awakened_form: bool) -> void:
	if alpha <= 0.01 or radius < 1.0 or not layer in [Kit.FLOOR, Kit.SIGIL]:
		return
	var here := base
	canvas.draw_set_transform_matrix(here * Transform2D(0.0, Vector2(1.0, Kit.FLOOR_SQUASH), 0.0, at))
	var tone := Color(Kit.SEPIA, 0.5) if layer == Kit.FLOOR else (Color(1.0, 0.95, 0.8) if awakened_form else Color.WHITE)
	var height := minf(radius * 0.5, 17.0)
	ring_of_writing(canvas, Vector2.ZERO, Vector2.ONE * radius, height, alpha, spin, 0, -PI, PI, tone)
	var line := Ribbon.arc(Vector2.ZERO, Vector2.ONE * (radius + height * 0.62), -PI, PI, 45)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(line.size()):
		widths.append(2.4)
		tint.append(Color(Kit.SEPIA if layer == Kit.FLOOR else Kit.GOLD, alpha * (0.4 if layer == Kit.FLOOR else 0.8)))
	Ribbon.draw(canvas, line, widths, tint, band)
	canvas.draw_set_transform_matrix(here)

## A soft glow along `points`.
func band_glow(canvas: Node2D, points: PackedVector2Array, width: float, tone: Color) -> void:
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var s := n / float(points.size() - 1)
		widths.append(width)
		tint.append(Color(tone, tone.a * smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.85, 1.0, s))))
	Ribbon.draw(canvas, points, widths, tint, band)

## The fine thread of light from the page at `from` (world, the base) to `to` (world).
func thread(canvas: Node2D, from: Vector2, to: Vector2, alpha: float, phase: float) -> void:
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var way := to - from
	if way.length() < 4.0:
		return
	for n in range(21):
		var s := n / 20.0
		points.append(way * s + way.orthogonal().normalized() * sin(s * PI) * sin(phase * 9.0 + s * 6.0) * 2.2)
		widths.append(1.3)
		tint.append(Color(Kit.GOLD, alpha * (0.5 + 0.5 * sin(s * 9.0 - phase * 26.0))))
	Ribbon.draw(canvas, points, widths, tint, band)

# --- Pages in flight --------------------------------------------------------------------------

## The way a shot has come, relative to where it is drawn now, oldest first.
func _way(track: Dictionary, count: int) -> PackedVector2Array:
	var points := PackedVector2Array(track.points)
	if points.is_empty() or points[-1].distance_to(track.now) > 0.1:
		points.append(track.now)
	if points.size() < 2:
		return PackedVector2Array()
	for n in range(points.size()):
		points[n] -= track.now
	return Ribbon.resample(points, count)

## The streak behind a page: ink on FRONT, light on LIGHT, a soft band on GLOW.
func page_trail(canvas: Node2D, layer: int, track: Dictionary, width: float, alpha: float, awakened_form: bool, variant: int) -> void:
	var points := _way(track, 22)
	if points.is_empty():
		return
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var s := n / float(points.size() - 1)
		widths.append(width * (0.15 + 0.85 * pow(s, 0.8)))
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.45, s)))
	match layer:
		Kit.GLOW:
			Ribbon.draw(canvas, points, widths, tinted(tint, Color(Kit.tone(awakened_form), 0.6)), band)
		Kit.FRONT:
			strip(canvas, points, widths, tint, "ink", variant, awakened_form)
		Kit.LIGHT:
			strip(canvas, points, widths, tint, "light", variant)

## A strip of writing fluttering behind a page, `offset` below its middle (LIGHT).
func flutter(canvas: Node2D, track: Dictionary, offset: float, height: float, alpha: float, variant: int) -> void:
	var points := _way(track, 24)
	if points.is_empty():
		return
	var length := points[0].length()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var across := -points[0].normalized().orthogonal() if length > 1.0 else Vector2.DOWN
	if across.y < 0.0:
		across = -across
	for n in range(points.size()):
		var s := n / float(points.size() - 1)
		points[n] += across * (offset + sin(s * 6.5 + time * 22.0 + variant) * 3.4 * (1.0 - s))
		widths.append(height)
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.5, s) * (1.0 - 0.6 * smoothstep(0.88, 1.0, s))))
	writing(canvas, points, widths, tint, Color.WHITE, variant, time * 0.4, length / maxf(1.0, height * 9.0))

# --- Pictures ---------------------------------------------------------------------------------

func light(canvas: Node2D, at: Vector2, radius: float, tone: Color) -> void:
	if glow != null and tone.a > 0.005:
		canvas.draw_texture_rect(glow, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, tone)

## A burst of light (a cell of glints.png), `size` across: LIGHT, with a soft glow on GLOW.
func glint(canvas: Node2D, layer: int, at: Vector2, size: float, alpha: float, cell: int, angle: float) -> void:
	if alpha <= 0.01:
		return
	if layer == Kit.GLOW:
		light(canvas, at, size * 0.5, Color(Kit.AMBER, 0.24 * alpha))
	elif layer == Kit.LIGHT:
		var side := glint_sheet.get_width() / 3.0
		var here := base
		canvas.draw_set_transform_matrix(here * Transform2D(angle, at))
		canvas.draw_texture_rect_region(glint_sheet, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), Rect2((cell % 3) * side, (cell / 3) * side, side, side), Color(1, 1, 1, alpha))
		canvas.draw_set_transform_matrix(here)

## One drawing of the tumbling sheet (a cell of pages.png), `height` tall.
func page(canvas: Node2D, at: Vector2, cell: int, height: float, angle: float, alpha: float, stretch: Vector2 = Vector2.ONE) -> void:
	if alpha <= 0.01 or height <= 0.5:
		return
	var side := page_sheet.get_width() / 4.0
	var size := height * PAGE_CELL
	var here := base
	canvas.draw_set_transform_matrix(here * Transform2D(angle, at) * Transform2D(0.0, stretch, 0.0, Vector2.ZERO))
	canvas.draw_texture_rect_region(page_sheet, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), Rect2((cell % 4) * side, (cell / 4) * side, side, side), Color(1, 1, 1, alpha))
	canvas.draw_set_transform_matrix(here)

## One drawing of the crane's wing beat, `size` across, flying `toward` (1 right), climbing by
## `angle`; darker and smaller on the far side (`near` 0).
func crane(canvas: Node2D, at: Vector2, cell: int, size: float, toward: float, angle: float, alpha: float, near: float) -> void:
	if alpha <= 0.01 or size <= 0.5:
		return
	var side := Vector2(crane_sheet.get_width() / 3.0, crane_sheet.get_height() / 2.0)
	var box := size * CRANE_CELL
	var here := base
	var shade := lerpf(0.72, 1.0, near)
	canvas.draw_set_transform_matrix(here * Transform2D(0.0, Vector2(toward, 1.0), 0.0, at) * Transform2D(angle, Vector2.ZERO))
	canvas.draw_texture_rect_region(crane_sheet, Rect2(-Vector2.ONE * box * 0.5, Vector2.ONE * box), Rect2((cell % 3) * side.x, (cell / 3) * side.y, side.x, side.y), Color(shade, shade, shade, alpha))
	canvas.draw_set_transform_matrix(here)

## One brush character centred on `at`, `size` tall, with an outline when `edge` has alpha.
func character(canvas: Node2D, letter: String, at: Vector2, size: float, tone: Color, edge: Color, squeeze: float = 1.0, angle: float = 0.0) -> void:
	if tone.a <= 0.01:
		return
	var points := clampi(int(size * camera.zoom), 24, 340)
	var extent := brush.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var origin := Vector2(-extent.x * 0.5, (brush.get_ascent(points) - brush.get_descent(points)) * 0.5)
	var here := base
	canvas.draw_set_transform_matrix(here * Transform2D(angle, at) * Transform2D(0.0, Vector2(squeeze, 1.0) * size / points, 0.0, Vector2.ZERO))
	if edge.a > 0.0:
		canvas.draw_char_outline(brush, origin, letter, points, maxi(2, points / 5), edge)
	canvas.draw_char(brush, origin, letter, points, tone)
	canvas.draw_set_transform_matrix(here)

## A line of the poem centred on `at` (fighter-local), gold on dark ink, its characters `pitch`
## of their size apart. It reads left to right whichever way she faces.
func verse(canvas: Node2D, f: RefCounted, at: Vector2, text: String, size: float, pitch: float, alpha: float, awakened_form: bool) -> void:
	set_base(canvas, world_transform(Vector2(f.x, f.y)))
	var tone := Color(Kit.WHITE.lerp(Kit.GOLD, 0.25 if awakened_form else 0.5), alpha)
	for n in range(text.length()):
		character(canvas, text[n], Vector2(at.x * f.facing + (n - (text.length() - 1) * 0.5) * size * pitch, at.y), size, tone, Color(0.2, 0.07, 0.03, alpha * 0.85))
	set_base(canvas, frame_transform(f.x, f.y, f.facing))

## A thin level wake of light from `from`, where it has all but gone, to `to`.
func wake(canvas: Node2D, from: Vector2, to: Vector2, width: float, alpha: float, variant: int) -> void:
	if alpha <= 0.01 or from.distance_to(to) < 4.0:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(13):
		var s := n / 12.0
		points.append(from.lerp(to, s))
		widths.append(width * lerpf(0.3, 1.0, s))
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.9, s)))
	strip(canvas, points, widths, tint, "light", variant)

## Long thin rays from the base's origin (LIGHT).
func rays(canvas: Node2D, seed: int, count: int, length: float, alpha: float) -> void:
	for n in range(count):
		var direction := Vector2.from_angle(TAU * (n + rand(seed, n + 90) * 0.7) / count)
		var reach := length * lerpf(0.5, 1.0, rand(seed, n + 110))
		Ribbon.draw(canvas, PackedVector2Array([direction * reach * 0.12, direction * reach * 0.55, direction * reach]), PackedFloat32Array([2.0, 1.2, 0.0]),
			PackedColorArray([Color(Kit.WHITE, 0.8 * alpha), Color(Kit.GOLD, 0.6 * alpha), Color(Kit.AMBER, 0.0)]), band)

## The dusk of her supers over the stage (FLOOR, screen space, under the fighters).
func wash(canvas: Node2D, layer: int, alpha: float) -> void:
	if layer != Kit.FLOOR or alpha <= 0.01:
		return
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	canvas.draw_rect(Rect2(-40, -40, 1360, 800), Color(Kit.DUSK, WASH * alpha))
	canvas.draw_set_transform_matrix(base)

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

static func scaled(widths: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for w in widths:
		result.append(w * factor)
	return result

static func tinted(alphas: PackedColorArray, tone: Color) -> PackedColorArray:
	var result := PackedColorArray()
	for c in alphas:
		result.append(Color(tone.r * c.r, tone.g * c.g, tone.b * c.b, tone.a * c.a))
	return result

func awakened(slot: int) -> bool:
	return slot < actors.size() and actors[slot] != null and actors[slot].form_active()

## Fighter-local point or direction to world, for anything with x, y, facing.
func world(frame: Variant, local: Vector2) -> Vector2:
	return Vector2(frame.x + local.x * frame.facing, frame.y + local.y)

static func world_dir(frame: Variant, local: Vector2) -> Vector2:
	return Vector2(local.x * frame.facing, local.y)

## Deterministic 0..1 noise so a replayed move always sheds the same particles.
static func rand(seed: int, n: int) -> float:
	var h := (seed * 73856093) ^ (n * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0
