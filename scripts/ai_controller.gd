class_name DuelAI
extends RefCounted
## Offline player. The only output is a held command going through the same
## recognizer as a human's. Neither a live target nor its inputs reach tactics.
const Combat = preload("res://scripts/combat.gd")
const Catalog = preload("res://scripts/combat_catalog.gd")
const Profiles = preload("res://scripts/ai_profiles.gd")
const Observation = preload("res://scripts/ai_observation.gd")
const Tactics = preload("res://scripts/ai_tactics.gd")
var catalog := Catalog.new()
var rng := RandomNumberGenerator.new()
var tune := Profiles.tuning(1)
var level: float = 1.0:
	set(value):
		level = clampf(value, 1.0, 3.0)
		tune = Profiles.tuning(level)
var endless_awakening := false
var obs := Observation.new()
var tactics: Tactics
var queue: Array[Dictionary] = []
var cooldown := 0
var think := 0
var direction := 0
var low_guard := false
var cancelled_move := ""
var defending := false
var reacted := false
var escaped := false
## In this blockstun the guard follows the attack seen instead of keeping its stance.
var steady := false
## The queue is a run's double tap.
var running := false
## The last shot answered: one choice for each, whatever else was planned.
var answered := -1
## Being hit, and whether to guard on recovering from it rather than strike back at once.
var hurt := false
var wary := false
var air_attack := false
var was_attacking := false
var bait_wake := false
var closing_in := false
## With the gauge for it, awaken over this fallen opponent instead of meeting the wake-up.
var ascend := false

func _init(seed_value: int = 713) -> void:
	rng.seed = seed_value

## New match (including rematches and retries). The RNG advances across matches.
func reset() -> void:
	obs = Observation.new()
	reset_round()

## Keep player tendencies, but never carry inputs or an old target across a cut.
func reset_round() -> void:
	obs.reset_round()
	tactics = null
	queue.clear()
	cooldown = 0
	think = 0
	direction = 0
	low_guard = false
	cancelled_move = ""
	defending = false
	reacted = false
	escaped = false
	steady = false
	running = false
	answered = -1
	hurt = false
	wary = false
	air_attack = false
	was_attacking = false
	bait_wake = false
	closing_in = false
	ascend = false

## The live game and simulation audits use this adapter. Intro/outro length
## cannot advance reaction history, RNG, movement choices or command buffers.
func match_command(model: Combat, slot: int) -> Dictionary:
	if model.phase != "fight" or model.cinematic_blocks_combat():
		return Combat.neutral()
	var shots: Array[Dictionary] = []
	for p: Dictionary in model.projectiles:
		if p.owner != slot and p.life > 0:
			shots.append({"x": p.x, "y": p.y, "vx": p.vx, "vy": p.get("vy", 0.0), "move": p.move,
				"instance": p.instance})
	var me: Dictionary = model.fighters[slot].observable()
	for p: Dictionary in model.pages:
		if p.owner == slot:
			me.get_or_add("pages", []).append({"x": p.x, "y": p.y})
	return command(me, model.fighters[1 - slot].observable(), shots,
		model.hitstop > 0 or model.super_freeze > 0)

func _chance(percent: int) -> bool:
	return rng.randi_range(0, 99) < percent

func _enqueue(notation: String, facing: int) -> void:
	# A neutral does not separate 6 from 236 in the recognizer's DP window.
	# Release through down-back instead. Same length, no change to human inputs.
	queue.append({"x": -facing, "y": 1, "buttons": 0} if notation in ["236A", "236C"] else Combat.neutral())
	var digits := ""
	var mask := 0
	for token in notation:
		if token in "123456789":
			digits += token
		elif token in "ABCD":
			mask |= 1 << "ABCD".find(token)
	if digits.is_empty():
		digits = "5"
	for i in range(digits.length()):
		var number := int(digits[i])
		queue.append({"x": ((number - 1) % 3 - 1) * facing, "y": 1 - int((number - 1) / 3),
			"buttons": mask if i == digits.length() - 1 else 0})
	queue.append(Combat.neutral())
	queue.append(Combat.neutral())

func _press(notation: String, facing: int) -> Dictionary:
	_enqueue(notation, facing)
	return queue.pop_front()

func _hold(facing: int) -> Dictionary:
	return {"x": facing * direction, "y": 1 if low_guard else 0, "buttons": 0}

