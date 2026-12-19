extends RefCounted
const StageRoll = preload("res://scripts/ui/stage_roll.gd")
const Order = preload("res://scripts/ui/order_controller.gd")
var app: Node
var ready: Array[bool] = [false, false]
var active_slot: int = 0
var modal: bool = false
var held: Dictionary = {}
var repeat_time: Dictionary = {}
var special: Array[int] = [-1, -1]
## Slots locked through the random cell; the showcase plays its roulette for them.
var rolled: Array[bool] = [false, false]
var rng := RandomNumberGenerator.new()
## Once both slots lock, the screen holds on the matchup (seals, the VS slam over the grid)
## so both players see the result before the stage screen (in practice, before the match). A
## random final lock first lets its roulette land (`hold_lead`). Confirm cannot skip the hold;
## cancel unlocks and ends it.
var hold: float = 0.0
var hold_elapsed: float = 0.0
var hold_lead: float = 0.0
## Practice: the hold has run out but the coming match is still loading (it holds on meanwhile),
## and whether this lock-in has started that loading.
var loading: bool = false
var _practice_warmed: bool = false
## Team format: a random pick spins the showcase's roulette; that side waits for it to land
## (seconds left), and each spin bumps the side's serial so the showcase restarts it.
var spin: Array[float] = [0.0, 0.0]
var spin_serial: Array[int] = [0, 0]
## Team format: how many of the side's last members the current spin rolled together (1, or the
## whole line-up for the CPU's own roll); member n of them lands at land_time(n).
var reels: Array[int] = [1, 1]
## Team format: whether each member of a side's line-up came from the random cell (in pick
## order, beside app.teams), so taking it back puts the cursor on the random cell again.
var from_random: Array = [[], []]
## Team format: the member a random pick rolled while the side still has picks to make
## ("" when none). The showcase shows it through the roulette and REVEAL seconds after it lands,
## then follows the cursor back to the random cell; a move, a pick or a take-back ends it.
var reveal_id: Array[String] = ["", ""]
var reveal_left: Array[float] = [0.0, 0.0]
## The CPU picking for itself: seconds until its roll (-1 when none is coming), and whether its
## side has started to show.
var cpu_wait: float = -1.0
var cpu_shown: bool = false
var stage_roll := StageRoll.new()
## The order screen (team format).
var order := Order.new()
## Online: the peer's action is being applied (no message goes out, its cursor moves are silent,
## nothing of ours moves), and the character its machine rolled for a random pick.
var _peer: bool = false
var _given: String = ""
## Online guest: the lock-in has started and holds until the host moves both machines on.
var waiting_host: bool = false
const COLS := 4
const MIN_CELLS := 16
const RANDOM := "@random"
const ROULETTE := 0.7
const LOCK_HOLD := 1.3
## Team format: the lock-in's short hold before the order screen (its seals, no VS).
const TEAM_HOLD := 0.5
## One on one with a random stage: the stage names start flicking under the VS this long after it
## lands, and the lock-in holds on ROLL_SETTLE after the roll has landed.
const ROLL_LEAD := 0.25
const ROLL_SETTLE := 0.6
## Practice starts loading its match this long into the lock-in, once the VS slam has played
## (uploads during the slam would make it stutter).
const PRACTICE_WARM := 0.45
const REVEAL := 0.6
## The CPU's roll waits this long after P1's last lock (after its roulette lands, for a random
## one), so P1's ready seal reads first.
const CPU_LEAD := 0.35
## Members rolled together land this far apart; the panel shows each one in turn meanwhile.
const STAGGER := 0.5

func _init() -> void:
	rng.randomize()

func reset() -> void:
	ready.assign([false, false])
	active_slot = 0
	modal = false
	held.clear()
	repeat_time.clear()
	special.assign([-1, -1])
	rolled.assign([false, false])
	spin.assign([0.0, 0.0])
	reels.assign([1, 1])
	from_random = [[], []]
	reveal_id.assign(["", ""])
	reveal_left.assign([0.0, 0.0])
	cpu_wait = -1.0
	cpu_shown = false
	stage_roll.stop()
	order.stop()
	if auto_cpu():
		special[1] = cells().size() - 1
	_end_hold()
	if _local() >= 0:
		active_slot = _local()

func _team() -> bool:
	return app.format == "team"

## Online: the side this machine picks for (-1 offline).
func _local() -> int:
	return app.online.local_slot if app.online != null else -1

func _guest() -> bool:
	return _local() >= 0 and not app.online.is_host()

func _net() -> RefCounted:
	return app.net_flow

