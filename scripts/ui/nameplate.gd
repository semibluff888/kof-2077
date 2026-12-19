extends Control
## The player's plate in the top-right corner, on the home screen's bar (home_bar.gd) and on
## 自定义房间's way in (a room has its own player plates): the avatar as the first round mark of the
## icons' row, and left of it, ending at it, the nickname over the rank. A click opens 个人资料,
## which the mouse names under the avatar as it does the icons (system_corner.gd). Left of it stand the
## players online and the rooms (online_counts.gd), so a long nickname ends in … at NAME_WIDTH.
const Art = preload("res://scripts/ui/rank_art.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const CAPTION := "个人资料"
## Its right edge (before the system icons) and its line's middle, and whether it stands on the
## home screen's bar, which is ink in 破墨宿命 too.
var right := 1096.0
var middle := 36.0
var on_bar := false
const RADIUS := 21.0
## From the avatar to the text, and the two lines' baselines from the line's middle.
const GAP := 13.0
const NAME_SIZE := 19
const NAME_WIDTH := 132.0
const NAME_LINE := -3.5
const RANK_SIZE := 14
const RANK_LINE := 17.5
## The crest before the rank's name, and the room between them.
const CREST := 11.0
const CREST_GAP := 6.0
## The mouse's room round it all.
const MARGIN := 8.0

var app: Node2D
var nickname: String = ""
var rank_name: String = ""
## Kept hidden on this screen (a room's page).
var hidden_here: bool = false
var light: float = 0.0
var hovered: bool = false
var _face: Texture2D
var _avatar := ""
var _rank := -1

func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	accessibility_name = CAPTION
	mouse_entered.connect(func() -> void: hovered = true)
	mouse_exited.connect(func() -> void: hovered = false)

## Takes the profile's nickname and rank, and fits itself to them (right-aligned at `right`).
func refresh() -> void:
	nickname = app.profile.nickname
	visible = not hidden_here
	if _avatar != app.profile.avatar or _face == null:
		_avatar = app.profile.avatar
		_face = Art.small(_avatar)
	_rank = Art.tier(int(app.ranked.stats.rating)) if app.ranked.stats.games > 0 else -1
	rank_name = Art.title(app.ranked.stats)
	var wide := ceilf(maxf(Kit.width(app.catalog.title_font, _title(), NAME_SIZE), _rank_width())) + GAP + RADIUS * 2.0
	position = Vector2(right - wide - MARGIN, middle - RADIUS - MARGIN)
	size = Vector2(wide + MARGIN * 2.0, (RADIUS + MARGIN) * 2.0)
	queue_redraw()

## Where the nameplate starts (its left edge as drawn); its right edge when it is hidden.
func left_edge() -> float:
	return position.x + MARGIN if visible else right

func _title() -> String:
	if nickname.is_empty():
		return CAPTION
	var font: Font = app.catalog.title_font
	if Kit.width(font, nickname, NAME_SIZE) <= NAME_WIDTH:
		return nickname
	var kept := nickname
	while not kept.is_empty() and Kit.width(font, kept + "…", NAME_SIZE) > NAME_WIDTH:
		kept = kept.left(-1)
	return kept + "…"

## The crest with its wings, then the rank's name.
func _rank_width() -> float:
	return CREST * Art.WINGS * 2.0 + CREST_GAP + Kit.width(app.catalog.title_font, rank_name, RANK_SIZE)

func _process(delta: float) -> void:
	if app.profile.nickname != nickname or _avatar != app.profile.avatar or rank_name != Art.title(app.ranked.stats):
		refresh()
	var before := light
	light = move_toward(light, 1.0 if hovered else 0.0, delta * 7.0)
	if before != light:
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		app.sound.ui("ui.confirm")
		app.show_profile()

func _draw() -> void:
	var font: Font = app.catalog.title_font
	var paper: bool = Haku.active() and app.gui.on_paper and not on_bar
	var a := Kit.ease_out(light)
	var ink: Color = Haku.SUMI.lerp(Haku.SHU, a) if paper else Kit.PAPER.lerp(Kit.GOLD_HI, a)
	var outline := 0 if paper else 3
	var center := Vector2(size.x - MARGIN - RADIUS, size.y * 0.5)
	Art.medallion(self, _face, center, RADIUS, (Haku.SUMI if paper else Kit.GOLD).lerp(Haku.SHU if paper else Kit.GOLD_HI, a))
	var text_end := center.x - RADIUS - GAP
	Kit.text_aligned(self, font, _title(), Vector2(text_end, center.y + NAME_LINE), NAME_SIZE, ink, 2, outline)
	var tone := Art.tint(_rank, paper)
	var wide := Kit.text_aligned(self, font, rank_name, Vector2(text_end, center.y + RANK_LINE), RANK_SIZE, tone, 2, outline + 1 if outline > 0 else 0)
	Art.crest(self, Vector2(text_end - wide - CREST_GAP - CREST * Art.WINGS, center.y + RANK_LINE - 5.0), CREST, _rank)
	if on_bar:
		Kit.tag(self, font, CAPTION, center.x, center.y + 37.0, a)
	elif a > 0.0:
		var caption: Color = (Haku.SUMI if paper else Haku.TEXT_ON_INK) if Haku.active() else Kit.GOLD_HI
		Kit.text_aligned(self, font, CAPTION, center + Vector2(0, 39), 15, Color(caption, a), 1, 0 if Haku.active() else 3)
