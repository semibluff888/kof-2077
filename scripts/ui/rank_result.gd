extends Control
const Art = preload("res://scripts/ui/rank_art.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Ranked = preload("res://scripts/net/ranked_client.gd")
## 破墨宿命's block ends at the screens' right margin, its points on the winner's name's baseline,
## clear above 天梯匹配's status bar; 金屏雪月's line starts under the winner's name and stops short of
## the news in the middle (notices.gd).
const BLOCK := Rect2(924, 556, 316, 84)
const LINE := Rect2(54, 0, 400, 54)

## Seconds: the block coming in once settled, when the count starts and how long it runs, and the
## crest's pop at a promotion.
const FADE := 0.3
const COUNT_AT := 0.9
const COUNT := 0.8
const POP := 0.6
## The same two have fought the day's counted matches of a room.
const DONE_TODAY := "今日天梯计分场次已用完"

var app: Node
var game: Dictionary
var _notice := ""
var paper: bool
## Seconds since it was settled and in sight, and since the promotion landed (-1: not yet).
var shown := 0.0
var popped := -1.0
## Negative while the screen change covers it.
var _time := 0.0

func setup(owner: Node, on_paper: bool, notice: String = "") -> void:
	app = owner
	_notice = notice
	game = app.ranked.last_game if notice.is_empty() else {}
	paper = on_paper
	var place := BLOCK if paper else LINE
	position = place.position
	size = place.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

## Waits for the screen change (MenuView.reveal()).
func hold_entry(delay: float) -> void:
	_time = -delay

func _process(delta: float) -> void:
	_time += delta
	if _time >= 0.0 and settled():
		shown += delta
		if popped >= 0.0:
			popped += delta
		elif promoted() and points() >= int(Art.THRESHOLDS[Art.tier(int(_result().after))]):
			popped = 0.0
		if shown > COUNT_AT + COUNT + POP + 0.2:
			set_process(false)
	queue_redraw()

func _result() -> Dictionary:
	return game.get("result", {})

func settled() -> bool:
	return str(_result().get("state", "")) == "settled"

func promoted() -> bool:
	return settled() and Art.tier(int(_result().after)) > Art.tier(int(_result().before))

## The points as they stand in the count now.
func points() -> int:
	var t := Kit.ease_out(clampf((shown - COUNT_AT) / COUNT, 0.0, 1.0))
	return roundi(lerpf(float(_result().before), float(_result().after), t))

## What it says while there are no points to show.
func waiting() -> String:
	if not _notice.is_empty():
		return _notice
	if Ranked.unheard(game):
		return ""
	match str(_result().get("state", "")):
		"":
			return "战绩同步中…"
		"void":
			return "本场无效"
		"unranked":
			return DONE_TODAY if _result().get("reason") == "limit" else "本场不计天梯分"
	return "战绩待确认"

func _draw() -> void:
	if _time < 0.0:
		return
	var enter := Kit.ease_out(clampf(_time / FADE, 0.0, 1.0))
	if not settled() and waiting().is_empty():
		return
	if paper:
		_mist(enter)
	if not settled():
		var dim := Haku.SUMI_SOFT if paper else Kit.PAPER_DIM
		var at := Vector2(size.x, 62) if paper else Vector2(0, 34)
		Kit.text_aligned(self, app.catalog.title_font, waiting(), at, 17, Color(dim, enter), 2 if paper else 0)
		return
	var alpha := Kit.ease_out(clampf(shown / FADE, 0.0, 1.0))
	if paper:
		_draw_block(alpha)
	else:
		_draw_line(alpha)

func _draw_block(alpha: float) -> void:
	var now := points()
	var rank := Art.tier(now)
	var left := 82.0
	_crest(Vector2(34, 42), 31.0, rank, alpha)
	Kit.text(self, app.catalog.title_font, _heading(rank), Vector2(left, 18), 18, Color(Haku.SUMI, alpha))
	_score(Vector2(left, 62), 42, 26, now, Haku.SUMI, alpha)
	Kit.text_aligned(self, app.catalog.title_font, _ahead(rank, now), Vector2(size.x, 18), 14, Color(Haku.SUMI_SOFT, alpha), 2)
	Art.progress(self, Rect2(left, 76, size.x - left, 4), now, rank, true)

func _draw_line(alpha: float) -> void:
	var now := points()
	var rank := Art.tier(now)
	_crest(Vector2(23, 27), 18.0, rank, alpha)
	var x := 56.0
	var heading := _heading(rank)
	Kit.text(self, app.catalog.title_font, heading, Vector2(x, 34), 17, Color(Kit.PAPER, alpha))
	x += Kit.width(app.catalog.title_font, heading, 17) + 16.0
	_score(Vector2(x, 38), 32, 21, now, Kit.PAPER, alpha)
	Kit.text_aligned(self, app.catalog.title_font, _ahead(rank, now), Vector2(size.x, 34), 14, Color(Kit.PAPER_DIM, alpha), 2)
	Art.progress(self, Rect2(0, 50, size.x, 3), now, rank, false)

func _heading(rank: int) -> String:
	return ("段位晋升 · " if popped >= 0.0 else "你 · ") + str(Art.NAMES[rank])

## How far the next rank is ("" at the top one).
func _ahead(rank: int, now: int) -> String:
	if rank >= Art.NAMES.size() - 1:
		return ""
	return "距%s %d 分" % [Art.NAMES[rank + 1], maxi(0, int(Art.THRESHOLDS[rank + 1]) - now)]

## The points at `at` (their baseline) and the change after them.
func _score(at: Vector2, points_size: int, change_size: int, now: int, ink: Color, alpha: float) -> void:
	var number: Font = app.catalog.numeric_font
	var change := int(_result().after) - int(_result().before)
	Kit.text(self, number, str(now), at, points_size, Color(ink, alpha))
	at.x += Kit.width(number, str(now), points_size) + points_size * 0.34
	Kit.text(self, number, "%+d" % change, at, change_size, Color(Art.tint(3 if change >= 0 else 5, paper), alpha))

## The crest, a size larger with a burst of gold as the promotion lands.
func _crest(at: Vector2, radius: float, rank: int, alpha: float) -> void:
	if popped >= 0.0 and popped < POP:
		var t := popped / POP
		Kit.glow(self, at, radius * 2.4, Color(Kit.GOLD_HI, 0.9 * (1.0 - t)), 12)
		radius *= lerpf(1.5, 1.0, Kit.ease_out_back(minf(t * 1.6, 1.0), 1.8))
	if alpha > 0.5:
		Art.crest(self, at, radius, rank)

## 破墨宿命: the paper's blank foot reaches a little higher behind the block, with no edge of its own.
func _mist(amount: float) -> void:
	var area := Rect2(-120, -64, size.x + 160, size.y + 80)
	Kit.shade(self, area, Kit.PAPER, func(u: float, v: float) -> float:
		return 0.9 * amount * smoothstep(0.0, 0.4, u) * smoothstep(0.0, 0.6, v) * (1.0 - smoothstep(0.66, 1.0, v)), 12, 16)
