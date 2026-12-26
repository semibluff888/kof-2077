extends RefCounted
const ELEMENT_KEYS := ["water_slash", "water_wheel", "iai", "thunder", "flame", "blood", "shockwave", "beast", "thorn", "net", "word"]
var bank: RefCounted
## Game mode ("cpu", "local", "practice"); kept for mode-specific announcer lines.
var mode: String = ""

func _init(sfx_bank: RefCounted) -> void:
	bank = sfx_bank

func resolve(events: Array, combat: RefCounted) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var contacts := {}
	var tech := false
	# Claude's pages answering a 214: slot -> "recall" / "burst".
	var called := {}
	# An awakening that ends because the round ended, a blow was lethal or a MAX consumed it
	# makes no sound of its own: the KO / MAX flash owns that moment.
	var settled: bool = combat != null and str(combat.get("phase")) not in ["fight", "<null>"]
	for event: Dictionary in events:
		var type: String = event.get("type", "")
		if type in ["hit", "block"]:
			contacts[_contact_key(event)] = true
		elif type == "throw_tech":
			tech = true
		elif type == "page_call":
			called[int(event.get("attacker", 0))] = str(event.get("why", ""))
		if type in ["round_end", "super", "ko_announce"] or bool(event.get("lethal", false)):
			settled = true
	var speed := 1.0
	if combat != null and combat.has_method("presentation_speed"):
		speed = combat.presentation_speed()
	for event: Dictionary in events:
		var before := out.size()
		match str(event.get("type", "")):
			"swing": _swing(out, event, combat)
			"strike": _strike(out, event, combat, contacts, str(called.get(int(event.get("attacker", 0)), "")))
			"hit": _hit(out, event, combat)
			"block": _block(out, event, combat)
			"grab": _add(out, "throw.grab", event, _x(event, combat, 1), 0.0, "", _key(event))
			"throw":
				_add(out, "throw.slam", event, _x(event, combat))
				if event.get("lethal", false):
					_add(out, "accent.lethal", event, _x(event, combat), bank.mix_value("accent_db", -2.0))
			"throw_tech": _add(out, "throw.tech", event, _x(event, combat))
			"clash":
				if not tech:
					_add(out, "clash.projectile", event, _x(event, combat))
			"projectile_end":
				var element := _element(combat, int(event.get("attacker", 0)), _move(combat, event), false)
				if not element.is_empty():
					_add(out, "element.%s.end" % element, event, _x(event, combat))
			"jump": _add(out, "move.jump_dash" if event.get("dash", false) else "move.jump", event, _fighter_x(combat, event))
			"land": _land(out, event, combat)
			"dash": _add(out, "move.backdash" if event.get("back", false) else "move.dash", event, _fighter_x(combat, event))
			# A held forward dash runs on (KOF run): two more steps every Arena.RUN_STEP_TICKS.
			"run": _add(out, "move.run", event, _fighter_x(combat, event))
			"roll": _add(out, "move.roll", event, _fighter_x(combat, event))
			"wake": _add(out, "move.wake", event, _fighter_x(combat, event))
			"recover": _recover(out, event, combat)
			"super": _super(out, event, combat)
			# One burst (爆气) for every character's awakening.
			"awakening_start": _add(out, "awaken.start", event, _fighter_x(combat, event))
			"awakening_warning":
				if not settled:
					_add(out, "awaken.warning", event, NAN)
			"awakening_end":
				if not settled:
					_add(out, "awaken.end", event, _fighter_x(combat, event))
			# Meter, heal and refused-resource events stay silent: their chimes read as stray
			# "ding-dongs" in the middle of exchanges (the HUD shows them).
			# Round flow is the announcer alone: "Round" + number (or "Final round"), "Fight",
			# "K" + "O" (or "Double K.O."), "Time over", then "Perfect" / "Draw game".
			"round_call":
				var final: bool = event.get("final", false)
				_add(out, "announce.final_round" if final else "announce.round_%d" % clampi(int(event.get("round", 1)), 1, 5), event, NAN)
			"fight": _add(out, "announce.fight", event, NAN)
			"ko_announce": _add(out, "announce.double_ko" if event.get("double", false) else "announce.ko", event, NAN)
			"round_end":
				if not event.get("knockout", false):
					_add(out, "announce.time_over", event, NAN)
			"victory": _victory(out, event)
			# A character's line: before a round in its intro, after a round win in its pose
			# (the model plans when; the line comes from the speaker's side).
			"voice":
				var speaker := _character(combat, int(event.get("attacker", -1)))
				if not speaker.is_empty():
					_add(out, "voice.%s.%s" % [speaker, str(event.get("line", ""))], event, _fighter_x(combat, event))
		if speed > 0.0 and speed < 1.0:
			var floor_pitch: float = bank.mix_value("slowmo", {}).get("pitch_floor", 0.62)
			for i in range(before, out.size()):
				var request: Dictionary = out[i]
				if str(request.kind).begins_with("move.") or str(request.kind).begins_with("fall.") or str(request.kind).begins_with("whoosh."):
					request.pitch = lerpf(floor_pitch, 1.0, speed)
	return out

