extends Button
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Corner = preload("res://scripts/ui/system_corner.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
## The back icon's chevron tip, this far left of its centre, and its label's size.
const ICON_CHEVRON := 6.0
const ICON_CAPTION := 15
var accent := Color("d02b3f")
var primary: bool = false
var main_action: bool = false
var shu_focus: bool = false
var selected: bool = false
var hover_amount: float = 0.0
var arrow: bool = false
var back: bool = false
var icon_back: bool = false
## Icon-only previous and next page controls share the back button's round plate.
var page_direction: int = 0
var list_row: bool = false
## Keycap shown after battle footer labels (for example Esc).
var hotkey: String = ""
## Tab variant draws an underline instead of a plate.
var tab: bool = false
## Keycap variant for key-binding buttons.
var keycap: bool = false
var battle_style: bool = false
var text_only: bool = false
var intro_delay: float = 0.0
var intro_time: float = 0.0
## Off on the select and stage screens, whose grid and stage column hold the focus themselves.
var follows_mouse: bool = true
## 破墨宿命: the button sits on a dark ground (the select screen) rather than on paper: light
## text at rest.
var on_ink: bool = false
## 破墨宿命's menu lists: a row's plate reaches this far past the row, left and right.
const ROW_REACH := 7.0
## A back button's chevron tip, at rest (it steps 4 px left when lit).
const CHEVRON_AT := 22.0
## A hovered tab's rail glow stops this far in from its ends.
const PAD_HOVER := 18.0
const BAND_MARGIN := [3.0, 4.0, 12.0, 4.0]
const BAND_SLANT := 8.0
const BAND_DEEP := Color(0.745, 0.125, 0.204, 0.88)
const BAND_KNEE := 0.72
## A back button's label starts at least this far in, clear of its chevron.
const BACK_ROOM := 46.0
## 破墨宿命: the narrowest key-binding cap.
const KEY_MIN := 92.0

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)

func _gui_input(event: InputEvent) -> void:
	if follows_mouse:
		Kit.follow_mouse(self, event)

## Lit by the mouse itself only when the mouse does not bring the focus along (nor while the player
## types in the chat, which keeps the focus).
func _mouse_lit() -> bool:
	return is_hovered() and (focus_mode == Control.FOCUS_NONE or not follows_mouse or Kit.typing_on(self))

func _process(delta: float) -> void:
	var goal := 1.0 if not disabled and (_mouse_lit() or has_focus() or selected or (toggle_mode and button_pressed)) else 0.0
	var previous := hover_amount
	hover_amount = move_toward(hover_amount, goal, delta * 8.0)
	var entering := intro_time < intro_delay + 0.3
	intro_time += delta
	if entering or not is_equal_approx(previous, hover_amount):
		queue_redraw()

func _intro() -> float:
	return Kit.ease_out((intro_time - intro_delay) / 0.2)

func _font() -> Font:
	return get_theme_font("font")

func _draw() -> void:
	if icon_back or page_direction != 0:
		_draw_navigation_icon()
	elif battle_style:
		_draw_battle()
	elif keycap:
		if Haku.active():
			_draw_keycap_paper()
		else:
			_draw_keycap()
	elif tab:
		_draw_tab()
	elif Haku.active():
		_draw_plate()
	else:
		_draw_menu()

