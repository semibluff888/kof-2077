extends RefCounted
## The random stage (GameSettings.stage_pick "random", the default; there is no stage screen then).
## The stage is rolled up front, every stage with the same chance, so the background loading starts
## on it; then the stages flick past from the current one, slowing like the select screen's
## roulette, until it lands on the rolled one: behind the line-ups on the order screen (team
## format, order_screen.gd), and as the name under the select screen's VS one on one (menu_view
## _animate_lockin_stage). A pure clock: the views draw from shown() / landed();
## selection_controller.tick() advances it, and the order screen's reveal waits for landed().
## The first hop comes this long after the order screen opens: the page turn's ink lifts at 0.2 s
## and the line-ups slide in over the next 0.3 s.
const LEAD := 0.45
## From the first hop to the landing.
const SPIN := 1.4
const WARM_WAIT := 3.0
## How sharply the hops slow down towards the landing (as the select roulette's reels).
const EASE := 2.2
var ids: Array[String] = []
## The rolled stage, and the card the highlight starts on (index into `ids`).
var target: String = ""
var start: int = 0
## Hops from the start card to the landing: one lap round the list and on to the target (a full
## lap back to it when the roll repeats the current stage).
var hops: int = 0
## Seconds since the first hop (negative before it).
var clock: float = 0.0
## A roll is running (it stays set after the landing, until the match starts or the screen closes).
var active: bool = false

## Rolls any of `stage_ids` and starts the highlight on `current`. Returns the rolled id.
func begin(stage_ids: Array, current: String, rng: RandomNumberGenerator) -> String:
	if stage_ids.is_empty():
		active = false
		return current
	return begin_to(stage_ids, current, stage_ids[rng.randi_range(0, stage_ids.size() - 1)])

func begin_to(stage_ids: Array, current: String, rolled: String) -> String:
	ids.assign(stage_ids)
	active = not ids.is_empty() and ids.has(rolled)
	if not active:
		return current
	target = rolled
	start = maxi(0, ids.find(current))
	hops = ids.size() + posmod(ids.find(target) - start, ids.size())
	clock = -LEAD
	return target

func stop() -> void:
	active = false

func tick(delta: float) -> void:
	if active:
		clock += delta

## Hops made so far: 0 until the spin starts, `hops` once it has landed.
func hop_count() -> int:
	if clock <= 0.0:
		return 0
	if clock >= SPIN:
		return hops
	return mini(hops - 1, int(hops * (1.0 - pow(1.0 - clock / SPIN, EASE))))

## The stage the highlight is on now (the rolled one once landed).
func shown() -> String:
	return ids[(start + hop_count()) % ids.size()] if active else ""

## Still running towards the landing (from the screen opening): there is nothing to start yet.
func spinning() -> bool:
	return active and clock < SPIN

func landed() -> bool:
	return active and clock >= SPIN
