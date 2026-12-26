class_name DuelCombat
extends RefCounted
## Pure, deterministic 60 Hz model. Contacts are collected before resolution.
const Fighter = preload("res://scripts/fighter_state.gd")
const Move = preload("res://scripts/move_data.gd")
const Catalog = preload("res://scripts/combat_catalog.gd")
const Commands = preload("res://scripts/command_recognizer.gd")
const Arena = preload("res://scripts/arena_rules.gd")
const FLOOR_Y: float = Arena.FLOOR_Y
const LEFT: float = Arena.LEFT
const RIGHT: float = Arena.RIGHT
const ROUND_TICKS := 3600
## Minimum lead after a super's final knockdown. Block and whiff recovery are unchanged.
const FINISHER_LEAD := 4
const GUARD_CANCEL_COST := 100
const GUARD_PUSH_SPEED := 10.0
const GUARD_RECOIL_SPEED := 4.0
const COUNTER_STUN := 3
const WIN_RECOVERY_BASE := 100
const WIN_RECOVERY_TIME_BONUS := 100
const BUFFER_TICKS := 6
const SUPER_BUFFER_TICKS := 10
# Move-set expansion limits; only reachable through optional move data.
const AIR_CHAIN_LIMIT := 3
const AIR_SPECIAL_LIMIT := 1
const AIR_SPECIAL_MIN_HEIGHT := 20.0
const GRAVITY := 0.42
## Pages: how many one fighter keeps, how far behind the opponent it struck one settles, how far
## past the fighters' limits it may hang, the ticks between two called home, and between two
## strikes of one shot (DuelMove.projectile_hits).
const PAGE_LIMIT := 3
const PAGE_BEHIND := 40.0
const PAGE_MARGIN := 20.0
const PAGE_STAGGER := 4
const SHOT_REHIT := 5
## Share of its dash speed a whiffed pass-through slides on with (DuelMove.cross_turn).
const CROSS_SKID := 0.3
const Flow = preload("res://scripts/round_flow.gd")
const DetMath = preload("res://scripts/det_math.gd")
const MODEL_REVISION := 7
const STATE_FIELDS: Array[StringName] = [&"fighters", &"wins", &"format", &"teams", &"eliminated",
	&"fighting", &"drawn_out", &"replay_round", &"entering", &"phase", &"phase_frames", &"go_frames",
	&"outro_ticks", &"outro_landed_at", &"outro_paths", &"victory_at", &"outro_tail_until",
	&"ko_call_at", &"finale", &"lethal_throw_ticks", &"remaining", &"hitstop", &"super_freeze",
	&"round_number", &"round_winner", &"match_winner", &"reason", &"ticks", &"throw_link",
	&"projectiles", &"next_instance", &"round_open_meter", &"round_open_hp", &"pending_healing",
	&"intro_plan", &"opening_ticks", &"curtain_ticks", &"intro_skipped", &"skip_held",
	&"previous_round_winner", &"round_characters", &"result_ticks", &"victory_anim_at",
	&"win_voice_at", &"win_skipped", &"cinematic", &"cinematic_victory_form_slot", &"pages"]
const CONFIG_FIELDS: Array[StringName] = [&"catalog", &"moves", &"practice", &"awakening_infinite",
	&"cinematic_moves", &"voice_lines", &"voice_skippers", &"opening_curtain", &"boosts"]
const TRANSIENT_FIELDS: Array[StringName] = [&"events"]
## Configuration that snapshot() records as well.
const SNAPSHOT_CONFIG: Array[StringName] = [&"practice", &"awakening_infinite", &"opening_curtain", &"boosts"]
var catalog := Catalog.new()
var fighters: Array = []
var moves: Dictionary = {}
var wins: Array[int] = [0, 0]
var format: String = "solo"
## Each side's line-up in fighting order ([[p1], [p2]] in solo).
var teams: Array = [[], []]
## Members each side has lost (team). Counted when the round ends, so during the outro it
## already includes the fighter lying on the floor.
var eliminated: Array[int] = [0, 0]
## Index in teams[slot] of the member fighting this round (set when the round starts).
var fighting: Array[int] = [0, 0]
## Rounds whose draw put both members out (team); they count towards the round number.
var drawn_out: int = 0
## The round that just ended is fought again from its opening: set when it ends, used by
## start_round().
var replay_round: bool = false
var entering: Array[bool] = [false, false]
var phase: String = "intro"
var phase_frames: int = Flow.OPENING
var go_frames: int = 0
var outro_ticks: int = 0
var outro_landed_at: Array[float] = [0.0, 0.0]
var outro_paths: Array[Dictionary] = [{}, {}]
var victory_at: int = Flow.RESULT_AT
var outro_tail_until: float = 0.0
## Outro tick of the knockout call (the ko_announce event and the "K.O." text): once every
## defeated fighter lies still. -1 when no knockout is pending.
var ko_call_at: int = -1
## The knockout that wins the match (set at the blow, or at a lethal throw's slam): no
## call and no winner banner; Flow.FINALE ticks of slow motion while presentation fades
## the screen to white, then the match ends (round_flow.gd).
var finale: bool = false
# Starts at a lethal throw's impact, while scoring still waits for the linked landing.
var lethal_throw_ticks: int = -1
var remaining: int = ROUND_TICKS
var hitstop: int = 0
var super_freeze: int = 0
var round_number: int = 1
var round_winner: int = -1
var match_winner: int = -1
var reason: String = ""
var events: Array[Dictionary] = []
var ticks: int = 0
var throw_link: Dictionary = {}
var projectiles: Array[Dictionary] = []
## Pages hovering in the arena (DuelMove.page_ticks), oldest first: {"owner", "move" (the move
## that left it), "x", "y", "from" (the x its shot ended at; the view glides it from there),
## "facing", "age", "life"}. They strike nothing until a page_command turns them into shots.
var pages: Array[Dictionary] = []
var next_instance: int = 1
var round_open_meter: Array[int] = [0, 0]
var round_open_hp: Array[int] = [1000, 1000]
var practice: bool = false
var awakening_infinite: bool = false
var boosts: Array[Dictionary] = [{}, {}]
var pending_healing: Array[int] = [0, 0]
# The application supplies only playable assets; headless combat stays opt-in. Each move id
# maps to the timing of its video in ticks: {"ticks", "tail", "recovery", "height",
# "face_away"} plus an optional "awakened" timing for the awakened form's video. With a
# timing the model runs the whole cinematic on its own clock (_step_cinematic); any other
# value leaves it to the caller's advance/begin_tail/finish calls (model tests).
var cinematic_moves: Dictionary = {}
var voice_lines: Dictionary = {}
## Slots whose fresh button press skips the characters' lines, the opening's and the round
## winner's (the application's human players; never the AI).
var voice_skippers: Array[bool] = [false, false]
## The opening of this round, per slot: {"anim": tick its round intro starts (-1: it stands
## ready in idle, as the last round's winner), "clip": that intro's length, "voice": tick
## its line starts (-1: silent)}, ticks counted from the round's start (intro_elapsed()).
var intro_plan: Array[Dictionary] = [{"anim": 0, "clip": Flow.ACTOR_INTRO, "voice": -1}, {"anim": 0, "clip": Flow.ACTOR_INTRO, "voice": -1}]
## phase_frames at the round's start: the fighters' part of the opening, then Flow.INTRO.
var opening_ticks: int = Flow.OPENING
## Ticks of scene change at the start of this round's opening (Flow.CURTAIN_OPEN after a
## round change, 0 for the first round and in practice): the view splits the black open over them,
## the fighters' opening starts Flow.CURTAIN_LEAD ticks in and no press skips it before they end.
var curtain_ticks: int = 0
## The first round opens out of the scene change's black as well (the order screen closed the bars
## over the line-ups before the match): set by the application before the match starts, like
## voice_lines. Off by default, so a match started any other way opens as before.
var opening_curtain: bool = false
var intro_skipped: bool = false
## The buttons each slot held on the previous tick of a skippable stretch (_skip_pressed).
var skip_held: Array[int] = [0, 0]
## The winner of the round before this one (-1 after a draw or before the first), and the
## characters that fought it: whoever is new or lost speaks before the next round.
var previous_round_winner: int = -1
var round_characters: Array[String] = ["", ""]
## The round winner's display, from victory_at: the pose starts victory_anim_at ticks in (a
## perfect round waits for the call), the line win_voice_at ticks in (-1: silent), and the
## next round (or the match end) result_ticks after victory_at. A skip (win_skipped) drops
## the line and cuts the display back to the banner's Flow.RESULT.
var result_ticks: int = Flow.RESULT
var victory_anim_at: int = 0
var win_voice_at: int = -1
var win_skipped: bool = false
## The running cinematic: its "phase" ("video", then "ko" on a lethal blow, "tail", or
## "finale" when the blow wins the match) and the "ticks" spent in that phase. The view
## only follows these; it never advances them.
var cinematic: Dictionary = {}
var cinematic_victory_form_slot: int = -1
## A lethal video's K.O. holds on its last frame for CINEMATIC_KO ticks; the fighters are
## set down on the map under it at CINEMATIC_KO_LANDING, for the cross-fade out of the frame.
const CINEMATIC_KO := 48
const CINEMATIC_KO_LANDING := 41
const AWAKENING_COST := 200
const AWAKENING_MAX_COST := 100
const AWAKENING_SUPER_DAMAGE_PERCENT := 110
const AWAKENING_FREEZE := 12

func _init() -> void:
	moves = catalog.moves
	var ids: Array = catalog.characters.keys()
	assert(not ids.is_empty(), "No character definitions registered")
	new_match(ids[0], ids[mini(1, ids.size() - 1)])

static func neutral() -> Dictionary:
	return {"x": 0, "y": 0, "buttons": 0}

func definition(f: Fighter) -> Resource:
	return catalog.characters[f.character]

## A one-on-one match: the first to win two rounds.
func new_match(p1: String, p2: String) -> void:
	_begin_match("solo", [[p1], [p2]])

func new_team_match(team1: Array, team2: Array) -> void:
	_begin_match("team", [team1, team2])

func _begin_match(match_format: String, lineups: Array) -> void:
	for lineup: Array in lineups:
		assert(not lineup.is_empty())
		for id in lineup:
			assert(catalog.characters.has(id))
	format = match_format
	teams = [lineups[0].duplicate(), lineups[1].duplicate()]
	wins = [0, 0]
	eliminated.assign([0, 0])
	fighting.assign([0, 0])
	drawn_out = 0
	replay_round = false
	entering.assign([false, false])
	match_winner = -1
	fighters = [Fighter.new(), Fighter.new()]
	fighters[0].character = teams[0][0]
	fighters[1].character = teams[1][0]
	ticks = 0
	next_instance = 1
	reason = ""
	start_round([0, 0])

func start_round(meters: Array = []) -> void:
	var carry: Array = meters.duplicate() if not meters.is_empty() else [fighters[0].meter, fighters[1].meter]
	var continuing := meters.is_empty() and not reason.is_empty() and not practice
	previous_round_winner = round_winner if continuing else -1
	var most_hp: Array[int] = [1000, 1000]
	for i in range(2):
		most_hp[i] = clampi(int(boosts[i].get("hp", 1000)), 1, 1000)
	var opening_hp: Array[int] = most_hp.duplicate()
	if continuing and round_winner >= 0:
		# KOF-style survival recovery: 10% base plus up to 10% for time left.
		var recovery := WIN_RECOVERY_BASE + floori(float(WIN_RECOVERY_TIME_BONUS * clampi(remaining, 0, ROUND_TICKS)) / ROUND_TICKS)
		opening_hp[round_winner] = clampi(fighters[round_winner].hp + recovery, 1, most_hp[round_winner])
	elif continuing and (format != "team" or replay_round):
		# A draw is fought again from its opening. A team draw that put both members out
		# keeps the defaults instead: two fresh members, the team meters as they are.
		carry = round_open_meter.duplicate()
		opening_hp = round_open_hp.duplicate()
	replay_round = false
	for i in range(2):
		var fresh := Fighter.new()
		fresh.character = member(i)
		fighting[i] = mini(eliminated[i], teams[i].size() - 1) if format == "team" else 0
		fresh.slot = i
		fresh.x = Arena.CENTER + (-114.0 if i == 0 else 114.0)
		fresh.previous_x = fresh.x
		fresh.facing = 1 if i == 0 else -1
		fresh.input.last_facing = fresh.facing
		fresh.meter = clampi(int(carry[i]), 0, 300)
		if bool(boosts[i].get("meter_infinite", false)):
			fresh.meter = 300
		else:
			fresh.meter = maxi(fresh.meter, clampi(int(boosts[i].get("meter", 0)), 0, 300))
		fresh.hp = opening_hp[i]
		round_open_meter[i] = fresh.meter
		round_open_hp[i] = fresh.hp
		fighters[i] = fresh
	cinematic.clear()
	cinematic_victory_form_slot = -1
	remaining = ROUND_TICKS
	throw_link.clear()
	projectiles.clear()
	pages.clear()
	hitstop = 0
	super_freeze = 0
	phase = "fight" if practice else "intro"
	_plan_opening(continuing)
	phase_frames = opening_ticks if not practice else 0
	go_frames = 0
	outro_ticks = 0
	outro_landed_at.assign([0.0, 0.0])
	outro_paths.assign([{}, {}])
	victory_at = Flow.RESULT_AT
	result_ticks = Flow.RESULT
	victory_anim_at = 0
	win_voice_at = -1
	win_skipped = false
	outro_tail_until = 0.0
	ko_call_at = -1
	finale = false
	lethal_throw_ticks = -1
	round_winner = -1
	reason = ""
	round_number = wins[0] + wins[1] + drawn_out + 1
	pending_healing.assign([0, 0])
	events.clear()

