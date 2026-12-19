extends RefCounted
const Art = preload("res://scripts/ui/rank_art.gd")
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const TextField = preload("res://scripts/ui/text_field.gd")
const Profile = preload("res://scripts/profile.gd")
const Corner = preload("res://scripts/ui/system_corner.gd")
const Notices = preload("res://scripts/ui/notices.gd")
const PER_PAGE := 24
## The page's columns: the player's card and, right of it, the rank over the four numbers.
const PLAYER := Rect2(40,114,328,266)
const RANK := Rect2(392,114,848,142)
const AVATAR := Rect2(139,130,130,130)
## Where what stands at the cards' and the table's right side ends.
const COLUMN := 1208.0
## The middle of the picker's page dots and their arrows.
const DOTS := 560.0
## The sync states that are only noted.
const CALM := ["已同步", "正在同步…"]
var menu: Control
var app: Node
var paper: bool
var ink: Color
var accent: Color
var dim: Color
var canvas: Control
var header: Control
var field: Control
var history := 0
var picking := false
var chosen := 0
var offset := 0
var _previous := []
var _rows: Array = []
var _back: Button
var _slots: Array[BaseButton] = []
var _faces: Array[Texture2D] = []
var _page_indicator: Control

func build(owner: Control) -> void:
	menu = owner
	app = menu.app
	paper = Haku.active()
	ink = Haku.SUMI if paper else Kit.PAPER
	accent = Haku.SHU if paper else Kit.GOLD_HI
	dim = Haku.SUMI_SOFT if paper else Kit.PAPER_DIM
	menu.painted_backdrop()
	header = menu._header("个人资料")
	header.ink = paper
	_back = menu.corner_back("profile_back", "返回", app.system.back)
	menu.show_tab(_overview)
	menu.reveal()
	_link()
	field.edit.grab_focus()

## The header's title: the page's, or the picker's. It slides in again as the content changes.
func _title(text: String) -> void:
	if header.title != text:
		header.title = text
		header.time = 0.0

func _overview() -> void:
	_title("个人资料")
	canvas = menu.paint(Rect2(0,0,1280,720), _draw)
	var avatar := _tile("avatar", AVATAR, open_picker)
	avatar.tooltip_text = "更换头像"
	avatar.accessibility_name = "更换头像"
	menu.texture(Art.face(app.profile.avatar), AVATAR.grow(-5))
	var badge: Control = menu.paint(Rect2(AVATAR.end - Vector2(30,30), Vector2(26,26)), _draw_pencil.bind(avatar))
	avatar.focus_entered.connect(badge.queue_redraw)
	avatar.focus_exited.connect(badge.queue_redraw)
	field = TextField.new()
	field.name = "ProfileNickname"
	field.font = app.catalog.title_font
	field.font_size = 20
	field.position = Vector2(62,276)
	field.size = Vector2(284,42)
	field.edit.placeholder_text = "设置昵称"
	field.edit.max_length = Profile.NAME_CHARS
	field.edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.edit.text = app.profile.nickname
	field.edit.editing_toggled.connect(_edited)
	menu.tab_layer.add_child(field)
	menu.actions.profile_nickname = field.edit
	var metrics := []
	for i in range(4):
		metrics.append(_tile("metric_%d" % i,Rect2(392+215*i,272,203,108), _describe.bind(i)))
	var prev := _page_button("history_prev", Vector2(1092,421), -1)
	var next := _page_button("history_next", Vector2(1220,421), 1)
	_rows = [[_back], [avatar], [field.edit], metrics, [prev,next]]
	_previous = []
	_slots.clear()
	_faces.clear()

func _page_button(id: String, center: Vector2, step: int) -> Button:
	var node: Button = menu.button(id, "", Rect2(center - Vector2(20,20), Vector2(40,40)), turn.bind(step))
	node.page_direction = step
	node.accessibility_name = "上一页" if step < 0 else "下一页"
	return node

func _tile(id: String, bounds: Rect2, action: Callable) -> BaseButton:
	var node := BaseButton.new()
	if not id.is_empty():
		node.name = id
		menu.actions[id] = node
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.gui_input.connect(func(event: InputEvent) -> void: Kit.follow_mouse(node,event))
	node.pressed.connect(action)
	node.focus_entered.connect(canvas.queue_redraw)
	node.focus_exited.connect(canvas.queue_redraw)
	menu.tab_layer.add_child(node)
	return node

