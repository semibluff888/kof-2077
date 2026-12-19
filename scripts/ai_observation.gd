extends RefCounted
## Only the frame leaving this delay line can influence tactics and memory.
## An observation contains values, never a reference to a live fighter or shot.
var history: Array[Dictionary] = []
var seen: Dictionary = {}
## Ticks the seen move has really played (a hitstop or a super's freeze holds it still), and how
## many more have been played since the frame now seen.
var move_age := 0
var lag := 0
## The seen frame starts another move (or none).
var fresh := true
## Ticks on the ground, counted the same way, and whether the seen frame begins them.
var down_age := 0
var fell := false
var dx := 0.0
var dy := 0.0
var wake_window := 0
var jump_in := 0
var crouch_guard := 0
var wake_attack := 0
var rush := 0
var _pair := ""
var _ticks := 0

func reset_round() -> void:
	history.clear()
	seen = {}
	move_age = 0
	lag = 0
	fresh = true
	down_age = 0
	fell = false
	dx = 0.0
	dy = 0.0
	wake_window = 0

func observe(me: Dictionary, opponent: Dictionary, shots: Array, delay: int, moves: Dictionary, frozen: bool = false) -> bool:
	var frame := opponent.duplicate()
	frame.shots = shots.duplicate(true) if not shots.is_empty() else []
	frame.frozen = frozen
	history.append(frame)
	if history.size() <= delay:
		return false
	var old := seen
	seen = history.pop_front()
	var pair := str(me.character) + "/" + str(seen.character)
	if pair != _pair:
		_pair = pair
		jump_in /= 2
		crouch_guard /= 2
		wake_attack /= 2
		rush /= 2
		old = {}
	var same_move: bool = not old.is_empty() and seen.move != "" and seen.move == old.move
	fresh = not same_move
	move_age = move_age + int(not old.frozen) if same_move else 0
	# A stop holds both fighters, so our own body tells how long it lasted.
	lag = 0
	if delay > 0:
		lag = int(not seen.frozen)
		for n in range(delay - 1):
			lag += int(not history[n].frozen)
	var down: bool = seen.state == "knockdown"
	fell = down and (old.is_empty() or old.state != "knockdown")
	down_age = 0 if fell or not down else down_age + int(not old.frozen)
	dx = float(seen.x - old.x) if not old.is_empty() else 0.0
	dy = float(seen.y - old.y) if not old.is_empty() else 0.0
	_ticks += 1
	# Forget an old pattern in a few seconds. Count actions once, not once
	# per frame of an attack, and distinguish a real jump from a launch.
	if _ticks % 12 == 0:
		jump_in = maxi(0, jump_in - 4)
		rush = maxi(0, rush - 4)
		wake_attack = maxi(0, wake_attack - 2)
		crouch_guard = clampi(crouch_guard + (16 if seen.crouching and seen.state in ["block", "crouch"] else -7), 0, 100)
	if not old.is_empty() and old.grounded and not seen.grounded and seen.state == "air" and dx * seen.facing > 0:
		jump_in = mini(100, jump_in + 44)
	wake_window = maxi(0, wake_window - 1)
	if not old.is_empty() and old.state == "knockdown" and not down:
		wake_window = 15
	if seen.state == "attack" and not same_move:
		var move: Resource = moves.get(seen.move)
		if move != null and move.kind == "skill" and move.stance != "air" and move.travel >= 4.0:
			rush = mini(100, rush + 45)
		if wake_window > 0:
			wake_attack = mini(100, wake_attack + 55)
			wake_window = 0
	return true
