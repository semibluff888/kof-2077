extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Selection = preload("res://scripts/ui/selection_controller.gd")
const FONT := 19
## The opponent's token, on the line's middle, and the room after it and around its name.
const TOKEN := 40.0
const TOKEN_MIDDLE := 27.0
const TOKEN_GAP := 10.0
const PART_GAP := 20.0
## The opponent's draw: when the token starts to spin, after the line has come in, and how long it spins.
const DRAW_AT := 0.6
const DRAW := 1.0
var app: Node2D
var font: Font
## 破墨宿命: ink on the blank foot of the paper; 金屏雪月: gold in the black band.
var paper: bool = false
var time: float = 0.0
var _step: int = -1
var _landed: bool = false

func _init() -> void:
	name = "ArcadeNext"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

## Holds the entry back while the screen change covers it (MenuView.reveal()).
func hold_entry(delay: float) -> void:
	time = -delay

func _process(delta: float) -> void:
	time += delta
	_cue_draw()
	queue_redraw()

## The stage the line leads to, and what it says.
func heading() -> String:
	var run: ArcadeRun = app.arcade
	if run == null:
		return ""
	return "下一关 · " + ArcadeRun.stage_name(run.stage + 1)

func detail() -> String:
	var run: ArcadeRun = app.arcade
	if run == null:
		return ""
	if not app._devices_ready():
		return "请连接操作设备"
	if run.stage + 1 >= run.count():
		return ""
	return ArcadeRun.note_of(run.stages[run.stage + 1])

## One on one, the next stage's opponent; in team format "" (the order screen draws the line-up).
func rival() -> String:
	var run: ArcadeRun = app.arcade
	if run == null or run.format != "solo" or run.stage + 1 >= run.count():
		return ""
	return str(run.opponents[run.stage + 1][0])

## The opponent's draw has landed: its name shows.
func drawn() -> bool:
	return time >= DRAW_AT + DRAW

## The face the token shows while it spins.
func _face() -> int:
	return Selection.reel_step(maxf(time - DRAW_AT, 0.0), DRAW, 0)

## The draw's sounds: the roulette's ticks and the lock.
func _cue_draw() -> void:
	if app.sound == null or rival().is_empty():
		return
	if drawn():
		if not _landed:
			_landed = true
			app.sound.ui("ui.lock")
		return
	var step := _face()
	if step != _step:
		if _step >= 0:
			app.sound.ui("ui.roulette")
		_step = step

func _draw() -> void:
	var run: ArcadeRun = app.arcade
	if run == null:
		return
	var enter := Kit.ease_out(clampf((time - 0.3) / 0.35, 0.0, 1.0))
	var left := clampf(run.advance_left / ArcadeRun.ADVANCE, 0.0, 1.0)
	var top := heading()
	var under := detail()
	var ink: Color = Haku.SUMI if paper else Kit.GOLD_HI
	var id := rival()
	var width: float
	var middle := size.x * 0.5
	if id.is_empty():
		var line := top if under.is_empty() else top + "  ·  " + under
		width = Kit.width(font, line, FONT)
		_text(line, middle - width * 0.5, Color(ink, enter))
	else:
		# Laid out for the name it lands on, so nothing moves as it comes in.
		var rival_name: String = app.catalog.characters[id].display_name
		var tail := "" if under.is_empty() else "·  " + under
		var name_width := Kit.width(font, rival_name, FONT)
		width = Kit.width(font, top, FONT) + PART_GAP + TOKEN + TOKEN_GAP + name_width
		if not tail.is_empty():
			width += PART_GAP * 0.5 + Kit.width(font, tail, FONT)
		var x := middle - width * 0.5
		_text(top, x, Color(ink, enter))
		x += Kit.width(font, top, FONT) + PART_GAP
		_draw_rival(id, Vector2(x + TOKEN * 0.5, TOKEN_MIDDLE), enter)
		x += TOKEN + TOKEN_GAP
		_text(rival_name, x, Color(ink, enter * clampf((time - DRAW_AT - DRAW) / 0.2, 0.0, 1.0)))
		if not tail.is_empty():
			_text(tail, x + name_width + PART_GAP * 0.5, Color(ink, enter))
	width = minf(size.x, width + 40.0)
	draw_line(Vector2(middle - width * 0.5, 4), Vector2(middle + width * 0.5, 4), Color(ink, 0.18 * enter), 1.5)
	draw_line(Vector2(middle - width * 0.5 * left, 4), Vector2(middle + width * 0.5 * left, 4), Color(ink, 0.85 * enter), 1.5)

func _text(value: String, x: float, color: Color) -> void:
	Kit.text(self, font, value, Vector2(x, 34), FONT, color, 0 if paper else 3)

## The opponent's token: the faces flick past, slowing, and the opponent's stamps in.
func _draw_rival(id: String, center: Vector2, enter: float) -> void:
	if enter <= 0.0:
		return
	var ids: Array = app.catalog.characters.keys()
	var since := time - DRAW_AT - DRAW
	var shown: String = id if since >= 0.0 else str(ids[_face() % ids.size()])
	var scale := enter
	if since >= 0.0 and since < 0.25:
		scale = lerpf(1.35, 1.0, Kit.ease_out_back(since / 0.25, 2.0))
	var side := Vector2.ONE * TOKEN * scale
	SelectStyle.look().token(self, Rect2(center - side * 0.5, side), SelectStyle.card(shown), true, "picked", Kit.player_color(1))