func _guard(facing: int, low: bool, ticks: int) -> Dictionary:
	direction = -1
	low_guard = low
	think = ticks
	return _hold(facing)

func command(me: Dictionary, opponent: Dictionary, shots: Array = [], frozen: bool = false) -> Dictionary:
	if not obs.observe(me, opponent, shots, tune.reaction, catalog.moves, frozen):
		return Combat.neutral()
	var seen := obs.seen
	var facing := int(me.facing)
	var distance := absf(seen.x - me.x)
	if tactics == null or tactics.definition.id != me.character:
		tactics = Tactics.new(catalog.characters[me.character])
		# A visible first step followed by a seeded opening choice.
		direction = 1
		think = rng.randi_range(2, int(tune.think) + 2)
	think -= 1
	cooldown -= 1
	if me.grounded:
		air_attack = false
	if obs.fell:
		# The knockdown may become visible while our own finisher is still playing.
		closing_in = true
		bait_wake = _chance(int(tactics.style.bait) + obs.wake_attack * tune.adapt / 125)
		ascend = _chance(tune.ascend)
	if seen.state != "attack" or obs.fresh:
		reacted = false
		defending = false
	if me.state != "block":
		escaped = false
	if me.state != "attack":
		cancelled_move = ""
	if me.state in ["hit", "block", "knockdown", "thrown"]:
		queue.clear()
		running = false
		was_attacking = false
		if me.state == "block":
			return _block(me, distance)
		if not hurt:
			hurt = true
			wary = _chance(tune.wary)
		# Neither wait out an old gap nor answer every hit alike: the next one is on its way.
		cooldown = 0
		return _guard(facing, seen.grounded, tune.reaction + 4 if wary else 0)
	hurt = false
	if not queue.is_empty():
		if running and me.state == "dash":
			# A step taken just before made the first tap the second one: keep it held.
			queue.clear()
			return _hold(facing)
		return queue.pop_front()
	running = false
	if me.state in ["roll", "throwing", "awakening", "landing"] or me.awakening_startup > 0:
		return Combat.neutral()
	if me.state == "attack":
		was_attacking = true
		if me.confirmed and me.move != cancelled_move:
			cancelled_move = me.move
			var next := _follow_up(me, distance)
			if next != "":
				return _press(next, facing)
		return Combat.neutral()
	if was_attacking:
		was_attacking = false
		# Leave a small opening after a whiff or a blocked string.
		cooldown = rng.randi_range(2, tune.think + 3)
		return _guard(facing, seen.grounded, cooldown)
	if not me.grounded:
		return _air(me, distance)
	var answer := _respond(me, distance)
	if not answer.is_empty():
		return answer
	if seen.state == "knockdown":
		return _pressure(me, distance)
	if closing_in:
		closing_in = false
		think = 0
	if think > 0:
		return _hold(facing)
	think = rng.randi_range(tune.think - 1, tune.think + 3)
	low_guard = false
	if cooldown > 0:
		direction = 1 if distance > int(tactics.style.space) + 18 else -1
		return _hold(facing)
	var action := tactics.ground(me, obs, tune, distance, rng)
	match action:
		"wait":
			direction = 0
		"bait":
			return _guard(facing, false, maxi(4, think - 2))
		"guard":
			return _guard(facing, distance < 90 and _chance(65), think)
		"walk":
			direction = 1
		"run":
			direction = 1
			running = true
			# Let go first: walking in, the direction is down already and would be no tap.
			# Keep the second tap held until we reassess.
			queue.append(_hold(facing))
			queue.append(Combat.neutral())
			queue.append(_hold(facing))
			return Combat.neutral()
		"jump":
			var jump := {"x": facing, "y": -1, "buttons": 0}
			if distance >= 120:
				for tick in range(Combat.Arena.HOP_RELEASE_TICKS):
					queue.append(jump.duplicate())
			return jump
		_:
			cooldown = rng.randi_range(tune.gap - 3, tune.gap + 5)
			return _press(action, facing)
	return _hold(facing)

