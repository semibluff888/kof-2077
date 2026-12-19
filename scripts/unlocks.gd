extends RefCounted

## The online matches each locked character takes.
const RULES := {"lucy": 1}
const SECTION := "unlock"
const MATCHES := "online_matches"
## What the showcase says of a teaser: the state, then the line under it.
const TEASER := ["未开放", "敬请期待"]

static func matches(records: ConfigFile) -> int:
	var count: Variant = records.get_value(SECTION, MATCHES, 0)
	return maxi(0, count) if count is int else 0

static func open(records: ConfigFile, id: String) -> bool:
	return matches(records) >= int(RULES.get(id, 0))

## One more online match played to its result; returns the characters it opened.
static func finish_online(records: ConfigFile) -> Array[String]:
	var count := matches(records) + 1
	records.set_value(SECTION, MATCHES, count)
	var opened: Array[String] = []
	for id: String in RULES:
		if int(RULES[id]) == count:
			opened.append(id)
	return opened

## What the showcase says of a character still locked: the state, then what opens it.
static func lines(id: String) -> Array:
	return ["未解锁", "完成 %d 场在线对战后解锁" % int(RULES[id])] if RULES.has(id) else TEASER
