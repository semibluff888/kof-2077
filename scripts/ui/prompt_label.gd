extends Label
const PromptBar = preload("res://scripts/ui/prompt_bar.gd")
const Kit = preload("res://scripts/ui/kit.gd")
var alignment: int = 1
## The hint text's colour (ink on a paper screen; dark text is drawn without an outline).
var color: Color = Kit.PAPER_DIM

func _ready() -> void:
	clip_text = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for state in ["font_color", "font_shadow_color", "font_outline_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)

func _draw() -> void:
	if not text.is_empty():
		# Dark text stands on paper: paper keycaps too.
		PromptBar.paint(self, Rect2(Vector2.ZERO, size), text, get_theme_font("font"), color, alignment, color.get_luminance() < 0.4)