func _link() -> void:
	menu.hook_controls()
	var ring: Array = []
	for r in range(_rows.size()):
		var row: Array = _rows[r]
		var above: Array = _rows[posmod(r-1,_rows.size())]
		var below: Array = _rows[(r+1)%_rows.size()]
		for i in range(row.size()):
			var node: Control = row[i]
			node.focus_neighbor_top = node.get_path_to(above[mini(i, above.size()-1)])
			node.focus_neighbor_bottom = node.get_path_to(below[mini(i, below.size()-1)])
			node.focus_neighbor_left = node.get_path_to(row[posmod(i-1,row.size())])
			node.focus_neighbor_right = node.get_path_to(row[(i+1)%row.size()])
			ring.append(node)
	for i in range(ring.size()):
		ring[i].focus_previous = ring[i].get_path_to(ring[posmod(i-1,ring.size())])
		ring[i].focus_next = ring[i].get_path_to(ring[(i+1)%ring.size()])

func tick(_delta: float) -> void:
	if not picking:
		var current := [app.profile.id, app.ranked.state, app.ranked.stats.games, app.account != null]
		if app.ranked.stats.recent.size() <= 5:
			history = 0
		if current != _previous:
			_previous = current
			canvas.queue_redraw()

func _edited(editing: bool) -> void:
	if editing or not is_instance_valid(field):
		return
	var raw: String = field.edit.text
	var problem := Profile.name_problem(raw)
	if problem.is_empty() and app.profile.nickname != Profile.clean_name(raw):
		app.set_nickname(Profile.clean_name(raw))
		var kept: bool = app.account_state != "profile_storage"
		app.say("已保存" if kept else "保存失败", not kept, Notices.BRIEF)
	elif not problem.is_empty() and not Profile.blank(raw):
		app.say(problem, true)
	field.edit.text = app.profile.nickname

func account_changed() -> void:
	if not picking and not field.edit.is_editing():
		field.edit.text = app.profile.nickname
	canvas.queue_redraw()

func _describe(i: int) -> void:
	var s: Dictionary = app.ranked.stats
	app.say(["统计天梯匹配和计分的房间对战", "负场  %d" % int(s.losses), "胜率 = 胜场 ÷ 比赛场数",
		"主动退出  %d    掉线  %d" % [int(s.quits), int(s.drops)]][i])

func open_picker() -> void:
	picking = true
	chosen = maxi(0, Art.ids.find(app.profile.avatar))
	menu.show_tab(_grid)
	_set_page(chosen / PER_PAGE)
	_slots[chosen - offset].grab_focus()

func _grid() -> void:
	_title("选择头像")
	_page_indicator = menu.paint(Rect2(0,0,1280,720), _draw_page)
	canvas = menu.paint(Rect2(0,0,1280,720), _draw_grid)
	for i in range(PER_PAGE):
		var bounds := Rect2(118+132*(i%8),126+132*(i/8),119,119)
		_slots.append(_tile("",bounds,_choose.bind(i)))
	_page_button("face_prev", Vector2(540,DOTS), -1)
	_page_button("face_next", Vector2(740,DOTS), 1)
	menu.button("face_confirm","确认",Rect2(437,612,190,48),_confirm,true)
	menu.button("face_cancel","取消",Rect2(653,612,190,48),cancel_picker)

func _page_count() -> int:
	return ceili(float(Art.ids.size()) / PER_PAGE)

## Rebind the same grid slots without replaying the tab fade or button entrances.
func _set_page(page: int) -> void:
	var focused := _slots.find(menu.get_viewport().gui_get_focus_owner())
	for i in range(_faces.size()):
		menu.actions.erase("face_%d" % (offset+i))
	offset = posmod(page, _page_count()) * PER_PAGE
	_faces.clear()
	_rows = [[_back]]
	for i in range(PER_PAGE):
		var slot := _slots[i]
		slot.visible = offset+i < Art.ids.size()
		if not slot.visible:
			continue
		menu.actions["face_%d" % (offset+i)] = slot
		if i % 8 == 0:
			_rows.append([])
		_rows.back().append(slot)
		_faces.append(Art.face(Art.ids[offset+i]))
	_rows.append([menu.actions.face_prev, menu.actions.face_next])
	_rows.append([menu.actions.face_confirm, menu.actions.face_cancel])
	_link()
	if focused >= _faces.size():
		_slots[_faces.size()-1].grab_focus()
	_page_indicator.queue_redraw()
	canvas.queue_redraw()