func clear_inputs(held: Array = []) -> void:
	for i in range(fighters.size()):
		fighters[i].input.reset(held[i] if held.size() > i else {})
		fighters[i].clear_buffer()

func step(commands: Array) -> void:
	_step(commands)
	# An endless gauge (boosts) is full again after every tick, awakened or not.
	for slot in range(2):
		if bool(boosts[slot].get("meter_infinite", false)) and fighters[slot].meter < 300:
			fighters[slot].meter = 300

func _step(commands: Array) -> void:
	events.clear()
	if cinematic_blocks_combat():
		_step_cinematic()
		return
	if not cinematic.is_empty():
		# The attacker is free again while the victim finishes landing.
		_step_cinematic()
	ticks += 1
	if phase == "match_end":
		return
	if go_frames > 0:
		go_frames -= 1
	if phase == "intro":
		phase_frames -= 1
		if phase_frames > 0:
			var first := phase_frames == opening_ticks - 1
			# Display-only cues for sound and voice; the round clock is unaffected.
			if first:
				events.append({"type": "intro", "round": round_number})
			if phase_frames > Flow.INTRO and not intro_skipped:
				if _skip_pressed(commands, first or intro_elapsed() <= curtain_ticks):
					# A player's fresh press cuts the opening's lines short: on to "Round N".
					intro_skipped = true
					phase_frames = Flow.INTRO + 1
					events.append({"type": "voice_skip", "line": "intro"})
				else:
					for slot in range(2):
						if int(intro_plan[slot].voice) == intro_elapsed():
							events.append({"type": "voice", "attacker": slot, "line": "intro"})
			clear_inputs(commands)
			if phase_frames == Flow.INTRO:
				events.append({"type": "round_call", "round": round_number, "final": final_round()})
			elif phase_frames == Flow.READY:
				events.append({"type": "ready"})
			return
		# The previous locked tick seeded held buttons. A NEW edge on GO works.
		phase = "fight"
		go_frames = Flow.GO
		events.append({"type": "fight"})
		for f: Fighter in fighters:
			if str(boosts[f.slot].get("awaken", "")) in ["start", "infinite"]:
				_grant_awakening(f)
	if phase == "round_end":
		_advance_outro(commands)
		return
	if lethal_throw_ticks >= 0:
		clear_inputs(commands)
		_advance_lethal_throw()
		return
	_face_opponent()
	var samples: Array[Dictionary] = []
	for i in range(2):
		samples.append(fighters[i].input.sample(commands[i], fighters[i].facing, fighters[i].can_guard_cancel()))
		if cinematic_holds_victim(i):
			fighters[i].clear_buffer()
		else:
			_read_command(fighters[i], samples[i])
	if not throw_link.is_empty():
		var victim: int = 1 - int(throw_link.attacker)
		if int(throw_link.frame) < 7 and (int(samples[victim].pressed) & Commands.D) != 0:
			_tech_throw()
			return
		if hitstop > 0:
			hitstop -= 1
			return
		_tick_clock()
		_advance_throw()
		_tick_awakenings()
		return
	if super_freeze > 0:
		super_freeze -= 1
		return
	if hitstop > 0:
		hitstop -= 1
		return
	# Resolve both activation requests before either fighter advances.
	var activated := false
	for f in fighters:
		if f.buffer_left > 0 and f.buffer_action.get("type", "") == "awaken":
			activated = _try_awaken(f) or activated
	if activated:
		return
	_tick_clock()
	_update_sequences()
	for f in fighters:
		if not cinematic_holds_victim(f.slot):
			_advance(f)
	_resolve_push()
	_constrain_separation()
	_face_opponent()
	if super_freeze > 0:
		return
	_advance_projectiles()
	var contacts: Array[Dictionary] = []
	for i in range(2):
		var a: Fighter = fighters[i]
		var d: Fighter = fighters[1 - i]
		if a.move == null or not a.hitbox().has_area():
			continue
		var segment: int = a.move.segment(a.move_frame)
		if segment in a.hit_registry or not a.hitbox().intersects(d.hurtbox()):
			continue
		if a.move.kind == "throw":
			if not _throwable(d):
				continue
		elif not _can_be_struck(d, a, a.move, a.attack_instance, false):
			continue
		a.hit_registry.append(segment)
		contacts.append(_contact(a, d, a.move, a.attack_instance, segment, false))
	for projectile in projectiles:
		if projectile.life <= 0 or int(projectile.get("pause", 0)) > 0 or projectile.get("spent", false):
			continue
		var a: Fighter = fighters[projectile.owner]
		var d: Fighter = fighters[1 - int(projectile.owner)]
		var move: Move = moves[projectile.move]
		var bounds := projectile_box(projectile)
		bounds = bounds.merge(Rect2(bounds.position - Vector2(projectile.vx, projectile.get("vy", 0.0)), bounds.size))
		if bounds.intersects(d.hurtbox()) and _can_be_struck(d, a, move, projectile.instance, true):
			contacts.append(_contact(a, d, move, projectile.instance, int(projectile.get("hits", 0)), true, projectile))
			_spend_projectile(projectile, d)
	var struck: Array[int] = []
	# Determine trades before resolving either side. A blocked projectile or
	# a throw interrupted on the same tick does not count as a trade.
	var hit_sides := 0
	for contact in contacts:
		if contact.move.kind != "throw" and not contact.blocked:
			hit_sides |= 1 << int(contact.attacker)
	for contact in contacts:
		if contact.move.kind != "throw":
			struck.append(1 - int(contact.attacker))
			_resolve_contact(contact, hit_sides == 3)
	_flush_awakening_healing()
	var grabs: Array[Dictionary] = []
	for contact in contacts:
		if contact.move.kind == "throw" and not int(contact.attacker) in struck and _throwable(fighters[1 - int(contact.attacker)]):
			grabs.append(contact)
	if grabs.size() == 2:
		_tech_throw()
	elif grabs.size() == 1:
		_start_throw(grabs[0])
	projectiles = projectiles.filter(func(p: Dictionary) -> bool: return int(p.life) > 0)
	# Resolve trades first. Interrupted or defeated attackers cannot capture a victim.
	for contact in contacts:
		var actor: Fighter = fighters[contact.attacker]
		if not contact.blocked and contact.move.is_super() and cinematic_moves.has(contact.move.id) and actor.hp > 0 and actor.move == contact.move and actor.attack_instance == contact.instance:
			_begin_cinematic(contact)
			return
	if not throw_link.is_empty():
		_tick_awakenings()
		return
	for f in fighters:
		if f.move != null and not _holding(f):
			f.move_frame += 1
			_rush_whiff(f)
			if f.move_frame >= f.move.total_frames():
				events.append({"type": "recover", "attacker": f.slot, "move": f.move.id})
				f.move = null
				_restore_stance(f)
		if f.awakening_startup == 0:
			f.buffer_left = maxi(0, f.buffer_left - 1)
		f.jump_buffer = maxi(0, f.jump_buffer - 1)
		f.combo_display = maxi(0, f.combo_display - 1)
	_tick_awakenings()
	if cinematic.is_empty() and not practice and (fighters[0].hp <= 0 or fighters[1].hp <= 0 or remaining <= 0):
		_finish_round()

## Counts the round clock down; the last ten whole seconds emit a display-only `timer`
## event on the tick the HUD's ceil(remaining / 60) changes.
func _tick_clock() -> void:
	if practice:
		return
	remaining = maxi(0, remaining - 1)
	if remaining > 0 and remaining <= 600 and remaining % 60 == 0:
		events.append({"type": "timer", "seconds": floori(remaining / 60.0)})

func _begin_cinematic(contact: Dictionary) -> void:
	cinematic = {"contact":contact.duplicate(), "attacker":int(contact.attacker), "move":str(contact.move.id),
		"next_segment":int(contact.segment) + 1, "facing":int(contact.facing), "tail":false,
		"awakened":fighters[contact.attacker].attack_awakened, "ko_announced":false,
		"phase":"video", "ticks":0, "timing":{}}
	var timing: Variant = cinematic_moves.get(cinematic.move)
	if timing is Dictionary:
		cinematic.timing = timing.get("awakened", timing) if cinematic.awakened else timing
	hitstop = 0
	super_freeze = 0
	clear_inputs()
	events.append({"type":"cinematic_start", "attacker":contact.attacker, "move":contact.move.id})

## One tick of a cinematic that carries its timing: the video's segments resolve as its
## clock passes them, a lethal blow is called on the last frame (or closes the match), both
## fighters land, the attacker is released and the round goes on. Nothing here reads the
## video: a stalled or missing decoder cannot move damage or the hand-back.
func _step_cinematic() -> void:
	var timing: Dictionary = cinematic.timing
	if timing.is_empty():
		return
	cinematic.ticks += 1
	var t: int = cinematic.ticks
	match str(cinematic.phase):
		"video":
			_resolve_cinematic_segments(float(t) / maxi(1, int(timing.ticks)))
			if t >= int(timing.ticks):
				_end_cinematic_video()
		"ko":
			if t >= CINEMATIC_KO_LANDING:
				_land_cinematic()
			if t >= CINEMATIC_KO:
				_enter_cinematic_phase("tail")
		"tail":
			_pose_cinematic_tail(t)
			if t >= int(timing.recovery):
				release_cinematic_actor()
			if t >= int(timing.tail):
				_finish_cinematic()
		"finale":
			_pose_cinematic_tail(t)
			if t >= Flow.FINALE:
				_finish_cinematic()

func _enter_cinematic_phase(next: String) -> void:
	cinematic.phase = next
	cinematic.ticks = 0

func _end_cinematic_video() -> void:
	_resolve_cinematic_segments(1.0)
	if cinematic_is_lethal() and blow_decides_match(int(cinematic.attacker)):
		_enter_cinematic_phase("finale")
		cinematic.finale_presented = true
		_land_cinematic()
	elif cinematic_is_lethal():
		_enter_cinematic_phase("ko")
		announce_cinematic_ko()
	else:
		_enter_cinematic_phase("tail")
		_land_cinematic()

func _land_cinematic() -> void:
	if cinematic.tail:
		return
	_begin_cinematic_tail(bool(cinematic.timing.get("face_away", false)))
	_pose_cinematic_tail(0)

## The short landing after the video: the attacker drops from the video's last height and
## the victim settles onto the floor.
func _pose_cinematic_tail(t: int) -> void:
	var seconds := t / 60.0
	var actor: Fighter = fighters[cinematic.attacker]
	var victim: Fighter = fighters[1 - int(cinematic.attacker)]
	var fall := clampf(seconds / 0.32, 0, 1)
	var land := clampf(seconds / 0.24, 0, 1)
	if cinematic_blocks_combat():
		var height := float(cinematic.timing.get("height", 0.0))
		actor.y = FLOOR_Y - height * (1.0 - land * land)
		actor.grounded = land >= 1.0 or is_zero_approx(height)
	victim.y = FLOOR_Y - 28.0 * (1.0 - fall * fall)
	victim.grounded = fall >= 1.0

func advance_cinematic(progress: float) -> void:
	events.clear()
	_resolve_cinematic_segments(progress)

func _resolve_cinematic_segments(progress: float) -> void:
	if cinematic.is_empty() or cinematic.tail:
		return
	var attack: Move = moves[cinematic.move]
	var target := mini(attack.hit_count() - 1, floori(clampf(progress, 0, 1) * (attack.hit_count() - 1) / 0.9))
	var actor: Fighter = fighters[cinematic.attacker]
	var victim: Fighter = fighters[1 - int(cinematic.attacker)]
	while int(cinematic.next_segment) <= target:
		var segment: int = cinematic.next_segment
		cinematic.next_segment += 1
		if victim.hp <= 0:
			continue
		var contact: Dictionary = cinematic.contact.duplicate()
		contact.segment = segment
		contact.position = Vector2(victim.x, victim.y - 36)
		_resolve_contact(contact)
		if not segment in actor.hit_registry:
			actor.hit_registry.append(segment)
	hitstop = 0
	super_freeze = 0

## After the video both fighters land side by side round their midpoint. `face_away`
## leaves the attacker with its back to the victim. A pass-through (DuelMove.cross_turn,
## 霹雳一闪·神速) has carried the attacker through: it lands on the far side of the
## victim, which turns to it.
func begin_cinematic_tail(face_away: bool) -> void:
	if cinematic.is_empty() or cinematic.tail:
		return
	events.clear()
	_begin_cinematic_tail(face_away)

func _begin_cinematic_tail(face_away: bool) -> void:
	_resolve_cinematic_segments(1.0)
	cinematic.tail = true
	var actor: Fighter = fighters[cinematic.attacker]
	var victim: Fighter = fighters[1 - int(cinematic.attacker)]
	var direction: int = cinematic.facing
	var center := clampf((actor.x + victim.x) * 0.5, LEFT + 95, RIGHT - 95)
	var toward := -direction if (moves[cinematic.move] as Move).is_cross() else direction
	actor.x = center - toward * 60
	victim.x = center + toward * 70
	actor.facing = -toward if face_away else toward
	victim.facing = -toward
	for f in fighters:
		f.previous_x = f.x
		f.y = FLOOR_Y
		f.grounded = true
		f.vx = 0
		f.vy = 0
		f.move = null
		f.stun = 0
		f.knockdown_pending = false
		f.roll_frame = -1
		f.guard_cancel = false
		f.flip_jump = false
		f.jump_duration = 0
		f.crouching = false
		f.axis = 0
		f.down = false
		f.air_chain.clear()
		f.air_specials = 0
		f.landing_move = ""
		_stop_dash(f)
	actor.state = "idle"
	victim.state = "knockdown"
	victim.reaction = "cinematic_landed"
	victim.stun = 24
	projectiles.clear()
	clear_inputs()

func cinematic_blocks_combat() -> bool:
	return not cinematic.is_empty() and not bool(cinematic.get("released", false))

