extends RefCounted
## A board's table: ten places under a ruled heading, shields for the first three, the player's own
## row lit, 虚位以待 where nobody stands yet. The 排行榜 tab (leaderboard_panel.gd) and 无尽试炼's end
## page (trial_board.gd) draw theirs with it, each at its own place and size.
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Art = preload("res://scripts/ui/rank_art.gd")
const Player = preload("res://scripts/profile.gd")
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const PLACES := 10
const MEDALS := [Color("ffcf69"), Color("d6e1ef"), Color("e39868")]
const TRIAL_HEADS := ["闯关", "重试", "用时"]
var app: Node2D
var catalog: RefCounted
var paper: bool = Haku.active()
var ink: Color = Haku.SUMI if paper else Kit.PAPER
var dim: Color = Haku.SUMI_SOFT if paper else Kit.PAPER_DIM
var accent: Color = Haku.SHU if paper else Kit.GOLD_HI
## The rows' left edge, width and pitch, the first one's top and the headings' middle.
var left := 40.0
var width := 1200.0
var top := 194.0
var pitch := 43.0
var heads_y := 173.0
## The columns: the place's middle, where the name starts and how wide it may be, the three
## values' middles.
var rank_x := 110.0
var name_x := 244.0
var name_width := 265.0
var centers: Array = [646.0, 878.0, 1110.0]
## The type's and the shields' size against the 排行榜 tab's.
var k := 1.0
var _portraits := {}

func _init(game: Node2D, visuals: RefCounted) -> void:
	app = game
	catalog = visuals

func forget_portraits() -> void:
	_portraits.clear()

func text(c: Control, told: String, x: float, y: float, size: float, color: Color, number := false, align := 1) -> float:
	var font: Font = catalog.numeric_font if number else catalog.title_font
	var drawn := roundi(size)
	var baseline := y + (font.get_ascent(drawn) - font.get_descent(drawn)) * 0.5
	return Kit.text_aligned(c, font, told, Vector2(x, roundf(baseline)), drawn, color, align)

## The headings (`labels`: the three values') and the rule under them.
func head(c: Control, labels: Array) -> void:
	text(c, "排名", rank_x, heads_y, 17 * k, dim)
	text(c, "玩家名称", name_x, heads_y, 17 * k, dim, false, 0)
	for i in range(3):
		text(c, labels[i], centers[i], heads_y, 17 * k, accent if i == 0 else dim)
	c.draw_line(Vector2(left, top), Vector2(left + width, top), Color(Haku.SUMI if paper else Kit.GOLD, 0.45), 1.0)

## The ten places; `cell.call(c, player, i, x, y)` draws a player's value `i`.
func rows(c: Control, players: Array, cell: Callable) -> void:
	for i in range(PLACES):
		row(c, i + 1, players[i] if i < players.size() else {}, top + pitch * i, cell)

func row(c: Control, place: int, player: Dictionary, at: float, cell: Callable) -> void:
	var rect := Rect2(left, at, width, pitch - 2)
	var y := rect.get_center().y + 1.0
	if player.is_empty():
		var faded := Color(dim, 0.62)
		text(c, str(place), rank_x, y, 19 * k, faded, true)
		text(c, "虚位以待", name_x, y, 18 * k, faded, false, 0)
		for x: float in centers:
			text(c, "—", x, y, 18 * k, faded)
	else:
		_player(c, place, player, rect, y, cell)
	if paper:
		Haku.row_rule(c, rect)
	else:
		Kit.row_rule(c, rect)

func _player(c: Control, place: int, player: Dictionary, rect: Rect2, y: float, cell: Callable) -> void:
	var mine := int(player.id) == int(app.profile.id)
	if place == 1:
		_wash(c, rect, Color("c98b18") if paper else Kit.GOLD, 0.18)
	if mine:
		_wash(c, rect, Haku.SHU if paper else Kit.CRIMSON, 0.16 if paper else 0.38)
		c.draw_rect(Rect2(left, y - 15 * k, 4, 30 * k), accent)
	if place <= MEDALS.size():
		_medal(c, place, Vector2(rank_x, y))
	else:
		text(c, str(place), rank_x, y, 20 * k, dim, true)
	var avatar: String = app.profile.avatar if mine else Player.avatar_id(player.get("avatar"))
	if not _portraits.has(avatar):
		_portraits[avatar] = Art.face(avatar)
	Art.portrait(c, _portraits[avatar], Rect2(name_x - 46 * k, y - 16 * k, 32 * k, 32 * k), accent if mine else dim)
	var size := Kit.fitted(catalog.title_font, player.name, roundi(20 * k), name_width)
	var drawn := text(c, player.name, name_x, y, size, ink, false, 0)
	if mine:
		text(c, "（我）", name_x + drawn + 3, y, 17 * k, accent, false, 0)
	for i in range(3):
		cell.call(c, player, i, centers[i], y)

func value(c: Control, told: String, i: int, x: float, y: float) -> void:
	text(c, told, x, y, (25 if i == 0 else 20) * k, accent if i == 0 else ink, true)

## A 无尽试炼 score's three values: the stages cleared, the retries, the time.
func trial_cell(c: Control, player: Dictionary, i: int, x: float, y: float) -> void:
	value(c, ArcadeRun.clock(int(player.ticks)) if i == 2 else str(int(player.stages if i == 0 else player.retries)), i, x, y)

func _wash(c: Control, rect: Rect2, tone: Color, strength: float) -> void:
	Kit.shade(c, rect, tone, func(u: float, _v: float) -> float:
		return strength * minf(1.0, minf(16.0 * u, 8.0 * (1.0 - u))), 16, 1)

## Cut-metal shields with a bright bevel and a pair of short tapered ribbons.
func _medal(c: Control, place: int, at: Vector2) -> void:
	var metal: Color = MEDALS[place - 1]
	var edge := metal.darkened(0.55)
	c.draw_set_transform(at, 0.0, Vector2.ONE * k)
	for side in [-1, 1]:
		var d := float(side)
		var ribbon := PackedVector2Array([Vector2(12*d,-7), Vector2(28*d,-10), Vector2(20*d,1), Vector2(12*d,5)])
		Kit.gradient_fill(c, ribbon, metal, edge)
	var shield := PackedVector2Array([Vector2(0,-18), Vector2(15,-11), Vector2(13,8),
		Vector2(0,18), Vector2(-13,8), Vector2(-15,-11)])
	Kit.gradient_fill(c, shield, metal.lightened(0.52), metal.darkened(0.22))
	c.draw_polyline(Kit.closed(shield), edge, 1.5, true)
	c.draw_polyline(Transform2D.IDENTITY.scaled(Vector2.ONE * 0.85) * Kit.closed(shield), metal.lightened(0.5), 1, true)
	text(c, str(place), 0, -1, 20, metal.darkened(0.8), true)
	c.draw_set_transform(Vector2.ZERO)