func _choose(slot: int) -> void:
	chosen = offset + slot
	canvas.queue_redraw()
	menu.actions.face_confirm.grab_focus()

func _confirm() -> void:
	var old: String = app.profile.avatar
	app.profile.avatar = Art.ids[chosen]
	if app.profile.save_profile() != OK:
		app.profile.avatar = old
		app.say("头像保存失败，请检查本地存储", true)
		return
	if app.profile.avatar != old:
		if app.online != null:
			app.online.set_avatar(app.profile.avatar_code())
		app.ranked.refresh()
	cancel_picker()
	app.say("已保存", false, Notices.BRIEF)

func cancel_picker() -> void:
	picking = false
	menu.show_tab(_overview)
	_link()
	menu.actions.avatar.grab_focus()

func turn(step: int) -> void:
	if picking:
		_set_page(offset / PER_PAGE + step)
	else:
		history = posmod(history+step,2) if app.ranked.stats.recent.size() > 5 else 0
		canvas.queue_redraw()

func _text(value: String, x: float, y: float, size: int, color: Color, align := 0, numbers := false) -> void:
	Kit.text_aligned(canvas,app.catalog.numeric_font if numbers else app.catalog.title_font,value,Vector2(x,y),size,color,align)

func _plate(bounds: Rect2, focused := false) -> void:
	canvas.draw_rect(bounds,Color(Haku.SUMI,0.065) if paper else Color(Kit.INK_900,0.83))
	if focused:
		canvas.draw_rect(bounds,accent,false,3)
	elif not paper:
		canvas.draw_rect(bounds,Color(Kit.GOLD,0.38),false,1)

func _draw_page(c: Control) -> void:
	var page := offset / PER_PAGE
	var count := _page_count()
	for i in range(count):
		c.draw_circle(Vector2(640+(2*i-count+1)*12,DOTS),5,accent if i==page else Color(dim,0.42),true,-1,true)

## The pencil on the avatar's corner, where the picker puts its check mark; lit with the avatar.
func _draw_pencil(c: Control, avatar: Control) -> void:
	var center := c.size * 0.5
	c.draw_circle(center,12.5,Haku.PAPER_HI if paper else Kit.INK_900,true,-1,true)
	var tone := Corner.disc(c,center,12.5,1.0 if avatar.has_focus() else 0.0,paper)
	# Along the pencil from its tip, and across it.
	var along := Vector2(1,-1).normalized()
	var across := along.orthogonal() * 2.1
	var tip := center - along * 6.8
	c.draw_polyline(PackedVector2Array([tip, tip+along*4+across, tip+along*13.2+across, tip+along*13.2-across, tip+along*4-across, tip]),
		tone,1.3,true)
	c.draw_line(tip+along*10.4+across, tip+along*10.4-across, tone,1.3,true)

func _draw_grid(c: Control) -> void:
	var saved := maxi(0,Art.ids.find(app.profile.avatar))
	for i in range(_faces.size()):
		var tile := _slots[i]
		var bounds := tile.get_rect()
		_plate(bounds, tile.has_focus())
		c.draw_texture_rect(_faces[i],bounds.grow(-5),false)
		if offset+i == chosen:
			c.draw_rect(bounds.grow(-5),accent,false,3)
		if offset+i == saved:
			var pt := bounds.end-Vector2(17,17)
			c.draw_circle(pt,13,Haku.SHU)
			c.draw_polyline(PackedVector2Array([pt+Vector2(-6,0),pt+Vector2(-2,5),pt+Vector2(6,-5)]),Color.WHITE,2.5,true)

static func percent(count: int, games: int) -> String:
	return "%.1f%%" % (100.0*count/games) if games > 0 else "—"

static func match_time(unix_seconds: int, bias_minutes: int) -> String:
	var t := Time.get_datetime_dict_from_unix_time(unix_seconds + bias_minutes * 60)
	return "%04d/%d/%d %02d:%02d:%02d" % [t.year,t.month,t.day,t.hour,t.minute,t.second]