## Crouching guards everything but an overhead, so stand up only for one seen coming.
## A lapse (per blockstun, by difficulty) keeps the old stance and lets a switch through.
## One escape decision per blockstun, never spend the last stock just to
## escape a stray long poke. AB/CD are sampled while still holding guard.
func _block(me: Dictionary, distance: float) -> Dictionary:
	var decide := not escaped
	if decide:
		escaped = true
		steady = _chance(tune.guard)
	var low: bool = me.crouching
	if steady:
		var attack: Resource = catalog.moves.get(obs.seen.move)
		low = attack == null or attack.level != "high"
	var result := _guard(me.facing, low, 2)
	if decide:
		var cornered := minf(me.x - Combat.LEFT, Combat.RIGHT - me.x) < 48.0
		if me.meter >= Combat.GUARD_CANCEL_COST and (cornered or distance < 66) and _chance(tune.escape):
			var roll := cornered or distance > 55 or _chance(30)
			result.buttons = (Combat.Commands.A | Combat.Commands.B) if roll else (Combat.Commands.C | Combat.Commands.D)
			if roll and cornered:
				result.x = me.facing
	return result

func _respond(me: Dictionary, distance: float) -> Dictionary:
	var seen := obs.seen
	var facing := int(me.facing)
	var delay := obs.lag
	var incoming := false
	for shot: Dictionary in seen.shots:
		if shot.vx == 0:
			continue
		var eta := float(me.x - shot.x) / float(shot.vx)
		var height := float(shot.y) + float(shot.vy) * eta
		if eta >= delay - 3 and eta < delay + 14 and height >= Combat.FLOOR_Y - 70 and height <= Combat.FLOOR_Y:
			incoming = true
			if int(shot.instance) != answered:
				answered = shot.instance
				if _chance(tune.guard):
					return _guard(facing, false, 14)
	if seen.state in ["hit", "knockdown", "thrown"]:
		return {}
	var move: Resource = catalog.moves.get(seen.move)
	if not seen.grounded and seen.state in ["air", "attack"]:
		var horizon := delay + 6
		var landing := absf(seen.x + obs.dx * horizon - me.x)
		var altitude := Combat.FLOOR_Y - float(seen.y) - obs.dy * horizon - Combat.GRAVITY * horizon * (horizon + 1) * 0.5
		if landing < 78 and think <= 0:
			var ready: int = tune.anti_air + obs.jump_in * tune.adapt / 400
			ready = mini(95, ready * int(tactics.style.weights.get("623A", 100)) / 100)
			if cooldown <= 0 and landing < 65 and altitude > 0 and _chance(ready):
				cooldown = tune.gap
				var upper: Resource = tactics.definition.command_normals.get("6C")
				return _press("6C" if upper != null and upper.anti_air_until > 0 and _chance(45) else "623A", facing)
			if _chance(tune.guard):
				return _guard(facing, false, 10)
			think = tune.think
			direction = 1 if landing < 26 else -1
			low_guard = false
			return _hold(facing)
	if seen.state != "attack" or move == null:
		return {}
	# Infer timing from the first visible frame, never from live move_frame.
	var age: int = obs.move_age + delay
	# Guarded or not, its recovery is the time to answer (hits leave before this point).
	if age >= move.startup + move.active:
		if incoming:
			return {}
		if not reacted or defending:
			reacted = true
			defending = false
			# A move is first seen with its first tick already played.
			var left: int = move.total_frames() - age - 1
			if left >= tune.think and _chance(tune.counter):
				var punish := tactics.punish(distance, left)
				if punish != "":
					cooldown = tune.gap
					return _press(punish, facing)
		return {}
	# From afar only the shot itself needs guarding, not the throwing of it.
	if distance > Tactics.reach(move) + 18 or (move.projectile_speed != 0 and distance > 90):
		return {}
	if not reacted:
		reacted = true
		defending = _chance(tune.guard + obs.rush * tune.adapt / 500)
	if defending:
		var low: bool = seen.grounded and seen.crouching
		if level >= 2 and move.level != "mid":
			low = move.level == "low"
		return _guard(facing, low, 3)
	return {}

func _pressure(me: Dictionary, distance: float) -> Dictionary:
	var down: int = obs.down_age + obs.lag
	var early: bool = down <= 14 and obs.seen.shots.is_empty()
	if ascend and early and me.meter >= Combat.AWAKENING_COST and me.awakening_ticks == 0 and me.state in ["idle", "walk", "crouch"]:
		return _press("BC", me.facing)
	if bait_wake and distance < 81:
		return _guard(me.facing, distance > 60, 5)
	if closing_in and down >= 25 and distance < 57:
		closing_in = false
		cooldown = tune.gap
		return _press("5B" if me.character == "nezuko" else "5A", me.facing)
	direction = 1 if distance > 43 else 0
	low_guard = false
	return _hold(me.facing)