func _draw_menu() -> void:
	var w := size.x
	var h := size.y
	var enter := _intro()
	var shift := Vector2(-18.0 * (1.0 - enter) + (1.0 if is_pressed() else 0.0), 1.0 if is_pressed() else 0.0)
	var active := hover_amount
	var plate := Kit.chamfer(Rect2(shift, size), minf(10.0, h * 0.24), 6)
	if primary:
		var top := Kit.CRIMSON.lerp(Color("e8445a"), active * 0.6)
		Kit.gradient_fill(self, plate, Color(top, enter), Color(Kit.CRIMSON_DEEP, enter))
		Kit.frame(self, plate, Kit.GOLD.lerp(Kit.GOLD_HI, active), enter, 3.0, 1.4)
	else:
		Kit.gradient_fill(self, plate, Color(Kit.INK_700, 0.72 * enter), Color(Kit.INK_900, 0.82 * enter))
		if active > 0.0:
			_draw_band(shift, Kit.ease_out(active), enter)
		draw_polyline(Kit.closed(plate), Color(Kit.GOLD, (0.22 + active * 0.56) * enter), 1.0, true)
	if disabled:
		draw_colored_polygon(plate, Color(Kit.INK_900, 0.55))
	var font := _font()
	var font_size := get_theme_font_size("font_size")
	var rest := Kit.VERMILION if main_action else Kit.PAPER_DIM
	var paper := rest.lerp(Kit.PAPER, maxf(active, 0.75 if primary else 0.0))
	if disabled:
		paper = Color("6c7280")
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var text_width := Kit.width(font, text, font_size)
	var tx := (w - text_width) * 0.5
	if back:
		# Centred like any other label, but never into the chevron.
		tx = maxf(tx, BACK_ROOM)
	Kit.text(self, font, text, Vector2(tx, baseline) + shift, font_size, Color(paper, enter), 3)
	var tint := Color(Kit.GOLD_HI, (0.35 + active * 0.65) * enter)
	if arrow:
		_chevrons(Vector2(w - 22 + active * 4, h * 0.5) + shift, 1.0, tint)
	if back:
		_chevrons(Vector2(22 - active * 4, h * 0.5) + shift, -1.0, tint)
	if (has_focus() or _mouse_lit()) and not disabled:
		Kit.brackets(self, Rect2(shift + Vector2(-3, -3), size + Vector2(6, 6)), 8.0, Color(Kit.GOLD_HI, enter * active), 1.5)