func cinematic_is_lethal() -> bool:
	return not practice and not cinematic.is_empty() and fighters[1 - int(cinematic.attacker)].hp <= 0

func announce_cinematic_ko() -> void:
	if not cinematic_is_lethal() or cinematic.get("ko_announced", false):
		return
	cinematic.ko_announced = true
	events.append({"type":"ko_announce", "double": fighters[0].hp <= 0 and fighters[1].hp <= 0})

## Display-only: whether a lethal blow by `attacker` now would win the match (a finale).
func blow_decides_match(attacker: int) -> bool:
	if practice or attacker < 0:
		return false
	if format == "team":
		return eliminated[1 - attacker] + 1 >= teams[1 - attacker].size()
	return wins[attacker] + 1 >= 2

## The cinematic view presents a lethal video's blow as the finale: its last impact fades
## to white instead of the K.O. call (the HUD clears for it), and finishing the cinematic
## then ends the match at once.
func present_cinematic_finale() -> void:
	if cinematic_is_lethal() and blow_decides_match(int(cinematic.attacker)):
		cinematic.finale_presented = true

func cinematic_holds_victim(slot: int) -> bool:
	return not cinematic.is_empty() and bool(cinematic.get("tail", false)) and slot != int(cinematic.attacker)

func release_cinematic_actor() -> void:
	if cinematic.is_empty() or not cinematic.tail or bool(cinematic.get("released", false)) or cinematic_is_lethal():
		return
	cinematic.released = true
	# The attacker can start a fresh action while the victim finishes landing.
	var actor: Fighter = fighters[cinematic.attacker]
	actor.quick_awakening_used = false
	actor.combo_active = false
	actor.combo_instances.clear()
	actor.chain_instances.clear()
	actor.chain_normals.clear()
	actor.chain_counts.clear()
	clear_inputs()

func finish_cinematic() -> void:
	if cinematic.is_empty():
		return
	events.clear()
	_finish_cinematic()

func _finish_cinematic() -> void:
	if not cinematic.tail:
		_begin_cinematic_tail(false)
	var victim_slot: int = 1 - int(cinematic.attacker)
	var released := bool(cinematic.get("released", false))
	var presented_ko := cinematic_is_lethal() and bool(cinematic.get("ko_announced", false))
	var presented_finale := cinematic_is_lethal() and bool(cinematic.get("finale_presented", false))
	var actor_slot: int = cinematic.attacker
	var victory_form: bool = fighters[actor_slot].character == "nezuko" and (cinematic.get("awakened", false) or cinematic.move == "nezuko_max")
	cinematic.clear()
	if not released:
		hitstop = 0
		super_freeze = 0
		clear_inputs()
	if not practice and (fighters[0].hp <= 0 or fighters[1].hp <= 0 or remaining <= 0):
		_finish_round()
		if fighters[victim_slot].hp <= 0:
			outro_paths[victim_slot]["settled"] = true
			outro_landed_at[victim_slot] = 0.0
			_schedule_ko_call()
			if finale and presented_finale:
				# The video and its fade to white already closed the match.
				match_winner = round_winner
				phase = "match_end"
			elif presented_ko:
				# Video and local landing already presented the entire knockout.
				outro_ticks = victory_at
				phase_frames = result_ticks
				if victory_form:
					cinematic_victory_form_slot = actor_slot
				events.append(_victory_event())

## Display-only result cue for the winner banner (sound and, later, voice).
func _victory_event() -> Dictionary:
	return {"type": "victory", "winner": round_winner, "reason": reason, "perfect": is_perfect(), "match_over": match_decided()}

## The round's winner took no damage (the "PERFECT" call and text).
func is_perfect() -> bool:
	return round_winner >= 0 and fighters[round_winner].hp >= round_open_hp[round_winner]

func _restore_stance(f: Fighter) -> void:
	f.guard_cancel = false
	# Resolve held input on the completion tick, before presentation reads state.
	f.crouching = f.grounded and f.down
	f.state = ("crouch" if f.crouching else "idle") if f.grounded else "air"

func _update_sequences() -> void:
	for i in range(2):
		var a: Fighter = fighters[i]
		var d: Fighter = fighters[1 - i]
		if d.stun == 0 and d.throw_role.is_empty():
			a.quick_awakening_used = false
			a.combo_active = false
			a.combo_instances.clear()
			a.chain_instances.clear()
			a.chain_normals.clear()
			a.chain_counts.clear()
			d.juggle_instances.clear()

func _face_opponent() -> void:
	for i in range(2):
		var f: Fighter = fighters[i]
		if f.move == null and f.stun == 0 and f.throw_role.is_empty() and f.dash_ticks == 0 and f.roll_frame < 0:
			_turn_to_opponent(f)

func _turn_to_opponent(f: Fighter) -> void:
	var difference: float = fighters[1 - f.slot].x - f.x
	if absf(difference) > 0.01:
		f.facing = 1 if difference > 0 else -1

func _read_command(f: Fighter, command: Dictionary) -> void:
	f.axis = command.x
	f.down = command.y > 0
	f.dash_request = command.dash
	if not f.throw_role.is_empty():
		f.clear_buffer()
		return
	if f.grounded and f.move == null and f.roll_frame < 0 and (f.stun == 0 or f.state == "block"):
		f.crouching = f.down
	if command.jump:
		f.jump_buffer = BUFFER_TICKS
		# Pressing up again while a jump may still turn into a hop belongs to that jump.
		if f.jump_duration == 0 or f.air_ticks > Arena.HOP_RELEASE_TICKS:
			f.jump_hold = 0
	if command.y < 0:
		f.jump_hold = mini(f.jump_hold + 1, Arena.HOP_RELEASE_TICKS + 1)
	if not command.action.is_empty():
		if command.action.type == "awaken" and not can_awaken(f):
			f.clear_buffer()
			events.append({"type":"awakening_denied", "attacker":f.slot})
			return
		f.buffer_action = command.action.duplicate()
		f.buffer = command.action.type
		f.buffer_left = SUPER_BUFFER_TICKS if command.action.type == "max" or command.action.get("motion", "") == "236236" else BUFFER_TICKS

func _advance(f: Fighter) -> void:
	f.previous_x = f.x
	if f.state == "awakening" and f.awakening_startup == 0:
		_restore_stance(f)
	f.throw_invulnerable = maxi(0, f.throw_invulnerable - 1)
	if f.buffer_left > 0 and f.buffer in ["guard_roll", "guard_push"]:
		_try_guard_cancel(f)
		if f.roll_frame >= 0:
			_integrate(f)
			return
	if f.stun > 0:
		_stop_dash(f)
		f.stun -= 1
		if f.stun == 0:
			f.reaction = ""
			if f.state == "knockdown":
				f.throw_invulnerable = 8
				events.append({"type": "wake", "attacker": f.slot})
			_restore_stance(f)
		_integrate(f)
		return
	if f.awakening_startup > 0:
		f.state = "awakening"
		f.crouching = false
		f.jump_buffer = 0
		if f.awakening_quick:
			var gap: float = (fighters[1 - f.slot].x - f.x) * f.facing - 26.0
			f.x += f.facing * minf(4.0, maxf(0.0, gap))
		f.awakening_startup -= 1
		_integrate(f)
		return
	if f.roll_frame >= 0:
		if f.roll_frame < 20:
			f.x += f.roll_direction * 4.4
		f.roll_frame += 1
		if f.roll_frame >= 28:
			f.roll_frame = -1
			_restore_stance(f)
		f.clear_buffer()
		_integrate(f)
		return
	if f.dash_ticks > 0 and (f.down or (f.axis != 0 and f.axis != f.dash_direction)):
		_stop_dash(f)
	if f.move == null and f.grounded and f.jump_buffer > 0:
		# Capture the established forward dash before clearing its state. Neutral-up
		# preserves momentum; reversing/crouching already cancelled the dash above.
		var forward_dash: bool = f.dash_ticks > 0 and not f.dash_back
		var jump_axis: int = f.dash_direction if forward_dash and f.axis == 0 else f.axis
		var jump_speed: float = definition(f).walk_speed * (Arena.DASH_JUMP_MULTIPLIER if forward_dash else 1.0)
		_stop_dash(f)
		f.air_ticks = 0
		f.jump_duration = Arena.JUMP_TICKS
		f.air_used_move = false
		f.air_chain.clear()
		f.air_specials = 0
		f.flip_jump = jump_axis != 0
		f.jump_facing = f.facing
		f.jump_back = f.axis * f.facing < 0
		f.grounded = false
		f.crouching = false
		f.vy = -7.8
		f.vx = jump_axis * jump_speed
		f.jump_buffer = 0
		f.state = "air"
		events.append({"type": "jump", "attacker": f.slot, "dash": forward_dash, "back": f.jump_back})
	# Latch a tap as soon as up is released, on takeoff if a buffered press already was. The
	# hold counts from the press, so a jump pressed early needs no longer one. Apply the cut on
	# the same movement tick for all taps so a one-tick difference cannot change sides.
	if f.jump_duration == Arena.JUMP_TICKS and f.air_ticks <= Arena.HOP_RELEASE_TICKS \
			and f.jump_hold <= Arena.HOP_RELEASE_TICKS and f.input.last_y != -1:
		f.jump_duration = Arena.HOP_TICKS
		events.append({"type": "hop", "attacker": f.slot})
	if f.jump_duration == Arena.HOP_TICKS and f.air_ticks == Arena.HOP_RELEASE_TICKS:
		f.vy += Arena.HOP_SPEED_CUT
	if f.buffer_left > 0 and not f.buffer_action.is_empty():
		_try_action(f)
	if f.roll_frame >= 0:
		_integrate(f)
		return
	if f.move == null and f.grounded and not f.down and f.dash_ticks == 0 and f.dash_request != 0:
		f.dash_direction = f.dash_request
		f.dash_back = f.dash_direction * f.facing < 0
		f.dash_ticks = Arena.DASH_BACK_TICKS if f.dash_back else Arena.DASH_FORWARD_TICKS
		f.dash_frame = 0
		# KOF run: the second tap of a forward dash is down on this tick; held, it runs on.
		f.dash_held = not f.dash_back
		f.vx = 0
		events.append({"type": "dash", "attacker": f.slot, "back": f.dash_back})
	f.dash_request = 0
	if f.move != null:
		if f.move.lift != 0 and f.move.lift_frame > 0 and f.move_frame == f.move.lift_frame:
			_take_off(f, f.move.lift)
		if not f.grounded:
			_apply_air_velocity(f, f.move)
		if f.move_frame < f.move.startup:
			f.x += f.move.startup_travel * f.facing
		elif f.move_frame < f.move.startup + f.move.active:
			var segment := f.move.segment(f.move_frame)
			if segment >= 0 and f.move_frame == f.move.segment_start(segment):
				events.append({"type":"strike", "attacker":f.slot, "move":f.move.id, "instance":f.attack_instance, "segment":segment})
			if f.move.passes_through():
				_rush_motion(f, 1.0)
			else:
				var travel: float = f.move.travel
				var target: Fighter = fighters[1 - f.slot]
				# Connected multihit supers must not dash beneath their airborne target.
				# Keep natural forward movement until contact spacing is reached; no warp.
				if f.move.is_super() and f.confirmed and f.move.hit_count() > 1 and target.stun > 0 and f.attack_instance in target.juggle_instances:
					travel = minf(travel, maxf(0, (target.x - f.x) * f.facing - 26))
				f.x += travel * f.facing
			if f.move.projectile_speed != 0 and not f.projectile_spawned:
				_spawn_projectile(f)
			if not f.move.page_command.is_empty() and not f.projectile_spawned:
				_call_pages(f)
	elif f.dash_ticks > 0:
		f.state = "dash"
		f.x += f.dash_direction * (Arena.DASH_BACK_SPEED if f.dash_back else Arena.DASH_FORWARD_SPEED) * awakening_movement(f, true)
		f.dash_frame += 1
		if f.dash_held and f.axis != f.dash_direction:
			f.dash_held = false
		# Held, the dash holds before its stop and runs on; let go, it counts down through
		# the stop (a released tap never holds: the short dash is unchanged).
		if not f.dash_held or f.dash_ticks > Arena.RUN_STOP_TICKS:
			f.dash_ticks -= 1
		elif f.dash_frame % Arena.RUN_STEP_TICKS == 0:
			events.append({"type": "run", "attacker": f.slot})
	elif f.grounded:
		f.crouching = f.down
		if f.crouching:
			f.state = "crouch"
		else:
			f.x += f.axis * definition(f).walk_speed * awakening_movement(f, false)
			f.state = "walk" if f.axis != 0 else "idle"
	_integrate(f)

func _begin_roll(f: Fighter, direction: int) -> void:
	_stop_dash(f)
	f.roll_frame = 0
	f.roll_direction = f.facing * (-1 if direction < 0 else 1)
	f.state = "roll"
	f.crouching = false
	f.vx = 0
	f.input.last_action = "后滚" if direction < 0 else "前滚"
	f.clear_buffer()
	events.append({"type": "roll", "attacker": f.slot})

## Only the first unfrozen tick may spend a stock. If the chord outlasted
## blockstun, never let it become a free roll, ordinary kick or throw.
func _try_guard_cancel(f: Fighter) -> void:
	var roll := f.buffer == "guard_roll"
	var direction := int(f.buffer_action.x)
	f.clear_buffer()
	if not f.can_guard_cancel():
		return
	if f.meter < GUARD_CANCEL_COST:
		events.append({"type": "meter_empty", "attacker": f.slot, "cost": GUARD_CANCEL_COST})
		return
	_change_meter(f, -GUARD_CANCEL_COST)
	f.stun = 0
	f.guard_cancel = true
	if roll:
		_begin_roll(f, direction)
		f.input.last_action = "防御取消·" + f.input.last_action
	else:
		# Blockstun holds the facing: a jump-in may have crossed over since the block.
		_turn_to_opponent(f)
		_begin_move(f, definition(f).normals["5D"])
		f.input.last_action = "防御反击"
	events.append({"type": "guard_cancel", "attacker": f.slot, "roll": roll})