## Whether this call may act for `slot`: offline either side; online our own, and the peer's while
## its action is applied.
func _mine(slot: int) -> bool:
	if _local() < 0:
		return true
	if not _peer and app.online.room_frozen():
		return false
	return slot == (1 - _local() if _peer else _local())

## Online: whether what `slot` just did goes to the peer (our own action, not the peer's applied).
func _sends(slot: int) -> bool:
	return _local() >= 0 and not _peer and slot == _local()

## The side the first player's device acts for; online it stays ours.
func _set_active(slot: int) -> void:
	if _local() < 0:
		active_slot = slot

## The CPU picks its own fighters (single player, AI 选人 set to 随机; 无尽试炼 always: its run has
## drawn them, and the roll lands on them).
func auto_cpu() -> bool:
	return app.mode == "cpu" and (app.arcade_on() or app.rule("cpu_pick") == "random")

## The CPU picks for itself and has not started yet: nothing of its side shows.
func cpu_hidden() -> bool:
	return auto_cpu() and not cpu_shown

## 无尽试炼's 重新选人 after a lost stage: the opponents just fought stand on the AI's side from the
## start, locked in, so the player picks against them.
func show_opponent() -> void:
	if not (app.arcade_on() and app.arcade.begun):
		return
	var line_up: Array = app.arcade.opponent()
	cpu_shown = true
	ready[1] = true
	special[1] = -1
	app.characters[1] = str(line_up.back())
	if _team():
		app.teams[1].assign(line_up)
		_fit_from_random(1)

## The CPU is picking for itself: P1 has finished (its roll is coming, spinning or landed, up to
## the stage screen), so a confirm has nothing to do and the 确认 button stays disabled until P1
## takes a pick back.
func awaiting_cpu() -> bool:
	return auto_cpu() and ready[0]

## Whether `slot` is picking now: the active side (both in a local match), or the CPU while it
## rolls for itself.
func picking(slot: int) -> bool:
	if ready[slot]:
		return false
	if _local() >= 0:
		return true
	if slot == 1 and auto_cpu():
		return cpu_shown
	return app.mode == "local" or active_slot == slot

## When member `n` of the members a spin rolled together lands, from the spin's start.
static func land_time(n: int) -> float:
	return ROULETTE + n * STAGGER

## The avatar (of a list, counted on and on) a token shows `clock` seconds into a spin that lands it
## at `land`: 18 of them per ROULETTE, slowing towards the landing; `offset` keeps tokens that spin
## together out of step.
static func reel_step(clock: float, land: float, offset: int) -> int:
	return offset + int(18.0 * land / ROULETTE * (1.0 - pow(1.0 - clampf(clock / land, 0, 1), 2.2)))

## How long `slot`'s current spin lasts: until its last member lands.
func roll_length(slot: int) -> float:
	return land_time(reels[slot] - 1)

## The side's random pick is still spinning (team format): its input waits.
func spinning(slot: int) -> bool:
	return spin[slot] > 0.0

## Whether `slot`'s player may only look at `id`: a teaser for everyone, a locked character for this
## machine's player. An online opponent's machine judges its own side, and the AI rolls from the
## whole roster.
func barred(slot: int, id: String) -> bool:
	if app.catalog.teasers.has(id):
		return true
	if (_local() >= 0 and slot != _local()) or (slot == 1 and auto_cpu()):
		return false
	return not app.unlocked(id)

## Grid cells in display order: character ids, teasers, "" placeholders, RANDOM last.
func cells() -> Array[String]:
	var result: Array[String] = []
	for id: String in app.catalog.characters:
		result.append(id)
	for id: String in app.catalog.teasers:
		result.append(id)
	var count := maxi(MIN_CELLS, ceili((result.size() + 1) / float(COLS)) * COLS)
	while result.size() < count - 1:
		result.append("")
	result.append(RANDOM)
	return result

func cursor_cell(slot: int) -> int:
	if special[slot] >= 0:
		return special[slot]
	return maxi(0, cells().find(app.characters[slot]))

## Character or teaser id, "" (placeholder) or RANDOM under `slot`'s cursor.
func cell_id(slot: int) -> String:
	return cells()[cursor_cell(slot)]

func holding() -> bool:
	return hold > 0.0 or loading or waiting_host

## Seconds since the VS lock-in appeared, or -1 when it is not showing.
func lockin_time() -> float:
	return hold_elapsed - hold_lead if holding() and hold_elapsed >= hold_lead else -1.0

## Both sides locked in for a match that starts straight from the lock-in, loading behind it:
## practice (fought on the practice stage), and one on one with a random stage (rolled under the VS) or
## online, on the stage set in the room.
func load_hold() -> bool:
	return app.screen == "setup" and ready[0] and ready[1] and (practice_lockin() or rolled_lockin() or (app.online != null and not _team()))