## 圣典彩绘 (haku_plate.gd): the focus brings up the enamel plate, a primary button always has it, with
## a gold line round it while lit; at rest there is the ivory cartouche (in a menu list nothing).
func _draw_plate() -> void:
	var enter := _intro()
	var press := 1.0 if is_pressed() else 0.0
	draw_set_transform(Vector2(-18.0 * (1.0 - enter) + press, press))
	var lit := 0.0 if disabled else Kit.ease_out(hover_amount)
	var font := _font()
	var font_size := get_theme_font_size("font_size")
	var text_width := Kit.width(font, text, font_size)
	var baseline := (size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var tx := (size.x - text_width) * 0.5
	if back:
		tx = maxf(tx, BACK_ROOM)
	var rect := plate_rect()
	var kind := "primary" if primary or shu_focus else "focus"
	var ink: Color
	if primary:
		Plate.plate(self, rect, kind, 1.0, enter * (0.45 if disabled else 1.0))
		Plate.halo(self, rect, lit, enter)
		ink = Plate.text_color(kind)
	else:
		if not list_row:
			Plate.rest(self, rect, (1.0 - lit) * enter, on_ink)
		Plate.plate(self, rect, kind, lit, enter)
		var rest: Color = (Haku.SHU_HI if on_ink else Haku.SHU) if main_action else (Haku.TEXT_ON_INK if on_ink else Haku.SUMI)
		ink = rest.lerp(Plate.text_color(kind), lit)
	if disabled:
		ink.a *= 0.4
	var plated_outline := 2 if (primary or lit > 0.35) else 0
	Kit.text(self, font, text, Vector2(tx, baseline), font_size, Color(ink, ink.a * enter), plated_outline, Color("0b0d1c", 0.68 * (1.0 if primary else lit)))
	if back:
		var hook: Color = Haku.SHU_HI if on_ink else Haku.SHU
		_chevrons(Vector2(CHEVRON_AT - lit * 4, size.y * 0.5), -1.0, Color(hook.lerp(Plate.text_color(kind), lit), enter))
	draw_set_transform(Vector2.ZERO)

## Where 破墨宿命's plate lies: the button itself, or in a menu list a little round the row.
func plate_rect() -> Rect2:
	var bounds := Rect2(Vector2.ZERO, size)
	return bounds.grow_individual(ROW_REACH, 1.0, ROW_REACH, 1.0) if list_row else bounds

## The chevrons nudge in the direction of travel. Only Back has a caption.
func _draw_navigation_icon() -> void:
	var enter := _intro()
	var lit := 0.0 if disabled else Kit.ease_out(hover_amount)
	var shift := Vector2(-10.0 * (1.0 - enter) + (1.0 if is_pressed() else 0.0), 1.0 if is_pressed() else 0.0)
	var center := size * 0.5 + shift
	var paper := Haku.active() and not on_ink
	var alpha := enter * (0.4 if disabled else 1.0)
	var tone := Corner.disc(self, center, size.x * 0.5 - 1.5, lit, paper, alpha)
	if page_direction != 0:
		_chevrons(center + Vector2(page_direction * (ICON_CHEVRON + lit * 2.0), 0), page_direction, tone)
		return
	var tip := center + Vector2(-ICON_CHEVRON - lit * 2.0, 0)
	draw_polyline(PackedVector2Array([tip + Vector2(6, -6), tip, tip + Vector2(6, 6)]), tone, 2.2, true)
	draw_polyline(PackedVector2Array([tip + Vector2(13, -6), tip + Vector2(7, 0), tip + Vector2(13, 6)]), Color(tone, tone.a * 0.55), 2.2, true)
	if lit <= 0.01 or text.is_empty():
		return
	var font := _font()
	var label_size := ICON_CAPTION
	var width := Kit.width(font, text, label_size) + 24.0
	var plate := Rect2(center.x - width * 0.5, size.y + 6.0, width, 26.0)
	plate.position.x = maxf(plate.position.x, 8.0 - position.x)
	var baseline := plate.position.y + (plate.size.y + font.get_ascent(label_size) - font.get_descent(label_size)) * 0.5
	if paper:
		draw_colored_polygon(Kit.chamfer(plate, 5), Color(Haku.PAPER_HI, 0.96 * lit))
		draw_polyline(Kit.closed(Kit.chamfer(plate, 5)), Color(Haku.SUMI, 0.55 * lit), 1.0, true)
		Kit.text_aligned(self, font, text, Vector2(plate.get_center().x, baseline), label_size, Color(Haku.SUMI, lit), 1)
	else:
		draw_colored_polygon(Kit.chamfer(plate, 5), Color(Kit.INK_900, 0.9 * lit))
		draw_polyline(Kit.closed(Kit.chamfer(plate, 5)), Color(Kit.GOLD, 0.55 * lit), 1.0, true)
		Kit.text_aligned(self, font, text, Vector2(plate.get_center().x, baseline), label_size, Color(Kit.GOLD_HI, lit), 1, 2)

## The lacquer band's outline at full length, from the plate's top-left: a square left end, the
## bottom edge stopping BAND_SLANT short of the right end.
func band_points() -> PackedVector2Array:
	var x := float(BAND_MARGIN[0])
	var y := float(BAND_MARGIN[1])
	var right := size.x - float(BAND_MARGIN[2])
	var bottom := size.y - float(BAND_MARGIN[3])
	return PackedVector2Array([Vector2(x, y), Vector2(right, y), Vector2(right - BAND_SLANT, bottom), Vector2(x, bottom)])

## The band wiped in to `reach` of its length from the left; its colour runs from crimson to
## BAND_DEEP at BAND_KNEE of its length, then fades out.
func _draw_band(shift: Vector2, reach: float, enter: float) -> void:
	var outline := band_points()
	var left := outline[0].x
	var length := outline[1].x - left
	var top := outline[0].y + shift.y
	var bottom := outline[3].y + shift.y
	var along := func(x: float) -> float: return shift.x + left + (x - left) * reach
	var knee := left + length * BAND_KNEE
	var corner := outline[2].x
	var points := PackedVector2Array([Vector2(along.call(left), top), Vector2(along.call(knee), top),
		Vector2(along.call(knee), bottom), Vector2(along.call(left), bottom)])
	var start := _band_color(0.0, enter)
	var deep := _band_color(BAND_KNEE, enter)
	draw_polygon(points, PackedColorArray([start, deep, deep, start]))
	points = PackedVector2Array([Vector2(along.call(knee), top), Vector2(along.call(outline[1].x), top),
		Vector2(along.call(corner), bottom), Vector2(along.call(knee), bottom)])
	draw_polygon(points, PackedColorArray([deep, _band_color(1.0, enter), _band_color((corner - left) / length, enter), deep]))

func _band_color(t: float, enter: float) -> Color:
	var near := Color(Kit.CRIMSON, 0.95)
	var far := Color(Kit.CRIMSON, 0.1)
	var color := near.lerp(BAND_DEEP, t / BAND_KNEE) if t <= BAND_KNEE else BAND_DEEP.lerp(far, (t - BAND_KNEE) / (1.0 - BAND_KNEE))
	return Color(color, color.a * enter)

## The double chevron with its tip at `at`, pointing right (1) or left (-1); the trailing one fainter.
func _chevrons(at: Vector2, direction: float, tint: Color) -> void:
	var d := direction
	draw_polyline(PackedVector2Array([at + Vector2(-6 * d, -6), at, at + Vector2(-6 * d, 6)]), tint, 2.0, true)
	draw_polyline(PackedVector2Array([at + Vector2(-13 * d, -6), at + Vector2(-7 * d, 0), at + Vector2(-13 * d, 6)]), Color(tint, tint.a * 0.45), 2.0, true)

## A page tab is only its label: the TabStrip under the row draws the rail and the light of the open
## tab. The open label is bright, the others dim until hovered; focus adds the gold corner brackets
## the settings rows use.
func _draw_tab() -> void:
	var w := size.x
	var h := size.y
	var enter := _intro()
	var active := maxf(hover_amount, 1.0 if selected else 0.0)
	var font := _font()
	var font_size := get_theme_font_size("font_size")
	var text_width := Kit.width(font, text, font_size)
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	if Haku.active():
		if on_ink:
			# 圣典彩绘 top bar tabs: champagne-gold oval hover halo & champagne-gold active label.
			if not selected and hover_amount > 0.01:
				var pill_rect := Rect2(2.0, 2.0, w - 4.0, h - 4.0)
				var pill := Plate.rounded(pill_rect, pill_rect.size.y * 0.5, 8)
				draw_colored_polygon(pill, Color(Plate.GOLD, 0.16 * hover_amount * enter))
				draw_polyline(Kit.closed(pill), Color(Plate.GOLD, 0.48 * hover_amount * enter), 1.1, true)
			var tone := Plate.GOLD_HI if selected else Color("ebe3d2", 0.76).lerp(Color("fffaf0"), hover_amount)
			Kit.text(self, font, text, Vector2((w - text_width) * 0.5, baseline), font_size, Color(tone, tone.a * enter))
			return
		# Sub-page tabs on paper stay unchanged: open tab in full sumi, others faint ink.
		var tone := Haku.SUMI if selected else Haku.SUMI_DIM.lerp(Haku.SUMI, hover_amount)
		Kit.text(self, font, text, Vector2((w - text_width) * 0.5, baseline), font_size, Color(tone, enter))
		return
	var ink := Color(Kit.PAPER_DIM, 0.72).lerp(Kit.PAPER, active)
	if not selected and hover_amount > 0.01:
		draw_line(Vector2(PAD_HOVER, h + 3), Vector2(w - PAD_HOVER, h + 3), Color(Kit.GOLD_HI, 0.6 * hover_amount * enter), 1.5, true)
	Kit.text(self, font, text, Vector2((w - text_width) * 0.5, baseline), font_size, Color(ink, ink.a * enter), 4 if selected else 3)
	if has_focus():
		Kit.brackets(self, Rect2(-2, -1, w + 4, h + 2), 7.0, Color(Kit.GOLD_HI, enter), 1.5)

func _draw_keycap() -> void:
	var w := size.x
	var h := size.y
	var active := hover_amount
	var face := Kit.chamfer(Rect2(Vector2.ZERO, size), 5)
	var listening := selected
	Kit.gradient_fill(self, face, Kit.CRIMSON if listening else Kit.INK_600.lightened(0.08 + active * 0.08), Kit.CRIMSON_DEEP if listening else Kit.INK_900)
	draw_polyline(Kit.closed(face), Kit.GOLD_HI if listening or has_focus() else Color(Kit.GOLD, 0.35 + active * 0.4), 1.4 if has_focus() else 1.0, true)
	draw_line(Vector2(5, h - 1.5), Vector2(w - 5, h - 1.5), Color(Kit.INK_900, 0.9), 3.0, true)
	var font := _font()
	var font_size := get_theme_font_size("font_size")
	var label := text
	font_size = Kit.fitted(font, label, font_size, w - 16)
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5 - 1
	Kit.text_aligned(self, font, label, Vector2(w * 0.5, baseline), font_size, Kit.GOLD_HI if listening else Kit.PAPER, 1, 3)

## 破墨宿命's key-binding cap: a key as wide as its label (KEY_MIN at least), centred in the
## button, which keeps its whole rect for the mouse: a pale face on the paper page, its rim
## vermilion with focus, the whole cap vermilion while it waits for a key.
func _draw_keycap_paper() -> void:
	var h := size.y
	var listening := selected
	var focused := has_focus()
	var font := _font()
	var font_size := Kit.fitted(font, text, get_theme_font_size("font_size"), size.x - 16)
	var w := minf(maxf(Kit.width(font, text, font_size) + 32.0, KEY_MIN), size.x)
	if w < 2.0 or h < 2.0:
		return
	var x := (size.x - w) * 0.5
	var face := Kit.chamfer(Rect2(x, 0, w, h), 5)
	draw_colored_polygon(face, Haku.SHU if listening else Haku.PAPER_HI.lerp(Color.WHITE, hover_amount * 0.35))
	var rim := Haku.SHU_DEEP if listening else (Haku.SHU if focused else Color(Haku.SUMI, 0.4 + 0.25 * hover_amount))
	draw_polyline(Kit.closed(face), rim, 1.6 if focused else 1.0, true)
	draw_line(Vector2(x + 5, h - 1.5), Vector2(x + w - 5, h - 1.5), Color(Haku.SHU_DEEP if listening else Haku.SUMI, 0.6), 2.0, true)
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5 - 1
	Kit.text_aligned(self, font, text, Vector2(size.x * 0.5, baseline), font_size, Haku.PAPER_HI if listening else Haku.SUMI, 1)

func _draw_battle() -> void:
	var w := size.x
	var h := size.y
	var active := maxf(hover_amount, 0.65 if primary else 0.0)
	var color := Kit.GOLD if primary or (toggle_mode and button_pressed) else Kit.PAPER
	if text_only:
		color = Kit.PAPER if active > 0.1 else Color("c4ccd1")
	if disabled:
		color = Color("7b858e")
	elif is_pressed() and not toggle_mode:
		color = color.darkened(0.15)
	var font := _font()
	var font_size := get_theme_font_size("font_size")
	var text_width := Kit.width(font, text, font_size)
	var cap := 0.0
	if not hotkey.is_empty():
		cap = maxf(h - 8, Kit.width(font, hotkey, int((h - 8) * 0.56)) + (h - 8) * 0.6) + 8
	var tx := (w - text_width - cap) * 0.5
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	if not text_only:
		draw_line(Vector2(0, h - 1), Vector2(w - 8, h - 1), Color(Kit.GOLD, 0.22 + active * 0.45), 1, true)
		if active > 0.01:
			draw_line(Vector2(0, 9), Vector2(0, h - 11), Color(Kit.GOLD, active), 2, true)
		if has_focus() and not disabled:
			draw_line(Vector2(0, h - 1), Vector2(w - 8, h - 1), Kit.GOLD, 2, true)
	Kit.text(self, font, text, Vector2(tx, baseline), font_size, color, 3)
	if not hotkey.is_empty():
		Kit.keycap(self, font, hotkey, Vector2(tx + text_width + 8, h * 0.5), h - 8, active > 0.5)
	if text_only and active > 0.01:
		draw_line(Vector2(tx, h - 2), Vector2(tx + text_width, h - 2), Color(Kit.GOLD, active), 1, true)
	if arrow:
		var at := Vector2(w - 25 + hover_amount * 2, h * 0.5)
		draw_line(at - Vector2(12, 0), at, Kit.GOLD, 1, true)
		draw_polyline(PackedVector2Array([at + Vector2(-4, -4), at, at + Vector2(-4, 4)]), Kit.GOLD, 1, true)
	if toggle_mode:
		var at := Vector2(w - 18, h * 0.5)
		draw_arc(at, 6, 0, TAU, 24, Color(Kit.GOLD, 0.8), 1, true)
		if button_pressed:
			draw_circle(at, 3, Kit.GOLD, true, -1, true)
