extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
var title: String = ""
var chip: String = ""
var steps: PackedStringArray = PackedStringArray()
var step: int = -1
## Drawn in ink for a paper screen (破墨宿命's order page): the title in sumi, the trail in ink.
var ink: bool = false
var display_font: Font
var title_font: Font
var numeric_font: Font
var time: float = 0.0
## The news' reach along this line (Notices.reach()): the steps under it fade out while it is up.
var news := Callable()
var _reach := Vector2.ZERO
## The right edge of the step trail and the mode chip: left of the system layer's icons
## (system_corner.gd), which take the top-right corner.
const RIGHT := 1094.0
## Where the title starts: after the back icon (menu_view.BACK_ICON, 40 to 78) and a gap; and where
## the rule under it starts, level with the icon's left edge.
const TITLE_X := 94.0
const RULE_X := 40.0
## A title as long as a room's name may be is set smaller, to end before the news in the middle.
const TITLE_SIZE := 50
const TITLE_MOST := 400.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 96)

## Holds the entry slide back `delay` seconds (while a screen transition covers it).
func hold_entry(delay: float) -> void:
	time = -delay

func _process(delta: float) -> void:
	if time < 0.6:
		time += delta
		queue_redraw()
	if not steps.is_empty() and news.is_valid():
		var reach: Vector2 = news.call()
		if reach != _reach:
			_reach = reach
			queue_redraw()

## How much of a step starting at `x` shows past the news.
func _clear(x: float) -> float:
	return 1.0 - _reach.y if x < _reach.x else 1.0

func _draw() -> void:
	var enter := Kit.ease_out(time / 0.32)
	var shift := -22.0 * (1.0 - enter)
	var title_size := Kit.fitted(display_font, title, TITLE_SIZE, TITLE_MOST)
	var title_width := Kit.width(display_font, title, title_size)
	var at := Vector2(TITLE_X + shift, 82.0 - (TITLE_SIZE - title_size) * 0.15)
	if ink and Haku.active():
		Kit.text(self, display_font, title, at, title_size, Color(Haku.SUMI, enter))
	elif ink:
		Kit.text(self, display_font, title, at, title_size, Color(Kit.INK_900, enter))
	else:
		Kit.text(self, display_font, title, at, title_size, Color(Kit.PAPER, enter), 6)
	if not (ink and Haku.active()):
		var reach := TITLE_X - RULE_X + title_width + 220.0
		Kit.rule_out(self, Vector2(RULE_X, 93), Vector2(RULE_X + reach * enter, 93), Color(Kit.GOLD_LO if ink else Kit.GOLD, 0.85), 1.5)
	if not steps.is_empty():
		var x := RIGHT
		for i in range(steps.size() - 1, -1, -1):
			var label: String = steps[i]
			var w := Kit.width(title_font, label, 15)
			var shown := enter * _clear(x - w - 25)
			var done := i < step
			var current := i == step
			var color: Color = Kit.GOLD_HI if current else (Kit.PAPER_DIM if done else Color(Kit.MUTED, 0.6))
			if ink:
				color = Kit.CRIMSON_DEEP if current else (Color(Kit.INK_700, 0.9) if done else Color(Kit.INK_700, 0.45))
			Kit.text(self, title_font, label, Vector2(x - w, 50), 15, Color(color, shown * color.a), 0 if ink else 3)
			var badge := Vector2(x - w - 16, 45)
			Kit.diamond(self, badge, 9, Color(Kit.CRIMSON if current else Kit.INK_600, shown))
			Kit.diamond(self, badge, 9, Color(Kit.GOLD if current or done else Color(Kit.GOLD, 0.35), shown), false, 1.2)
			Kit.text_aligned(self, numeric_font, str(i + 1), badge + Vector2(0, 4.5), 12, Color(Kit.PAPER, shown), 1)
			x = badge.x - 22
			if i > 0:
				# The link goes with the step before it.
				shown = enter * _clear(x - 59 - Kit.width(title_font, steps[i - 1], 15))
				Kit.rule(self, Vector2(x - 26, 45), Vector2(x + 4, 45), Color(Kit.GOLD, 0.6 * shown))
				x -= 34
	if not chip.is_empty():
		var w := Kit.width(title_font, chip, 14) + 28
		var plate := Rect2(RIGHT - w, 64, w, 24)
		draw_colored_polygon(Kit.slant(plate, 8), Color(Kit.CRIMSON_DEEP, 0.9 * enter))
		draw_polyline(Kit.closed(Kit.slant(plate, 8)), Color(Kit.GOLD, 0.7 * enter), 1.0, true)
		Kit.text_aligned(self, title_font, chip, Vector2(plate.get_center().x, plate.end.y - 7), 14, Color(Kit.GOLD_HI, enter), 1)
