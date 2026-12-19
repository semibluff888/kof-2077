extends RefCounted
const LADDER := "res://resources/arcade/ladder.json"
const LIVES := 3
const STAGES := 20
## Seconds a won stage's result screen stays before the next stage (a confirm press skips it).
const ADVANCE := 4.0
const TICKS_PER_SECOND := 60
## The line-ups' size (main.TEAM_SIZE).
const TEAM_SIZE := 3
const FORMATS := ["team", "solo"]
## The records file's sections: the run under way, and trial_<format>, each format's best score.
const SAVED := "trial_run"
const BEST := "trial_"

var revision: int = 0
var format: String = "team"
## The player's picks, in pick order, and the order the last stage was fought in (team format).
var picks: Array[String] = []
var order: Array[String] = []
## Each stage's opponents and arena (stage id), and the ladder's entries.
var opponents: Array = []
var arenas: Array[String] = []
var stages: Array = []
## The stage being fought (0-based).
var stage: int = 0
var rng := RandomNumberGenerator.new()
## Read back from the file, and not on this game's ladder any more (fits()).
var playable: bool = true
## The run has a line-up (its first match started): a way back from here leaves it waiting.
var begun: bool = false
## The stage's fight is under way: leaving it now costs a life.
var fighting: bool = false
var repick: bool = false
## How many stages' opponents the player has met (meet()).
var met: int = 0
## The run is being played (false while it waits on the home screen).
var running: bool = true
## The last stage is won.
var cleared: bool = false
## Seconds left on a won stage's result screen (-1: none running).
var advance_left: float = -1.0
var losses: int = 0
## Ticks fought (pauses do not count), and what they were when the fight under way began.
var ticks: int = 0
var _ticks_before: int = 0
var perfects: int = 0
var _perfects_before: int = 0
## {"stages", "retries", "ticks"} as the last cleared stage left them; empty before the first.
var score: Dictionary = {}
## The score beat the player's best in this format (store()).
var record: bool = false

func _init() -> void:
	var data := ladder()
	stages = data.get("stages", [])
	revision = int(data.get("revision", 0))
	rng.randomize()

static func ladder() -> Dictionary:
	var file := FileAccess.open(LADDER, FileAccess.READ)
	if file == null:
		push_error("ARCADE: %s did not open" % LADDER)
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}

## The run starts on the player's `line_up` in `match_format`: the opponents and the arenas of every
## stage are drawn now from `roster` and `stage_ids` (the final stage's arena is the ladder's).
func begin(match_format: String, line_up: Array, roster: Array, stage_ids: Array) -> void:
	format = match_format
	picks.assign(line_up)
	order.assign(line_up)
	stage = 0
	cleared = false
	fighting = false
	repick = false
	met = 0
	advance_left = -1.0
	var size := TEAM_SIZE if format == "team" else 1
	opponents.clear()
	var bag: Array = []
	for n in range(count()):
		opponents.append(_draw_line_up(bag, roster, size, opponents.back() if n > 0 else []))
	var final: String = str(ladder().get("final_stage", ""))
	var pool: Array = stage_ids.filter(func(id: String) -> bool: return id != final)
	arenas.clear()
	bag = []
	for n in range(count()):
		if n == count() - 1 and final in stage_ids:
			arenas.append(final)
		else:
			arenas.append(_take(bag, pool if not pool.is_empty() else stage_ids, arenas.slice(-1)))

## `size` different members of `roster`, from a bag everyone comes out of once before anyone comes
## again; never the line-up just fought: its last member is another when the rest are the same.
func _draw_line_up(bag: Array, roster: Array, size: int, previous: Array) -> Array:
	var line_up: Array = []
	for n in range(mini(size, roster.size())):
		var again := n == size - 1 and line_up.all(func(id: String) -> bool: return id in previous)
		line_up.append(_take(bag, roster, line_up + (previous if again else [])))
	return line_up