func practice_lockin() -> bool:
	return app.mode == "practice" and app.catalog.practice_stage != null

## One on one with the 场景选择 setting on 随机: the lock-in rolls the stage and the match follows it.
func rolled_lockin() -> bool:
	return app.mode != "practice" and not _team() and (app.rule("stage_pick") == "random" or app.arcade_on())

## `finished`: the hold ran out and the next screen (or the match) follows.
func _end_hold(finished: bool = false) -> void:
	# A lock-in taken back drops what it started loading (the match start keeps it) and its roll.
	if _practice_warmed and not finished:
		app.warmer.release()
	if not finished and app.screen == "setup":
		stage_roll.stop()
	hold = 0.0
	hold_elapsed = 0.0
	hold_lead = 0.0
	loading = false
	waiting_host = false
	_practice_warmed = false

func activate(slot: int) -> void:
	# Online each machine has its own side; the side tags only name them.
	if (slot == 1 and auto_cpu()) or _local() >= 0:
		return
	_end_hold()
	_end_reveal(slot)
	active_slot = slot
	# A full line-up unlocks by taking back its last pick (as cancel does).
	if _team():
		spin[slot] = 0.0
		if ready[slot]:
			_take_back(slot)
	ready[slot] = false
	rolled[slot] = false
	if auto_cpu():
		_cpu_clear()
	app.gui.refresh_setup()

func choose(slot: int, id: String) -> void:
	if ready[slot] or spinning(slot) or not app.catalog.characters.has(id) or (slot == 1 and auto_cpu()) or not _mine(slot):
		return
	# Pointing again at the cell the cursor already rests on (a mouse click's release after
	# its press moved the cursor) is silent: one click, one sound. The peer's moves are silent.
	var moved: bool = app.characters[slot] != id or special[slot] >= 0
	if moved:
		_end_reveal(slot)
	_set_active(slot)
	special[slot] = -1
	app.characters[slot] = id
	if moved and not _peer:
		app.sound.ui("ui.select_move")
	app.gui.refresh_setup()

## Puts `slot`'s cursor on any grid cell (mouse clicks, and every keyboard/pad move).
func point(slot: int, index: int) -> void:
	var grid := cells()
	if ready[slot] or spinning(slot) or index < 0 or index >= grid.size() or (slot == 1 and auto_cpu()) or not _mine(slot):
		return
	var before := cursor_cell(slot)
	if app.catalog.characters.has(grid[index]):
		choose(slot, grid[index])
	else:
		var moved: bool = special[slot] != index
		if moved:
			_end_reveal(slot)
		_set_active(slot)
		special[slot] = index
		if moved and not _peer:
			app.sound.ui("ui.select_move")
		app.gui.refresh_setup()
	if _sends(slot) and cursor_cell(slot) != before:
		_net().sel({"op": "point", "cell": index})

func move_cursor(slot: int, direction: Vector2i) -> void:
	if app.screen == "order":
		if direction.x != 0 and order.move(slot, direction.x):
			app.sound.ui("ui.select_move")
		return
	if app.screen == "stage":
		var ids: Array = app.catalog.stages.keys()
		var index := ids.find(app.stage_id)
		var before: String = app.stage_id
		app.point_stage(ids[posmod(index + (direction.x if direction.x != 0 else direction.y), ids.size())])
		if app.stage_id != before:
			app.sound.ui("ui.select_move")
		return
	if ready[slot] or spinning(slot):
		return
	var rows := int(cells().size() / float(COLS))
	var current := cursor_cell(slot)
	var row := int(current / float(COLS))
	var column := current % COLS
	if direction.x != 0:
		column = posmod(column + direction.x, COLS)
	else:
		row = posmod(row + direction.y, rows)
	point(slot, row * COLS + column)

func confirm(slot: int) -> void:
	if holding() or not _mine(slot):
		return
	if not app._devices_ready() or (app.mode == "local" and app.devices[0] == app.devices[1]):
		app._validate_setup()
		return
	if app.screen == "stage":
		if slot == 0:
			app.stage_chosen()
		return
	if app.screen == "order":
		_order_confirm(slot)
		return
	if ready[slot] or spinning(slot) or (slot == 1 and auto_cpu()):
		return
	var id := cell_id(slot)
	if id.is_empty():
		app.sound.ui("ui.error")
		return
	if barred(slot, id):
		app.sound.ui("ui.error")
		app.gui.refuse_locked(slot)
		return
	if _team():
		_pick(slot, id)
		return
	_lock(slot, id)

