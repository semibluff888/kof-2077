extends "res://scripts/ui/figure_scene.gd"
const ART := "res://art/ui/result/"
const FOOT := 684.0
const BUTTON_HEIGHT := 48.0
const BUTTON_WIDTHS := [180.0, 152.0, 152.0]
const LAYOUT := {
	"hakuboku": {"gap": 24.0, "fonts": [24, 18]},
	"kinbyobu": {"gap": 10.0, "fonts": [22, 16]},
}
const INK_BROWN := Color("3a2a20")
## The winner's tag: its size at least, and the room before what stands beside it.
const CHIP := Vector2(68, 30)
const CHIP_GAP := 16.0
## How far the tallest fighter's head stays from the top of the screen, at least.
const HEADROOM := 24.0
## The longest the big name runs (a nickname has up to twelve characters).
const NAME_WIDTH := 620.0
## A lost match's line: the fighter's name in the brush face or the nickname in the title face, and
## the 胜 after it.
const LOST_BRUSH := 52
const LOST_TYPE := 42
const LOST_MARK := 30
const LOST_GAP := 16.0

var look: String = "kinbyobu"
var slot: int = 0
var winner: String = ""
var mates: Array[String] = []
## "2 : 1" in a solo match; empty in a team match (the line-up says it all).
var score: String = ""
## The winner's side as the other screens tag it: P1, P2 or AI.
var tag: String = "P1"
var winner_name: String = ""
## This machine's player lost, to the AI or online to the other player (main.lost_to()).
var lost: bool = false
## Where 金屏雪月's score ends: before the system icons (system_corner.gd).
const SCORE_RIGHT := 1094.0
var stage: Texture2D

func _init() -> void:
	super()
	name = "ResultScreen"

## What a result screen in `look_name` for `ids` (the winning side) loads, so main.gd can warm
## it through the finale: the victory art and the look's own images (no 胜 for a `beaten` player).
static func asset_paths(visuals: RefCounted, look_name: String, ids: Array, beaten: bool = false) -> PackedStringArray:
	var paths := figure_paths(visuals, ids)
	if look_name == "hakuboku":
		paths.append(ART + "ink-slash.png")
	if not beaten:
		paths.append(ART + ("victory-ink.png" if look_name == "hakuboku" else "victory-gold.png"))
	return paths

## Where `count` buttons stand in `look_name`: the row centred on the screen, whatever their number.
static func row(look_name: String, count: int) -> Array[Rect2]:
	var gap: float = LAYOUT[look_name].gap
	var total := gap * (count - 1)
	for i in range(count):
		total += BUTTON_WIDTHS[i]
	var places: Array[Rect2] = []
	var x := 640.0 - total * 0.5
	for i in range(count):
		places.append(Rect2(x, FOOT - BUTTON_HEIGHT * 0.5, BUTTON_WIDTHS[i], BUTTON_HEIGHT))
		x += BUTTON_WIDTHS[i] + gap
	return places

func setup(visuals: RefCounted, look_name: String, winning_slot: int, winner_id: String, line_up: Array[String],
		match_score: String, stage_art: Texture2D) -> void:
	catalog = visuals
	look = look_name if LAYOUT.has(look_name) else "kinbyobu"
	slot = winning_slot
	winner = winner_id
	mates = line_up
	score = match_score
	stage = stage_art
	if look == "hakuboku":
		_build_ink()
	else:
		_build_night()
	_apply()

# --- Pieces ------------------------------------------------------------------------------

## The winner's tag in the side's colour; returns where what stands beside it starts.
func _chip(canvas: Control, at: Vector2) -> float:
	var chip := Rect2(at, Vector2(maxf(CHIP.x, ceilf(Kit.width(catalog.numeric_font, tag, 18)) + 32.0), CHIP.y))
	Kit.side_tag(canvas, catalog.numeric_font, chip, tag, slot, 18)
	return chip.end.x + CHIP_GAP

func _name() -> String:
	return catalog.characters[winner].display_name

## What the big letters say: online the player who won, offline the fighter (also online when the
## other side gave no nickname).
func headline() -> String:
	return winner_name if not winner_name.is_empty() else _name()

func _name_size(brush: int, type: int) -> int:
	if lost:
		brush = LOST_BRUSH
		type = LOST_TYPE
	return Kit.fitted(_name_font(), headline(), type if _typed() else brush, _name_room())

## The name at `at`, `drawn` px high, and once lost the small 胜 after it.
func _draw_name(canvas: Control, at: Vector2, drawn: int, ink: Color, mark_ink: Color, outline_color: Color) -> void:
	var outline := 6 if lost else 8
	Kit.text(canvas, _name_font(), headline(), at, drawn, ink, outline, outline_color)
	if lost:
		at.x += Kit.width(_name_font(), headline(), drawn) + LOST_GAP
		Kit.text(canvas, catalog.title_font, "胜", at, LOST_MARK, mark_ink, outline, outline_color)

