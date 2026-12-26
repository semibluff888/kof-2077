class_name DuelMove
extends Resource
## Frame data is shared, immutable at runtime. Instances live in Fighter/Combat.
@export var id: String = ""
@export var display_name: String = ""
# Name while awakened, for a move the form performs differently; empty keeps display_name.
@export var awakened_display_name: String = ""
@export_enum("light", "heavy", "skill", "super", "max", "throw") var kind: String = "light"
@export_enum("mid", "low", "high", "throw") var level: String = "mid"
@export var startup: int = 5
@export var active: int = 3
@export var recovery: int = 12
@export var damage: int = 45
@export var hitstun: int = 22
@export var blockstun: int = 10
@export var hitstop: int = 4
@export var push: float = 1.5
@export var travel: float = 0.0
@export var startup_travel: float = 0.0
@export var lift: float = 0.0
@export var lift_frame: int = 0
@export var launch: float = 0.0
@export var box: Rect2 = Rect2(10, -48, 44, 24)
@export var cancel_window: int = 18
@export var knockdown: bool = false
@export var stance: String = "stand"
@export var animation_id: String = ""
@export var effect_id: String = ""
@export var presentation: Resource
@export var cancel_targets: PackedStringArray = []
@export var meter_cost: int = 0
@export var freeze_frames: int = 0
@export var anti_air_until: int = 0
@export var hit_frames: PackedInt32Array = []
@export var projectile_speed: float = 0.0
@export var projectile_lifetime: int = 0
@export var projectile_box: Rect2 = Rect2(-12, -18, 24, 36)
# Optional move-set expansion; every default keeps the original behaviour.
# Target-combo stages: button letter -> next DuelMove. Reached only after this
# move made contact; skips cancel categories but not the chain limits.
@export var follow_ups: Dictionary = {}
# Cancels and follow-ups from this move require a hit, not a block.
@export var cancel_requires_hit: bool = false
# Recovery after an air move is cut short by landing.
@export var landing_recovery: int = 5
# Airborne motion while this move runs: gravity scale and velocity keyframes
# (move frame -> (forward, down) velocity, forward mirrored by facing).
@export var air_gravity_percent: int = 100
@export var air_velocity_frames: PackedInt32Array = []
@export var air_velocities: PackedVector2Array = []
# Vertical projectile speed; non-zero projectiles vanish at the floor.
@export var projectile_vy: float = 0.0
# Cross-up rush (Zenitsu's 霹雳一闪·六连). The opening dash runs at `travel` until it
# connects. A hit engages the rush: every later segment is a pass straight through the
# airborne target. Pass p starts on rush_turns[p - 1], where the attacker turns back
# and holds, then dashes over the last rush_dash frames of the pass from rush_reach
# before the spot of the first hit to rush_reach beyond it; its hit frame is the first
# of those dash frames. Between cuts the target is held rush_float above the floor,
# drawn back to that spot; the last cut throws it by rush_fling (forward, up). Without
# a hit by the first turn (a whiff or a block) the move goes straight to its recovery.
@export var rush_turns: PackedInt32Array = []
@export var rush_dash: int = 4
@export var rush_reach: float = 0.0
@export var rush_float: float = 0.0
@export var rush_fling: Vector2 = Vector2.ZERO
# Pass-through iai (Zenitsu's 霹雳一闪·神速). The opening dash runs at `travel` until it
# connects (a block stops it). A hit carries the attacker on through the target, still at
# `travel` a frame, to cross_reach beyond the spot it struck (moved off the wall it runs
# at), where it stops with its back to the target. The later segments strike the target
# there, behind the attacker: struck from behind, it turns to the attacker and hangs
# cross_float above the floor, drawn back to that spot, until the last throws it away
# from the attacker by cross_fling (away, up). Without a hit by cross_turn (a whiff or a
# block) the move goes straight to its recovery; a whiff slides out of the dash.
@export var cross_turn: int = 0
@export var cross_reach: float = 0.0
@export var cross_float: float = 0.0
@export var cross_fling: Vector2 = Vector2.ZERO
# Pages (Claude's 书签). A shot of a move with page_ticks leaves a page
# hovering where it ends (past the opponent it touched, where its flight ran out, on the
# floor) for that many ticks; it has no hitbox. A move with a page_command calls every page
# of its fighter on its first active frame: "recall" flies them back through the opponent,
# "burst" sets them off where they hang. page_shot is what a called page strikes with; all
# of it is one attack with the move itself.
@export var page_ticks: int = 0
@export var page_command: String = ""
@export var page_shot: Resource
# Counts (one per chain) and cancels (cancel_targets) under this name instead of `kind`, so
# a page call may follow the skill that left the page. Empty: the kind.
@export var chain_group: String = ""
# A shot that strikes this many times, and how many opposing shots it survives.
@export var projectile_hits: int = 1
@export var projectile_pierce: int = 0
# Holding A or C on move frame hold_frame waits there; after hold_ticks the move goes on as
# hold_move (same startup), let go earlier it goes on as itself. An awakened fighter gets
# hold_move at once.
@export var hold_frame: int = 0
@export var hold_ticks: int = 0
@export var hold_move: Resource