## The next of `bag` that is not in `avoid`, the bag filled up from `pool` in a new order when it has
## none left to give.
func _take(bag: Array, pool: Array, avoid: Array) -> Variant:
	for attempt in range(2):
		for i in range(bag.size()):
			if not bag[i] in avoid:
				return bag.pop_at(i)
		var fresh := pool.duplicate()
		while not fresh.is_empty():
			bag.append(fresh.pop_at(rng.randi_range(0, fresh.size() - 1)))
	return bag.pop_front()

## 重新选人 after a lost stage: the run goes on with `line_up`.
func change(line_up: Array) -> void:
	picks.assign(line_up)
	order.assign(line_up)

## Whether the stage's opponents are new to the player, who has met them from now on: their roll
## plays once (the select screen's for stage 1, then the order screen's), not again on a retry.
func meet() -> bool:
	var fresh := stage >= met
	met = maxi(met, stage + 1)
	return fresh

func count() -> int:
	return stages.size()

## The stage being fought: its line-up, arena, AI level, the opponents' head start, the player's
## handicap and its line.
func opponent() -> Array:
	return opponents[stage] if stage < opponents.size() else []

func arena() -> String:
	return arenas[stage] if stage < arenas.size() else ""

func entry() -> Dictionary:
	return stages[stage] if stage < stages.size() else {}

func level() -> float:
	return float(entry().get("level", 1))

func boosts() -> Dictionary:
	var value: Variant = entry().get("boosts", {})
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}

func handicap() -> Dictionary:
	return {"hp": int(entry().hp)} if entry().has("hp") else {}

func note() -> String:
	return note_of(entry())

## What stands against the player on a stage beyond the AI: the opponents' head start, then the
## player's own health ("" on the plain stages).
static func note_of(entry: Dictionary) -> String:
	var told := PackedStringArray()
	if not str(entry.get("note", "")).is_empty():
		told.append(str(entry.note))
	if int(entry.get("hp", 1000)) < 1000:
		told.append("我方体力%d%%" % roundi(int(entry.hp) / 10.0))
	return " · ".join(told)

func final() -> bool:
	return stage >= count() - 1

func lives() -> int:
	return maxi(0, LIVES - losses)

## 剩余挑战次数 as the screens tell it: the tries left once this stage is lost, so a fight under way
## counts as lost already.
func tries_left() -> int:
	return maxi(0, lives() - (1 if fighting else 0))

func over() -> bool:
	return cleared or losses >= LIVES

## The stage as the screens name it: 第1关 … 第20关.
static func stage_name(index: int) -> String:
	return "第%d关" % (index + 1)

# --- A stage's fight --------------------------------------------------------------------------

func start_fight() -> void:
	begun = true
	fighting = true
	repick = false
	_ticks_before = ticks
	_perfects_before = perfects

## A match of the run is over (`won`: by the player). A won stage starts the result screen's count
## to the next one; the last one clears the run, and the last life lost ends it (no count then).
func finish(won: bool) -> void:
	fighting = false
	advance_left = -1.0
	if not won:
		losses += 1
		repick = true
		return
	score = {"stages": stage + 1, "retries": losses, "ticks": ticks}
	cleared = final()
	if not cleared:
		advance_left = ADVANCE

## The game was closed on the fight under way: the stage is lost.
func forfeit() -> void:
	if fighting:
		finish(false)

## A ladder match breaks into the fight under way: the stage will start over as if it never had.
func recall() -> void:
	if fighting:
		fighting = false
		ticks = _ticks_before
		perfects = _perfects_before

## The next stage, after a won one.
func next() -> void:
	advance_left = -1.0
	stage = mini(stage + 1, count() - 1)

## The player leaves for the home screen: the run waits there, at the next stage when this
## one was won (its result was counting down), with the line-up it has.
func set_aside() -> void:
	if advance_left >= 0.0:
		next()
	repick = false
	running = false

# --- Kept in the records file -------------------------------------------------------------------

func save(records: ConfigFile) -> void:
	records.set_value(SAVED, "run", {"revision": revision, "format": format, "picks": Array(picks), "order": Array(order),
		"opponents": opponents.duplicate(true), "arenas": Array(arenas), "losses": losses, "ticks": ticks,
		# A won stage's result screen closed with the game goes on at the next stage.
		"stage": stage + 1 if advance_left >= 0.0 else stage,
		"fighting": fighting, "perfects": perfects, "score": score.duplicate(), "met": met})

