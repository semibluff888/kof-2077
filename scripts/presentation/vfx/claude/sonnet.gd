extends "res://scripts/presentation/vfx/claude/technique.gd"
## 十四行诗 (super): fourteen lines, one a blow. Each line leaves the quill at her hand and
## scrolls level across the reach and through the opponent, fast at first and then drifting on,
## seven characters in gold on dark ink with a thin wake of light behind them, and fades as it
## goes past. All fourteen are treated alike; they take seven heights by turns, so that a line
## has gone before another comes at its height.

const LINE := "达里奥是个畜生"
## The heights the lines scroll at (fighter-local, their middle), all under the super's title,
## and the step from one line's to the next one's.
const LANES := 7
const LOWEST := -13.0
const LANE_GAP := 14.2
const LANE_STEP := 5
## The characters' size, and the pitch between them (share of it).
const TEXT := 14.0
const PITCH := 1.12
## Move frames a line is on its way, how long it takes to appear and to fade.
const TRAVEL := 25.0
const APPEAR := 2.0
const VANISH := 9.0
## Where a line's near end sets out from, how far past the reach its far end drifts, and how
## much of its way is one even drift.
const FROM := 12.0
const PAST := 40.0
const DRIFT := 0.5
## The wake of light behind the words: its length and width.
const WAKE := 58.0
const WAKE_WIDTH := 5.0

## How wide the words of a line are.
static func words() -> float:
	return TEXT * (1.0 + PITCH * (LINE.length() - 1))

func lane(n: int) -> float:
	return LOWEST - float((n * LANE_STEP) % LANES) * LANE_GAP

## How far along line `n` is at move time `t` (0 at her hand, 1 gone).
func travelled(f: RefCounted, n: int, t: float) -> float:
	return (t - float(starts(f.move)[n]) + LEAD) / TRAVEL

## The near end of a line that is `k` of the way along; its far end goes past the reach.
func place(f: RefCounted, k: float) -> float:
	return lerpf(FROM, box_front(f.move, 0.97) + PAST - words(), lerpf(1.0 - pow(1.0 - k, 3.0), k, DRIFT))

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	emit_activation(f, actor, tick)
	var hits := starts(f.move)
	for n in range(hits.size()):
		if tick == int(hits[n]) - int(LEAD):
			var seed: int = f.attack_instance * 191 + n * 37 + f.slot * 7919
			vfx.mote_burst(vfx.world(f, fingers(f, actor, tick)), 3, Vector2(0.0, -0.3), 15.0, 60.0, seed, 0.8)
		if tick == int(hits[n]):
			var seed: int = f.attack_instance * 211 + n * 41 + f.slot * 7919
			var at := Vector2(place(f, travelled(f, n, float(tick))) + words(), lane(n))
			vfx.drop_burst(vfx.world(f, at), 3, vfx.world_dir(f, Vector2(1.0, -0.2)), 40.0, 130.0, seed, actor.form_active())

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	if int(event.get("segment", 0)) < move.hit_count() - 1:
		vfx.strike(event, attacker, 0.42, awakened)
		return
	vfx.strike(event, attacker, 1.4, awakened)
	if event.type == "hit":
		vfx.scrap_burst(event.position, 14, Vector2(float(attacker.facing) * 0.7, -0.6), 150.0, attacker.attack_instance * 61, 1.2)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var awake: bool = actor.form_active()
	var hits := starts(move)
	if f.move_frame == 0 or t < 3.0:
		charge(canvas, layer, f, actor, clampf(charge_age(f) / float(move.freeze_frames), 0.0, 1.0) * (1.0 - smoothstep(0.0, 3.0, t)), awake, f.attack_instance, 40.0)
	var last := float(hits[hits.size() - 1])
	vfx.wash(canvas, layer, 0.6 * smoothstep(0.0, 7.0, t) * (1.0 - smoothstep(last + 5.0, last + 24.0, t)))
	if not layer in [Kit.FRONT, Kit.LIGHT]:
		return
	for n in range(hits.size()):
		var k := travelled(f, n, t)
		if k <= 0.0 or k >= 1.0:
			continue
		var alpha := smoothstep(0.0, APPEAR / TRAVEL, k) * (1.0 - smoothstep(1.0 - VANISH / TRAVEL, 1.0, k))
		var near := place(f, k)
		if layer == Kit.FRONT:
			vfx.verse(canvas, f, Vector2(near + words() * 0.5, lane(n)), LINE, TEXT, PITCH, alpha, awake)
		else:
			vfx.wake(canvas, Vector2(maxf(FROM - 4.0, near - WAKE), lane(n)), Vector2(near + 3.0, lane(n)), WAKE_WIDTH, 0.75 * alpha * (1.0 - 0.6 * k), n)
