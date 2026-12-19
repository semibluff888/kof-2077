extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const NetSignal = preload("res://scripts/ui/net_signal.gd")
const FONT := 13
const DIGITS := 3
const CELL := 7.2
## The baseline's left end (clear of the home screen's logo).
const AT := Vector2(4, 13)
## A little under 60: the count of a steady 60 Hz screen wavers by a frame or two.
const SLOW := 55

var app: Node2D
var system: CanvasLayer
var _shown: Array = []

func _init() -> void:
	name = "Fps"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	# The pages' turns and wipes stand over their layer's other parts (z 5).
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	visible = false

## The number it shows.
func rate() -> int:
	return roundi(Engine.get_frames_per_second())

## Where each digit of `count` stands from the meter's left end (its middle); the last always at the same.
func spots(count: int) -> Array[float]:
	var found: Array[float] = []
	var length := str(count).length()
	for i in range(length):
		found.append(CELL * (DIGITS - length + i + 0.5))
	return found

## Its colour at `count` frames a second, on ink or on 破墨宿命's paper.
static func tone(count: int, paper: bool) -> Color:
	return NetSignal.tint(2 if count < SLOW else NetSignal.BARS, paper)

func _process(_delta: float) -> void:
	visible = app.settings.show_fps
	if not visible:
		return
	# The home screen's bar is ink in 破墨宿命 too.
	var now := [rate(), system.paper() and not system.under_bar()]
	if now != _shown:
		_shown = now
		queue_redraw()

func _draw() -> void:
	if _shown.is_empty():
		return
	var paper: bool = _shown[1]
	var color := tone(_shown[0], paper)
	var font: Font = app.catalog.numeric_font
	var outline := 0 if paper else 3
	var number := str(_shown[0])
	var places := spots(_shown[0])
	for i in range(number.length()):
		Kit.text_aligned(self, font, number[i], AT + Vector2(places[i], 0), FONT, color, 1, outline)
	Kit.text(self, font, "FPS", AT + Vector2(CELL * DIGITS + 3.5, 0), FONT, color, outline)