func total_frames() -> int:
	return startup + active + recovery

## The name to show for a fighter in or out of the awakened form.
func shown_name(awakened: bool) -> String:
	return awakened_display_name if awakened and not awakened_display_name.is_empty() else display_name

func clip_id() -> String:
	return animation_id if not animation_id.is_empty() else id

func effect() -> String:
	return effect_id if not effect_id.is_empty() else clip_id()

func segment(frame: int) -> int:
	if frame < startup or frame >= startup + active:
		return -1
	if hit_frames.is_empty():
		return 0
	for n in range(hit_frames.size() - 1, -1, -1):
		if frame >= hit_frames[n]:
			return n
	return -1

func segment_start(index: int) -> int:
	return hit_frames[index] if not hit_frames.is_empty() else startup

func segment_end(index: int) -> int:
	return hit_frames[index + 1] if index + 1 < hit_frames.size() else startup + active

func segment_progress(frame: int) -> float:
	var index := segment(frame)
	if index < 0:
		return 0.0
	return float(frame - segment_start(index)) / maxi(1, segment_end(index) - segment_start(index) - 1)

func hit_count() -> int:
	return maxi(maxi(1, hit_frames.size()), projectile_hits)

## What this move counts as in a chain.
func chain_key() -> String:
	return kind if chain_group.is_empty() else chain_group

## Whether this move's contact may be cancelled into `next`.
func cancels_into(next: DuelMove) -> bool:
	return next.kind in cancel_targets or (not next.chain_group.is_empty() and next.chain_group in cancel_targets)

func segment_damage(index: int, scale_percent: int = 100, attack_percent: int = 100, defense_percent: int = 100) -> int:
	var count := hit_count()
	# Scale once before splitting so extra hits do not add rounding losses.
	var total := maxi(count, int(damage * scale_percent * attack_percent * defense_percent / 1000000))
	return int(total / count) + (total % count if index == count - 1 else 0)

func is_super() -> bool:
	return kind in ["super", "max"]

func is_rush() -> bool:
	return not rush_turns.is_empty()

func is_cross() -> bool:
	return cross_turn > 0

## A rush or a pass-through: its hit carries the attacker through the target.
func passes_through() -> bool:
	return is_rush() or is_cross()

## Move frame by which the opening of a rush or a pass-through must have hit.
func pass_cutoff() -> int:
	return rush_turns[0] if is_rush() else cross_turn

## Pass of a rush under way on move `frame`: 0 is the opening dash.
func rush_pass(frame: int) -> int:
	var count := 0
	for turn in rush_turns:
		if frame >= turn:
			count += 1
	return count

## First frame after pass `index` of a rush (the next turn, or the end of the active frames).
func rush_pass_end(index: int) -> int:
	return rush_turns[index] if index < rush_turns.size() else startup + active

## Index into air_velocities for this move frame, or -1.
func air_velocity_index(frame: int) -> int:
	var index := air_velocity_frames.find(frame)
	return index if index < air_velocities.size() else -1
