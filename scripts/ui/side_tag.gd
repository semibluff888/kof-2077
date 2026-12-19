extends BaseButton
const Kit = preload("res://scripts/ui/kit.gd")
const FONT_SIZE := 16
var slot: int = 0
var font: Font
var text: String = "":
	set(value):
		text = value
		queue_redraw()
## Counts up from the moment the tag may show (a screen change holds it back).
var shown_time: float = 0.0

func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func hold_entry(delay: float) -> void:
	shown_time = -delay

func _process(delta: float) -> void:
	if shown_time < 0.3:
		shown_time += delta
		queue_redraw()

func _draw() -> void:
	var enter := Kit.ease_out(clampf(shown_time / 0.25, 0.0, 1.0))
	Kit.side_tag(self, font, Rect2(Vector2.ZERO, size), text, slot, FONT_SIZE, enter, 0.35 if is_hovered() else 0.0)
