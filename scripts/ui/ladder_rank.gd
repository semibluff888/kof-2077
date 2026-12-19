extends Control
const Art = preload("res://scripts/ui/rank_art.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const FADE := 0.35
## Between the rank's name and the points, in the text's size.
const SPACE := 0.36

var slot: int = 0
## main.ladder_ratings(); without it nothing shows.
var source: Callable
var font: Font
var number: Font
var font_size: int = 14
## On 破墨宿命's paper: the rank's deep shade, no outline.
var paper: bool = false
## Set over the figures on paper (the order screen's reveal): the text gets a paper edge.
var edged: bool = false
## 0..1, how far it has come in.
var shown: float = 0.0
## The points (below 0: 未定级), null until they are known.
var rating: Variant = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func setup(for_slot: int, ratings: Callable, title_font: Font, numeric_font: Font, text_size: int, on_paper: bool = false) -> void:
	slot = for_slot
	source = ratings
	font = title_font
	number = numeric_font
	font_size = text_size
	paper = on_paper
	_take()
	# Already known (the screen after the one that told them): there from the start.
	shown = 0.0 if rating == null else 1.0

func _process(delta: float) -> void:
	_take()
	shown = move_toward(shown, 0.0 if rating == null else 1.0, delta / FADE)

func _take() -> void:
	var told: Array = source.call() if source.is_valid() else []
	var now: Variant = null if told.is_empty() else told[slot]
	if now != rating:
		rating = now
		queue_redraw()

## How far it has come in, eased (what its neighbours move by).
func entered() -> float:
	return Kit.ease_out(shown)

func _tier() -> int:
	return Art.tier(int(rating)) if int(rating) >= 0 else -1

func rank_name() -> String:
	return Art.title({"rating": rating, "games": 1 if int(rating) >= 0 else 0})

func _points() -> String:
	return str(rating) if int(rating) >= 0 else ""

func _crest() -> float:
	return font_size * 0.8

## Its whole width (0 while unknown).
func wide() -> float:
	if rating == null:
		return 0.0
	var points := _points()
	return _crest() * Art.WINGS * 2.0 + font_size * 0.4 + Kit.width(font, rank_name(), font_size) \
		+ (0.0 if points.is_empty() else font_size * SPACE + Kit.width(number, points, font_size + 2))

func outline_width(width: int) -> int:
	return width if edged or not paper else 0

func outline_color() -> Color:
	return Color(Kit.PAPER if paper else Kit.INK_900, 0.9)

func _draw() -> void:
	if rating == null:
		return
	var tone := Art.tint(_tier(), paper)
	var outline := outline_width(4)
	var radius := _crest()
	var x := 0.0 if slot == 0 else -wide()
	Art.crest(self, Vector2(x + radius * Art.WINGS, -font_size * 0.36), radius, _tier())
	x += radius * Art.WINGS * 2.0 + font_size * 0.4
	Kit.text(self, font, rank_name(), Vector2(x, 0), font_size, tone, outline, outline_color())
	x += Kit.width(font, rank_name(), font_size) + font_size * SPACE
	Kit.text(self, number, _points(), Vector2(x, 0), font_size + 2, tone, outline, outline_color())
