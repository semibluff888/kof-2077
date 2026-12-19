extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const TabStrip = preload("res://scripts/ui/tab_strip.gd")
const Nameplate = preload("res://scripts/ui/nameplate.gd")
const OnlineCounts = preload("res://scripts/ui/online_counts.gd")
const Corner = preload("res://scripts/ui/system_corner.gd")
const HAKU_BAR = preload("res://art/ui/hakuboku/topbar.png")
const TABS := [["solo", "单机"], ["online", "在线"], ["help", "帮助"], ["settings", "设置"], ["leaderboard", "排行榜"]]
const HEIGHT := 64.0
const MIDDLE := 32.0
## Each look's logo: its texture, its left edge, its width (the height follows) and how far under
## the bar's middle its own middle stands.
const LOGOS := {
	"kinbyobu": ["res://art/ui/title-logo-kinbyobu.png", 43.0, 188.0, 1.0],
	"hakuboku": ["res://art/ui/title-logo-kinbyobu.png", 43.0, 188.0, 1.0],
}
const STRIP := Vector2(242, 12)
const FONT := 22
## A tab is as wide as its label and this much more.
const TAB_PAD := 40.0
## The nameplate's right edge, and the plates of 更多游戏 and the exit.
const PLATE_RIGHT := 1146.0
const SITE := Rect2(1161, 15, 34, 34)
const QUIT := Rect2(1205, 15, 34, 34)

var menu: Control
var app: Node2D
var strip: TabStrip
var nameplate: Nameplate
var counts: OnlineCounts
var site: Mark
var quit: Mark
var over_poster := false
## The poster under it is pale (HomeScreen.POSTERS).
var over_pale := false