## One on one: locks `slot` on `id` (the random cell rolls any character; the peer's machine rolled
## the peer's, 无尽试炼's run the AI's: `_given`).
func _lock(slot: int, id: String) -> void:
	var cell := cursor_cell(slot)
	rolled[slot] = id == RANDOM
	if rolled[slot]:
		var ids: Array = app.catalog.characters.keys().filter(func(candidate: String) -> bool: return not barred(slot, candidate))
		app.characters[slot] = _given if not _given.is_empty() else str(ids[rng.randi_range(0, ids.size() - 1)])
		special[slot] = -1
	ready[slot] = true
	# A random pick spins its roulette first; the showcase plays the lock when it lands.
	app.sound.ui("ui.roulette" if rolled[slot] else "ui.lock")
	if _sends(slot):
		_net().sel({"op": "lock", "cell": cell, "id": app.characters[slot]})
	if ready[0] and ready[1]:
		_start_hold(ROULETTE if rolled[slot] else 0.0)
	elif auto_cpu():
		active_slot = 0
		if slot == 0:
			_cpu_start()
	else:
		_set_active(1 if ready[0] else 0)
	app.gui.refresh_setup()

## Team format: adds `id` (or, for the random cell, a character the line-up does not have
## yet) to `slot`'s line-up. A character already in it is refused; the third pick readies the
## side, and P1 then picks the CPU's line-up as one on one does (or the CPU rolls its own).
func _pick(slot: int, id: String) -> void:
	var cell := cursor_cell(slot)
	var team: Array = app.teams[slot]
	if id == RANDOM:
		var pool: Array = app.catalog.characters.keys().filter(func(candidate: String) -> bool: return not candidate in team and not barred(slot, candidate))
		if _peer and not _given in pool:
			return
		id = _given if _peer else pool[rng.randi_range(0, pool.size() - 1)]
		rolled[slot] = true
		reels[slot] = 1
		spin[slot] = ROULETTE
		spin_serial[slot] += 1
	elif id in team:
		if not _peer:
			app.sound.ui("ui.error")
		return
	else:
		rolled[slot] = false
	_end_reveal(slot)
	_fit_from_random(slot)
	team.append(id)
	from_random[slot].append(rolled[slot])
	# A random pick spins its roulette first; the showcase plays the lock when it lands.
	app.sound.ui("ui.roulette" if rolled[slot] else "ui.lock")
	ready[slot] = team.size() >= app.TEAM_SIZE
	if ready[slot]:
		# The full line-up's last pick is what the showcase lands on and holds.
		app.characters[slot] = id
		special[slot] = -1
	elif rolled[slot]:
		# Still picking from the random cell: the cursor stays there, the showcase reveals.
		reveal_id[slot] = id
		reveal_left[slot] = ROULETTE + REVEAL
	else:
		# Still picking: the cursor moves on to a character the line-up does not have.
		_advance(slot)
	app.warm_figures([id])
	if _sends(slot):
		# Where the cursor went next goes along: the peer does not know what we have locked.
		_net().sel({"op": "lock", "cell": cell, "id": id, "at": cursor_cell(slot)})
	if ready[0] and ready[1]:
		_start_hold(ROULETTE if rolled[slot] else 0.0)
	elif auto_cpu():
		active_slot = 0
		if slot == 0 and ready[0]:
			_cpu_start()
	elif ready[slot]:
		_set_active(1 if ready[0] else 0)
	app.gui.refresh_setup()

## Team format: puts `slot`'s cursor on the first character after it in grid order (wrapping
## round) that its line-up does not have yet and may take, without a move sound (the lock already
## sounded).
func _advance(slot: int) -> void:
	var grid := cells()
	var start := cursor_cell(slot)
	for step in range(1, grid.size()):
		var id := grid[(start + step) % grid.size()]
		if app.catalog.characters.has(id) and not id in app.teams[slot] and not barred(slot, id):
			app.characters[slot] = id
			special[slot] = -1
			return

## Team format: takes back `slot`'s last pick and returns its cursor to the cell the pick
## came from (the random cell for a random pick).
func _take_back(slot: int) -> void:
	_end_reveal(slot)
	var team: Array = app.teams[slot]
	if team.is_empty():
		return
	var id: String = team.pop_back()
	var was_random: bool = from_random[slot].size() > team.size() and from_random[slot][team.size()]
	_fit_from_random(slot)
	if was_random:
		special[slot] = cells().size() - 1
	else:
		app.characters[slot] = id
		special[slot] = -1

## Whether the showcase is revealing `slot`'s rolled member (the id) instead of its cursor's cell.
func revealing(slot: int) -> bool:
	return not reveal_id[slot].is_empty()

