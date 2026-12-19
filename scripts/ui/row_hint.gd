extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const FONT := 15
const GAP := 26.0
const HEIGHT := 26.0
var text: String = ""
var font: Font
## Over the row, and how far in the tag is.
var hovered: bool = false
var light: float = 0.0
var _left: float = 0.0

## Laid on `row` for `control`, the row's value: where that takes the mouse its coming and going is
## listened to, and where it does not (a rule the guest only sees) this takes it.
func lay(row: Control, control: Control, value: String, face: Font) -> void:
	name = str(control.name) + "_hint"
	text = value
	font = face
	position = row.position
	size = row.size
	focus_mode = Control.FOCUS_NONE
	_left = 36.0 + Kit.width(row.font, row.text, row.font_size) + GAP
	var over: Control = self if control.mouse_filter == Control.MOUSE_FILTER_IGNORE else control
	mouse_filter = Control.MOUSE_FILTER_PASS if over == self else Control.MOUSE_FILTER_IGNORE
	over.mouse_entered.connect(func() -> void: hovered = true)
	over.mouse_exited.connect(func() -> void: hovered = false)

## The tag on the row.
func tag_rect() -> Rect2:
	return Rect2(_left, (size.y - HEIGHT) * 0.5, Kit.width(font, text, FONT) + 24.0, HEIGHT)

func _process(delta: float) -> void:
	var before := light
	light = move_toward(light, 1.0 if hovered else 0.0, delta * 8.0)
	if light != before:
		queue_redraw()

func _draw() -> void:
	var plate := tag_rect()
	Kit.tag(self, font, text, plate.get_center().x, plate.position.y, Kit.ease_out(light), FONT)