func _air(me: Dictionary, distance: float) -> Dictionary:
	if air_attack:
		return Combat.neutral()
	var height := Combat.FLOOR_Y - float(me.y)
	var specials: Dictionary = tactics.definition.air_motions
	if height >= 46 and distance < 121 and not specials.is_empty() and think <= 0:
		think = 9
		var key := "j214B" if me.character == "yor" or _chance(30) else "j236A"
		var move: Resource = specials.get(key)
		if move != null and (move.projectile_speed == 0 or distance > 70) and _chance(60 if me.character == "yor" else 27):
			air_attack = true
			return _press(key.substr(1), me.facing)
	if distance < 79 and height > 36:
		air_attack = true
		return _press("C" if obs.seen.grounded else "A", me.facing)
	return Combat.neutral()

## Only hit confirms can reach this branch. Favor the cheapest lethal route,
## reserving meter for later confirms or a guard cancel when damage won't kill.
func _finisher(me: Dictionary, move: Resource, distance: float) -> String:
	var supers: Dictionary = tactics.definition.motions
	var normal: Resource = supers["super"]
	var ultimate: Resource = supers["max"]
	var awake: bool = me.awakening_ticks > 0
	var hp := int(obs.seen.hp)
	var received := 100
	if obs.seen.awakening_ticks > 0:
		received = int(catalog.characters[obs.seen.character].awakening.received_percent)
	var power := Combat.AWAKENING_SUPER_DAMAGE_PERCENT if awake else 100
	var damage: int = normal.damage * power * received / 10000
	var cost: int = Combat.AWAKENING_MAX_COST if awake else ultimate.meter_cost
	var can_max: bool = "max" in move.cancel_targets and me.meter >= cost and distance <= Tactics.reach(ultimate)
	if me.meter < normal.meter_cost or not "super" in move.cancel_targets or distance > Tactics.reach(normal):
		return ""
	if hp <= damage:
		return "236236A"
	if can_max and hp <= ultimate.damage * received / 100:
		return "236236AC"
	if not endless_awakening and not awake and me.meter < 200 and hp > 450 and me.hp > 260 and _chance(65):
		return ""
	if not _chance(tune.spend):
		return ""
	if can_max and (not awake or me.awakening_ticks <= 120 or (endless_awakening and _chance(50))):
		return "236236AC"
	return "236236A"

func _follow_up(me: Dictionary, distance: float) -> String:
	var move: Resource = catalog.moves.get(me.move)
	if move == null or move.is_super() or move.kind == "throw":
		return ""
	if move.stance == "air":
		return "C" if "heavy" in move.cancel_targets and _chance(tune.confirm) else ""
	if move.kind == "skill" or move.knockdown:
		var finisher := _finisher(me, move, distance)
		if finisher.is_empty() and "page" in move.cancel_targets and me.has("pages") and _chance(tune.confirm):
			# The page just laid hangs behind them: call it back through them.
			return "214B" if distance > 70 or _chance(65) else "214D"
		if finisher.is_empty() and move.page_command == "recall" and "light" in move.cancel_targets and distance <= Tactics.reach(tactics.definition.normals["2A"]) and _chance(tune.confirm):
			return "2A"
		return finisher
	if move.kind == "light":
		if not _chance(tune.confirm):
			return ""
		for button: String in move.follow_ups:
			var next: Resource = move.follow_ups[button]
			if distance > Tactics.reach(next):
				continue
			if next.kind == "light":
				var last: Resource = next.follow_ups.values().front() if not next.follow_ups.is_empty() else next
				if last.knockdown and last.launch < 0 and me.meter < 100:
					continue
				if not _chance(78 if me.character == "nezuko" else 48):
					continue
			return "5" + button
		if "heavy" in move.cancel_targets and distance <= Tactics.reach(tactics.definition.normals["5C"]):
			return "5C"
	if not me.grounded or not "skill" in move.cancel_targets:
		return ""
	if move.kind == "heavy" and me.awakening_ticks == 0 and not me.quick_awakening_used and me.meter >= Combat.AWAKENING_COST and obs.seen.grounded and obs.seen.hp > 340 and (level == 1 or _chance(37)):
		return "BC"
	var close: Resource = tactics.definition.motions["214B"]
	var main: Resource = tactics.definition.motions["236A"]
	if distance <= Tactics.reach(close) and _chance(60 if main.projectile_speed != 0 else 32):
		return "214B"
	if distance <= Tactics.reach(main):
		return "236A"
	return ""