func _end_reveal(slot: int) -> void:
	reveal_id[slot] = ""
	reveal_left[slot] = 0.0

## Keeps `from_random` as long as the line-up (tests and tools may set app.teams directly).
func _fit_from_random(slot: int) -> void:
	var count: int = app.teams[slot].size()
	if from_random[slot].size() > count:
		from_random[slot].resize(count)
	while from_random[slot].size() < count:
		from_random[slot].append(false)

## P1 has finished picking: the CPU's first roll comes CPU_LEAD seconds after P1's last lock
## (after its roulette lands, for a random one). 无尽试炼's run draws its opponents and arenas now, and
## the roll lands on the first stage's.
func _cpu_start() -> void:
	if app.arcade_on():
		app.arcade_begin()
	cpu_wait = (ROULETTE if rolled[0] else 0.0) + CPU_LEAD

## The CPU's pick from the random cell: one on one a random lock, in team format its whole
## line-up at once.
func _cpu_roll() -> void:
	cpu_wait = -1.0
	cpu_shown = true
	special[1] = cells().size() - 1
	if app.arcade_on():
		app.arcade.meet()
		_given = str(app.arcade.opponent()[0])
	if _team():
		_roll_team(1)
	else:
		_lock(1, RANDOM)
	_given = ""

## Team format: rolls `slot`'s whole line-up at once from the random cell (different members; in
## 无尽试炼 the run's first opponents); the showcase spins every token together and lands them STAGGER
## apart, then the lock-in.
func _roll_team(slot: int) -> void:
	_end_reveal(slot)
	var team: Array = app.teams[slot]
	team.clear()
	if app.arcade_on():
		team.assign(app.arcade.opponent())
	else:
		var pool: Array = app.catalog.characters.keys()
		for n in range(mini(app.TEAM_SIZE, pool.size())):
			team.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	from_random[slot] = []
	_fit_from_random(slot)
	from_random[slot].fill(true)
	rolled[slot] = true
	reels[slot] = team.size()
	spin[slot] = roll_length(slot)
	spin_serial[slot] += 1
	ready[slot] = true
	# The showcase lands on the last member, as a full line-up's last pick shows.
	app.characters[slot] = team.back()
	special[slot] = -1
	app.sound.ui("ui.roulette")
	app.warm_figures(team)
	if ready[0] and ready[1]:
		_start_hold(roll_length(slot))
	app.gui.refresh_setup()

## Both sides are locked in: the matchup holds `lead` (a roulette landing) and then LOCK_HOLD (the
## VS), or in team format only TEAM_HOLD before the order screen. One on one with a random stage
## the stage is rolled now, its names flicking under the VS until it lands.
func _start_hold(lead: float) -> void:
	# Online the guest holds on the host's lock-in (lockin_from_host).
	if _guest():
		return
	hold_lead = lead
	hold = hold_lead + (TEAM_HOLD if _team() else LOCK_HOLD)
	hold_elapsed = 0.0
	var from: String = app.stage_id
	var roll := rolled_lockin()
	if roll and app.arcade_on() and app.arcade.begun:
		# A lost stage picked for again: its arena is known, so nothing is rolled.
		app.stage_id = app.arcade.arena()
	elif roll:
		if app.arcade_on():
			# 无尽试炼's arena is the run's, already drawn: the roll only lands on it.
			app.stage_id = stage_roll.begin_to(app.catalog.stages.keys(), app.stage_id, app.arcade.arena())
		else:
			app.stage_id = stage_roll.begin(app.catalog.stages.keys(), app.stage_id, rng)
		# The roll's first hop waits for the VS (after a roulette's landing).
		stage_roll.clock = -hold_lead - ROLL_LEAD
	if _local() >= 0:
		_net().lockin(lead, roll, from)

