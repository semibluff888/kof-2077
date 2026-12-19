extends RefCounted
const Flow = preload("res://scripts/round_flow.gd")
## Seconds to order in, counted from ENTRY (the page turn and the line-ups' entry).
const TIME_LIMIT := 15.0
const ENTRY := 0.6
## The CPU covers its first and second member this far into the screen (the third follows).
const CPU_PLACES := [0.9, 1.4]
## A line-up drawn here: when each token lands (the first by the screen edge), its figure coming in
## with it, and when the CPU then covers its members. All of it is over as the stage roll lands
## (StageRoll.LEAD + SPIN), so the reveal waits no longer for it.
const DRAW_LANDS := [0.95, 1.25, 1.55]
const DRAW_PLACES := [1.65, 1.8]
## The reveal, from its start: the covered sides walk into their places over MARCH, lit front to
## back STAGGER apart; the slash and the VS land at VS_AT; HOLD later the bars close, or once
## the match has loaded (at most WARM_WAIT more).
const MARCH := 0.55
const STAGGER := 0.12
const VS_AT := 0.85
const HOLD := 1.2
const WARM_WAIT := 3.0
## The bars closing over the screen (the battle opens out of them).
const CLOSE := Flow.CURTAIN_CLOSE / 60.0

## Each side's order, the first to fight first.
var lineups: Array = [[], []]
## Each side's order when the screen opened: a covered side stands in it until the reveal.
var picks: Array = [[], []]
## How many members of each side are placed, from the front.
var placed: Array[int] = [0, 0]
## The member each side's cursor is on ("" once the side is placed).
var cursor: Array[String] = ["", ""]
## The side's order is hidden until the reveal.
var covered: Array[bool] = [false, false]
## The CPU orders the side itself.
var cpu: Array[bool] = [false, false]
## The covered side's members show by their tokens' faces, in pick order (无尽试炼's AI side).
var named: Array[bool] = [false, false]
## The CPU's line-up is drawn on this screen (DRAW_LANDS).
var draws: bool = false
## The side the first player orders now when they order both (the CPU's side picked by the
## player, AI 选人 set to 玩家指定): their own first, then the CPU's.
var active_slot: int = 0
## Online: the side ordered on the other machine (covered here, its cursor unknown).
var remote: Array[bool] = [false, false]
## Online guest: the reveal waits for the host's (reveal_with); and once that has come, the
## orders are sealed (nothing more is placed or taken back here).
var await_reveal: bool = false
var sealed: bool = false
## Seconds since the screen opened, since the reveal began (-1: not yet) and since the bars
## started closing (-1: not yet).
var clock: float = 0.0
var reveal_clock: float = -1.0
var close_clock: float = -1.0
var active: bool = false

## Opens the screen on `team1` / `team2` in their current order. `cpu_side`: the CPU orders side 1
## itself (randomly, with `rng`); `local`: two players, both covered; `remote_slot` (online, -1
## offline): the side the peer orders, covered; `tell_cpu`: the CPU's covered side is `named`, and
## `draw_cpu`: drawn here.
func begin(team1: Array, team2: Array, cpu_side: bool, local: bool, rng: RandomNumberGenerator, remote_slot: int = -1,
		tell_cpu: bool = false, draw_cpu: bool = false) -> void:
	lineups = [team1.duplicate(), team2.duplicate()]
	picks = [team1.duplicate(), team2.duplicate()]
	placed.assign([0, 0])
	cpu.assign([false, cpu_side])
	covered.assign([local, cpu_side or local])
	remote.assign([false, false])
	named.assign([false, cpu_side and tell_cpu])
	draws = cpu_side and draw_cpu
	if remote_slot >= 0:
		remote[remote_slot] = true
		covered.assign([remote_slot == 0, remote_slot == 1])
	await_reveal = false
	sealed = false
	active_slot = 0
	clock = 0.0
	reveal_clock = -1.0
	close_clock = -1.0
	active = true
	if cpu_side:
		var order: Array = lineups[1].duplicate()
		lineups[1].clear()
		while not order.is_empty():
			lineups[1].append(order.pop_at(rng.randi_range(0, order.size() - 1)))
	for slot in range(2):
		cursor[slot] = "" if lineups[slot].is_empty() else str(lineups[slot][0])

func stop() -> void:
	active = false

func size(slot: int) -> int:
	return lineups[slot].size()

func done(slot: int) -> bool:
	return placed[slot] >= size(slot)

## Still ordering: the reveal has not begun.
func ordering() -> bool:
	return active and reveal_clock < 0.0

func revealing() -> bool:
	return active and reveal_clock >= 0.0

func closing() -> bool:
	return active and close_clock >= 0.0

## Seconds since `index` (in pick order) of `slot`'s line-up was drawn: negative while its token
## still spins, and long ago on a side that is not drawn here.
func drawn_for(slot: int, index: int) -> float:
	return clock - float(DRAW_LANDS[mini(index, DRAW_LANDS.size() - 1)]) if draws and slot == 1 else INF

## `slot`'s line-up is still being drawn.
func drawing(slot: int) -> bool:
	return active and drawn_for(slot, size(slot) - 1) < 0.0

## The bars have closed: the match starts.
func finished() -> bool:
	return active and close_clock >= CLOSE

## Held after the reveal while the match still loads.
func loading() -> bool:
	return active and reveal_clock >= VS_AT + HOLD and close_clock < 0.0

func time_left() -> float:
	return clampf(TIME_LIMIT - maxf(clock - ENTRY, 0.0), 0.0, TIME_LIMIT)