func _try_action(f: Fighter) -> void:
	var request: Dictionary = f.buffer_action
	if f.guard_cancel:
		return
	if request.type == "roll":
		if f.move == null and f.grounded:
			_begin_roll(f, request.x)
		return
	var selected: Move = _choose_move(f)
	if selected == null:
		return
	if f.move != null:
		if f.move_frame > f.move.startup + f.move.active + f.move.cancel_window:
			# An expired uppercut cancel must not linger until landing and spend
			# meter on an unintended standalone super at the end of recovery.
			if f.move.lift != 0 and selected.is_super():
				f.clear_buffer()
			return
		# Target-combo stages skip the cancel categories; chain limits still apply.
		var follow_up: bool = selected in f.move.follow_ups.values()
		if not f.connected or (not follow_up and not f.move.cancels_into(selected)):
			return
		if f.move.cancel_requires_hit and not f.confirmed:
			return
		if selected.is_super() and not f.confirmed:
			return
		if selected.kind == "skill" and not f.grounded and selected.stance != "air":
			return
		if selected.stance == "air" and (selected.id in f.air_chain or f.air_chain.size() >= AIR_CHAIN_LIMIT):
			return
	if not f.grounded and selected.stance != "air" and not (selected.is_super() and f.move != null and f.confirmed):
		return
	if selected.stance != "air":
		if selected.id in f.chain_normals:
			return
		if selected.kind == "light" and int(f.chain_counts.get("light", 0)) >= 2:
			return
		if selected.kind in ["heavy", "skill", "super", "max"] and int(f.chain_counts.get(selected.chain_key(), 0)) >= 1:
			return
	if selected.projectile_speed != 0:
		for p in projectiles:
			if int(p.owner) == f.slot:
				return
	var cost := move_meter_cost(f, selected)
	if f.meter < cost:
		events.append({"type": "meter_empty", "attacker": f.slot, "cost": cost})
		f.clear_buffer()
		return
	_begin_move(f, selected)

func _choose_move(f: Fighter) -> Move:
	var request: Dictionary = f.buffer_action
	var data: Resource = definition(f)
	if request.type == "max":
		return data.motions.get("max")
	if request.type == "motion":
		if request.motion == "236236":
			return data.motions.get("super")
		var key := str(request.motion) + str(request.button)
		# Air specials need height left; otherwise the ground version buffers to landing.
		if not f.grounded and f.air_specials < AIR_SPECIAL_LIMIT and FLOOR_Y - f.y >= AIR_SPECIAL_MIN_HEIGHT:
			var air: Move = data.air_motions.get("j" + key)
			if air != null:
				return air
		return data.motions.get(key)
	if request.type == "normal":
		if f.move != null and f.connected and int(request.y) == 0:
			var next: Move = f.move.follow_ups.get(request.button)
			if next != null:
				return next
		var d: Fighter = fighters[1 - f.slot]
		if request.button == "D" and int(request.x) != 0 and int(request.y) == 0 and f.grounded and f.move == null and _throwable(d) and absf(f.x - d.x) <= 40:
			f.throw_back = request.x < 0
			return data.throw_move
		if f.grounded and f.dash_ticks == 0 and int(request.x) != 0 and int(request.y) >= 0:
			var command: Move = data.command_normals.get(str(5 + int(request.x) - 3 * int(request.y)) + str(request.button))
			if command != null:
				return command
		var stance := "j" if not f.grounded else ("2" if int(request.y) > 0 else "5")
		return data.normals.get(stance + str(request.button))
	return null

func move_meter_cost(f: Fighter, selected: Move) -> int:
	# An awakened MAX costs one stock plus all remaining awakening time.
	return AWAKENING_MAX_COST if selected.kind == "max" and f.awakening_ticks > 0 else selected.meter_cost

func _begin_move(f: Fighter, selected: Move) -> void:
	if selected.hold_move != null and f.awakening_ticks > 0:
		selected = selected.hold_move
	f.hold_count = 0
	var cost := move_meter_cost(f, selected)
	f.attack_awakened = f.awakening_ticks > 0
	_stop_dash(f)
	# A hit-confirmed uppercut cancel arrests ascent; the ground super falls naturally
	# into its stance instead of carrying a standing animation through the whole arc.
	if selected.is_super() and f.move != null and f.move.lift != 0 and not f.grounded:
		f.vy = maxf(0, f.vy)
		# A late hit-confirm must not let the launched victim land during the
		# ground super's startup. Carry only the still-stunned airborne victim;
		# this cannot pick up an already grounded knockdown or grant a new juggle.
		var victim: Fighter = fighters[1 - f.slot]
		if victim.state == "hit" and victim.stun > 0 and not victim.grounded:
			victim.vy = minf(victim.vy, -3.2)
	# A cancel out of a pass-through that has carried the attacker through its target (Lucy's
	# 光学迷彩·瞬袭) turns the attacker back to the target, so the follow-up faces it. Supers are
	# never cancelled, so Zenitsu's 神速 is unaffected.
	if f.move != null and f.move.is_cross() and f.rushing():
		var target: Fighter = fighters[1 - f.slot]
		if absf(target.x - f.x) > 0.01:
			f.facing = 1 if target.x > f.x else -1
	f.move = selected
	f.attack_damage_percent = 100
	if f.attack_awakened:
		if selected.kind == "super":
			f.attack_damage_percent = AWAKENING_SUPER_DAMAGE_PERCENT
		elif selected.kind in ["light", "heavy", "skill"]:
			f.attack_damage_percent = int(definition(f).awakening.damage_percent)
	f.attack_instance = next_instance
	next_instance += 1
	f.hit_registry.clear()
	f.projectile_spawned = false
	if not f.grounded:
		f.air_used_move = true
		f.air_chain.append(selected.id)
		if selected.stance == "air" and selected.kind == "skill":
			f.air_specials += 1
	f.landing_move = ""
	f.move_frame = 0
	f.connected = false
	f.confirmed = false
	f.clear_buffer()
	f.state = "attack"
	f.crouching = selected.stance == "crouch"
	f.last_move = selected.id
	f.input.last_action = selected.shown_name(f.awakening_ticks > 0)
	if f.grounded:
		f.vx = 0
	if selected.lift != 0 and selected.lift_frame == 0:
		_take_off(f, selected.lift)
	if cost > 0:
		_change_meter(f, -cost)
	if selected.kind == "max" and f.attack_awakened:
		_end_awakening(f)
	if selected.is_super():
		super_freeze = maxi(super_freeze, selected.freeze_frames)
		events.append({"type": "super", "attacker": f.slot, "move": selected.id})
	events.append({"type": "swing", "attacker": f.slot, "move": selected.id, "effect": selected.effect()})

## Overwrites airborne velocity on the move frames listed in the move data.
func _apply_air_velocity(f: Fighter, move: Move) -> void:
	var index := move.air_velocity_index(f.move_frame)
	if index < 0:
		return
	var velocity: Vector2 = move.air_velocities[index]
	f.vx = velocity.x * f.facing
	f.vy = velocity.y

## One tick (or `delta` of one, in a knockout's slow motion) of a cross-up rush
## (DuelMove.rush_turns) or a pass-through (DuelMove.cross_turn). Before its opening
## connects either is a plain dash at `travel` that stops on contact (a block too).
## Once engaged, a pass-through runs on at `travel` to cross_reach beyond the spot and
## stops there; each pass of a rush faces its own way (alternating from the opening's
## facing) and holds until its dash frames, which cover the distance to rush_reach
## beyond the rush's spot evenly, arriving on the pass's last frame; the opening heads
## there straight after its hit.
func _rush_motion(f: Fighter, delta: float) -> void:
	var move: Move = f.move
	if not f.rushing():
		if not f.connected:
			var step := move.travel * delta
			if move.is_cross():
				# A pass-through's dash is faster than a body is wide: before it connects it
				# stops at the opponent's body instead of skipping past it.
				var target: Fighter = fighters[1 - f.slot]
				var body := target.pushbox()
				var gap := (target.x - f.x) * f.facing
				if body.has_area() and gap > 0 and absf(target.y - f.y) < body.size.y:
					step = minf(step, maxf(0.0, gap - body.size.x))
			f.x += step * f.facing
		return
	f.vx = 0
	if move.is_cross():
		f.x = DetMath.toward(f.x, f.rush_anchor + f.rush_facing * move.cross_reach, move.travel * delta)
		return
	var index := move.rush_pass(f.move_frame)
	f.facing = f.rush_facing * (1 if index % 2 == 0 else -1)
	var end := move.rush_pass_end(index)
	if index > 0 and f.move_frame < end - move.rush_dash:
		return
	var target: float = f.rush_anchor + f.facing * move.rush_reach
	f.x += (target - f.x) * minf(1.0, delta / float(end - f.move_frame))

## A rush or a pass-through whose opening has not hit by its cutoff (a whiff or a
## block) skips the rest of its active frames and goes straight into its recovery. A
## pass-through that whiffed slides out of its dash.
func _rush_whiff(f: Fighter) -> void:
	var move: Move = f.move
	if move.passes_through() and not f.rushing() and f.move_frame >= move.pass_cutoff() and f.move_frame < move.startup + move.active:
		f.move_frame = move.startup + move.active
		if move.is_cross() and not f.connected and f.grounded:
			f.vx = f.facing * move.travel * CROSS_SKID

## A rush or pass-through cut holds its target in the air. The opening's hit engages it
## on the spot it struck: a rush keeps the spot rush_reach plus a body clear of both
## walls, so every pass fits the stage; a pass-through keeps cross_reach plus a body
## clear of the wall it runs at. Each cut pops the target so it is rush_float (or
## cross_float) above the floor when the next cut arrives, drawn back to that spot; the
## last cut throws it by rush_fling (or cross_fling). A pass-through's later cuts strike
## from behind: the target turns to the attacker and is driven away from it.
func _rush_hold(a: Fighter, d: Fighter, attack: Move, contact: Dictionary) -> void:
	var segment: int = contact.segment
	var instance: int = contact.instance
	var cross := attack.is_cross()
	if segment == 0 and a.move == attack and a.attack_instance == instance and a.rush_instance != instance:
		a.rush_instance = instance
		a.rush_facing = a.facing
		if cross:
			var clear: float = attack.cross_reach + 26.0
			a.rush_anchor = minf(d.x, RIGHT - clear) if a.facing > 0 else maxf(d.x, LEFT + clear)
		else:
			var room: float = attack.rush_reach + 26.0
			a.rush_anchor = clampf(d.x, LEFT + room, RIGHT - room)
	var away: int = contact.facing
	if cross and segment > 0 and a.rush_instance == instance:
		d.facing = a.rush_facing
		away = -a.rush_facing
	if segment >= attack.hit_count() - 1:
		var fling: Vector2 = attack.cross_fling if cross else attack.rush_fling
		d.vx = away * fling.x
		d.vy = -fling.y
		return
	var gap := maxi(1, attack.hit_frames[segment + 1] - a.move_frame)
	var height: float = FLOOR_Y - d.y
	var lift: float = attack.cross_float if cross else attack.rush_float
	d.vy = -((lift - height) + GRAVITY * gap * (gap + 1) * 0.5) / gap
	# A struck fighter's air drag (0.94 a tick, _integrate) carries it this many ticks of
	# its speed by the next cut: the pull lands it back on the spot by then.
	var carry := (1.0 - DetMath.pow_int(0.94, gap)) / 0.06
	d.vx = away * attack.push
	if a.rush_instance == instance:
		d.vx += (a.rush_anchor - d.x) / carry

func _take_off(f: Fighter, velocity: float) -> void:
	f.flip_jump = false
	f.jump_duration = 0
	f.grounded = false
	f.crouching = false
	f.air_ticks = 0
	f.vy = velocity

func _integrate(f: Fighter, delta_ticks: float = 1.0, air_tick_step: int = 1) -> void:
	f.x += f.vx * delta_ticks
	if f.grounded:
		f.vx *= DetMath.pow_quarters(0.76, delta_ticks)
	else:
		f.air_ticks += air_tick_step
		if f.state == "hit":
			f.vx *= DetMath.pow_quarters(0.94, delta_ticks)
		var gravity := GRAVITY
		if f.move != null and f.move.air_gravity_percent != 100:
			gravity *= f.move.air_gravity_percent / 100.0
		f.vy += gravity * delta_ticks
		f.y += f.vy * delta_ticks
		if f.y >= FLOOR_Y:
			# Classified before the branches below rewrite the state (display-only event).
			var landing: String = "knockdown" if f.knockdown_pending else ("move" if f.move != null and f.move.stance == "air" else ("hit" if f.state == "hit" else "jump"))
			events.append({"type": "land", "attacker": f.slot, "kind": landing, "speed": f.vy})
			f.y = FLOOR_Y
			f.vy = 0
			f.vx = 0
			f.grounded = true
			f.flip_jump = false
			f.jump_duration = 0
			f.air_chain.clear()
			f.air_specials = 0
			if f.knockdown_pending:
				f.knockdown_pending = false
				f.move = null
				f.state = "knockdown"
				f.stun = maxi(24, f.stun)
			elif f.move != null and f.move.stance == "air":
				f.landing_move = f.move.id
				f.stun = maxi(f.stun, f.move.landing_recovery)
				f.move = null
				f.state = "landing"
			elif f.stun == 0 and f.move == null:
				_restore_stance(f)
	var bounded := clampf(f.x, LEFT, RIGHT)
	if not is_equal_approx(bounded, f.x):
		_stop_dash(f)
		f.vx = 0
	f.x = bounded