## Online guest: the host locked the matchup in, with both sides as it has them and the stage it
## rolled one on one. The lock-in holds here as on the host, and then until the host moves both
## machines on (waiting_host).
func lockin_from_host(data: Dictionary) -> void:
	var characters: Variant = data.get("chars")
	var teams: Variant = data.get("teams")
	if not characters is Array or characters.size() != 2 or not teams is Array or teams.size() != 2:
		return
	for id: Variant in characters:
		if not id is String or not app.catalog.characters.has(id):
			return
	for slot in range(2):
		var team: Variant = teams[slot]
		if not team is Array or team.size() != (app.TEAM_SIZE if _team() else 0):
			return
		for id: Variant in team:
			if not id is String or not app.catalog.characters.has(id) or team.count(id) != 1:
				return
	for slot in range(2):
		app.characters[slot] = characters[slot]
		app.teams[slot].assign(teams[slot])
		_fit_from_random(slot)
		special[slot] = -1
		_end_reveal(slot)
	ready.assign([true, true])
	var lead: float = clampf(float(data.lead), 0.0, 3.0) if data.get("lead") is float or data.get("lead") is int else 0.0
	hold_lead = lead
	hold = hold_lead + (TEAM_HOLD if _team() else LOCK_HOLD)
	hold_elapsed = 0.0
	var stage: Variant = data.get("stage")
	if data.get("roll") == true and stage is String and app.catalog.stages.has(stage):
		var from: Variant = data.get("from")
		var start: String = from if from is String and app.catalog.stages.has(from) else app.stage_id
		app.stage_id = stage_roll.begin_to(app.catalog.stages.keys(), start, stage)
		stage_roll.clock = -hold_lead - ROLL_LEAD
	elif stage is String and app.catalog.stages.has(stage):
		app.stage_id = stage
	waiting_host = true
	app.gui.refresh_setup()

## Online: the peer's action on its own side, as its machine played it (online_flow.gd): a cursor
## move ("point" to `cell`), a pick or lock ("lock" at `cell`, `id` the character it took, a
## random cell's roll included, `at` the cell its cursor went on to) or a take-back ("cancel").
func apply_peer(data: Dictionary) -> void:
	var slot := 1 - _local()
	var grid := cells()
	var cell: int = data.cell if data.get("cell") is int else -1
	# The peer moved on: its roulette is over there.
	spin[slot] = 0.0
	_peer = true
	match str(data.get("op", "")):
		"point":
			point(slot, cell)
		"lock":
			var id: Variant = data.get("id")
			if cell >= 0 and cell < grid.size() and id is String and app.catalog.characters.has(id):
				point(slot, cell)
				var target := cell_id(slot)
				if cursor_cell(slot) == cell and (target == RANDOM or target == id) and not ready[slot]:
					_given = id
					if _team():
						_pick(slot, target)
						if data.get("at") is int:
							point(slot, data.at)
					else:
						_lock(slot, target)
					_given = ""
		"cancel":
			cancel(slot)
	_peer = false

## P1 took a pick back: the CPU's side empties and hides until P1 finishes again (the opponents of a
## lost stage picked for again stay).
func _cpu_clear() -> void:
	cpu_wait = -1.0
	cpu_shown = false
	app.teams[1].clear()
	from_random[1] = []
	ready[1] = false
	rolled[1] = false
	spin[1] = 0.0
	reels[1] = 1
	_end_reveal(1)
	special[1] = cells().size() - 1
	show_opponent()

## Plays the CPU's roll once it falls due.
func _cpu_tick(delta: float) -> void:
	if cpu_wait < 0.0 or app.screen != "setup":
		return
	cpu_wait -= delta
	if cpu_wait <= 0.0:
		_cpu_roll()

## Both sides lose their lock (a controller went away). In team format a full line-up also
## takes back its last pick, so the next confirm picks it again rather than a fourth member.
func unlock_all() -> void:
	for slot in range(2):
		if _team() and ready[slot]:
			_take_back(slot)
		spin[slot] = 0.0
	ready.assign([false, false])
	# Nobody is locked in any more: the matchup hold ends (as a cancel's does).
	_end_hold()
	if auto_cpu():
		_cpu_clear()

func cancel(slot: int) -> void:
	if not _peer and app.online != null and app.online.room_frozen():
		return
	if app.screen == "order":
		_order_cancel(slot)
		return
	if app.screen == "stage":
		app.phase_menu()
		return
	if _local() >= 0:
		_cancel_online(slot)
		return
	_end_hold()
	app.sound.ui("ui.back")
	if _team():
		# Take back the last pick; an empty CPU line-up goes back to P1's last pick.
		spin[slot] = 0.0
		var back := slot
		if app.teams[slot].is_empty():
			if app.mode == "local" or slot == 0:
				app.selection_back()
				return
			back = 0
			spin[0] = 0.0
		_take_back(back)
		ready[back] = false
		rolled[back] = false
		active_slot = back
		if auto_cpu():
			_cpu_clear()
		app.gui.refresh_setup()
		return
	if ready[slot]:
		ready[slot] = false
		rolled[slot] = false
		active_slot = slot
		if auto_cpu():
			_cpu_clear()
	elif app.mode != "local" and slot == 1:
		ready[0] = false
		rolled[0] = false
		active_slot = 0
	else:
		app.selection_back()
		return
	app.gui.refresh_setup()