## Whether a player orders `slot` now (not the CPU, not placed, not revealed or sealed yet).
func can_order(slot: int) -> bool:
	return ordering() and not sealed and not cpu[slot] and not done(slot)

## Where `id` fights in `slot`'s order (0 first), or -1.
func place_of(slot: int, id: String) -> int:
	return lineups[slot].find(id)

func is_placed(slot: int, id: String) -> bool:
	var index := place_of(slot, id)
	return index >= 0 and index < placed[slot]

## The members still to place, left to right as the screen shows them: an open side's tentative
## places run from the back (at the screen edge) to the front (by the centre line); a covered
## side stands in its pick order, the first by the screen edge. P2 is the mirror image.
func free_on_screen(slot: int) -> Array:
	var free: Array = []
	var source: Array = lineups[slot].slice(placed[slot]) if not covered[slot] else picks[slot].filter(
		func(id: String) -> bool: return not is_placed(slot, id))
	if not covered[slot]:
		source.reverse()
	free.assign(source)
	if slot == 1:
		free.reverse()
	return free

## Moves `slot`'s cursor `step` members left (-1) or right (1) on screen, wrapping.
func move(slot: int, step: int) -> bool:
	if not can_order(slot) or step == 0:
		return false
	var free := free_on_screen(slot)
	if free.size() < 2:
		return false
	var index := maxi(0, free.find(cursor[slot]))
	cursor[slot] = free[posmod(index + step, free.size())]
	return true

## Puts `slot`'s cursor on `id` (the mouse pointing at a member still to place).
func point(slot: int, id: String) -> bool:
	if not can_order(slot) or is_placed(slot, id) or place_of(slot, id) < 0 or cursor[slot] == id:
		return false
	cursor[slot] = id
	return true

## Places the member under `slot`'s cursor.
func confirm(slot: int) -> bool:
	return place(slot, cursor[slot])

## Places `id` next in `slot`'s order (in front of the members not placed yet); the last member
## follows on its own.
func place(slot: int, id: String) -> bool:
	if not can_order(slot):
		return false
	var index := place_of(slot, id)
	if index < placed[slot]:
		return false
	_put(slot, index)
	if done(slot) and slot == 0 and not cpu[1] and not covered[1] and active_slot == 0 and _one_player():
		active_slot = 1
	return true

func _put(slot: int, index: int) -> void:
	var order: Array = lineups[slot]
	order.insert(placed[slot], order.pop_at(index))
	placed[slot] += 1
	if placed[slot] >= order.size() - 1:
		placed[slot] = order.size()
	_aim(slot)

## The cursor on the first member still to place, in the side's order ("" when placed).
func _aim(slot: int) -> void:
	cursor[slot] = "" if done(slot) else str(lineups[slot][placed[slot]])

## The first player orders both sides (the CPU's side when the player picked it).
func _one_player() -> bool:
	return not covered[0]

## Takes back `slot`'s last confirm (with the last member, which followed it), or with `id` every
## placement from that member on. False when there is nothing to take back.
func take_back(slot: int, id: String = "") -> bool:
	if not ordering() or sealed or cpu[slot] or placed[slot] == 0:
		return false
	var count := size(slot)
	var to := placed[slot] - 1
	if placed[slot] >= count:
		to = maxi(0, count - 2)
	if not id.is_empty():
		var index := place_of(slot, id)
		if index < 0 or index >= placed[slot]:
			return false
		to = mini(index, maxi(0, count - 2))
	placed[slot] = to
	_aim(slot)
	return true

## Places every member `slot` has left as they stand (confirm-all, or the countdown running out).
func place_all(slot: int) -> void:
	if not ordering() or sealed or done(slot):
		return
	placed[slot] = size(slot)
	_aim(slot)

## Online guest: the host's reveal, with both orders as the host has them (each a reordering of
## that side's line-up; anything else is ignored). The reveal itself starts once the stage roll
## here has landed too. Returns whether it was taken.
func reveal_with(orders: Array) -> bool:
	if not ordering() or orders.size() != 2:
		return false
	for slot in range(2):
		var order: Variant = orders[slot]
		if not order is Array or order.size() != size(slot):
			return false
		for id: Variant in order:
			if not lineups[slot].has(id) or order.count(id) != 1:
				return false
	for slot in range(2):
		lineups[slot].assign(orders[slot])
		placed[slot] = size(slot)
		_aim(slot)
	sealed = true
	await_reveal = false
	return true

## Advances the screen. `stage_ready`: the stage roll (if any) has landed, so the reveal may show
## it; `loaded`: the match's background loading has finished, so the bars may close.
func tick(delta: float, stage_ready: bool, loaded: bool) -> void:
	if not active:
		return
	clock += delta
	if ordering():
		if cpu[1]:
			var places: Array = DRAW_PLACES if draws else CPU_PLACES
			for n in range(places.size()):
				if clock >= float(places[n]) and placed[1] <= n and not done(1):
					_put(1, placed[1])
		if time_left() <= 0.0:
			# Online the peer's machine places its own side.
			for slot in range(2):
				if not remote[slot]:
					place_all(slot)
		if done(0) and done(1) and stage_ready and not await_reveal:
			reveal_clock = 0.0
		return
	if close_clock < 0.0:
		reveal_clock += delta
		if reveal_clock >= VS_AT + HOLD and (loaded or reveal_clock >= VS_AT + HOLD + WARM_WAIT):
			close_clock = 0.0
		return
	close_clock += delta

## Seconds into the reveal for member `place` of a covered side lighting up (negative before).
func lit_time(place: int) -> float:
	return reveal_clock - place * STAGGER