func _resolve_push() -> void:
	var a: Fighter = fighters[0]
	var b: Fighter = fighters[1]
	if not a.pushbox().has_area() or not b.pushbox().has_area() or not a.pushbox().intersects(b.pushbox()):
		return
	var left: Fighter = a if a.x < b.x or (a.x == b.x and a.previous_x <= b.previous_x) else b
	var right: Fighter = b if left == a else a
	# KOF run: a forward dash keeps running into the body and pushes. Both share the overlap,
	# so a standing opponent goes at half the run's speed, one walking in slows it further and
	# a cornered one leaves the runner running on the spot. A back dash still bumps to a stop.
	for f: Fighter in [left, right]:
		if f.dash_ticks == 0 or f.dash_back:
			_stop_dash(f)
	var overlap: float = 26.0 - (right.x - left.x)
	if cinematic_holds_victim(left.slot):
		right.x += overlap
	elif cinematic_holds_victim(right.slot):
		left.x -= overlap
	else:
		left.x -= overlap / 2
		right.x += overlap / 2
	if left.x < LEFT:
		right.x += LEFT - left.x
		left.x = LEFT
	if right.x > RIGHT:
		left.x -= right.x - RIGHT
		right.x = RIGHT

func _can_block(f: Fighter, attack: Move) -> bool:
	if f.awakening_startup > 0 or f.state == "awakening" or attack.level == "throw" or not f.grounded or f.move != null or f.hp <= 0 or f.dash_ticks > 0 or f.state == "dash" or f.roll_frame >= 0:
		return false
	if f.stun > 0 and f.state != "block":
		return false
	if f.axis != -f.facing:
		return false
	if attack.level == "low":
		return f.crouching
	if attack.level == "high":
		return not f.crouching
	return true

func _throwable(f: Fighter) -> bool:
	return f.grounded and f.stun == 0 and f.hp > 0 and f.throw_role.is_empty() and f.throw_invulnerable == 0

func _can_be_struck(d: Fighter, a: Fighter, _move: Move, instance: int, projectile: bool) -> bool:
	if cinematic_holds_victim(d.slot) or d.strike_invulnerable():
		return false
	if d.move != null and d.move_frame < d.move.anti_air_until and not a.grounded and not projectile:
		return false
	if not d.grounded and not instance in d.juggle_instances and d.juggle_instances.size() >= 3:
		return false
	return true

func _contact(a: Fighter, d: Fighter, move: Move, instance: int, segment: int, projectile: bool, shot: Dictionary = {}) -> Dictionary:
	return {"attacker": a.slot, "move": move, "instance": instance, "segment": segment,
		"guard_push": a.guard_cancel and not projectile and a.move == move,
		"facing": shot.get("facing", a.facing),
		"blocked": _can_block(d, move), "projectile": projectile, "airborne": not d.grounded,
		"damage_percent": shot.get("damage_percent", a.attack_damage_percent),
		"awakened": shot.get("awakened", a.attack_awakened),
		"received_percent": awakening_defense(d),
		"received_chip_percent": int(definition(d).awakening.received_chip_percent) if d.awakening_ticks > 0 else 100,
		"position": Vector2(d.x, d.y - 36)}

func _record_chain(a: Fighter, attack: Move, instance: int) -> void:
	if instance in a.chain_instances:
		return
	a.chain_instances.append(instance)
	if attack.stance != "air":
		var group := attack.chain_key()
		a.chain_counts[group] = int(a.chain_counts.get(group, 0)) + 1
		if attack.kind in ["light", "heavy"]:
			a.chain_normals.append(attack.id)

func _resolve_contact(contact: Dictionary, trade: bool = false) -> void:
	var a: Fighter = fighters[contact.attacker]
	var d: Fighter = fighters[1 - int(contact.attacker)]
	var attack: Move = contact.move
	var instance: int = contact.instance
	var first_contact := not instance in a.chain_instances
	_record_chain(a, attack, instance)
	if a.attack_instance == instance:
		a.connected = true
		a.confirmed = a.confirmed or not bool(contact.blocked)
	_stop_dash(d)
	# Read the interrupted action before clearing the defender's move.
	var interrupted: String = "" if d.move == null else ("counter" if d.move_frame < d.move.startup + d.move.active else "punish")
	d.roll_frame = -1
	d.guard_cancel = false
	d.jump_duration = 0
	d.air_used_move = true
	d.throw_frame = 0
	d.reaction = ""
	d.move = null
	d.awakening_startup = 0
	d.clear_buffer()
	if contact.blocked:
		d.state = "block"
		d.stun = attack.blockstun
		d.vx = contact.facing * attack.push * 0.55
		var chip := 0
		if attack.kind in ["skill", "super", "max"]:
			# Apply the skill bonus before rounding the 8% base, then the guard reduction.
			# Rounding first would erase Yor's 10% bonus on every skill.
			var chip_percent := 100
			if attack.kind == "skill" and contact.get("awakened", false):
				chip_percent = int(definition(a).awakening.chip_percent)
			chip = maxi(1, int(attack.segment_damage(contact.segment) * 8 * chip_percent / 10000))
			chip = int(chip * int(contact.get("received_chip_percent", 100)) / 100)
			d.hp = maxi(1, d.hp - chip)
		if first_contact:
			_change_meter(d, 3)
		events.append({"type": "block", "position": contact.position, "attacker": contact.attacker, "move":attack.id, "instance":instance, "segment":contact.segment,
			"defender": d.slot, "chip": chip, "projectile": bool(contact.get("projectile", false))})
	else:
		if not a.combo_active:
			a.combo = 0
			a.combo_damage = 0
			a.combo_instances.clear()
			a.combo_active = true
		if not a.combo_instances.has(instance):
			var index := a.combo_instances.size()
			var scale := 100 if attack.is_super() else maxi(40, 100 - index * 5)
			a.combo_instances[instance] = scale
		var damage := attack.segment_damage(contact.segment, int(a.combo_instances[instance]), int(contact.get("damage_percent", 100)), int(contact.get("received_percent", 100)))
		damage = mini(d.hp, damage)
		d.hp = maxi(0, d.hp - damage)
		if a.awakening_ticks > 0 and attack.kind in ["light", "heavy", "skill"]:
			pending_healing[a.slot] += damage * int(definition(a).awakening.healing_percent)
		var rush := attack.passes_through()
		if rush:
			# A rush or pass-through cut carries its target into the air; _rush_hold sets
			# the velocity below.
			_take_off(d, 0.0)
		elif attack.launch < 0:
			_take_off(d, attack.launch)
		var knockdown := attack.knockdown and int(contact.segment) == attack.hit_count() - 1
		d.state = "knockdown" if knockdown and d.grounded else "hit"
		d.stun = 34 if d.state == "knockdown" else attack.hitstun
		# Reward the opening interrupt only. Later segments set their normal
		# stun, and supers and knockdowns keep their own hand-back timing.
		var bonus := 0
		if interrupted == "counter" and first_contact and not trade and not knockdown and d.hp > 0 \
				and not attack.is_super() and not contact.get("guard_push", false) \
				and (contact.get("projectile", false) or a.hit_registry.size() <= 1):
			bonus = COUNTER_STUN
			d.stun += bonus
		# The attack advances once more at the end of this tick. Both clocks then
		# pause in hitstop. Landing retains any remaining stun (see _integrate).
		if knockdown and attack.is_super() and d.hp > 0 and a.move == attack and a.attack_instance == instance and cinematic.is_empty():
			var recovery_left := attack.total_frames() - a.move_frame - 1
			d.stun = maxi(d.stun, recovery_left + FINISHER_LEAD)
		d.knockdown_pending = knockdown and not d.grounded
		d.crouching = false
		d.vx = contact.facing * attack.push
		if contact.get("guard_push", false):
			# Recoil opens space even when the target is against a wall.
			d.vx = contact.facing * GUARD_PUSH_SPEED
			a.vx = -contact.facing * GUARD_RECOIL_SPEED
		if not d.grounded:
			d.vy = minf(d.vy, -1.8)
			# A juggled fighter cannot use an air special to escape before landing.
			d.air_specials = AIR_SPECIAL_LIMIT
			if not instance in d.juggle_instances:
				d.juggle_instances.append(instance)
		if rush:
			_rush_hold(a, d, attack, contact)
		if d.hp == 0:
			d.state = "knockdown"
		_scatter_pages(d)
		a.combo += 1
		a.combo_damage += damage
		a.combo_display = 100
		# The later strikes of a shot thrown while awakened earn nothing either, even once a MAX
		# has ended the awakening.
		var spent: bool = contact.get("awakened", false) and contact.get("projectile", false) and attack.projectile_hits > 1
		if attack.kind in ["light", "heavy", "skill"] and not contact.get("guard_push", false) and not spent:
			_change_meter(a, int(damage * 0.25))
		_change_meter(d, int(damage * 0.15))
		events.append({"type": "hit", "position": contact.position, "attacker": contact.attacker,
			"damage": damage, "instance": instance, "segment": contact.segment, "move":attack.id,
			"defender": d.slot, "knockdown": knockdown, "launch": attack.launch < 0, "airborne": bool(contact.get("airborne", false)),
			"projectile": bool(contact.get("projectile", false)), "lethal": d.hp == 0 and not practice, "combo": a.combo,
			"counter": interrupted, "awakened": contact.get("awakened", false)})
		# Its own event: online, a rollback can turn a hit already shown into a counter, and the
		# replayed hit is not shown again (net/event_log.gd).
		if bonus > 0:
			events.append({"type": "counter", "attacker": contact.attacker, "defender": d.slot, "bonus": bonus})
	hitstop = maxi(hitstop, attack.hitstop)

func _change_meter(f: Fighter, amount: int) -> void:
	if amount > 0 and f.awakening_ticks > 0:
		return
	var old := f.meter
	f.meter = clampi(f.meter + amount, 0, 300)
	if f.meter != old:
		events.append({"type": "meter", "attacker": f.slot, "amount": f.meter - old, "value": f.meter})

func _spawn_projectile(f: Fighter) -> void:
	f.projectile_spawned = true
	var projectile := {"owner": f.slot, "instance": f.attack_instance, "move": f.move.id,
		"x": f.x + f.facing * 27, "y": f.y - 32, "vx": f.move.projectile_speed * f.facing,
		"facing": f.facing, "life": f.move.projectile_lifetime, "damage_percent": f.attack_damage_percent,
		"awakened": f.attack_awakened}
	if f.move.projectile_vy != 0:
		projectile.vy = f.move.projectile_vy
	if f.move.projectile_hits > 1:
		projectile.hits = 0
	if f.move.projectile_pierce > 0:
		projectile.pierce = f.move.projectile_pierce
	projectiles.append(projectile)
	events.append({"type": "projectile", "attacker": f.slot, "move": f.move.id})

func projectile_box(projectile: Dictionary) -> Rect2:
	var rect: Rect2 = moves[projectile.move].projectile_box
	if int(projectile.facing) < 0:
		rect.position.x = -rect.end.x
	rect.position += Vector2(projectile.x, projectile.y)
	return rect

func _advance_projectiles() -> void:
	_tick_pages()
	for p in projectiles:
		if int(p.get("pause", 0)) > 0:
			p.pause -= 1
			continue
		if p.get("call", "") == "recall":
			_fly_home(p)
			continue
		p.x += p.vx
		p.life -= 1
		if p.has("vy"):
			p.y += float(p.vy)
			if p.y >= FLOOR_Y - 4:
				p.life = 0
		if p.x < LEFT - 40 or p.x > RIGHT + 40:
			p.life = 0
		if p.life <= 0:
			events.append({"type": "projectile_end", "attacker": p.owner, "move": p.move, "instance": p.instance, "position": Vector2(p.x, p.y)})
			_leave_page(p, p.x)
	for i in range(projectiles.size()):
		for j in range(i + 1, projectiles.size()):
			var a: Dictionary = projectiles[i]
			var b: Dictionary = projectiles[j]
			if a.life > 0 and b.life > 0 and a.owner != b.owner and projectile_box(a).intersects(projectile_box(b)):
				_clash_projectile(a)
				_clash_projectile(b)
				events.append({"type": "clash", "position": Vector2((a.x + b.x) * 0.5, a.y)})

func _clash_projectile(p: Dictionary) -> void:
	if int(p.get("pierce", 0)) > 0:
		p.pierce -= 1
	else:
		p.life = 0

## A shot that touched the opponent. One that strikes several times stays on them for the next;
## a called page strikes once and goes on; any other is spent, and may leave a page behind them.
func _spend_projectile(p: Dictionary, d: Fighter) -> void:
	if p.has("call"):
		p.spent = true
		return
	if p.has("hits"):
		p.hits += 1
		if p.hits < moves[p.move].projectile_hits:
			p.pause = SHOT_REHIT
			return
	p.life = 0
	_leave_page(p, d.x + int(p.facing) * PAGE_BEHIND)

# --- Pages (DuelMove.page_ticks) ---------------------------------

func _leave_page(shot: Dictionary, x: float) -> void:
	var move: Move = moves[shot.move]
	if move.page_ticks <= 0:
		return
	var kept: Array = pages.filter(func(p: Dictionary) -> bool: return int(p.owner) == int(shot.owner))
	if kept.size() >= PAGE_LIMIT:
		_end_page(kept[0], "replaced")
		pages.erase(kept[0])
	var page := {"owner": shot.owner, "move": shot.move, "x": clampf(x, LEFT - PAGE_MARGIN, RIGHT + PAGE_MARGIN),
		"y": minf(shot.y, FLOOR_Y - 14.0), "from": shot.x, "facing": shot.facing, "age": 0, "life": move.page_ticks}
	pages.append(page)
	events.append({"type": "page", "attacker": page.owner, "move": page.move, "position": Vector2(page.x, page.y)})

func _end_page(page: Dictionary, why: String) -> void:
	events.append({"type": "page_end", "attacker": page.owner, "why": why, "position": Vector2(page.x, page.y)})