## The big letters are in the title face, not the brush.
func _typed() -> bool:
	return not winner_name.is_empty()

func _name_room() -> float:
	return NAME_WIDTH

## Where the winner stands, and how far its teammates do to either side. 破墨宿命's stand right of the
## big 胜; without it they come back toward the middle.
func _stand() -> Vector2:
	return Vector2(785 if lost else 830, 318) if look == "hakuboku" else Vector2(640, 372)

## How the winner is painted (result_figure.gdshader).
func _front_paint(paint: Dictionary) -> Dictionary:
	return paint

## The big 胜, or null on a page without one.
func _mark(path: String, height: float, at: Vector2, align: int = 0) -> TextureRect:
	if lost:
		return null
	var mark := _image(path, height, at, align)
	mark.name = "Mark"
	return mark

func _name_font() -> Font:
	return catalog.title_font if _typed() else catalog.display_font

## Where the tag's top stands over a name `drawn` px high on the baseline `line`.
func _chip_top(line: float, drawn: int) -> float:
	return roundf(line - drawn * 0.86 - CHIP.y - 14.0)

## The fighter's line; none under a player's nickname, where it would read as the player's.
func _quote() -> String:
	var line: String = catalog.characters[winner].win_quote
	return "" if line.is_empty() or not winner_name.is_empty() else "「%s」" % line

# --- 破墨宿命 ------------------------------------------------------------------------------

const SLASH_X := 96.0
const SLASH_TILT := 8.0
const SLASH_PIVOT := Vector2(1604, 130)
const BLANK_FROM := 520.0
const BLANK_TO := 656.0
## The name's baseline with the line under it, and alone.
const NAME_LINE := 590.0
const NAME_ALONE := 618.0

## The sheet's aged corners: how far AGED tints it at (u, v) of the screen.
const AGED := Color("8a6f45")
func _aged(u: float, v: float) -> float:
	var dx := (u - 0.55) * 1.6
	var dy := (v - 0.5) * 1.2
	return 0.3 * smoothstep(0.35, 1.1, sqrt(dx * dx + dy * dy))

func _build_ink() -> void:
	_painter(func(canvas: Control):
		canvas.draw_rect(Rect2(Vector2.ZERO, size), Kit.PAPER)
		Kit.shade(canvas, Rect2(Vector2.ZERO, size), AGED, _aged, 16, 10))
	var tint := _image(ART + "ink-slash.png", 800, Vector2(328 + SLASH_X, -52))
	tint.modulate = Color(accent(winner).darkened(0.1), 0.55)
	_brushed(tint, Vector2(1, -0.55), 0.06, 0.36)
	var slash := _image(ART + "ink-slash.png", 800, Vector2(300 + SLASH_X, -30))
	slash.modulate = Color(1, 1, 1, 0.94)
	_brushed(slash, Vector2(1, -0.55), 0.0, 0.34)
	for node: Control in [tint, slash]:
		node.pivot_offset = SLASH_PIVOT - node.position
		node.rotation = deg_to_rad(-SLASH_TILT)
	var center := _stand().x
	var sides := [-1.0, 1.0]
	for i in range(mates.size()):
		var side: float = sides[i]
		var mate := _figure(mates[i], Vector2(center + side * _stand().y, 790), 700, i == 1, {"ink": 0.74, "paper": Kit.PAPER})
		if mate != null:
			_fade_in(mate, 0.16, 0.42, Vector2(side * 36.0, 0))
	var halo := _glow(Vector2(center, 400), Vector2(300, 420), Color(Kit.PAPER, 0.9), false)
	_fade_in(halo, 0.06, 0.4)
	var front := _figure(winner, Vector2(center, 862), 862 - HEADROOM, false,
		_front_paint({"rim": 0.9, "rim_color": Kit.PAPER, "rim_width": 0.003, "rim_dir": Vector2(-1, -0.4)}))
	if front != null:
		_fade_in(front, 0.06, 0.46, Vector2(56, 0))
	_painter(func(canvas: Control):
		var foot := Rect2(0, BLANK_FROM, size.x, size.y - BLANK_FROM)
		var blank := func(v: float) -> float: return smoothstep(0.0, (BLANK_TO - BLANK_FROM) / foot.size.y, v)
		Kit.shade(canvas, foot, Kit.PAPER, func(_u: float, v: float) -> float: return blank.call(v), 1, 24)
		Kit.shade(canvas, foot, AGED, func(u: float, v: float) -> float:
			return blank.call(v) * _aged(u, lerpf(BLANK_FROM / size.y, 1.0, v)), 16, 24))
	var mark := _mark(ART + "victory-ink.png", 262, Vector2(30, 34))
	if mark != null:
		_brushed(mark, Vector2(1, 0.25), 0.14, 0.5)
	var words := _painter(func(canvas: Control):
		var quote := _quote()
		var line := NAME_ALONE if quote.is_empty() else NAME_LINE
		var drawn := _name_size(70, 66)
		var top := _chip_top(line, drawn)
		var beside := _chip(canvas, Vector2(52, top))
		if not score.is_empty():
			Kit.text(canvas, catalog.title_font, score, Vector2(beside, top + 25), 26, Kit.INK_900, 6, Kit.PAPER)
		_draw_name(canvas, Vector2(50 if lost else 46, line), drawn, Kit.INK_900, Kit.INK_900, Color(Kit.PAPER, 0.9))
		# 「 stands at the right of its cell, so a line that opens with it starts further left.
		Kit.text(canvas, catalog.title_font, quote, Vector2(42 if quote.begins_with("「") else 50, line + 38), 20, INK_BROWN, 6, Color(Kit.PAPER, 0.9)))
	_fade_in(words, 0.34, 0.34, Vector2(0, 12))