func build(owner: Control, open: String, poster: bool = false, pale: bool = false) -> void:
	menu = owner
	app = menu.app
	over_poster = poster
	over_pale = pale
	name = "HomeBar"
	size = Vector2(1280, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	menu.add_child(self)
	var host: Control = menu._host
	menu._host = self
	var placed: Array = LOGOS[SelectStyle.current]
	var mark: Texture2D = load(placed[0])
	var high: float = float(placed[2]) * mark.get_height() / mark.get_width()
	var logo: TextureRect = menu.texture(mark, Rect2(placed[1], MIDDLE - high * 0.5 + float(placed[3]), placed[2], high))
	logo.name = "HomeLogo"
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	strip = TabStrip.new()
	strip.name = "HomeTabs"
	strip.menu = menu
	strip.turn = app.turn_home
	strip.font = menu.catalog.body_font
	strip.on_ink = true
	strip.rail = HEIGHT - STRIP.y
	strip.position = STRIP
	add_child(strip)
	var x := STRIP.x + TabStrip.PROMPT
	for entry: Array in TABS:
		var wide := ceilf(Kit.width(menu.catalog.title_font, entry[1], FONT) + TAB_PAD)
		var tab: Button = menu.button("tab_" + str(entry[0]), entry[1], Rect2(x, STRIP.y, wide, TabStrip.HEIGHT),
			app.open_home_tab.bind(entry[0]), false, false, FONT)
		tab.tab = true
		tab.on_ink = true
		tab.focus_mode = Control.FOCUS_NONE
		# The bar is there at once: it does not enter again with each page.
		tab.intro_time = 1.0
		strip.tabs.append(tab)
		x += wide + TabStrip.GAP
	strip.size = Vector2(x - TabStrip.GAP + TabStrip.PROMPT - STRIP.x, strip.rail + 4.0)
	strip.settle()
	nameplate = Nameplate.new()
	nameplate.name = "HomePlayer"
	nameplate.app = app
	nameplate.right = PLATE_RIGHT
	nameplate.middle = MIDDLE
	nameplate.on_bar = true
	add_child(nameplate)
	menu.actions["home_player"] = nameplate
	nameplate.refresh()
	counts = OnlineCounts.new()
	counts.setup(nameplate)
	add_child(counts)
	site = _mark("site", "更多游戏", SITE, app.open_site)
	quit = _mark("quit", "退出游戏", QUIT, app.system.confirm_quit)
	menu._host = host
	mark_tab(open)

## Lights `open`'s tab ("" none).
func mark_tab(open: String) -> void:
	for i in range(TABS.size()):
		strip.tabs[i].selected = TABS[i][0] == open
		strip.tabs[i].queue_redraw()
	strip.queue_redraw()

func _mark(kind: String, caption: String, rect: Rect2, action: Callable) -> Mark:
	var mark := Mark.new()
	mark.name = "home_" + kind
	mark.kind = kind
	mark.caption = caption
	mark.accessibility_name = caption
	mark.font = menu.catalog.title_font
	mark.position = rect.position
	mark.size = rect.size
	mark.pressed.connect(func() -> void:
		if app.sound != null:
			app.sound.ui("ui.confirm")
		action.call())
	add_child(mark)
	menu.actions[str(mark.name)] = mark
	return mark

func _draw() -> void:
	if Haku.active():
		draw_texture_rect(HAKU_BAR, Rect2(0, 0, 1280, HEIGHT), false)
		Kit.shade(self, Rect2(0, HEIGHT, 1280, 10), Color("0a0c18"), func(_u: float, v: float) -> float:
			return 0.36 * (1.0 - v) * (1.0 - v), 2, 6)
		var brass := Color(Plate.GOLD, 0.35)
		var bright := Color(Plate.GOLD_HI, 0.52)
		draw_polyline_colors(PackedVector2Array([Vector2(0, HEIGHT), Vector2(330, HEIGHT), Vector2(950, HEIGHT), Vector2(1280, HEIGHT)]),
			PackedColorArray([brass, bright, bright, brass]), 1.0, true)
		return
	var solid := over_pale
	if solid:
		var shades := [Color(Kit.INK_900, 0.97), Color(Kit.INK_800, 0.97)]
		Kit.gradient_fill(self, PackedVector2Array([Vector2.ZERO, Vector2(1280, 0), Vector2(1280, HEIGHT), Vector2(0, HEIGHT)]), shades[0], shades[1])
		Kit.shade(self, Rect2(0, HEIGHT, 1280, 9), Color("120d08"), func(_u: float, v: float) -> float:
			return 0.3 * (1.0 - v) * (1.0 - v), 2, 6)
	elif over_poster:
		Kit.shade(self, Rect2(0, 0, 1280, 120), Kit.INK_900, func(_u: float, v: float) -> float:
			return 0.88 * (1.0 - smoothstep(0.3, 1.0, v)), 4, 16)
	var line := Color(Kit.GOLD, 0.75 if solid else 0.42)
	var end := Color(line, line.a * 0.35)
	draw_polyline_colors(PackedVector2Array([Vector2(0, HEIGHT), Vector2(320, HEIGHT), Vector2(960, HEIGHT), Vector2(1280, HEIGHT)]),
		PackedColorArray([end, line, line, end]), 1.0, true)

## 更多游戏 and 退出游戏: round like the system icons, gold on the bar in both looks, naming themselves
## under the mouse. Mouse only; the system menu has both for the keys and pads.
class Mark extends Button:
	var kind: String
	var caption: String
	var font: Font
	var hover := 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true
		set_meta("sfx_hooked", true)

	func _ready() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		var before := hover
		hover = move_toward(hover, 1.0 if is_hovered() else 0.0, delta * 8.0)
		if before != hover:
			queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var lit := Kit.ease_out(hover)
		draw_circle(center, 15.5, Color(Kit.INK_900, 0.6 + 0.2 * lit))
		if lit > 0.0:
			draw_circle(center, 15.5, Color(Kit.CRIMSON_DEEP, 0.55 * lit))
		draw_arc(center, 15.5, 0, TAU, 40, Color(Kit.GOLD, 0.6 + 0.4 * lit), 1.5, true)
		var tone := Kit.GOLD.lerp(Kit.GOLD_HI, lit)
		if kind == "site":
			Corner._planet(self, center, tone)
		else:
			Corner._power(self, center, tone)
		# Kept on the screen: the marks are near its right edge.
		var wide := Kit.width(font, caption, 15) + 24.0
		Kit.tag(self, font, caption, minf(center.x, 1272.0 - position.x - wide * 0.5), HEIGHT + 5.0 - position.y, lit)