func _tick_pages() -> void:
	if pages.is_empty():
		return
	for page in pages:
		page.age += 1
		page.life -= 1
		if page.life <= 0:
			_end_page(page, "timeout")
	pages.assign(pages.filter(func(p: Dictionary) -> bool: return int(p.life) > 0))

## A fighter who is hit or thrown loses its pages, those on their way home too.
func _scatter_pages(f: Fighter) -> void:
	for page in pages:
		if int(page.owner) == f.slot:
			_end_page(page, "scatter")
	pages.assign(pages.filter(func(p: Dictionary) -> bool: return int(p.owner) != f.slot))
	for p in projectiles:
		if int(p.owner) == f.slot and p.get("call", "") == "recall" and p.life > 0:
			p.life = 0
			events.append({"type": "page_end", "attacker": f.slot, "why": "scatter", "position": Vector2(p.x, p.y)})

## Every page of `f` becomes a shot of its current attack (one instance with the move's own
## strike): called home one after another, or set off at once.
func _call_pages(f: Fighter) -> void:
	f.projectile_spawned = true
	var shot: Move = f.move.page_shot
	var called := 0
	for page in pages:
		if int(page.owner) != f.slot:
			continue
		var toward: int = 1 if f.x > page.x else -1
		var p := {"owner": f.slot, "instance": f.attack_instance, "move": shot.id, "x": page.x, "y": page.y,
			"vx": 0.0, "vy": 0.0, "facing": toward, "life": shot.projectile_lifetime,
			"damage_percent": f.attack_damage_percent, "awakened": f.attack_awakened, "call": f.move.page_command}
		if f.move.page_command == "recall":
			p.pause = called * PAGE_STAGGER
		else:
			p.pierce = PAGE_LIMIT
		projectiles.append(p)
		called += 1
		events.append({"type": "page_call", "attacker": f.slot, "why": f.move.page_command, "position": Vector2(page.x, page.y)})
	if called > 0:
		pages.assign(pages.filter(func(p: Dictionary) -> bool: return int(p.owner) != f.slot))

## A page called home: straight to its owner's hand wherever that has moved to.
func _fly_home(p: Dictionary) -> void:
	var f: Fighter = fighters[p.owner]
	var speed: float = moves[p.move].projectile_speed
	var gap: float = f.x + f.facing * 14.0 - p.x
	p.life -= 1
	if absf(gap) <= speed or p.life <= 0:
		p.life = 0
		events.append({"type": "page_home", "attacker": f.slot, "position": Vector2(p.x, p.y)})
		return
	p.facing = 1 if gap > 0 else -1
	p.vx = speed * int(p.facing)
	p.vy = (f.y - 36.0 - p.y) * speed / absf(gap)
	p.x += p.vx
	p.y += p.vy

## The current move waits on its hold_frame while the button stays down (DuelMove.hold_ticks).
func _holding(f: Fighter) -> bool:
	if f.move.hold_ticks <= 0 or f.move_frame != f.move.hold_frame or f.hold_count >= f.move.hold_ticks:
		return false
	if (f.input.last_buttons & (Commands.A | Commands.C)) == 0:
		f.hold_count = f.move.hold_ticks
		return false
	f.hold_count += 1
	if f.hold_count == f.move.hold_ticks:
		f.move = f.move.hold_move
		f.last_move = f.move.id
		f.input.last_action = f.move.shown_name(false)
		events.append({"type": "focus", "attacker": f.slot, "move": f.move.id})
		return false
	return true

func _finish_round() -> void:
	if phase != "fight":
		return
	throw_link.clear()
	for f in fighters:
		_end_awakening(f)
		_stop_dash(f)
		f.throw_role = ""
		f.roll_frame = -1
		f.guard_cancel = false
		f.clear_buffer()
		f.input.reset()
		f.juggle_instances.clear()
		f.chain_normals.clear()
		f.chain_counts.clear()
		f.chain_instances.clear()
		f.combo_active = false
		f.combo_instances.clear()
	phase = "round_end"
	go_frames = 0
	outro_ticks = maxi(0, lethal_throw_ticks)
	lethal_throw_ticks = -1
	outro_tail_until = 0
	for f in fighters:
		outro_landed_at[f.slot] = 0.0 if f.grounded else -1.0
	hitstop = 0
	super_freeze = 0
	var a: int = fighters[0].hp
	var b: int = fighters[1].hp
	if a == b:
		round_winner = -1
		reason = "DOUBLE K.O." if a == 0 else "DRAW"
		# Decided before counting: a team draw between both sides' last members is replayed.
		replay_round = format != "team" or final_round()
		if not replay_round:
			eliminated[0] += 1
			eliminated[1] += 1
			drawn_out += 1
	else:
		round_winner = 0 if a > b else 1
		wins[round_winner] += 1
		replay_round = false
		if format == "team":
			eliminated[1 - round_winner] += 1
		reason = "K.O." if mini(a, b) == 0 else "TIME UP"
	finale = is_knockout() and round_winner >= 0 and has_won(round_winner)
	pages.clear()
	if not is_knockout():
		projectiles.clear()
	else:
		# Pages on their way home steer by the fight; the outro only carries plain shots on.
		projectiles.assign(projectiles.filter(func(p: Dictionary) -> bool: return not p.has("call")))
	_prepare_defeats()
	_schedule_ko_call()
	events.append({"type": "round_end", "knockout": is_knockout(), "reason": reason, "winner": round_winner})

func _prepare_defeats() -> void:
	for f in fighters:
		if f.hp > 0:
			continue
		# A lethal throw has already hit the floor before settlement. Never launch twice.
		var thrown: bool = f.throw_frame >= Arena.THROW_IMPACT_TICK
		var direction: int = -f.throw_facing if thrown else -f.facing
		var flight: float = 0.0 if thrown else Flow.KO_FLIGHT + clampf((FLOOR_Y - f.y) / 12.0, 0, 8)
		var separation: float = Arena.MAX_SEPARATION - Flow.KO_EDGE_MARGIN * 2
		var other: Fighter = fighters[1 - f.slot]
		var share: float = 2.0 if other.hp <= 0 else 1.0
		var distance: float = minf(Flow.KO_DISTANCE, maxf(0, (separation - absf(f.x - other.x)) / share - Flow.KO_SLIDE))
		var destination: float = f.x if thrown else clampf(f.x + direction * distance, LEFT, RIGHT)
		# Leave room for the horizontal body without changing the fixed camera scale.
		if direction > 0:
			destination = maxf(f.x, minf(destination, other.x + separation))
		else:
			destination = minf(f.x, maxf(destination, other.x - separation))
		outro_paths[f.slot] = {"x":f.x, "y":f.y, "end_x":destination,
			"flight":flight, "direction":direction, "thrown":thrown, "pose_facing":f.throw_facing if thrown else f.facing}
		outro_landed_at[f.slot] = 0.0 if thrown else -1.0

## A knockout is called once every defeated fighter lies still (flight, landing and the
## defeat clip's settle drawings; a thrown or cinematic victim is already down), and the
## winner is declared Flow.KO_CALL ticks after the call.
func _schedule_ko_call() -> void:
	ko_call_at = -1
	victory_at = Flow.RESULT_AT
	if finale:
		# No call and no banner: the match ends when the screen has turned white.
		victory_at = Flow.FINALE
		phase_frames = victory_at - outro_ticks
		return
	if is_knockout():
		var settle := 0.0
		for f in fighters:
			var path: Dictionary = outro_paths[f.slot]
			if f.hp <= 0 and not path.is_empty() and not path.thrown and not path.get("settled", false):
				settle = maxf(settle, float(path.flight) + Flow.KO_SETTLE)
		ko_call_at = maxi(outro_ticks + 1, Flow.ticks_for_motion(settle))
		victory_at = maxi(victory_at, ko_call_at + Flow.KO_CALL)
	_plan_victory()
	phase_frames = victory_at + result_ticks - outro_ticks

func actor_intro_ticks() -> int:
	return clampi(opening_ticks - phase_frames, 0, Flow.ACTOR_INTRO)

## The match is decided: a fighter has won its second round (solo), or a team has lost its
## last member. In a team match a draw can decide it, with no fighter left standing.
func match_decided() -> bool:
	return has_won(0) or has_won(1)

## The side in `slot` has won the match (solo: two rounds; team: the other line-up is out).
func has_won(slot: int) -> bool:
	if format == "team":
		return eliminated[1 - slot] >= teams[1 - slot].size()
	return wins[slot] >= 2

## The winner of a decided match.
func decided_winner() -> int:
	return 0 if has_won(0) else 1

## Neither side can lose this round without losing the match: each has won a round (solo),
## or each is down to its last member (team). Its call is "Final round".
func final_round() -> bool:
	if format == "team":
		return eliminated[0] == teams[0].size() - 1 and eliminated[1] == teams[1].size() - 1
	return wins[0] == 1 and wins[1] == 1

## The character `slot` fights the next round with: in a team match the first of its line-up
## not yet out (after the match, the winner's last member standing). Only the round start and
## the result screen read it; presentation during a round reads fighters[slot].character,
## because once a round ends the loser's member is already counted out.
func member(slot: int) -> String:
	if format != "team":
		return fighters[slot].character
	return teams[slot][mini(eliminated[slot], teams[slot].size() - 1)]

## Members `slot` has left, the one fighting included (1 in solo).
func members_left(slot: int) -> int:
	return maxi(0, teams[slot].size() - eliminated[slot]) if format == "team" else 1

## A voice line of the fighter in `slot` ({"anim", "at", "ticks"}), or {} if it has none.
func _voice_line(slot: int, line: String) -> Dictionary:
	var lines: Dictionary = voice_lines.get(fighters[slot].character, {})
	return lines.get(line, {})

## Who speaks before this round (KOF): a fighter new to the match says its line, and so does
## one that lost the last round; the last round's winner stands ready in silence. P1 speaks
## first and P2 answers VOICE_GAP ticks after P1's line ends; each speaker's round intro is
## placed so its line starts on the line's own drawing ("at"), and P2 waits on its first
## drawing until then. After a draw, or without voice data, both play their intros silently
## from the first tick (the fixed Flow.OPENING). After a round change all of it starts
## Flow.CURTAIN_LEAD ticks in, as the black splits open. A side whose character changed
## counts as new, so a team mode needs no other rule.
func _plan_opening(continuing: bool) -> void:
	intro_skipped = false
	skip_held.assign([0, 0])
	# After a round change the opening waits for the black to clear the fighters (so does the
	# first round of a match the order screen closed the bars on).
	var curtained := continuing or (opening_curtain and ticks == 0 and not practice)
	curtain_ticks = Flow.CURTAIN_OPEN if curtained else 0
	var lead := Flow.CURTAIN_LEAD if curtained else 0
	var actor_end := lead
	var next_line := lead + 1
	for slot in range(2):
		var plan := {"anim": lead, "clip": Flow.ACTOR_INTRO, "voice": -1}
		var fresh: bool = not continuing or fighters[slot].character != round_characters[slot]
		var won: bool = continuing and previous_round_winner == slot and not fresh
		var lost: bool = continuing and previous_round_winner == 1 - slot
		var line := _voice_line(slot, "intro") if not practice else {}
		if not voice_lines.is_empty() and won:
			plan = {"anim": -1, "clip": 0, "voice": -1}
		elif (fresh or lost) and not line.is_empty():
			var voice := maxi(next_line, lead + int(line.at))
			plan = {"anim": voice - int(line.at), "clip": int(line.anim), "voice": voice}
			next_line = voice + int(line.ticks) + Flow.VOICE_GAP
			actor_end = maxi(actor_end, voice + int(line.ticks) + Flow.VOICE_TAIL)
		if int(plan.anim) >= 0:
			actor_end = maxi(actor_end, int(plan.anim) + int(plan.clip))
		intro_plan[slot] = plan
		entering[slot] = continuing and fresh
		round_characters[slot] = fighters[slot].character
	opening_ticks = maxi(actor_end, curtain_ticks) + Flow.INTRO

## A skipping player pressed a button that was not held on the previous tick. With `first`
## (the opening's first tick, the knockout before the winner display) it only records what
## is held, so the press that started the match, a button held through the round change or
## one still held from the knockout blow never skips.
func _skip_pressed(commands: Array, first: bool) -> bool:
	var pressed := false
	for slot in range(2):
		var buttons: int = int(commands[slot].get("buttons", 0)) if slot < commands.size() else 0
		if not first and voice_skippers[slot] and (buttons & ~skip_held[slot]) != 0:
			pressed = true
		skip_held[slot] = buttons
	return pressed

## The winner of a round that does not decide the match speaks in its victory pose; on a
## perfect round the pose and the line wait for the "Perfect" call. The next round starts
## once the pose has played and the line has ended.
func _plan_victory() -> void:
	result_ticks = Flow.RESULT
	victory_anim_at = 0
	win_voice_at = -1
	win_skipped = false
	if practice or finale or round_winner < 0 or match_decided():
		return
	var line := _voice_line(round_winner, "win")
	if line.is_empty():
		return
	victory_anim_at = Flow.PERFECT_CALL if is_perfect() else 0
	win_voice_at = maxi(1, victory_anim_at + int(line.at))
	var pose_end := victory_anim_at + maxi(Flow.RESULT, int(line.anim) + Flow.RESULT - Flow.VICTORY_CLIP)
	result_ticks = maxi(pose_end, win_voice_at + int(line.ticks) + Flow.WIN_TAIL)

## Display-only: ticks since this round's opening began (0 outside it).
func intro_elapsed() -> int:
	return opening_ticks - phase_frames if phase == "intro" else 0