# --- 金屏雪月 ------------------------------------------------------------------------------

func _build_night() -> void:
	_painter(func(canvas: Control): canvas.draw_rect(Rect2(Vector2.ZERO, size), Kit.INK_900))
	_stage_backdrop(stage, accent(winner))
	var light := _glow(Vector2(_stand().x, 330), Vector2(560, 420), Color(accent(winner), 0.35 if lost else 0.7), true)
	_fade_in(light, 0.1, 0.6)
	# Behind the figures: what the icons, the score and 天梯匹配's points stand on along the top.
	_painter(func(canvas: Control):
		Kit.shade(canvas, Rect2(0, 0, 1280, 190), Kit.INK_900, func(u: float, v: float) -> float:
			return (0.5 + 0.3 * smoothstep(0.2, 0.5, absf(u - 0.5))) * (1.0 - smoothstep(0.0, 1.0, v)), 16, 12))
	var sides := [-1.0, 1.0]
	for i in range(mates.size()):
		var side: float = sides[i]
		var mate := _figure(mates[i], Vector2(_stand().x + side * _stand().y, 880), 790, i == 1,
			{"grade": 0.8, "rim": 0.0, "rim_color": accent(mates[i]).lerp(Color.WHITE, 0.2), "rim_width": 0.007, "rim_dir": Vector2(-side * 0.6, -1)})
		if mate != null:
			_fade_in(mate, 0.18, 0.4, Vector2(side * 40.0, 0))
			var paint: ShaderMaterial = mate.material
			_motion(0.3, 0.6, func(t: float): paint.set_shader_parameter("rim", 1.9 * Kit.ease_out(t)))
	var front := _figure(winner, Vector2(_stand().x, 918), 918 - HEADROOM, false,
		_front_paint({"rim": 1.2, "rim_color": accent(winner).lerp(Color.WHITE, 0.45), "rim_width": 0.0035, "rim_dir": Vector2(0.2, -1)}))
	if front != null:
		_fade_in(front, 0.04, 0.46, Vector2(0, 28))
	# The foot: darker under the name first, then all of it ink for the buttons.
	_painter(func(canvas: Control):
		Kit.shade(canvas, Rect2(0, 400, 1280, 320), Kit.INK_900, func(u: float, v: float) -> float:
			var under_name := 0.7 * smoothstep(0.0, 0.72, v) * (1.0 - 0.6 * smoothstep(0.3, 0.8, u))
			return maxf(under_name, 0.97 * smoothstep(0.42, 0.88, v)), 16, 24))
	var title := _painter(func(canvas: Control):
		_draw_name(canvas, Vector2(58 if lost else 54, 626), _name_size(112, 82), Kit.PAPER, Kit.GOLD, Color(Kit.INK_900, 0.9)))
	_fade_in(title, 0.3, 0.44, Vector2(-56, 0))
	var line := _painter(func(canvas: Control):
		# Beside the fighter's line where it always stood; down by smaller words (the title face's, a lost match's).
		var top: float = _chip_top(626, _name_size(112, 82)) if _typed() or lost else 470.0
		var beside := _chip(canvas, Vector2(58, top))
		Kit.text(canvas, catalog.title_font, _quote(), Vector2(beside, top + 24), 21, Kit.GOLD_HI, 6))
	_fade_in(line, 0.44, 0.3)
	if not score.is_empty():
		# Before the system icons (system_corner.gd), on their line.
		_painter(func(canvas: Control):
			Kit.text_aligned(canvas, catalog.numeric_font, score, Vector2(SCORE_RIGHT, 45), 24, Kit.GOLD_HI, 2, 3))
	var mark := _mark(ART + "victory-gold.png", 170, Vector2(1250, 462), 2)
	if mark == null:
		return
	mark.pivot_offset = mark.size * 0.5
	_motion(0.5, 0.38, func(t: float):
		mark.modulate.a = Kit.ease_out(t * 1.6)
		mark.scale = Vector2.ONE * lerpf(1.35, 1.0, Kit.ease_out_back(t, 1.4)))
