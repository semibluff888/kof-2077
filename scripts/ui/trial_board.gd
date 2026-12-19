extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const ArcadeRun = preload("res://scripts/arcade_run.gd")
const Table = preload("res://scripts/ui/board_table.gd")
const NAMES := {"team": "三人组队", "solo": "一对一"}
const STATUS := {"server": "没有可用的服务器", "nickname": "设置昵称后可以查看排行榜", "failed": "排行榜加载失败"}
## The card, right of the fighters: under the system icons, over the buttons and 天梯匹配's bar.
const CARD := Rect2(668, 84, 572, 558)
const ROWS_TOP := 168.0
const PITCH := 36.0
## The line's middle, and the button beside it.
const LINE_Y := 608.0
const BUTTON := Rect2(1096, 588, 124, 40)
var menu: Control
var run: ArcadeRun
var table: Table
var canvas: Control
var button: Button
var _state := ""

func build(owner: Control) -> void:
	menu = owner
	run = menu.app.arcade
	table = Table.new(menu.app, menu.catalog)
	table.left = CARD.position.x + 20
	table.width = CARD.size.x - 40
	table.top = ROWS_TOP
	table.pitch = PITCH
	table.heads_y = 151.0
	table.rank_x = CARD.position.x + 56
	table.name_x = CARD.position.x + 134
	table.name_width = 158.0
	table.centers = [CARD.position.x + 374, CARD.position.x + 438, CARD.position.x + 510]
	table.k = 0.86
	canvas = menu.paint(Rect2(0, 0, 1280, 720), _draw)
	button = menu.button("trial_button", "", BUTTON, _press, false, false, 18)
	_settle()

## How the board stands, as on the 排行榜 tab (leaderboard_panel.gd).
func state() -> String:
	if menu.app.relay_server().is_empty():
		return "server"
	return "nickname" if menu.app.profile.nickname.is_empty() else menu.app.ranked.trial_state

func board() -> Dictionary:
	return menu.app.ranked.trials.get(run.format, {}) if _state == "ready" else {}

func tick() -> void:
	if _state != state():
		_settle()

func _settle() -> void:
	_state = state()
	var asks := "设置昵称" if _state == "nickname" else ("重试" if _state == "failed" else "")
	var had := button.has_focus()
	button.visible = not asks.is_empty()
	button.text = asks
	button.queue_redraw()
	menu.link_visible()
	if had and not button.visible:
		menu.take_focus(menu.actions.arcade_again)
	canvas.queue_redraw()

func _press() -> void:
	if _state == "nickname":
		menu.app.ask_nickname(menu.app.refresh_trials)
	else:
		menu.app.refresh_trials()

## Where the run leaves the player: `standing` is the state above, `told` the format's board as the
## server answered, `best` the best score kept on this machine.
static func line(ended: ArcadeRun, standing: String, told: Dictionary, best: Dictionary) -> String:
	if ended.score.is_empty():
		return "闯过第1关后才有成绩"
	if standing == "nickname":
		return "设置昵称后可上榜"
	if standing == "ready":
		var mine: Variant = told.get("mine")
		if mine == null:
			return ""
		if not (ended.record and _same(mine, ended.score)):
			return "未刷新个人最佳：%s，第%d名" % [brief(mine), int(mine.place)]
		if int(mine.place) <= Table.PLACES:
			return "登上排行榜第%d名" % int(mine.place)
		return "未上榜，当前第%d名，%s" % [int(mine.place), _short_of(mine, told.rows.back())]
	if not ended.record:
		return "未刷新个人最佳：%s" % brief(best)
	return "成绩已存在本机，联网后补传" if standing in ["server", "failed"] else "正在提交成绩…"

## 闯过12关 · 重试1次 · 40:02.
static func brief(score: Dictionary) -> String:
	return "闯过%d关 · %s" % [int(score.stages), spent(score)]

static func spent(score: Dictionary) -> String:
	return "重试%d次 · %s" % [int(score.retries), ArcadeRun.clock(int(score.ticks))]

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return int(a.stages) == int(b.stages) and int(a.retries) == int(b.retries) and int(a.ticks) == int(b.ticks)

## What keeps `mine` behind the tenth place: the first thing that ranks them apart.
static func _short_of(mine: Dictionary, tenth: Dictionary) -> String:
	if int(tenth.stages) > int(mine.stages):
		return "距第10名还差%d关" % (int(tenth.stages) - int(mine.stages))
	if int(tenth.retries) < int(mine.retries):
		return "比第10名多重试%d次" % (int(mine.retries) - int(tenth.retries))
	# Rounded up: a fraction of a second behind is still behind.
	return "比第10名慢%s" % ArcadeRun.clock(int(mine.ticks) - int(tenth.ticks) + ArcadeRun.TICKS_PER_SECOND - 1)

func _draw(c: Control) -> void:
	if table.paper:
		Haku.leaf(c, CARD)
	else:
		var shape := Kit.chamfer(CARD, 18, 5)
		Kit.gradient_fill(c, shape, Color(Kit.INK_700, 0.93), Color(Kit.INK_900, 0.95))
		Kit.frame(c, shape, Kit.GOLD, 0.9, 2.0, 1.0)
	table.text(c, "排行榜 · " + str(NAMES[run.format]), CARD.get_center().x, 117, 23, table.ink)
	table.head(c, Table.TRIAL_HEADS)
	var told := board()
	if told.is_empty():
		table.text(c, STATUS.get(_state, "正在加载排行榜…"), CARD.get_center().x, ROWS_TOP + PITCH * 5, 21, table.ink)
	else:
		table.rows(c, told.rows, table.trial_cell)
		if told.mine != null and int(told.mine.place) > Table.PLACES:
			var me: Dictionary = told.mine.duplicate()
			me.merge({"id": menu.app.profile.id, "name": menu.app.profile.nickname})
			table.row(c, int(me.place), me, ROWS_TOP + PITCH * Table.PLACES + 6, table.trial_cell)
	var said := line(run, _state, told, ArcadeRun.best(menu.app.records, run.format))
	var end := BUTTON.position.x - 16.0 if button.visible else CARD.end.x - 24.0
	var size := Kit.fitted(menu.catalog.title_font, said, 19, end - CARD.position.x - 24.0)
	if button.visible:
		table.text(c, said, CARD.position.x + 24, LINE_Y, size, table.ink, false, 0)
	else:
		table.text(c, said, CARD.get_center().x, LINE_Y, size, table.ink if table.paper else Kit.GOLD_HI)