func _draw(c: Control) -> void:
	var s: Dictionary = app.ranked.stats
	var points := int(s.rating)
	var rank := Art.tier(points)
	var rated: bool = s.games > 0
	var tone := Art.tint(rank if rated else -1,paper)
	_plate(PLAYER)
	_plate(menu.actions.avatar.get_rect(),menu.actions.avatar.has_focus())
	_text("#%d" % app.profile.id if app.profile.id > 0 else "尚无编号",62,355,17,dim)
	# Only a state that needs the player's eye stands out.
	var sync: String = "正在同步…" if app.account != null else app.ranked.state
	_text(sync,346,355,16,dim if sync in CALM else accent,2)
	_plate(RANK)
	Art.crest(c,Vector2(484,186),56,rank if rated else -1)
	_text(Art.title(s),590,164,34,tone)
	_text("天梯积分",590,194,17,dim)
	_text(str(points),757,187,60,ink,0,true)
	if not s.recent.is_empty():
		var delta := int(s.recent[0].after) - int(s.recent[0].before)
		_text("%+d" % delta,920,179,27,Art.tint(3 if delta>=0 else 5,paper),0,true)
	_text("历史最高  %d" % int(s.peak),COLUMN,153,18,dim,2)
	if rated and rank < 5:
		Art.progress(c,Rect2(590,214,COLUMN-590,6),points,rank,paper)
		_text("距离%s  %d 分" % [Art.NAMES[rank+1],int(Art.THRESHOLDS[rank+1])-points],COLUMN,243,16,dim,2)
	else:
		_text("已达最高段位" if rated else "完成首场天梯比赛后显示段位",590,231,17,dim)
	var labels := ["比赛场数","胜场","胜率","逃跑率"]
	var values := [str(int(s.games)), str(int(s.wins)), percent(int(s.wins),int(s.games)), percent(int(s.quits+s.drops),int(s.games))]
	for i in range(4):
		var button: Control = menu.actions["metric_%d" % i]
		var center := button.get_rect().get_center()
		var focused := button.has_focus()
		_plate(button.get_rect(),focused)
		var label: String = labels[i]
		if focused and i == 1:
			label += "  ·  负场 %d" % int(s.losses)
		if focused and i == 3:
			label = "退出 %d  ·  掉线 %d" % [int(s.quits),int(s.drops)]
		_text(label,center.x,306,17,dim,1)
		_text(values[i],center.x,357,36,ink,1,values[i] != "—")
	_text("最近比赛",42,432,25,ink)
	_text("%d / %d" % [history+1,2 if s.recent.size()>5 else 1],1156,428,18,dim,1,true)
	c.draw_line(Vector2(40,451),Vector2(1240,451),Color(Haku.LINE,0.5) if paper else Color(Kit.GOLD,0.5))
	if s.recent.is_empty():
		_text("暂无天梯比赛记录",640,563,23,dim,1)
		return
	_text("赛果",78,475,16,dim)
	_text("对手",220,475,16,dim)
	_text("结束方式",615,475,16,dim,1)
	_text("积分变化",906,475,16,dim,2)
	_text("比赛时间",COLUMN,475,16,dim,2)
	var bias := int(Time.get_time_zone_from_system().bias)
	for i in range(mini(5,s.recent.size()-5*history)):
		var row: Dictionary = s.recent[5*history+i]
		var y := 506+i*37
		var won := int(row.won)==1
		var result := "正常结束" if row.reason=="normal" else ("对手逃跑" if won else ("主动退出" if row.reason=="quit" else "掉线"))
		var shade := Art.tint(3 if won else 5,paper)
		c.draw_rect(Rect2(40,y-23,1200,35),Color(ink,0.065 if i%2==0 else 0.02))
		c.draw_rect(Rect2(40,y-23,4,35),shade)
		_text("胜利" if won else "失败",78,y,18,shade)
		_text(str(row.name),220,y,18,ink)
		_text(result,615,y,17,dim,1)
		_text("%+d" % (int(row.after)-int(row.before)),906,y,19,shade,2,true)
		_text(match_time(int(row.ended), bias),COLUMN,y,17,dim,2,true)