# ----------------------------------------------------------------------------- rules

func notation(move: Resource, combat: RefCounted, slot: int) -> String:
	var id := str(move.id)
	var prefix := _character(combat, slot) + "_"
	return id.substr(prefix.length()) if id.begins_with(prefix) else id

func button(move: Resource, combat: RefCounted, slot: int) -> String:
	var text := notation(move, combat, slot)
	for i in range(text.length() - 1, -1, -1):
		if text[i] in ["A", "B", "C", "D"]:
			return text[i]
	return ""

func material(move: Resource, combat: RefCounted, slot: int) -> String:
	if move == null:
		return "blade"
	var cfg: Dictionary = bank.character(_character(combat, slot))
	var override: Dictionary = cfg.get("moves", {}).get(str(move.id), {})
	if override.has("material"):
		return override.material
	if move.kind == "throw":
		return "throw"
	var key := button(move, combat, slot)
	if move.kind in ["super", "max"]:
		return cfg.get("super", cfg.get("hand", "blade"))
	if move.kind == "skill":
		return cfg.get("skill_bd" if key in ["B", "D"] else "skill_ac", cfg.get("hand", "blade"))
	if key in ["B", "D"] or (move.has_method("effect") and move.effect() == "body" and key.is_empty()):
		return cfg.get("foot", "kick")
	return cfg.get("hand", "blade")

## light / medium / heavy for whooshes (no rapid or super tier).
func swing_tier(move: Resource, combat: RefCounted, slot: int) -> String:
	if move == null or move.kind == "light":
		return "light"
	if move.kind == "heavy":
		return "heavy" if move.hitstop >= 7 else "medium"
	if move.kind == "skill":
		return "heavy" if button(move, combat, slot) in ["C", "D"] else "medium"
	return "heavy"

## rapid (the early hits of a multi-hit move) / light / medium / heavy / super (the last hit of
## a super or MAX).
func hit_tier(move: Resource, event: Dictionary, combat: RefCounted, slot: int) -> String:
	if move == null:
		return "medium"
	var final: bool = int(event.get("segment", 0)) >= move.hit_count() - 1
	if not final:
		return "rapid"
	match str(move.kind):
		"super", "max":
			return "super"
		"light":
			return "light"
		"heavy":
			return "heavy" if move.hitstop >= 8 or event.get("knockdown", false) or event.get("launch", false) else "medium"
		"skill":
			return "heavy" if move.hitstop >= 7 or event.get("knockdown", false) or event.get("launch", false) or button(move, combat, slot) in ["C", "D"] else "medium"
	return "heavy"

## The element layer for an attack, or "" for none. Normals only get one while awakened
## (plus the few normals whose presentation carries an element key, like Zenitsu's iai).
func element(combat: RefCounted, slot: int, move: Resource) -> String:
	return _element(combat, slot, move, true)

func _element(combat: RefCounted, slot: int, move: Resource, awakened_check: bool) -> String:
	if move == null:
		return ""
	var cfg: Dictionary = bank.character(_character(combat, slot))
	var override: Dictionary = cfg.get("moves", {}).get(str(move.id), {})
	if override.has("element"):
		return override.element
	var base: String = cfg.get("element", "")
	var awakened := awakened_check and _awakened(combat, slot)
	if awakened:
		var list: Array = cfg.get("awakened_elements", [])
		if not list.is_empty():
			base = list[-1]
	if move.kind in ["skill", "super", "max"]:
		return base
	var key: String = move.presentation.sound_key if move.presentation != null else ""
	if key in ELEMENT_KEYS or awakened:
		return base
	return ""

