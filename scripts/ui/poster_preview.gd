extends Control
## The home screen's poster as 设置 → 画面 → 主界面海报 has it, small under the row in a mount of the look
## (金屏雪月 a gilt line on ink, 破墨宿命 an ink line on paper with a gold one inside), so the choice is
## seen before going back to it; a change fades from one to the other. Decorative: no focus, no mouse.
## The posters are 4K, so a worker thread loads them and the picture comes up once it is there.
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Home = preload("res://scripts/ui/home_screen.gd")
## Short of 天梯匹配's bar, which may stand in the corner under it (match_status.gd).
const SIZE := Vector2(352, 198)
## The mount round the picture.
const MOUNT := 7.0
const FADE := 0.32

## The poster shown, the one fading out under it, and how far in the new one is (0..1).
var shown := ""
var before := ""
var light := 0.0
var enter := 0.0
var _art := {}

func _init() -> void:
	name = "PosterPreview"
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _ready() -> void:
	for poster: String in Home.POSTERS:
		ResourceLoader.load_threaded_request(Home.POSTERS[poster].art)

## A request still running when the page goes is taken off the loader's hands.
func _exit_tree() -> void:
	for poster: String in Home.POSTERS:
		if not _art.has(poster):
			_art[poster] = ResourceLoader.load_threaded_get(Home.POSTERS[poster].art)

func show_poster(poster: String) -> void:
	if poster == shown:
		return
	before = shown
	shown = poster
	light = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	for poster: String in Home.POSTERS:
		if not _art.has(poster) and ResourceLoader.load_threaded_get_status(Home.POSTERS[poster].art) == ResourceLoader.THREAD_LOAD_LOADED:
			_art[poster] = ResourceLoader.load_threaded_get(Home.POSTERS[poster].art)
	if enter < 1.0 or (light < 1.0 and _art.has(shown)):
		enter = minf(enter + delta / 0.25, 1.0)
		if _art.has(shown):
			light = minf(light + delta / FADE, 1.0)
		queue_redraw()

func _draw() -> void:
	var paper := Haku.active()
	var picture := Rect2(Vector2.ZERO, SIZE)
	var mount := picture.grow(MOUNT)
	var alpha := Kit.ease_out(enter)
	Haku.Plate.shadow(self, mount, 4.0, 16, 5.0, (0.24 if paper else 0.5) * alpha)
	draw_rect(mount, Color(Haku.PAPER_HI if paper else Kit.INK_900, alpha))
	draw_rect(picture, Color(Haku.PAPER if paper else Kit.INK_800, alpha))
	if _art.has(before):
		draw_texture_rect(_art[before], picture, false, Color(1, 1, 1, alpha))
	if _art.has(shown):
		draw_texture_rect(_art[shown], picture, false, Color(1, 1, 1, alpha * Kit.ease_out(light)))
	draw_rect(mount, Color(Haku.SUMI, 0.5 * alpha) if paper else Color(Kit.GOLD, 0.75 * alpha), false, 1.0)
	draw_rect(picture, Color(Haku.GILT, 0.7 * alpha) if paper else Color(Kit.GOLD, 0.3 * alpha), false, 1.0)
