class_name DuelFighter
extends RefCounted
const Move = preload("res://scripts/move_data.gd")
const Commands = preload("res://scripts/command_recognizer.gd")
const STATE_FIELDS: Array[StringName] = [&"character", &"slot", &"x", &"y", &"previous_x", &"vx",
	&"vy", &"facing", &"hp", &"meter", &"awakening_ticks", &"awakening_duration", &"awakening_startup",
	&"awakening_quick", &"awakening_heal_left", &"awakening_heal_fraction", &"quick_awakening_used",
	&"attack_damage_percent", &"attack_awakened", &"state", &"grounded", &"knockdown_pending",
	&"crouching", &"axis", &"down", &"stun", &"move", &"move_frame", &"connected", &"confirmed",
	&"attack_instance", &"hit_registry", &"projectile_spawned", &"buffer", &"buffer_action",
	&"buffer_left", &"jump_buffer", &"input", &"dash_direction", &"dash_request", &"dash_frame",
	&"dash_ticks", &"dash_back", &"dash_held", &"roll_frame", &"roll_direction", &"air_ticks",
	&"air_used_move", &"air_chain", &"air_specials", &"landing_move", &"jump_facing", &"jump_back",
	&"flip_jump", &"throw_role", &"throw_frame", &"throw_facing", &"throw_back", &"throw_invulnerable",
	&"reaction", &"combo", &"combo_damage", &"combo_display", &"combo_active", &"combo_instances",
	&"chain_instances", &"chain_normals", &"chain_counts", &"juggle_instances", &"last_move",
	&"rush_instance", &"rush_anchor", &"rush_facing", &"jump_duration", &"guard_cancel",
	&"jump_hold", &"hold_count"]
var character: String = ""
var slot: int = 0
var x: float = 200.0
var y: float = 286.0
var previous_x: float = 200.0
var vx: float = 0.0
var vy: float = 0.0
var facing: int = 1
var hp: int = 1000
var meter: int = 0
var awakening_ticks: int = 0
var awakening_duration: int = 0
var awakening_startup: int = 0
var awakening_quick: bool = false
var awakening_heal_left: int = 0
var awakening_heal_fraction: int = 0
var quick_awakening_used: bool = false
var attack_damage_percent: int = 100
# Form at attack startup, used for skill chip and presentation even after expiry.
var attack_awakened: bool = false
var state: String = "idle"
var grounded: bool = true
var knockdown_pending: bool = false
var crouching: bool = false
var axis: int = 0
var down: bool = false
var stun: int = 0
var move: Move = null
var move_frame: int = 0
var connected: bool = false
var confirmed: bool = false
var attack_instance: int = 0
var hit_registry: Array[int] = []
var projectile_spawned: bool = false
var buffer: String = ""
var buffer_action: Dictionary = {}
var buffer_left: int = 0
var jump_buffer: int = 0
var input := Commands.new()
var dash_direction: int = 0
var dash_request: int = 0
var dash_frame: int = 0
var dash_ticks: int = 0
var dash_back: bool = false
# A forward dash whose second tap is still held (it runs on until let go).
var dash_held: bool = false
var roll_frame: int = -1
## Active only for the paid roll or counter, never for an ordinary 5D.
var guard_cancel: bool = false
var roll_direction: int = 0
var air_ticks: int = 0
## Nominal flight length for a voluntary jump. Launchers and knockback use zero.
var jump_duration: int = 0
## Ticks up was held since the press behind the jump, buffered ones included (a tap hops).
## Stops counting once the hold is long enough for a full jump.
var jump_hold: int = 0
## Ticks the current move has waited on its hold_frame with the button held (DuelMove.hold_ticks).
var hold_count: int = 0
var air_used_move: bool = false
# Air moves started during the current jump (cancel repeat ban) and air specials used.
var air_chain: Array[String] = []
var air_specials: int = 0
# Air move whose landing recovery is running (presentation picks its landing clip).
var landing_move: String = ""
var jump_facing: int = 1
var jump_back: bool = false
var flip_jump: bool = false
var throw_role: String = ""
var throw_frame: int = 0
var throw_facing: int = 1
var throw_back: bool = true
var throw_invulnerable: int = 0
# Presentation reaction follows the existing stun clock; never adds recovery.
var reaction: String = ""
var combo: int = 0
var combo_damage: int = 0
var combo_display: int = 0
var combo_active: bool = false
var combo_instances: Dictionary = {}
var chain_instances: Array[int] = []
var chain_normals: Array[String] = []
var chain_counts: Dictionary = {}
var juggle_instances: Array[int] = []
var last_move: String = ""
# Cross-up rush (DuelMove.rush_turns) or pass-through (DuelMove.cross_turn): the attack
# instance whose first hit engaged it, the spot it passes through and the facing of its
# opening dash.
var rush_instance: int = -1
var rush_anchor: float = 0.0
var rush_facing: int = 1

func presents_awakened_finisher() -> bool:
	return attack_awakened and move != null and move.is_super()

## True while the current move is a rush or a pass-through whose opening has hit.
func rushing() -> bool:
	return move != null and move.passes_through() and rush_instance == attack_instance

func hurtbox() -> Rect2:
	if state == "knockdown" or hp <= 0 or not throw_role.is_empty():
		return Rect2()
	var height := 34.0 if crouching and grounded else 57.0
	return Rect2(x - 12, y - height, 24, height)

func pushbox() -> Rect2:
	if not throw_role.is_empty() or (roll_frame >= 0 and roll_frame < 20):
		return Rect2()
	# A rush or a pass-through goes straight through its target.
	if rushing() and move_frame < move.startup + move.active:
		return Rect2()
	return Rect2(x - 13, y - 44, 26, 44)