static func forget(records: ConfigFile) -> void:
	if records.has_section(SAVED):
		records.erase_section(SAVED)

## The run the file holds, waiting, or null when it holds none that can be read.
static func saved(records: ConfigFile) -> RefCounted:
	var data: Variant = records.get_value(SAVED, "run", "")
	if not data is Dictionary:
		return null
	for key: String in ["revision", "stage", "losses", "ticks", "perfects"]:
		if not data.get(key) is int or data[key] < 0:
			return null
	for key: String in ["picks", "order", "opponents", "arenas"]:
		if not data.get(key) is Array:
			return null
	if not data.get("format") in FORMATS or not data.get("fighting") is bool or not data.get("score") is Dictionary:
		return null
	if not data.score.is_empty() and not valid_score(data.score):
		return null
	var run: RefCounted = load("res://scripts/arcade_run.gd").new()
	for key: String in ["format", "stage", "losses", "ticks", "perfects", "fighting", "score"]:
		run.set(key, data[key])
	run.playable = int(data.revision) == run.revision
	run.revision = int(data.revision)
	run.met = int(data.met) if data.get("met") is int else run.stage
	for id: Variant in data.picks + data.order + data.arenas:
		if not id is String:
			return null
	run.picks.assign(data.picks)
	run.order.assign(data.order)
	run.arenas.assign(data.arenas)
	run.opponents = data.opponents
	run.begun = true
	run.running = false
	return run

## A saved run can go on: its ladder is the game's, and everyone and every place in it still is too.
func fits(roster: Array, stage_ids: Array) -> bool:
	var size := TEAM_SIZE if format == "team" else 1
	var line_ups := [picks, order] + opponents
	return playable and stage < count() and opponents.size() == count() and arenas.size() == count() \
		and arenas.all(func(id: String) -> bool: return id in stage_ids) \
		and line_ups.all(func(ids: Variant) -> bool:
			return ids is Array and ids.size() == size and ids.all(func(id: Variant) -> bool: return id in roster))

static func valid_score(value: Variant) -> bool:
	return value is Dictionary and ["stages", "retries", "ticks"].all(func(key: String) -> bool: return value.get(key) is int) \
		and value.stages >= 1 and value.retries >= 0 and value.retries < LIVES and value.ticks > 0

## Whether score `a` ranks above `b`: more stages, then fewer retries, then less time.
static func better(a: Dictionary, b: Dictionary) -> bool:
	if a.stages != b.stages:
		return a.stages > b.stages
	if a.retries != b.retries:
		return a.retries < b.retries
	return a.ticks < b.ticks

## The run is over: its score goes into `records` when it is the format's best on this ladder. A best
## that no server has heard of says so ("sent" is empty, see main.send_trials()).
func store(records: ConfigFile) -> void:
	record = false
	if score.is_empty():
		return
	var known := best(records, format)
	if not known.is_empty() and known.revision > revision:
		return
	record = known.is_empty() or known.revision < revision or better(score, known)
	if record:
		for key: String in ["stages", "retries", "ticks"]:
			records.set_value(BEST + format, key, int(score[key]))
		records.set_value(BEST + format, "revision", revision)
		records.set_value(BEST + format, "sent", "")

static func best(records: ConfigFile, match_format: String) -> Dictionary:
	var found := {}
	for key: String in ["stages", "retries", "ticks", "revision"]:
		found[key] = records.get_value(BEST + match_format, key, "")
		if not found[key] is int:
			return {}
	found["sent"] = str(records.get_value(BEST + match_format, "sent", ""))
	return found if valid_score(found) else {}

## 12:34 (minutes and seconds; hours add to the minutes).
static func clock(fought: int) -> String:
	var whole := maxi(0, fought / TICKS_PER_SECOND)
	return "%d:%02d" % [whole / 60, whole % 60]