## Display-only: ticks left while the scene change's bars close (Flow.CURTAIN_CLOSE down to 1, the
## last tick before the next round or the result screen), or -1: over the end of a round's
## winner display, and over the paper at the end of a finale (a video's too). Not in practice.
func curtain_closing() -> int:
	if practice:
		return -1
	var left := -1
	if str(cinematic.get("phase", "")) == "finale":
		left = Flow.FINALE - int(cinematic.ticks)
	elif phase == "round_end" and (finale or outro_ticks >= victory_at):
		left = phase_frames
	return left if left > 0 and left <= Flow.CURTAIN_CLOSE else -1

## Display-only: ticks into the scene change that opens this round (0 on its first tick), or -1.
func curtain_opening() -> int:
	var elapsed := intro_elapsed()
	return elapsed if phase == "intro" and elapsed < curtain_ticks else -1

## Display-only: where `slot` is in the opening: "wait" (before its turn, on its intro's
## first drawing), "intro" (playing it) or "idle" (done, standing ready as the last winner,
## or the opening has reached "Round N").
func intro_pose(slot: int) -> String:
	if phase != "intro" or phase_frames <= Flow.INTRO:
		return "idle"
	var anim := int(intro_plan[slot].anim)
	if anim < 0:
		return "idle"
	var t := intro_elapsed() - anim
	if t < 0:
		return "wait"
	return "intro" if t < int(intro_plan[slot].clip) else "idle"

## Display-only clock of `slot` in the opening, in ticks: time into its round intro while
## it plays, 0 while it waits, otherwise time since it settled into idle (so the idle
## breathes through "Round N" and "Ready" instead of holding one drawing).
func intro_pose_ticks(slot: int) -> int:
	var anim := int(intro_plan[slot].anim)
	var t := intro_elapsed() - anim
	match intro_pose(slot):
		"wait":
			return 0
		"intro":
			return t
	var settled := 0 if anim < 0 else anim + int(intro_plan[slot].clip)
	return maxi(0, (intro_elapsed() if phase == "intro" else opening_ticks) - settled)

func defeat_frame(slot: int) -> int:
	var path: Dictionary = outro_paths[slot]
	if path.is_empty():
		return 0
	if path.thrown or path.get("settled", false):
		return 11 # The throw has already finished landing; never replay a second impact.
	var motion := Flow.motion_ticks(outro_ticks, is_knockout(), finale)
	if motion < float(path.flight):
		return mini(5, int(motion / float(path.flight) * 6))
	return mini(11, 6 + int((motion - float(path.flight)) / Flow.KO_SETTLE_DRAWING))

func _advance_defeat(f: Fighter, motion: float) -> void:
	var path: Dictionary = outro_paths[f.slot]
	if path.get("settled", false):
		return
	var flight: float = path.flight
	var progress := 1.0 if is_zero_approx(flight) else clampf(motion / flight, 0, 1)
	var travel := 1.0 - DetMath.pow_quarters(1.0 - progress, 1.25)
	f.x = DetMath.mix(path.x, path.end_x, travel)
	f.y = DetMath.mix(path.y, FLOOR_Y, progress) - DetMath.sin_pi(progress) * 26.0
	f.grounded = progress >= 1.0
	f.vx = 0
	f.vy = 0
	f.move = null
	f.flip_jump = false
	f.knockdown_pending = false
	f.state = "knockdown" if f.grounded else "hit"
	if f.grounded:
		if outro_landed_at[f.slot] < 0 and not path.thrown:
			events.append({"type": "land", "attacker": f.slot, "kind": "ko", "speed": 0.0})
		outro_landed_at[f.slot] = flight
		var slide := (1.0 - DetMath.pow_int(1.0 - clampf((motion - flight) / 12.0, 0, 1), 2)) * Flow.KO_SLIDE
		if not path.thrown:
			f.x = clampf(f.x + path.direction * slide, LEFT, RIGHT)
		f.y = FLOOR_Y

func is_knockout() -> bool:
	return reason in ["K.O.", "DOUBLE K.O."]

## Display-only: from the knockout blow (a lethal hit or a lethal throw's slam) until the next
## round. Presentation clears the HUD for the fall and the call. A lethal super's video is
## its own presentation of the blow: the HUD stays over it until the K.O. is called on the
## video's final frame (its first hit may already have emptied the bar).
func in_knockout_outro() -> bool:
	if practice:
		return false
	if lethal_throw_ticks >= 0 or bool(cinematic.get("ko_announced", false)) or bool(cinematic.get("finale_presented", false)):
		return true
	return phase in ["round_end", "match_end"] and is_knockout()

## Display-only: presentation keeps the HUD off the screen through a round's opening (the
## actors' entrance, "Round N" and "Ready") and brings it in on the "Fight" call, the same
## way it clears it for a knockout's fall and call.
func hud_cleared() -> bool:
	return (phase == "intro" and not practice) or in_knockout_outro()

func presentation_speed() -> float:
	if lethal_throw_ticks >= 0:
		return Flow.speed(lethal_throw_ticks, true, finale)
	return Flow.speed(outro_ticks, is_knockout(), finale) if phase == "round_end" else 1.0

func presentation_time_ticks() -> float:
	var elapsed := lethal_throw_ticks if lethal_throw_ticks >= 0 else outro_ticks
	if lethal_throw_ticks >= 0 or (phase == "round_end" and is_knockout()):
		return float(ticks - elapsed) + Flow.motion_ticks(elapsed, true, finale)
	return float(ticks)

## Display-only: ticks since the blow that won the match (its slam for a throw), for the
## fade to white; Flow.FINALE once the match has ended on it; -1 without a finale.
func finale_ticks() -> int:
	if not finale:
		return -1
	if phase == "match_end":
		return Flow.FINALE
	return lethal_throw_ticks if lethal_throw_ticks >= 0 else outro_ticks

func presents_attack(slot: int) -> bool:
	return phase == "fight" or (phase == "round_end" and is_knockout() and fighters[slot].hp > 0 and outro_ticks < victory_at)

func preserves_throw_pose(slot: int) -> bool:
	return not outro_paths[slot].is_empty() and bool(outro_paths[slot].thrown)

func outro_pose_ticks(slot: int) -> float:
	if outro_ticks >= victory_at and round_winner == slot:
		return maxf(0, outro_ticks - victory_at - victory_anim_at)
	var motion := Flow.motion_ticks(outro_ticks, is_knockout(), finale)
	return motion - maxf(0, outro_landed_at[slot]) if fighters[slot].hp == 0 else motion

func round_cue() -> Dictionary:
	if practice:
		return {}
	if lethal_throw_ticks >= 0:
		return {} # The call waits until the thrown fighter lies still.
	if phase == "intro":
		if phase_frames > Flow.INTRO:
			return {}
		if phase_frames > Flow.READY:
			return {"text": "ROUND %d" % round_number, "age": Flow.INTRO - phase_frames, "duration": Flow.ROUND}
		return {"text": "READY", "age": Flow.READY - phase_frames, "duration": Flow.READY}
	if phase == "fight" and go_frames > 0:
		return {"text": "GO!", "age": Flow.GO - go_frames, "duration": Flow.GO}
	if phase == "round_end":
		if finale:
			return {} # The match closes on a fade to white: no call, no banner.
		if outro_ticks >= victory_at:
			if outro_ticks - victory_at >= Flow.RESULT:
				return {} # The banner keeps its 2 s while a winner's line plays on.
			return {"text": "DRAW" if round_winner < 0 else "P%d WINS" % (round_winner + 1),
				"subtitle": "" if round_winner < 0 else definition(fighters[round_winner]).display_name,
				"perfect": is_perfect(), "age": outro_ticks - victory_at, "duration": Flow.RESULT}
		if is_knockout():
			if ko_call_at < 0 or outro_ticks < ko_call_at:
				return {}
			return {"text": reason, "age": outro_ticks - ko_call_at, "duration": victory_at - ko_call_at}
		return {"text": "TIME UP", "age": outro_ticks, "duration": Flow.RESULT_AT}
	return {}

func _advance_lethal_throw() -> void:
	var before := Flow.motion_ticks(lethal_throw_ticks, true, finale)
	lethal_throw_ticks += 1
	var after := Flow.motion_ticks(lethal_throw_ticks, true, finale)
	if int(floor(after) - floor(before)) > 0:
		_advance_throw()

func _outro_skill_motion(f: Fighter, delta_ticks: float, advance_tick: bool) -> void:
	if f.move == null or not is_knockout():
		return
	var move: Move = f.move
	if advance_tick and move.lift != 0 and move.lift_frame > 0 and f.move_frame == move.lift_frame:
		_take_off(f, move.lift)
	if advance_tick and not f.grounded:
		_apply_air_velocity(f, move)
	if f.move_frame < move.startup:
		f.x += move.startup_travel * f.facing * delta_ticks
	elif f.move_frame < move.startup + move.active:
		var segment := move.segment(f.move_frame)
		if advance_tick and segment >= 0 and f.move_frame == move.segment_start(segment):
			events.append({"type":"strike", "attacker":f.slot, "move":move.id, "instance":f.attack_instance, "segment":segment})
		if move.passes_through():
			_rush_motion(f, delta_ticks)
		else:
			f.x += move.travel * f.facing * delta_ticks
		if move.projectile_speed != 0 and not f.projectile_spawned:
			_spawn_projectile(f)

func _outro_ready() -> bool:
	if not is_knockout() or round_winner < 0:
		return true
	var winner: Fighter = fighters[round_winner]
	return winner.move == null and winner.grounded and projectiles.is_empty() and Flow.motion_ticks(outro_ticks, true, finale) >= outro_tail_until

func _advance_outro(commands: Array = []) -> void:
	var before := Flow.motion_ticks(outro_ticks, is_knockout(), finale)
	outro_ticks += 1
	var after := Flow.motion_ticks(outro_ticks, is_knockout(), finale)
	var motion_delta := after - before
	var move_steps := int(floor(after) - floor(before))
	if outro_ticks == ko_call_at:
		events.append({"type": "ko_announce", "double": fighters[0].hp <= 0 and fighters[1].hp <= 0})
	if motion_delta > 0:
		for f in fighters:
			f.previous_x = f.x
			if not outro_paths[f.slot].is_empty():
				_advance_defeat(f, after)
				continue
			var airborne: bool = not f.grounded
			var previous_move: Move = f.move
			_outro_skill_motion(f, motion_delta, move_steps > 0)
			_integrate(f, motion_delta, move_steps)
			if airborne and f.grounded:
				outro_landed_at[f.slot] = after
			if f.move != null:
				f.move_frame += move_steps
				_rush_whiff(f)
				if f.move_frame >= f.move.total_frames():
					f.move = null
					_restore_stance(f)
			if previous_move != null and f.move == null and previous_move.presentation != null:
				var tail := maxf(0, previous_move.presentation.trail_lifetime * 60 - previous_move.recovery)
				outro_tail_until = maxf(outro_tail_until, after + tail)
		# Visual flight only. No contacts, damage, chip, meter, cancels or new input.
		for p in projectiles:
			p.x += p.vx * motion_delta
			p.y += float(p.get("vy", 0.0)) * motion_delta
			p.life -= motion_delta
		projectiles = projectiles.filter(func(p: Dictionary) -> bool: return p.life > 0 and p.x >= LEFT - 40 and p.x <= RIGHT + 40)
		_constrain_separation()
	if not finale:
		if outro_ticks >= victory_at and not _outro_ready():
			victory_at = outro_ticks + 1
		if outro_ticks == victory_at:
			events.append(_victory_event())
		if win_voice_at >= 0 and not win_skipped:
			# A player's fresh press once the winner is declared drops the line (or stops it
			# from starting); the banner still gets its Flow.RESULT, the pose plays on silently.
			# victory_at + 1 only records: a lethal video jumps the outro straight to victory_at.
			if _skip_pressed(commands, outro_ticks <= victory_at + 1):
				win_skipped = true
				# On to the scene change at once (or let it close if it already is).
				result_ticks = mini(result_ticks, maxi(outro_ticks - victory_at + Flow.CURTAIN_CLOSE, Flow.RESULT))
				events.append({"type": "voice_skip", "line": "win"})
			elif outro_ticks == victory_at + win_voice_at:
				events.append({"type": "voice", "attacker": round_winner, "line": "win"})
	# A finale ends the match as the screen turns white, without the winner display.
	phase_frames = victory_at + (0 if finale else result_ticks) - outro_ticks
	if phase_frames <= 0:
		if match_decided():
			match_winner = decided_winner()
			phase = "match_end"
		else:
			start_round()

func save_state() -> Array:
	return [[fighters[0].save_state(), fighters[1].save_state()], wins.duplicate(), format,
		teams.duplicate(true), eliminated.duplicate(), fighting.duplicate(), drawn_out, replay_round,
		entering.duplicate(), phase, phase_frames, go_frames, outro_ticks, outro_landed_at.duplicate(),
		outro_paths.duplicate(true), victory_at, outro_tail_until, ko_call_at, finale,
		lethal_throw_ticks, remaining, hitstop, super_freeze, round_number, round_winner,
		match_winner, reason, ticks, throw_link.duplicate(true), projectiles.duplicate(true),
		next_instance, round_open_meter.duplicate(), round_open_hp.duplicate(),
		pending_healing.duplicate(), intro_plan.duplicate(true), opening_ticks, curtain_ticks,
		intro_skipped, skip_held.duplicate(), previous_round_winner, round_characters.duplicate(),
		result_ticks, victory_anim_at, win_voice_at, win_skipped, _save_cinematic(),
		cinematic_victory_form_slot, pages.duplicate(true)]