func hitbox() -> Rect2:
	if not throw_role.is_empty() or move == null or move.segment(move_frame) < 0 or move.projectile_speed != 0:
		return Rect2()
	# A pass-through's later strikes land on its target where it hangs, behind the attacker.
	if move.is_cross() and rushing() and move.segment(move_frame) > 0:
		return Rect2(rush_anchor - 40, y - 140, 80, 140)
	var rect: Rect2 = move.box
	if facing < 0:
		rect.position.x = -rect.end.x
	rect.position += Vector2(x, y)
	return rect

func can_guard_cancel() -> bool:
	return state == "block" and stun > 0 and grounded and reaction.is_empty() and hp > 0

func strike_invulnerable() -> bool:
	if guard_cancel and move != null:
		return move_frame < move.startup + move.active
	return roll_frame >= (0 if guard_cancel else 2) and roll_frame <= 17

func clear_buffer() -> void:
	buffer = ""
	buffer_action.clear()
	buffer_left = 0
	jump_buffer = 0
	dash_request = 0

func observable() -> Dictionary:
	return {"character": character, "x": x, "y": y, "facing": facing, "state": state,
		"grounded": grounded, "crouching": crouching, "meter": meter, "hp": hp,
		"move": move.id if move != null else "", "connected": connected, "confirmed": confirmed,
		"awakening_ticks": awakening_ticks, "awakening_startup": awakening_startup,
		"quick_awakening_used": quick_awakening_used}

## The state as plain data in STATE_FIELDS order, every container copied and no object in it.
func save_state() -> Array:
	return [character, slot, x, y, previous_x, vx, vy, facing, hp, meter, awakening_ticks,
		awakening_duration, awakening_startup, awakening_quick, awakening_heal_left,
		awakening_heal_fraction, quick_awakening_used, attack_damage_percent, attack_awakened,
		state, grounded, knockdown_pending, crouching, axis, down, stun,
		move.id if move != null else "", move_frame, connected, confirmed, attack_instance,
		hit_registry.duplicate(), projectile_spawned, buffer, buffer_action.duplicate(true),
		buffer_left, jump_buffer, input.save_state(), dash_direction, dash_request, dash_frame,
		dash_ticks, dash_back, dash_held, roll_frame, roll_direction, air_ticks, air_used_move,
		air_chain.duplicate(), air_specials, landing_move, jump_facing, jump_back, flip_jump,
		throw_role, throw_frame, throw_facing, throw_back, throw_invulnerable, reaction, combo,
		combo_damage, combo_display, combo_active, combo_instances.duplicate(true),
		chain_instances.duplicate(), chain_normals.duplicate(), chain_counts.duplicate(true),
		juggle_instances.duplicate(), last_move, rush_instance, rush_anchor, rush_facing, jump_duration, guard_cancel,
		jump_hold, hold_count]

## Restores a save_state() result into this object (views keep their reference). `moves` is
## the combat's id -> DuelMove table. The save is copied, never shared, so it can be loaded again.
func load_state(saved: Array, moves: Dictionary) -> void:
	character = saved[0]
	slot = saved[1]
	x = saved[2]
	y = saved[3]
	previous_x = saved[4]
	vx = saved[5]
	vy = saved[6]
	facing = saved[7]
	hp = saved[8]
	meter = saved[9]
	awakening_ticks = saved[10]
	awakening_duration = saved[11]
	awakening_startup = saved[12]
	awakening_quick = saved[13]
	awakening_heal_left = saved[14]
	awakening_heal_fraction = saved[15]
	quick_awakening_used = saved[16]
	attack_damage_percent = saved[17]
	attack_awakened = saved[18]
	state = saved[19]
	grounded = saved[20]
	knockdown_pending = saved[21]
	crouching = saved[22]
	axis = saved[23]
	down = saved[24]
	stun = saved[25]
	move = moves[saved[26]] if saved[26] != "" else null
	move_frame = saved[27]
	connected = saved[28]
	confirmed = saved[29]
	attack_instance = saved[30]
	hit_registry.assign(saved[31])
	projectile_spawned = saved[32]
	buffer = saved[33]
	buffer_action = saved[34].duplicate(true)
	buffer_left = saved[35]
	jump_buffer = saved[36]
	input.load_state(saved[37])
	dash_direction = saved[38]
	dash_request = saved[39]
	dash_frame = saved[40]
	dash_ticks = saved[41]
	dash_back = saved[42]
	dash_held = saved[43]
	roll_frame = saved[44]
	roll_direction = saved[45]
	air_ticks = saved[46]
	air_used_move = saved[47]
	air_chain.assign(saved[48])
	air_specials = saved[49]
	landing_move = saved[50]
	jump_facing = saved[51]
	jump_back = saved[52]
	flip_jump = saved[53]
	throw_role = saved[54]
	throw_frame = saved[55]
	throw_facing = saved[56]
	throw_back = saved[57]
	throw_invulnerable = saved[58]
	reaction = saved[59]
	combo = saved[60]
	combo_damage = saved[61]
	combo_display = saved[62]
	combo_active = saved[63]
	combo_instances = saved[64].duplicate(true)
	chain_instances.assign(saved[65])
	chain_normals.assign(saved[66])
	chain_counts = saved[67].duplicate(true)
	juggle_instances.assign(saved[68])
	last_move = saved[69]
	rush_instance = saved[70]
	rush_anchor = saved[71]
	rush_facing = saved[72]
	jump_duration = saved[73]
	guard_cancel = saved[74]
	jump_hold = saved[75]
	hold_count = saved[76]

func snapshot() -> Dictionary:
	var saved := save_state()
	var data := {}
	for i in range(STATE_FIELDS.size()):
		data[String(STATE_FIELDS[i])] = saved[i]
	data["input"] = input.snapshot()
	return data