## Online: our cancel (or the peer's, applied) takes back the side's last pick or its lock. With
## nothing of ours to take back both machines go back to the room page (the guest asks the host).
func _cancel_online(slot: int) -> void:
	if not _mine(slot):
		return
	var has_pick: bool = not app.teams[slot].is_empty() if _team() else ready[slot]
	if not has_pick:
		if not _peer:
			app.sound.ui("ui.back")
			app.online_back()
		return
	_end_hold()
	app.sound.ui("ui.back")
	spin[slot] = 0.0
	if _team():
		_take_back(slot)
	ready[slot] = false
	rolled[slot] = false
	if _sends(slot):
		_net().sel({"op": "cancel"})
	app.gui.refresh_setup()

func _owner(device: String) -> int:
	# Online every device of this machine plays its own side.
	if _local() >= 0:
		return _local()
	if device == app.devices[0]:
		if app.screen == "order":
			return order_owner()
		return 0 if app.screen == "stage" or app.mode == "local" else active_slot
	if app.mode == "local" and device == app.devices[1]:
		return 1
	return -1

func handle(event: InputEvent) -> bool:
	if modal or app.screen not in ["setup", "stage", "order"]:
		return false
	if event is InputEventKey:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		var slot := -1
		var direction := Vector2i.ZERO
		var operation := ""
		var device := ""
		for keyboard in range(2):
			var mapping: Array = app.router.current_keys(keyboard)
			var keys: Array = [mapping[0],mapping[1],mapping[3],mapping[2],mapping[4],mapping[5]]
			var index := keys.find(key)
			if index >= 0:
				device = "keyboard:%d" % keyboard
				slot = _owner(device)
				if index < 4:
					direction = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][index]
				else:
					operation = "confirm" if index == 4 else "cancel"
				break
		if slot < 0 and key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			var focused: Control = app.get_viewport().gui_get_focus_owner()
			if focused != null and not focused.has_meta("select_cell") and not str(focused.name).begins_with("stage_"):
				return false
			if _local() >= 0:
				slot = _local()
			else:
				slot = 0 if app.screen == "stage" else (order_owner() if app.screen == "order" else active_slot)
			operation = "confirm"
		if slot < 0:
			return false
		if app.screen == "stage" and slot != 0:
			return true
		if event.pressed and operation == "confirm" and not device.is_empty():
			_used(device)
		if event.pressed:
			if direction != Vector2i.ZERO:
				move_cursor(slot, direction)
			elif not event.echo:
				if operation == "confirm": confirm(slot)
				elif operation == "cancel": cancel(slot)
		return true
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		var slot := _owner("pad:%d" % event.device)
		if slot < 0 or (app.screen == "stage" and slot != 0):
			return true
		var direction := Vector2i.ZERO
		var key := "%d" % event.device
		if event is InputEventJoypadMotion:
			if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
				return true
			var value := int(signf(event.axis_value)) if absf(event.axis_value) > 0.55 else 0
			direction = Vector2i(value, 0) if event.axis == JOY_AXIS_LEFT_X else Vector2i(0, value)
			key += ":%d" % event.axis
		else:
			if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START] and event.pressed:
				_used("pad:%d" % event.device)
				confirm(slot)
				return true
			if event.button_index == JOY_BUTTON_B and event.pressed:
				cancel(slot)
				return true
			var dirs := {JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT, JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN}
			if not dirs.has(event.button_index):
				return true
			direction = dirs[event.button_index] if event.pressed else Vector2i.ZERO
			key += ":%d" % event.button_index
		if direction != held.get(key, Vector2i.ZERO):
			held[key] = direction
			repeat_time[key] = 0.34
			if direction != Vector2i.ZERO:
				move_cursor(slot, direction)
		return true
	return false

## Online: the device a player confirms a pick with is the one they fight with.
func _used(device: String) -> void:
	if _local() >= 0 and app.screen == "setup" and app.router.connected(device):
		app.devices[0] = device

