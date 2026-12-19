extends Button
## Select-grid cell: a character avatar, the random cell or a 「敬请期待」 placeholder,
## with per-player cursor frames and lock seals; a character the player has yet to unlock stands
## dark under a padlock (`barred`).
const Kit = preload("res://scripts/ui/kit.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const CELL := Vector2(100, 100)
const PADLOCK := 0.45
## "character", "random" or "empty".
var kind: String = "character"
var portrait: Texture2D
var barred: bool = false
var cursors: Array[int] = []
var locked: Array[bool] = [false, false]
## Team format: the character is in P1's / P2's line-up (that side's seal, without a cursor).
var picked: Array[bool] = [false, false]
var accent := Color("ed526b")
var tag_font: Font
var glyph_font: Font
var label_font: Font
var time: float = 0.0

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = CELL
	set_meta("select_cell", true)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_color_override("font_color", Color.TRANSPARENT)

func _process(delta: float) -> void:
	time += delta
	if kind == "random" or not cursors.is_empty():
		queue_redraw()

## The card's outline in the current look (select_style.gd), grown by `grow` pixels.
func _shape(grow: float = 0.0) -> PackedVector2Array:
	return SelectStyle.look().card_shape(size, grow)

func _draw() -> void:
	var look := SelectStyle.look()
	look.draw_card(self)
	if barred:
		var area := Kit.bounds(_shape())
		look.padlock(self, Vector2(area.get_center().x, area.end.y - 25.0), 15.0, 0.0, PADLOCK)
	var font: Font = tag_font if tag_font != null else get_theme_font("font")
	var pulse := 0.8 + 0.2 * sin(time * 6.0)
	for slot: int in cursors:
		var tint := Kit.player_color(slot)
		var inset := 1.5 + slot * 4.0
		draw_polyline(Kit.closed(_shape(-inset)), Color(tint, pulse if not locked[slot] else 1.0), 3.0, true)
		var chip: Rect2 = look.chip_rect(slot, size)
		draw_colored_polygon(Kit.slant(chip, 4), tint)
		Kit.text_aligned(self, font, "%dP" % [slot + 1], Vector2(chip.get_center().x, chip.end.y - 4), 12, Kit.INK_900, 1)
		if locked[slot] and not picked[slot]:
			_seal(slot)
	for slot in range(2):
		if picked[slot]:
			_seal(slot)

## The side's diamond check seal: P1's top right, P2's bottom left.
func _seal(slot: int) -> void:
	var area := Kit.bounds(_shape(-4.0))
	var seal := Rect2(area.end.x - 22, area.position.y, 22, 22) if slot == 0 else Rect2(area.position.x, area.end.y - 22, 22, 22)
	Kit.diamond(self, seal.get_center(), 11, Kit.INK_900)
	Kit.diamond(self, seal.get_center(), 9.5, Kit.player_color(slot))
	draw_polyline(PackedVector2Array([seal.get_center() + Vector2(-4.5, 0), seal.get_center() + Vector2(-1, 3.5), seal.get_center() + Vector2(5, -3.5)]), Kit.INK_900, 2.2, true)