# ----------------------------------------------------------------------------- handlers

func _swing(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var move := _move(combat, event)
	if move != null and move.kind in ["super", "max"]:
		return
	_add(out, "cloth.start", event, _fighter_x(combat, event), 0.0, "", _key(event))

func _strike(out: Array[Dictionary], event: Dictionary, combat: RefCounted, contacts: Dictionary, called: String = "") -> void:
	var move := _move(combat, event)
	var slot := int(event.get("attacker", 0))
	var later: float = bank.mix_value("later_segment_db", -5.0) if int(event.get("segment", 0)) > 0 else 0.0
	var x := _fighter_x(combat, event)
	var base: float = later + (float(bank.mix_value("contact_whoosh_db", -6.0)) if contacts.has(_contact_key(event)) else 0.0)
	var kind_name: String = move.kind if move != null else "light"
	var surface := material(move, combat, slot)
	var whoosh := "whoosh.throw" if surface == "throw" else "whoosh.%s.%s" % [surface, swing_tier(move, combat, slot)]
	var elem := element(combat, slot, move)
	var cfg: Dictionary = bank.character(_character(combat, slot))
	var key: String = move.presentation.sound_key if move != null and move.presentation != null else ""
	var pin := _key(event)
	if bool(cfg.get("iai", false)) and key in ["iai", "thunder"]:
		_add(out, "iai.draw", event, x, later, "", pin)
	if elem.is_empty() or kind_name in ["light", "heavy", "throw"] and not key in ELEMENT_KEYS:
		_add(out, whoosh, event, x, base, "", pin)
		if not elem.is_empty():
			_add(out, "element.%s.cast" % elem, event, x, later + bank.mix_value("awakened_normal_element_db", -9.0), "element", pin)
		return
	var part := called if not called.is_empty() else _cast_part(cfg, move, int(event.get("segment", 0)))
	if part != "cast":
		# Pages that answer replace the flick of the hand that called them: one sound for one
		# action. A line written is a new line each time; the book opens and shuts at full level.
		if part == "write":
			pin = "%s:%d" % [pin, int(event.get("segment", 0))]
		else:
			later = 0.0
	_add(out, "element.%s.%s" % [elem, part], event, x, later + bank.mix_value("element_cast_db", -2.0), "element", pin)
	# The swing only steps back when the element layer actually sounds (Zenitsu's thunder,
	# Nezuko's blood and Inosuke's beast casts have no files yet).
	var under: float = bank.mix_value("whoosh_under_cast_db", -7.0) if bank.has_sound("element.%s.cast" % elem) else 0.0
	if part in ["write", "open", "close"]:
		return
	_add(out, whoosh, event, x, base + under, "", pin)

## The element cue of a strike: "cast", or what the character's rules name for the move
## (`first` and `last` for its first and last strike, `cast` for the ones between).
func _cast_part(cfg: Dictionary, move: Resource, segment: int) -> String:
	var own: Dictionary = cfg.get("moves", {}).get(str(move.id), {})
	if segment <= 0 and own.has("first"):
		return own.first
	if segment >= move.hit_count() - 1 and own.has("last"):
		return own.last
	return own.get("cast", "cast")

func _hit(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var move := _move(combat, event)
	var slot := int(event.get("attacker", 0))
	var x := _x(event, combat)
	var surface := material(move, combat, slot)
	if surface == "throw":
		surface = "fist"
	var tier := hit_tier(move, event, combat, slot)
	var pin := _key(event)
	# One recorded hit per contact: its own boom carries the weight, so no synthetic accents or
	# reaction foley are stacked on top.
	_add(out, "impact.%s.%s" % [surface, tier], event, x, 0.0, "impact", pin)
	# Skills and supers keep a quiet element colour under the impact; normals never do.
	var elem := element(combat, slot, move)
	if not elem.is_empty() and move != null and move.kind in ["skill", "super", "max"]:
		var level: float = float(bank.mix_value("element_hit_db", -8.0)) - (3.0 if tier == "rapid" else 0.0)
		_add(out, "element.%s.hit" % elem, event, x, level, "element", pin)
	if event.get("lethal", false):
		_add(out, "accent.lethal", event, x, 0.0, "lethal")

func _block(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var move := _move(combat, event)
	var slot := int(event.get("attacker", 0))
	var defender := int(event.get("defender", 1 - slot))
	var x := _x(event, combat)
	var guard: String = bank.character(_character(combat, defender)).get("guard", "arm")
	var heavy: bool = move != null and move.kind != "light"
	var later: float = bank.mix_value("later_segment_db", -5.0) if move != null and int(event.get("segment", 0)) < move.hit_count() - 1 and int(event.get("segment", 0)) > 0 else 0.0
	var pin := _key(event)
	# One guard sound by the defender's guard (weapon or arm); a chipped special keeps only a
	# quiet element colour under it.
	_add(out, "guard.%s.%s" % [guard, "heavy" if heavy else "light"], event, x, later, "guard", pin)
	if int(event.get("chip", 0)) > 0:
		var elem := element(combat, slot, move)
		if not elem.is_empty():
			_add(out, "element.%s.hit" % elem, event, x, later + float(bank.mix_value("element_hit_db", -8.0)) - 2.0, "element", pin)

func _land(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var x := _fighter_x(combat, event)
	match str(event.get("kind", "jump")):
		"knockdown": _add(out, "fall.knockdown", event, x)
		"ko": _add(out, "fall.ko", event, x)
		"move": _add(out, "move.land_heavy", event, x)
		_: _add(out, "move.land_heavy" if float(event.get("speed", 0.0)) > 9.0 else "move.land", event, x)

func _recover(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var move := _move(combat, event)
	var slot := int(event.get("attacker", 0))
	if move == null or not bool(bank.character(_character(combat, slot)).get("iai", false)):
		return
	var key: String = move.presentation.sound_key if move.presentation != null else ""
	if key in ["iai", "thunder"]:
		_add(out, "move.sheathe", event, _fighter_x(combat, event))

## 超杀 / MAX超杀: the freeze flash of a super or a MAX.
func _super(out: Array[Dictionary], event: Dictionary, combat: RefCounted) -> void:
	var move := _move(combat, event)
	_add(out, "flash.max" if move != null and move.kind == "max" else "flash.super", event, NAN)

## Result banner, after "K.O." / "Time over" has rung out: "Draw game" for a draw, "Perfect"
## when the winner took no damage this round, otherwise nothing.
func _victory(out: Array[Dictionary], event: Dictionary) -> void:
	if int(event.get("winner", -1)) < 0:
		_add(out, "announce.draw_game", event, NAN)
	elif event.get("perfect", false):
		_add(out, "announce.perfect", event, NAN)

# ----------------------------------------------------------------------------- helpers

func _add(out: Array[Dictionary], kind: String, event: Dictionary, x: float, gain_db: float = 0.0, layer: String = "", key: String = "") -> void:
	out.append({"kind": kind, "gain_db": gain_db, "layer": layer if not layer.is_empty() else kind.get_slice(".", 0),
		"event": str(event.get("type", "")), "slot": int(event.get("attacker", -1)), "x": x, "pitch": 1.0, "key": key})

## Pins a cue's variation to the move, so the same move always plays the same file.
func _key(event: Dictionary) -> String:
	return str(event.get("move", ""))

func _contact_key(event: Dictionary) -> String:
	return "%d:%d:%d" % [int(event.get("attacker", -1)), int(event.get("instance", -1)), int(event.get("segment", 0))]

func _move(combat: RefCounted, event: Dictionary) -> Resource:
	if combat == null or not event.has("move"):
		return null
	return combat.moves.get(event.move)

func _character(combat: RefCounted, slot: int) -> String:
	if combat == null or slot < 0 or slot >= combat.fighters.size():
		return ""
	return str(combat.fighters[slot].character)

func _awakened(combat: RefCounted, slot: int) -> bool:
	if combat == null or slot < 0 or slot >= combat.fighters.size():
		return false
	var f = combat.fighters[slot]
	return bool(f.attack_awakened) or int(f.awakening_ticks) > 0

func _x(event: Dictionary, combat: RefCounted, fallback_slot: int = 0) -> float:
	var position: Variant = event.get("position")
	if position is Vector2:
		return position.x
	return _fighter_x(combat, event, fallback_slot)

func _fighter_x(combat: RefCounted, event: Dictionary, offset: int = 0) -> float:
	var slot := int(event.get("attacker", -1))
	if combat == null or slot < 0 or slot >= combat.fighters.size():
		return NAN
	return float(combat.fighters[(slot + offset) % 2].x)
