extends RefCounted
## Grounded choices share the fighter's actual move resources. Frame estimates
## include the release/chord wait and the extra directions of a motion.
const Profiles = preload("res://scripts/ai_profiles.gd")
const Observation = preload("res://scripts/ai_observation.gd")
const BASE := {"5A": 46, "5B": 24, "2B": 44, "5C": 34, "5D": 15, "2D": 15,
	"6B": 18, "6C": 32, "3C": 30, "3D": 30, "236A": 26, "236C": 18, "214B": 22}
var style: Dictionary
var moves := {}
var definition: Resource
var recent: Array[String] = []

func _init(fighter: Resource) -> void:
	definition = fighter
	style = Profiles.STYLES.get(fighter.id, Profiles.STYLES.tanjiro)
	for key: String in BASE:
		var move: Resource = fighter.normals.get(key, fighter.command_normals.get(key, fighter.motions.get(key)))
		if move != null and move.anti_air_until == 0:
			moves[key] = move

static func reach(move: Resource) -> float:
	if move.projectile_speed != 0:
		return 27.0 + absf(move.projectile_speed) * (move.projectile_lifetime - 1) + move.projectile_box.end.x
	var active: int = move.pass_cutoff() - move.startup if move.passes_through() else move.active
	return move.box.end.x + move.startup_travel * move.startup + maxf(0.0, move.travel * active) + 7.0

static func impact(move: Resource, distance: float) -> int:
	var frames: int = move.startup + (6 if move.kind == "skill" else 4)
	if move.projectile_speed != 0:
		return frames + ceili(maxf(0, distance - 39 - move.projectile_box.end.x) / absf(move.projectile_speed))
	if move.travel > 0.0:
		var gap: float = distance - move.startup_travel * move.startup - move.box.end.x - 10.0
		frames += ceili(maxf(0, gap) / move.travel)
	return frames

## A punish needs both the range and the time. Prefer the highest damage
## starter that still fits; a light confirm is preferable to a late heavy.
func punish(distance: float, ticks: int) -> String:
	var best := ""
	var score := 0
	for key: String in moves:
		var move: Resource = moves[key]
		if distance > reach(move) or impact(move, distance) > ticks:
			continue
		var value: int = move.damage + (25 if "skill" in move.cancel_targets else 0)
		if value > score:
			score = value
			best = key
	return best

func _weight(action: String, value: int) -> int:
	var weight: int = value * int(style.weights.get(action, 100)) / 100
	for last in recent:
		if last == action:
			weight = weight / 3
	return maxi(1, weight)

func _pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0
	for action: String in weights:
		weights[action] = _weight(action, weights[action])
		total += int(weights[action])
	var choice := rng.randi_range(0, total - 1)
	for action: String in weights:
		choice -= int(weights[action])
		if choice < 0:
			recent.append(action)
			if recent.size() > 3:
				recent.pop_front()
			return action
	return "walk"

func ground(me: Dictionary, obs: Observation, tune: Dictionary, distance: float, rng: RandomNumberGenerator) -> String:
	var seen := obs.seen
	var crouch: int = obs.crouch_guard * tune.adapt / 100
	var careful: bool = me.hp < 240 and seen.hp > me.hp
	var pressure: bool = seen.hp < 170 or seen.state == "block"
	var bait: int = style.bait + (18 if careful else 0) + obs.rush * tune.adapt / 150
	var weights := {"wait": 12, "guard": 12 + bait / 2 + obs.jump_in * tune.adapt / 250}
	if distance > 47:
		weights.walk = 58 if distance > style.space else 22
	if distance > 102:
		weights.run = style.run
	if distance > 80 and distance < 218:
		weights.jump = style.jump + crouch / 4
	if distance < style.space + 28:
		weights.bait = bait
	if distance <= 37 and seen.grounded and seen.state not in ["hit", "block", "knockdown"]:
		weights["6D"] = 26 + crouch
	for key: String in moves:
		var move: Resource = moves[key]
		if distance > reach(move) or (move.projectile_speed != 0 and distance < 78):
			continue
		# Up close a slow starter loses to any jab, unless the opponent is guarding.
		if distance < 60 and impact(move, distance) > 14 and not (seen.crouching or seen.state == "block"):
			continue
		var value: int = BASE[key]
		if move.level == "high":
			value = value + 55 + crouch if seen.crouching else value / 3
		elif move.level == "low":
			value = value / 3 if seen.crouching else value + 18
		if move.kind == "light" and pressure:
			value += 25
		if move.kind == "skill" and distance > 160:
			value /= 2
		var risk: int = impact(move, distance) + move.recovery
		weights[key] = value * 36 / (risk + (12 if careful else 0))
	_pages(weights, me, seen)
	return _pick(weights, rng)

## Her own pages in the arena (DuelMove.page_command, `me.pages`): call them home while the
## opponent stands on their way, set them off while it stands by one; with none due, keep to
## laying more.
func _pages(weights: Dictionary, me: Dictionary, seen: Dictionary) -> void:
	var pages: Array = me.get("pages", [])
	if pages.is_empty():
		return
	var crossing := 0
	var beside := 0
	for page: Dictionary in pages:
		if (seen.x - page.x) * (me.x - seen.x) > 0.0:
			crossing += 1
		if absf(seen.x - page.x) < 38.0 and seen.y > page.y - 26.0:
			beside += 1
	if crossing > 0:
		weights["214B"] = 34 + 26 * crossing
	if beside > 0:
		weights["214D"] = 40 + 30 * beside
	if pages.size() >= 3:
		weights.erase("236A")
		weights.erase("236C")
