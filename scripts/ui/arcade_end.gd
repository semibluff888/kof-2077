extends "res://scripts/ui/result_screen.gd"
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const TrialBoard = preload("res://scripts/ui/trial_board.gd")
## Where the figures stand: the middle of what the board leaves free, and the teammates' distance.
const STAND := Vector2(330, 196)
var run: ArcadeRun

func _init() -> void:
	super()
	name = "ArcadeEnd"

## `front` stands in front (the last member who fought), `line_up` behind.
func setup_run(visuals: RefCounted, look_name: String, ended: ArcadeRun, front: String, line_up: Array[String],
		stage_art: Texture2D) -> void:
	run = ended
	setup(visuals, look_name, 0, front, line_up, "", stage_art)

func _name() -> String:
	return "通关" if run.cleared else "止步" + ArcadeRun.stage_name(run.stage)

## The run's score in the line's place: in 破墨宿命 under the big words, in 金屏雪月 beside the plate.
func _quote() -> String:
	if run.score.is_empty():
		return ""
	if not run.cleared:
		return TrialBoard.brief(run.score)
	# 通关 stands over it already.
	return TrialBoard.spent(run.score) + (" · 完美胜利%d回合" % run.perfects if run.perfects > 0 else "")

func _chip(canvas: Control, at: Vector2) -> float:
	var chip := _plate(canvas, Rect2(at, Vector2(0, 30)), "无尽试炼", Kit.player_color(0), Kit.INK_900)
	if run.record:
		chip = _plate(canvas, Rect2(chip.end.x + 10, at.y, 0, 30), "新纪录", Kit.CRIMSON, Kit.PAPER)
	return chip.end.x + CHIP_GAP

## A slanted plate as wide as `label`, from `place`'s corner; returns its rect.
func _plate(canvas: Control, place: Rect2, label: String, fill: Color, ink: Color) -> Rect2:
	var plate := Rect2(place.position, Vector2(Kit.width(catalog.title_font, label, 17) + 28, place.size.y))
	canvas.draw_colored_polygon(Kit.slant(plate, 8), fill)
	Kit.text_aligned(canvas, catalog.title_font, label, Vector2(plate.get_center().x, plate.end.y - 8), 17, ink, 1)
	return plate

func _stand() -> Vector2:
	return STAND

## The brush face's 1 is a bare slant: 第11关 read as 第ll关 in it.
func _typed() -> bool:
	return not run.cleared

func _name_room() -> float:
	return TrialBoard.CARD.position.x - 70.0

func _front_paint(paint: Dictionary) -> Dictionary:
	if not run.cleared:
		paint.merge({"ink": 0.66, "paper": Kit.PAPER} if look == "hakuboku" else {"grade": 0.56, "rim": 0.8}, true)
	return paint

## 胜 on a cleared run only, in both looks beside 通关, before the board.
func _mark(path: String, _height: float, _at: Vector2, _align: int = 0) -> TextureRect:
	return super(path, 142, Vector2(650, 506), 2) if run.cleared else null
