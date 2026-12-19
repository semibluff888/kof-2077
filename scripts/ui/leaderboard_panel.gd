extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Art = preload("res://scripts/ui/rank_art.gd")
const Table = preload("res://scripts/ui/board_table.gd")
const TrialBoard = preload("res://scripts/ui/trial_board.gd")
const Profile = preload("res://scripts/ui/profile_panel.gd")
const Ranked = preload("res://scripts/net/ranked_client.gd")
const LABELS := {"rating":"天梯分", "wins":"胜场数", "games":"比赛场次", "rate":"胜率", "streak":"最高连胜", "tier":"段位",
	"trial_team":"试炼·组队", "trial_solo":"试炼·单人"}
const COLUMNS := {
	"rating": ["rating", "tier", "rate"],
	"wins": ["wins", "rate", "tier"],
	"games": ["games", "rate", "tier"],
	"rate": ["rate", "games", "tier"],
	"streak": ["streak", "games", "tier"],
}
const NOTES := {
	"rating": "完成首场天梯赛后，按当前天梯分排名",
	"wins": "获得首胜后，按累计胜场数排名",
	"games": "仅统计有效天梯赛",
	"rate": "完成 10 场天梯赛后，按胜率排名",
	"streak": "至少连胜 2 场，保留历史最高连胜纪录",
}
const STATUS := {"failed": "排行榜加载失败", "server": "没有可用的服务器", "nickname": "设置昵称后可以查看排行榜"}
## What the tabs of 无尽试炼's boards start with, before the format.
const TRIAL := "trial_"
static var keys: Array = Ranked.BOARDS + ["trial_team", "trial_solo"]
var menu: Control
var ranked: Ranked
var table: Table
var canvas: Control
var refresh: Button
var nickname: Button
var board := ""
var _state := ""

func build(owner: Control) -> void:
	menu = owner
	ranked = menu.app.ranked
	table = Table.new(menu.app, menu.catalog)
	menu.painted_backdrop()
	menu.page_top("排行榜", "home", menu.app.system.back)
	var tabs := []
	for key: String in keys:
		tabs.append(["board_" + key, LABELS[key], select.bind(key)])
	menu.tab_strip(tabs)
	refresh = menu.button("board_refresh", "刷新", Rect2(1100, 102, 140, 42), menu.app.refresh_leaderboard, false, false, 19)
	nickname = menu.button("board_nickname", "设置昵称", Rect2(540, 430, 200, 46),
		func() -> void: menu.app.ask_nickname(menu.app.refresh_leaderboard), false, false, 20)
	select("rating")
	menu.actions.board_rating.grab_focus()
	menu.reveal()
	_settle()
	if nickname.visible:
		nickname.grab_focus()

func select(key: String) -> void:
	if board == key:
		return
	board = key
	table.forget_portraits()
	for id: String in keys:
		var tab: Button = menu.actions["board_" + id]
		tab.selected = id == board
		tab.queue_redraw()
	canvas = menu.show_tab(func() -> Control: return menu.paint(Rect2(0, 0, 1280, 720), _draw))
	# The two snapshots may stand differently.
	_settle()

func tick() -> void:
	if _state != state():
		table.forget_portraits()
		_settle()
		canvas.queue_redraw()

## Why there is nothing to show ("server", "nickname"), or how the snapshot stands.
func state() -> String:
	if menu.app.relay_server().is_empty():
		return "server"
	if menu.app.profile.nickname.is_empty():
		return "nickname"
	return ranked.trial_state if _trial() else ranked.board_state

func _trial() -> bool:
	return board.begins_with(TRIAL)

## The one control beside the tabs: 刷新, or 设置昵称 while there is no nickname.
func _beside() -> Button:
	return nickname if nickname.visible else refresh

func _settle() -> void:
	_state = state()
	refresh.text = "重试" if _state == "failed" else "刷新"
	refresh.visible = _state not in ["server", "nickname"]
	var asking := _state == "nickname"
	var left := nickname.has_focus() and not asking
	nickname.visible = asking
	menu.link_tabs(_beside())
	# The button that had the focus is gone (or 设置昵称's dialog has closed): the open tab takes it.
	if left or (menu.app.system.dialog == null and menu.get_viewport().gui_get_focus_owner() == null):
		menu.actions["board_" + board].grab_focus()

func _draw(c: Control) -> void:
	var trial := _trial()
	table.head(c, Table.TRIAL_HEADS if trial else COLUMNS[board].map(func(key: String) -> String: return LABELS[key]))
	var note := _note()
	if not note.is_empty():
		Kit.diamond(c, Vector2(56, 663), 4, table.accent)
		table.text(c, note, 74, 663, 16, table.dim, false, 0)
	if _state != "ready":
		table.text(c, STATUS.get(_state, "正在加载排行榜…"), 640, 396, 25, table.ink)
	elif trial:
		table.rows(c, ranked.trials[board.trim_prefix(TRIAL)].rows, table.trial_cell)
	else:
		table.rows(c, ranked.boards[board], _cell)

func _note() -> String:
	if not _trial():
		return NOTES[board]
	var mine: Variant = ranked.trials[board.trim_prefix(TRIAL)].mine if _state == "ready" else null
	return "" if mine == null else "我的最佳：%s，第%d名" % [TrialBoard.brief(mine), int(mine.place)]

func _cell(c: Control, row: Dictionary, i: int, x: float, y: float) -> void:
	var field: String = COLUMNS[board][i]
	if field == "tier":
		var tier := Art.tier(int(row.rating))
		Art.crest(c, Vector2(x - 27, y), 14, tier)
		table.text(c, Art.NAMES[tier], x + 12, y, 18, Art.tint(tier, table.paper))
	else:
		table.value(c, Profile.percent(int(row.wins), int(row.games)) if field == "rate" else str(int(row[field])), i, x, y)