func tick(delta: float) -> void:
	if stage_roll.active and app.screen in ["setup", "order"]:
		stage_roll.tick(delta)
	if app.screen == "order" and order.active:
		var mine := _local()
		var was_done: bool = mine >= 0 and order.done(mine)
		order.tick(delta, not stage_roll.active or stage_roll.landed(), app.warmer.pending_count() == 0)
		if mine >= 0 and not was_done and order.done(mine):
			# The countdown placed our side as it stood.
			_send_order("all")
		if mine >= 0 and app.online.is_host() and order.revealing() and not _net().revealed:
			_net().reveal(order.lineups)
		# Online the guest's bars stay closed until the host's match arrives.
		if order.finished() and app._devices_ready() and not _guest():
			# The bars have closed over the line-ups: the match opens out of them, in this order.
			for slot in range(2):
				app.teams[slot].assign(order.lineups[slot])
			order.stop()
			app.start_match(true)
			return
	var revealed := false
	for slot in range(2):
		spin[slot] = maxf(spin[slot] - delta, 0.0)
		if revealing(slot):
			reveal_left[slot] -= delta
			if reveal_left[slot] <= 0.0:
				_end_reveal(slot)
				revealed = true
	if revealed and app.screen == "setup":
		app.gui.refresh_setup()
	_cpu_tick(delta)
	if holding():
		hold = maxf(hold - delta, 0.0)
		hold_elapsed += delta
		held.clear()
		if load_hold():
			# No stage screen follows (practice, a random stage rolled here, a room's own): the coming match
			# loads behind the lock-in once its slam has played, and the matchup holds on past
			# LOCK_HOLD until the loading has finished and a rolled stage has settled (at most
			# StageRoll.WARM_WAIT more), so the start does not stall.
			if lockin_time() >= PRACTICE_WARM and not _practice_warmed:
				_practice_warmed = true
				app.warm_match()
			var settling: bool = stage_roll.active and stage_roll.clock < StageRoll.SPIN + ROLL_SETTLE
			loading = hold == 0.0 and (app.warmer.pending_count() > 0 or settling) and hold_elapsed < hold_lead + LOCK_HOLD + StageRoll.WARM_WAIT
		if not holding():
			_end_hold(true)
			if app.screen == "setup" and ready[0] and ready[1]:
				app.finish_setup()
		return
	if modal or app.screen not in ["setup", "stage", "order"]:
		held.clear()
		return
	for key: String in held:
		if held[key] == Vector2i.ZERO: continue
		repeat_time[key] = float(repeat_time[key]) - delta
		if repeat_time[key] <= 0:
			repeat_time[key] = 0.11
			var slot := _owner("pad:" + key.get_slice(":", 0))
			if slot >= 0 and (app.screen != "stage" or slot == 0):
				move_cursor(slot, held[key])

# --- Order screen (team format) ------------------------------------------------------------

## The side the first player's device (and the mouse) orders: their own, or in a single-player
## match where they picked the CPU's line-up, the CPU's once their own is placed.
func order_owner() -> int:
	if _local() >= 0:
		return _local()
	return 0 if app.mode == "local" else order.active_slot

func _order_confirm(slot: int) -> void:
	if not order.can_order(slot):
		return
	var id: String = order.cursor[slot]
	order.confirm(slot)
	app.sound.ui("ui.lock" if order.done(slot) else "ui.confirm")
	_send_order("place", id)

## Online: our side's order action goes to the peer.
func _send_order(op: String, id: String = "") -> void:
	if _local() >= 0:
		_net().ord(op, id)

## Online: the peer's order action on its own side.
func order_from_peer(op: String, id: String) -> void:
	var slot := 1 - _local()
	match op:
		"place":
			if order.place(slot, id):
				app.sound.ui("ui.lock" if order.done(slot) else "ui.confirm")
		"back":
			if order.take_back(slot, id):
				app.sound.ui("ui.back")
		"all":
			if order.can_order(slot):
				order.place_all(slot)
				app.sound.ui("ui.lock")

## The mouse points at a member still to place: the cursor follows.
func order_point(slot: int, id: String) -> void:
	if _mine(slot) and order.point(slot, id):
		app.sound.ui("ui.select_move")

## A click on a member: one still to place is placed next; a placed one is taken back with every
## placement after it.
func order_click(slot: int, id: String) -> void:
	if not _mine(slot):
		return
	if order.is_placed(slot, id):
		if order.take_back(slot, id):
			app.sound.ui("ui.back")
			_send_order("back", id)
		return
	if not order.can_order(slot):
		return
	order.cursor[slot] = id
	_order_confirm(slot)

## 确认: the first player's side is placed as it stands.
func order_place_all() -> void:
	var slot := order_owner()
	if not _mine(slot) or not order.can_order(slot):
		return
	order.place_all(slot)
	_send_order("all")
	if slot == 0 and app.mode == "cpu" and not order.cpu[1]:
		order.active_slot = 1
	app.sound.ui("ui.lock")

## Cancel takes back the side's last confirm; with nothing to take back the player who picked the
## CPU's side returns to their own, and otherwise the system menu opens (there is no way back to the
## screen before this one).
func _order_cancel(slot: int) -> void:
	if not order.ordering():
		return
	if order.take_back(slot):
		app.sound.ui("ui.back")
		_send_order("back")
		return
	if slot == 1 and app.mode == "cpu" and order.active_slot == 1:
		order.active_slot = 0
		order.take_back(0)
		app.sound.ui("ui.back")
		return
	app.phase_menu()