## Restores a save_state() result into the objects in place (views keep their references) and
## clears the events. The save is copied, never shared, so it can be loaded again.
func load_state(saved: Array) -> void:
	var fighter_saves: Array = saved[0]
	for i in range(fighters.size()):
		fighters[i].load_state(fighter_saves[i], moves)
	wins.assign(saved[1])
	format = saved[2]
	teams = saved[3].duplicate(true)
	eliminated.assign(saved[4])
	fighting.assign(saved[5])
	drawn_out = saved[6]
	replay_round = saved[7]
	entering.assign(saved[8])
	phase = saved[9]
	phase_frames = saved[10]
	go_frames = saved[11]
	outro_ticks = saved[12]
	outro_landed_at.assign(saved[13])
	outro_paths.assign(saved[14].duplicate(true))
	victory_at = saved[15]
	outro_tail_until = saved[16]
	ko_call_at = saved[17]
	finale = saved[18]
	lethal_throw_ticks = saved[19]
	remaining = saved[20]
	hitstop = saved[21]
	super_freeze = saved[22]
	round_number = saved[23]
	round_winner = saved[24]
	match_winner = saved[25]
	reason = saved[26]
	ticks = saved[27]
	throw_link = saved[28].duplicate(true)
	projectiles.assign(saved[29].duplicate(true))
	next_instance = saved[30]
	round_open_meter.assign(saved[31])
	round_open_hp.assign(saved[32])
	pending_healing.assign(saved[33])
	intro_plan.assign(saved[34].duplicate(true))
	opening_ticks = saved[35]
	curtain_ticks = saved[36]
	intro_skipped = saved[37]
	skip_held.assign(saved[38])
	previous_round_winner = saved[39]
	round_characters.assign(saved[40])
	result_ticks = saved[41]
	victory_anim_at = saved[42]
	win_voice_at = saved[43]
	win_skipped = saved[44]
	cinematic = _load_cinematic(saved[45])
	cinematic_victory_form_slot = saved[46]
	pages.assign(saved[47].duplicate(true))
	events.clear()

## A running cinematic's contact holds its DuelMove; its save holds the id.
func _save_cinematic() -> Dictionary:
	var saved := cinematic.duplicate(true)
	if saved.has("contact") and saved.contact.get("move") is Resource:
		saved.contact.move = saved.contact.move.id
	return saved

func _load_cinematic(saved: Dictionary) -> Dictionary:
	var restored := saved.duplicate(true)
	if restored.has("contact") and restored.contact.get("move") is String:
		restored.contact.move = moves[restored.contact.move]
	return restored

## Every STATE_FIELDS value by name, plus SNAPSHOT_CONFIG: what the determinism tests compare
## and an online desync dump records.
func snapshot() -> Dictionary:
	var saved := save_state()
	var data := {}
	for i in range(STATE_FIELDS.size()):
		data[String(STATE_FIELDS[i])] = saved[i]
	data["fighters"] = fighters.map(func(f: Fighter) -> Dictionary: return f.snapshot())
	for field in SNAPSHOT_CONFIG:
		var value: Variant = get(field)
		data[String(field)] = value.duplicate(true) if value is Array else value
	return data

func _stop_dash(f: Fighter) -> void:
	f.dash_ticks = 0
	f.dash_request = 0
	f.dash_held = false
	if f.state == "dash":
		f.state = "idle"

func _constrain_separation() -> void:
	var left: Fighter = fighters[0] if fighters[0].x <= fighters[1].x else fighters[1]
	var right: Fighter = fighters[1] if left == fighters[0] else fighters[0]
	var excess := right.x - left.x - Arena.MAX_SEPARATION
	if excess <= 0:
		return
	var outward_left := maxf(0, left.previous_x - left.x)
	var outward_right := maxf(0, right.x - right.previous_x)
	var take_left := minf(excess * 0.5, outward_left)
	var take_right := minf(excess * 0.5, outward_right)
	var rest := excess - take_left - take_right
	var extra := minf(rest, outward_left - take_left)
	take_left += extra
	rest -= extra
	extra = minf(rest, outward_right - take_right)
	take_right += extra
	rest -= extra
	take_left += rest * 0.5
	take_right += rest * 0.5
	left.x += take_left
	right.x -= take_right
	if take_left > 0:
		_stop_dash(left)
		left.vx = maxf(0, left.vx)
	if take_right > 0:
		_stop_dash(right)
		right.vx = minf(0, right.vx)

func _start_throw(contact: Dictionary) -> void:
	var a: Fighter = fighters[contact.attacker]
	var d: Fighter = fighters[1 - int(contact.attacker)]
	var direction: int = contact.facing
	var destination := direction * (-1 if a.throw_back else 1)
	var final_x := clampf(a.x, LEFT + (Arena.THROW_DISTANCE if destination < 0 else 0),
		RIGHT - (Arena.THROW_DISTANCE if destination > 0 else 0))
	throw_link = {"attacker": a.slot, "direction": direction, "destination": destination, "frame": 0,
		"move": contact.move.id, "start_a": a.x, "start_d": d.x, "final_a": final_x,
		"final_d": final_x + destination * Arena.THROW_DISTANCE}
	for f in [a, d]:
		f.awakening_startup = 0
		f.guard_cancel = false
		_stop_dash(f)
		f.move = null
		f.roll_frame = -1
		f.vx = 0
		f.vy = 0
		f.stun = 0
		f.clear_buffer()
		f.input.pending.clear()
		f.crouching = false
		f.flip_jump = false
		f.knockdown_pending = false
		f.throw_frame = 0
		f.throw_facing = direction
		f.throw_back = a.throw_back
		f.reaction = ""
	a.throw_role = "thrower"
	d.throw_role = "victim"
	a.state = "throwing"
	d.state = "thrown"
	_scatter_pages(d)
	events.append({"type": "grab", "attacker": a.slot, "position": Vector2(d.x, d.y - 35)})

func _tech_throw() -> void:
	for f in fighters:
		f.guard_cancel = false
		_stop_dash(f)
		f.move = null
		f.throw_role = ""
		f.throw_frame = 0
		f.roll_frame = -1
		f.y = FLOOR_Y
		f.grounded = true
		f.vy = 0
		f.state = "block"
		f.reaction = "throw_tech"
		f.stun = 16
		f.throw_invulnerable = 8
		f.vx = -f.facing * 3.0
		f.clear_buffer()
		f.input.pending.clear()
	throw_link.clear()
	hitstop = 5
	events.append({"type": "clash", "position": Vector2((fighters[0].x + fighters[1].x) / 2, FLOOR_Y - 35)})
	events.append({"type": "throw_tech", "position": Vector2((fighters[0].x + fighters[1].x) / 2, FLOOR_Y - 35)})

func _advance_throw() -> void:
	throw_link.frame += 1
	var frame: int = throw_link.frame
	var a: Fighter = fighters[throw_link.attacker]
	var d: Fighter = fighters[1 - int(throw_link.attacker)]
	var direction: int = throw_link.direction
	a.previous_x = a.x
	d.previous_x = d.x
	a.x = DetMath.mix(throw_link.start_a, throw_link.final_a, minf(1, frame / 8.0))
	a.y = FLOOR_Y
	a.grounded = true
	for f in [a, d]:
		f.throw_frame = frame
	if frame <= 4:
		d.x = DetMath.mix(throw_link.start_d, a.x + direction * 18, frame / 4.0)
		d.y = FLOOR_Y - frame * 5
	else:
		var progress := clampf((frame - 4) / 16.0, 0, 1)
		var start := Vector2(18 * direction, -20)
		var control := Vector2(4 * throw_link.destination, -124)
		var end := Vector2(Arena.THROW_DISTANCE * throw_link.destination, 0)
		var offset := DetMath.mix2(DetMath.mix2(start, control, progress), DetMath.mix2(control, end, progress), progress)
		d.x = a.x + offset.x
		d.y = FLOOR_Y + offset.y
	d.grounded = frame >= Arena.THROW_IMPACT_TICK
	if frame == Arena.THROW_IMPACT_TICK:
		var attack: Move = moves[throw_link.move]
		var damage := mini(d.hp, maxi(1, int(attack.damage * awakening_defense(d) / 100)))
		d.hp = maxi(0, d.hp - damage)
		d.state = "knockdown"
		d.stun = 34
		hitstop = attack.hitstop
		a.combo = 1
		a.combo_damage = damage
		a.combo_display = 100
		_change_meter(d, int(damage * 0.15))
		events.append({"type": "throw", "attacker": a.slot, "damage": damage,
			"position": Vector2(d.x, FLOOR_Y - 5), "defender": d.slot, "move": throw_link.move, "lethal": d.hp <= 0 and not practice})
		if d.hp <= 0:
			_end_awakening(d)
		if not practice and d.hp <= 0:
			_end_awakening(a)
			lethal_throw_ticks = 0
			finale = blow_decides_match(a.slot)
			hitstop = 0 # The shared KO clock freezes this exact impact, then slows the linked landing.
	if frame >= Arena.THROW_TICKS:
		a.x = throw_link.final_a
		d.x = throw_link.final_d
		_restore_stance(a)
		d.state = "knockdown"
		a.throw_role = ""
		d.throw_role = ""
		d.stun = 24
		throw_link.clear()
		_face_opponent()
		if not practice and (a.hp <= 0 or d.hp <= 0 or remaining <= 0):
			_finish_round()

func can_awaken(f: Fighter) -> bool:
	if phase != "fight" or f.guard_cancel or f.hp <= 0 or definition(f).awakening == null or f.awakening_ticks > 0:
		return false
	if not f.grounded or f.stun > 0 or f.roll_frame >= 0 or not f.throw_role.is_empty() or not throw_link.is_empty():
		return false
	if f.move == null:
		return true
	var d: Fighter = fighters[1 - f.slot]
	return not f.quick_awakening_used and f.confirmed and f.move.kind in ["light", "heavy"] and f.move.stance != "air" and not f.move.knockdown and f.move.launch == 0 and d.grounded and d.stun > 0 and d.state == "hit" and f.move_frame <= f.move.startup + f.move.active + f.move.cancel_window

func _try_awaken(f: Fighter) -> bool:
	var allowed := can_awaken(f)
	f.clear_buffer()
	if not allowed:
		events.append({"type":"awakening_denied", "attacker":f.slot})
		return false
	if f.meter < AWAKENING_COST:
		events.append({"type":"meter_empty", "attacker":f.slot, "cost":AWAKENING_COST})
		return false
	var quick := f.move != null
	_change_meter(f, -AWAKENING_COST)
	_stop_dash(f)
	f.awakening_duration = 360 if quick else 600
	f.awakening_ticks = f.awakening_duration
	f.awakening_startup = 6 if quick else 18
	f.awakening_quick = quick
	f.awakening_heal_left = int(definition(f).awakening.healing_limit)
	f.awakening_heal_fraction = 0
	f.vx = 0
	f.crouching = false
	f.move = null
	f.state = "awakening"
	if quick:
		f.quick_awakening_used = true
		f.chain_normals.clear()
		f.chain_counts.erase("light")
		f.chain_counts.erase("heavy")
	f.input.last_action = ("快速觉醒 · " if quick else "觉醒 · ") + str(definition(f).awakening.display_name)
	super_freeze = maxi(super_freeze, AWAKENING_FREEZE)
	events.append({"type":"awakening_start", "attacker":f.slot, "quick":quick})
	return true

## A head start's awakening (boosts "awaken"): the full one, given as the fight begins, with no
## gauge spent, no startup and no freeze; the fighter simply fights awakened.
func _grant_awakening(f: Fighter) -> void:
	if f.hp <= 0 or definition(f).awakening == null or f.awakening_ticks > 0:
		return
	f.awakening_duration = 600
	f.awakening_ticks = f.awakening_duration
	f.awakening_startup = 0
	f.awakening_quick = false
	f.awakening_heal_left = int(definition(f).awakening.healing_limit)
	f.awakening_heal_fraction = 0
	events.append({"type": "awakening_start", "attacker": f.slot, "quick": false, "granted": true})

## The side's awakening never runs out: practice's 无限觉醒, or a head start's "infinite".
func awakening_endless(slot: int) -> bool:
	return (practice and awakening_infinite) or str(boosts[slot].get("awaken", "")) == "infinite"

func awakening_movement(f: Fighter, dash: bool) -> float:
	if f.awakening_ticks <= 0:
		return 1.0
	var data: Resource = definition(f).awakening
	return float(data.dash_percent if dash else data.walk_percent) / 100.0

func awakening_defense(f: Fighter) -> int:
	return int(definition(f).awakening.received_percent) if f.awakening_ticks > 0 else 100

func _tick_awakenings() -> void:
	for f in fighters:
		if f.awakening_ticks <= 0:
			continue
		if f.hp <= 0:
			_end_awakening(f)
			continue
		if not awakening_endless(f.slot):
			f.awakening_ticks -= 1
			if f.awakening_ticks == 120:
				events.append({"type":"awakening_warning", "attacker":f.slot})
			if f.awakening_ticks == 0:
				_end_awakening(f)

func _end_awakening(f: Fighter) -> void:
	if f.awakening_duration > 0:
		events.append({"type":"awakening_end", "attacker":f.slot})
	f.awakening_ticks = 0
	f.awakening_duration = 0
	f.awakening_startup = 0
	f.awakening_heal_left = 0
	f.awakening_heal_fraction = 0
	if f.state == "awakening":
		f.state = "idle"

func _flush_awakening_healing() -> void:
	# Damage to BOTH fighters is resolved first: a trade cannot revive a KO.
	for f in fighters:
		var credit: int = pending_healing[f.slot]
		pending_healing[f.slot] = 0
		if f.hp <= 0 or f.awakening_ticks <= 0 or credit == 0 or f.awakening_heal_left <= 0:
			continue
		credit += f.awakening_heal_fraction
		f.awakening_heal_fraction = credit % 100
		var amount := mini(1000 - f.hp, mini(f.awakening_heal_left, int(credit / 100)))
		if amount > 0:
			f.hp += amount
			f.awakening_heal_left -= amount
			events.append({"type":"heal", "attacker":f.slot, "amount":amount, "value":f.hp})
