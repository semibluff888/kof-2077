extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const HakuLook = preload("res://scripts/ui/styles/hakuboku_look.gd")
var frame := Rect2(40, 108, 776, 470)
var stage: Resource
var previous: Texture2D
var avatars: Array[Texture2D] = []
var teams: Array = []
var accents: Array[Color] = [Kit.P1, Kit.P2]
var display_font: Font
var numeric_font: Font
var time: float = 0.0
var change_time: float = 1.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## Holds the entry slide back `delay` seconds (while a screen transition covers it).
func hold_entry(delay: float) -> void:
	change_time = minf(change_time, 0.0) - delay

func set_stage(next: Resource) -> void:
	if next == stage:
		return
	previous = stage.thumbnail if stage != null else null
	stage = next
	change_time = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	time += delta
	change_time += delta
	queue_redraw()

func _draw() -> void:
	if Haku.active():
		_draw_paper()
		return
	var shape := Kit.chamfer(frame, 22, 5)
	draw_colored_polygon(Kit.chamfer(frame.grow(6), 26, 5), Color(Kit.INK_900, 0.9))
	_draw_picture(shape)
	_draw_foot(Kit.INK_900)
	Kit.frame(self, shape, Kit.GOLD, 1.0, 4.0, 1.6)
	Kit.brackets(self, frame.grow(10), 18, Color(Kit.GOLD_HI, 0.8), 2.0)
	if stage == null:
		return
	var enter := Kit.ease_out(change_time / 0.3)
	var x := frame.position.x + 32 - (1.0 - enter) * 20
	# The name alone, level with the match-up diamonds on the right.
	Kit.text(self, display_font, stage.display_name, Vector2(x, frame.end.y - 42), 56, Color(Kit.PAPER, enter), 6)
	if teams.size() == 2:
		_draw_teams()
	elif avatars.size() == 2:
		var right := frame.end.x - 58
		for slot in [1, 0]:
			var center := Vector2(right - (0 if slot == 1 else 128), frame.end.y - 62)
			var diamond := Kit.diamond_points(center, 40)
			draw_colored_polygon(Kit.diamond_points(center, 44), Color(Kit.INK_900, 0.9))
			if avatars[slot] != null:
				Kit.clipped_texture(self, avatars[slot], diamond, Rect2(center - Vector2(40, 40), Vector2(80, 80)), Kit.cover_region(avatars[slot], Vector2(80, 80), Vector2(0.5, 0.42)), slot == 1)
			draw_polyline(Kit.closed(diamond), Kit.player_color(slot), 2.0, true)
		Kit.text_aligned(self, numeric_font, "VS", Vector2(right - 64, frame.end.y - 52), 30, Kit.GOLD_HI, 1, 5)

## The stage art clipped to `shape`, pushed in slowly, the previous stage fading out under it.
func _draw_picture(shape: PackedVector2Array) -> void:
	var zoom := 1.04 + 0.03 * sin(time * 0.18)
	var focus := Vector2(0.5 + 0.03 * sin(time * 0.11), 0.48)
	var blend := Kit.ease_out(change_time / 0.35)
	if previous != null and blend < 1.0:
		Kit.clipped_texture(self, previous, shape, frame, Kit.cover_region(previous, frame.size, focus, zoom))
	if stage != null and stage.thumbnail != null:
		Kit.clipped_texture(self, stage.thumbnail, shape, frame, Kit.cover_region(stage.thumbnail, frame.size, focus, zoom), false, Color(Color.WHITE, blend))

## Ink rising from the picture's foot, under the name and the match-up.
func _draw_foot(ink: Color) -> void:
	var shade := PackedVector2Array([Vector2(frame.position.x, frame.end.y - 170), Vector2(frame.end.x, frame.end.y - 170), frame.end, Vector2(frame.position.x, frame.end.y)])
	Kit.gradient_fill(self, shade, Color(ink, 0), Color(ink, 0.92))

## 破墨宿命: the print on the page (see the top of this script).
func _draw_paper() -> void:
	draw_colored_polygon(HakuLook.rough(frame.grow(8), 7.0, 2.2), Haku.SUMI)
	var cut := PackedVector2Array([frame.position, Vector2(frame.end.x, frame.position.y), frame.end, Vector2(frame.position.x, frame.end.y)])
	_draw_picture(cut)
	_draw_foot(Haku.SUMI)
	draw_rect(frame.grow(-5), Color(Haku.PAPER, 0.45), false, 1.0)
	if stage == null:
		return
	var enter := Kit.ease_out(change_time / 0.3)
	var x := frame.position.x + 32 - (1.0 - enter) * 20
	Kit.text(self, display_font, stage.display_name, Vector2(x, frame.end.y - 42), 56, Color(Haku.PAPER_HI, enter), 6, Haku.SUMI)
	if teams.size() == 2:
		_draw_teams()
	elif avatars.size() == 2:
		var right := frame.end.x - 58
		for slot in [1, 0]:
			var center := Vector2(right - (0 if slot == 1 else 128), frame.end.y - 62)
			_sticker(Rect2(center - Vector2(38, 38), Vector2(76, 76)), avatars[slot], slot, 3.0)
		Kit.text_aligned(self, numeric_font, "VS", Vector2(right - 64, frame.end.y - 52), 30, Haku.PAPER_HI, 1, 5, Haku.SUMI)

## 破墨宿命: a portrait card as a sticker: a hard shadow, the card, a sumi border and the side's
## colour inside it (P2's mirrored, as in the fight).
func _sticker(rect: Rect2, texture: Texture2D, slot: int, line: float) -> void:
	draw_rect(Rect2(rect.position + Vector2.ONE * (line + 1.0), rect.size), Color(Haku.SUMI, 0.9))
	if texture != null:
		var cut := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		Kit.clipped_texture(self, texture, cut, rect, Kit.cover_region(texture, rect.size, Vector2(0.5, 0.42)), slot == 1)
	draw_rect(rect.grow(-line * 0.5), Haku.SUMI, false, line)
	draw_rect(rect.grow(-line - 1.0), Kit.player_color(slot), false, 1.5)

## Both line-ups as small diamonds (破墨宿命: small stickers), each side's first member outermost,
## VS between them.
func _draw_teams() -> void:
	var right := frame.end.x - 52
	var y := frame.end.y - 62
	for slot in range(2):
		var team: Array = teams[slot]
		for index in range(team.size()):
			var x := right - index * 52 if slot == 1 else right - 304 + index * 52
			var center := Vector2(x, y)
			if Haku.active():
				_sticker(Rect2(center - Vector2(22, 22), Vector2(44, 44)), team[index], slot, 2.0)
				continue
			var diamond := Kit.diamond_points(center, 24)
			draw_colored_polygon(Kit.diamond_points(center, 28), Color(Kit.INK_900, 0.9))
			var texture: Texture2D = team[index]
			if texture != null:
				Kit.clipped_texture(self, texture, diamond, Rect2(center - Vector2(24, 24), Vector2(48, 48)), Kit.cover_region(texture, Vector2(48, 48), Vector2(0.5, 0.42)), slot == 1)
			draw_polyline(Kit.closed(diamond), Kit.player_color(slot), 1.6, true)
	if Haku.active():
		Kit.text_aligned(self, numeric_font, "VS", Vector2(right - 152, y + 10), 26, Haku.PAPER_HI, 1, 5, Haku.SUMI)
	else:
		Kit.text_aligned(self, numeric_font, "VS", Vector2(right - 152, y + 10), 26, Kit.GOLD_HI, 1, 5)
