extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Glyphs = preload("res://scripts/ui/command_glyphs.gd")
const RankArt = preload("res://scripts/ui/rank_art.gd")
const NetSignal = preload("res://scripts/ui/net_signal.gd")
## The page under the tabs, the two columns of the general pages, and the table of the character pages.
const LEFT := Rect2(40, 162, 580, 486)
const RIGHT := Rect2(660, 162, 580, 486)
const TABLE := Rect2(40, 162, 1200, 486)
const CAPTION := 32.0
const GROUP_GAP := 14.0
## 按键: row size, and the centres of the P1, P2 and pad columns from the column's left edge.
const KEY_ROW := 40.0
const KEY_PITCH := 44.0
const KEY_COLUMNS := [262.0, 388.0, 512.0]
const KEY_COLUMN_WIDTH := 116.0
## Room before a control's name for its button glyphs (B+C the widest).
const GLYPH_ZONE := 62.0
## Pad buttons for A, B, C and D (input_router: X, A, Y, B).
const PAD_BUTTONS := ["X", "A", "Y", "B"]
## 快捷键: three cells a row.
const HOTKEY_ROW := 34.0
const HOTKEY_PITCH := 40.0
## The rules: rows, and the room the term takes before the detail. 新手入门 and 模式说明 say less and
## stand wider apart.
const RULE_ROW := 30.0
const RULE_PITCH := 34.0
const WIDE_ROW := 40.0
const WIDE_PITCH := 44.0
const TERM_WIDTH := 94.0
const TERM_FONT := 17
const RULE_FONT := 16
## The glyphs' height in a detail.
const RULE_GLYPH := 19.0
## The room a group's note takes under its rows.
const NOTE_ROOM := 22.0
## [group, [[term, detail], ...], the note under it if it has one]
const RULES := [
	["移动与攻防", [
		["冲刺", "双击前或后冲刺；前冲按住不放持续奔跑"],
		["小跳", "轻点上或斜上 1～3 帧小跳，按住 4 帧正常跳"],
		["防御", "按住 {4} 站防、{1} 蹲防；跳攻须站防，下段须蹲防"],
		["投技", "近身 {6+D} 前投、{4+D} 背投；被抓后 7 帧内按 {D} 拆投"],
		["翻滚", "{A+B} 前滚、{4+A+B} 后滚；可躲打击，全程可被投"],
		["防御取消", "防御成功时按 {A+B} 翻滚或 {C+D} 反击，消耗 1 格"]]],
	["连段与资源", [
		["指令", "{236} 可省略斜方向，0.5 秒内完成；攻击键可晚 0.2 秒"],
		["取消", "轻技 → 重技 → 必杀 → 超杀；空挥不能取消"],
		["破招", "打断对手出招时，看到 +3F 可多用 3 帧接连段"],
		["超杀", "{236236+A/C} 耗 1 格；改按 {A+C} 为 MAX，耗 2 格"],
		["觉醒", "{B+C} 耗 2 格：普通觉醒 10 秒，普通技命中时快速觉醒 6 秒"],
		["觉醒中", "不回气；超杀耗 1 格并保留觉醒，MAX 耗 1 格并耗尽觉醒"]]]]
## 新手入门's left column. The numbers are the model's: DuelCombat.ROUND_TICKS, WIN_RECOVERY_*, the
## gauge's three stocks, _resolve_contact()'s chip, scaling and gains, Fighter.throw_invulnerable.
const START_RULES := [
	["对局规则", [
		["三人组队", "输一回合换下一人，胜者留场；对方三人都出局即获胜"],
		["一对一", "先赢两回合的一方获胜"],
		["留场", "胜者保留剩余体力并回复一些，剩余时间越多回得越多"],
		["时间", "每回合 60 秒，时间到时体力多的一方胜"]]],
	["体力与气", [
		["积气", "打中、挨打、防住攻击都会积气，最多 3 格，队友共用"],
		["削血", "防住必杀技和超杀仍会扣少量体力，但不会因此倒下"],
		["伤害递减", "连段越长，后面的招式伤害越低，最低四成；超杀不减"],
		["倒地", "倒地后不会再被追打；起身可立刻防御，片刻内不会被投"]],
		"默认三人组队，可在「游戏设置 · 对战」中改为一对一；天梯匹配目前均为三人组队模式"]]
## 新手入门's right column: the pad of digits (指令读法), its rows as [notation, how it is read], and
## the first steps.
const PAD_CELL := Vector2(58, 40)
const PAD_GAP := 6.0
const READING := [["5A", "站着按 {A}；5 是不按方向，通常省略"], ["2B", "按住 {2} 再按 {B}"],
	["j.C", "跳起后按 {C}"], ["236A", "{2}{3}{6} 连着划过，再按 {A}"]]
const READING_NOTE := "以角色面朝右为准，面朝左时左右相反"
const FIRST_STEPS := ["新手建议", [
	["先学防御", "按住后方向就能防；被跳攻就站防，被扫倒就蹲防"],
	["熟记连段", "轻技接重技再接必杀，各角色示例见「特殊技·派生」"],
	["留一格气", "被压制时用 1 格气做防御取消脱身，有余再放超杀"],
	["先练再战", "到「自由练习」设好木桩，连段练熟了再去对战"]]]
## 模式说明: the home screen's entries, then what online play keeps track of.
const MODES := [
	["单机", [
		["快速开始", "与 AI 打一场，AI 的角色和场景默认随机"],
		["无尽试炼", "选一次队伍连续闯关，共 3 条命，难度越来越高"],
		["本地双人", "两人同屏对战，共用键盘或各拿一只手柄"],
		["自由练习", "一对一练招，可设木桩防御、气量和觉醒时间"]]],
	["在线", [
		["天梯匹配", "自动找对手，固定三人组队，排队时可继续玩单机"],
		["自定义房间", "开房或从列表进房，也可凭房间码或 IP 地址加入"]],
		"试炼成绩和天梯战绩都可在「排行榜」查看"]]
const RANKED_RULES := [
	["天梯分", "从 1000 分起，赢加输减；对手分越高，赢得越多"],
	["房间对战", "同样计分，同两名玩家每天只计前 3 场"],
	["中途离开", "天梯从选人起、计分房间从开战起，离开即判负"]]
const LINK_RULES := [
	["信号", ""],
	["掉线", "会自动重连，20 秒内恢复可接着打同一局"],
	["版本", "双方游戏版本相同才能对战"]]
## 信号's three grades as net_signal.gd draws them: lit bars and what they mean.
const SIGNALS := [[4, "流畅"], [2, "略有延迟"], [1, "延迟明显"]]
const RANK_STRIP := 76.0
## 普通技 rows, and the room the slash takes between 站防 and 蹲防.
const NORMAL_ROW := 40.0
const NORMAL_PITCH := 44.0
const SLASH := 16.0
## Guard by move level: high must be blocked standing, low crouching, mid either way.
const GUARDS := {"high": "站防", "low": "蹲防"}
const LOW := Color("ff9aa8")
## Move lines on the character pages: the input, name and description columns and, on supers,
## the cost column at the right end; the room between two groups.
const MOVE_ROW := 44.0
const MOVE_PITCH := 48.0
const GLYPH_WIDTH := 236.0
const NAME_WIDTH := 276.0
const COST_WIDTH := 112.0
const MOVE_GROUP_GAP := 18.0
const COMBO_ROW := 44.0
const COMBO_PITCH := 48.0
const COMBO_LEGEND := "j. 空中 · 5 站立 · 2 蹲下"
const SUPER_NOTE := "觉醒：站定发动 10 秒，普通技命中时发动 6 秒。觉醒中使用超杀：伤害 110%，耗 1 格并保留觉醒；MAX 耗 1 格并耗尽觉醒。"

var menu: Control
var catalog: RefCounted
var title_font: Font
var body_font: Font
var numeric_font: Font
## 破墨宿命: ink on paper. The text colours and the outline the current look draws with.
var paper: bool = false
var ink: Color = Kit.PAPER
var ink_soft: Color = Kit.PAPER_DIM
var outline: int = 3

func _init(owner: Control) -> void:
	menu = owner
	catalog = owner.catalog
	title_font = catalog.title_font
	body_font = catalog.body_font
	numeric_font = catalog.numeric_font

## The faces move_row() takes: title, body and numerals.
func fonts() -> Array[Font]:
	return [title_font, body_font, numeric_font]

## Builds `tab`'s page for fighter `id` into the menu's current host (the tab layer).
func build(tab: String, id: String) -> void:
	paper = Haku.active()
	ink = Haku.SUMI if paper else Kit.PAPER
	ink_soft = Haku.SUMI_SOFT if paper else Kit.PAPER_DIM
	outline = 0 if paper else 3
	var general: Dictionary = {"start": _start, "modes": _modes, "basics": _basics}
	if general.has(tab):
		menu.paint(Rect2(0, 0, 1280, 720), general[tab])
		return
	var definition: Resource = menu.app.combat.catalog.characters[id]
	var painter: Callable = {"normals": _normals, "specials": _specials, "moves": _moves}.get(tab, _moves)
	menu.paint(Rect2(0, 0, 1280, 720), func(canvas: Control): painter.call(canvas, definition))

static func baseline(mid: float, font: Font, size: int) -> float:
	return mid + (font.get_ascent(size) - font.get_descent(size)) * 0.5

# --- The look's pieces --------------------------------------------------------------------------

func _caption(canvas: Control, value: String, rect: Rect2, size: int = 16, alpha: float = 1.0, rule_end: float = -1.0) -> float:
	if paper:
		return Haku.caption(canvas, title_font, value, rect, size, alpha, rule_end)
	return Kit.caption(canvas, title_font, value, rect, size, alpha, rule_end)

func _rule(canvas: Control, rect: Rect2) -> void:
	if paper:
		Haku.row_rule(canvas, rect)
	else:
		Kit.row_rule(canvas, rect)

func _key(canvas: Control, value: String, at: Vector2, height: float) -> float:
	if paper:
		return Haku.keycap(canvas, body_font, value, at, height)
	return Kit.keycap(canvas, body_font, value, at, height)

func _pad(canvas: Control, value: String, center: Vector2, radius: float) -> void:
	if paper:
		Haku.pad_glyph(canvas, body_font, value, center, radius)
	else:
		Kit.pad_glyph(canvas, body_font, value, center, radius)

## The "+" of a chord: vermilion on paper, gold on the ink.
func _plus(canvas: Control, at: Vector2) -> void:
	Kit.text_aligned(canvas, numeric_font, "+", at, 15, Haku.SHU if paper else Kit.GOLD, 1)

## The faint tick between a term (or a name) and its detail.
func _divider(canvas: Control, x: float, mid: float) -> void:
	canvas.draw_line(Vector2(x, mid - 9), Vector2(x, mid + 9), Color(Haku.LINE, 0.2) if paper else Color(Kit.GOLD, 0.3), 1.0, true)

## A normal's notation seal ("5A", "j.C"): lacquer with the fighter's colour on the ink; on paper
## an outlined seal, a pale face in an ink rim with the letters in sumi, lighter than the names
## beside it (the fighter's colour does not carry onto the washi).
func _seal(canvas: Control, rect: Rect2, value: String, accent: Color) -> void:
	if not paper:
		Kit.seal(canvas, rect, numeric_font, value, Kit.INK_900, accent.lightened(0.35))
		return
	var face := Kit.chamfer(rect, rect.size.x * 0.12)
	canvas.draw_colored_polygon(face, Color(Haku.PAPER_HI, 0.6))
	canvas.draw_polyline(Kit.closed(face), Color(Haku.SUMI, 0.6), 1.2, true)
	var size := Kit.fitted(numeric_font, value, int(rect.size.y * 0.66), rect.size.x - 6)
	Kit.text_aligned(canvas, numeric_font, value, Vector2(rect.get_center().x, rect.get_center().y + size * 0.36), size, Haku.SUMI_SOFT, 1)

## A footnote under a group: a small diamond and the note in faint text.
func _note(canvas: Control, value: String, at: Vector2) -> void:
	Kit.diamond(canvas, at + Vector2(-10, -5), 2.5, Color(Haku.SHU, 0.8) if paper else Color(Kit.GOLD, 0.7))
	Kit.text(canvas, body_font, value, at, 14, Haku.SUMI_SOFT if paper else Color(Kit.PAPER_DIM, 0.8), 0 if paper else 2)

# --- 基础攻防 -------------------------------------------------------------------------------------

func _basics(canvas: Control) -> void:
	var y := _controls(canvas)
	_hotkeys(canvas, y)
	_groups(canvas, RULES, RIGHT)

## 按键: one row per control with its keys for P1 and P2 (as set in the settings) and on a pad.
## Returns where the next group starts.
func _controls(canvas: Control) -> float:
	var router = menu.app.router
	var x := LEFT.position.x
	var y := LEFT.position.y
	_caption(canvas, "按键", Rect2(x, y, LEFT.size.x, CAPTION), 16, 1.0, KEY_COLUMNS[0] - KEY_COLUMN_WIDTH * 0.5 - 12)
	# A chip's colour, and its rules' (a deeper one on paper).
	var heads := [["P1", Kit.P1, Haku.P1], ["P2", Kit.P2, Haku.P2], ["手柄", Kit.GOLD, Haku.PAD]]
	for i in range(heads.size()):
		_column_head(canvas, heads[i][0], heads[i][1], heads[i][2] if paper else heads[i][1], Vector2(x + KEY_COLUMNS[i], y + CAPTION * 0.5 + 2))
	y += CAPTION
	var keys: Array = [router.current_keys(0), router.current_keys(1)]
	var rows := [["移动 / 跳跃", ""], ["轻攻击", "A"], ["轻体术", "B"], ["重攻击", "C"], ["重体术", "D"], ["觉醒", "B+C"]]
	for r in range(rows.size()):
		var rect := Rect2(x, y, LEFT.size.x, KEY_ROW)
		_rule(canvas, rect)
		var mid := rect.get_center().y
		# The game's buttons centred in a zone of their own, so every name starts on one line.
		var notation: String = rows[r][1]
		if not notation.is_empty():
			var drawn := Glyphs.measure(notation, 22, numeric_font)
			Glyphs.paint(canvas, numeric_font, notation, Vector2(x + 18 + (GLYPH_ZONE - drawn) * 0.5, mid), 22, 1.0, paper)
		Kit.text(canvas, title_font, rows[r][0], Vector2(x + 26 + GLYPH_ZONE, baseline(mid, title_font, 18)), 18, ink, outline)
		for player in range(2):
			var mine: Array = keys[player]
			var names: Array = []
			if r == 0:
				names = [mine[3], mine[0], mine[2], mine[1]].map(func(code: int) -> String: return router.key_name(code))
			elif r < 5:
				names = [router.key_name(mine[3 + r])]
			else:
				names = [router.key_name(mine[5]), router.key_name(mine[6])]
			_keycaps(canvas, names, x + KEY_COLUMNS[player], mid, r == 5)
		var pad_x: float = x + KEY_COLUMNS[2]
		if r == 0:
			_pad_move(canvas, pad_x, mid)
		elif r < 5:
			_pad(canvas, PAD_BUTTONS[r - 1], Vector2(pad_x, mid), 12)
		else:
			_pad(canvas, PAD_BUTTONS[1], Vector2(pad_x - 20, mid), 12)
			_plus(canvas, Vector2(pad_x, mid + 5))
			_pad(canvas, PAD_BUTTONS[2], Vector2(pad_x + 20, mid), 12)
		y += KEY_PITCH
	_note(canvas, "按键可在「游戏设置 · 按键」中修改", Vector2(x + 36, y + 14))
	return y + 26 + GROUP_GAP

## A column's heading on the caption line: the side tags' chip (Kit.side_tag()) in the column's colour
## with the rules of the settings' key table either side.
func _column_head(canvas: Control, label: String, color: Color, line: Color, center: Vector2) -> void:
	var numeric := label.begins_with("P")
	var face: Font = numeric_font if numeric else title_font
	var size := 15 if numeric else 13
	var w := maxf(52.0, Kit.width(face, label, size) + 24)
	var chip := Rect2(center.x - w * 0.5, center.y - 11, w, 22)
	Kit.slant_tag(canvas, face, chip, label, color, size)
	var half := KEY_COLUMN_WIDTH * 0.5
	Kit.rule(canvas, Vector2(center.x - half, center.y), Vector2(chip.position.x - 8, center.y), Color(line, 0.5))
	Kit.rule(canvas, Vector2(chip.end.x + 8, center.y), Vector2(center.x + half, center.y), Color(line, 0.5))

## Keycaps for `names` centred on `x`, apart or joined by "+" (a chord); smaller if they would
## not fit the column (long names bound in the settings).
func _keycaps(canvas: Control, names: Array, x: float, mid: float, chord: bool) -> void:
	var gap := 16.0 if chord else 3.0
	var height := 24.0
	var total := _keycaps_width(names, height, gap)
	if total > KEY_COLUMN_WIDTH - 4:
		height = maxf(15.0, height * (KEY_COLUMN_WIDTH - 4) / total)
		total = _keycaps_width(names, height, gap)
	var at := x - total * 0.5
	for i in range(names.size()):
		at += _key(canvas, names[i], Vector2(at, mid), height)
		if i < names.size() - 1:
			if chord:
				_plus(canvas, Vector2(at + gap * 0.5, mid + 5))
			at += gap

func _keycaps_width(names: Array, height: float, gap: float) -> float:
	var total := gap * (names.size() - 1)
	for name: String in names:
		total += Kit.keycap_width(body_font, name, height)
	return total

## A pad's directions: the D-pad and the left stick.
func _pad_move(canvas: Control, x: float, mid: float) -> void:
	var face := Color(Haku.PAPER_HI, 0.7) if paper else Color(Kit.INK_600.lightened(0.12))
	var edge := Color(Haku.SUMI, 0.55) if paper else Color(Kit.PAPER_DIM, 0.6)
	var pad := Vector2(x - 20, mid)
	var arm := 10.0
	var half := 3.6
	var cross := PackedVector2Array([pad + Vector2(-half, -arm), pad + Vector2(half, -arm), pad + Vector2(half, -half), pad + Vector2(arm, -half),
		pad + Vector2(arm, half), pad + Vector2(half, half), pad + Vector2(half, arm), pad + Vector2(-half, arm), pad + Vector2(-half, half),
		pad + Vector2(-arm, half), pad + Vector2(-arm, -half), pad + Vector2(-half, -half)])
	canvas.draw_colored_polygon(cross, face)
	canvas.draw_polyline(Kit.closed(cross), edge, 1.0, true)
	Kit.text_aligned(canvas, body_font, "/", Vector2(x, mid + 5), 14, Haku.SUMI_DIM if paper else Color(Kit.GOLD, 0.8), 1)
	var stick := Vector2(x + 20, mid)
	canvas.draw_circle(stick, 10.5, Color(Haku.PAPER_HI, 0.5) if paper else Color(Kit.INK_800), true, -1, true)
	canvas.draw_arc(stick, 10.5, 0, TAU, 28, edge, 1.0, true)
	canvas.draw_circle(stick, 6.0, Color(Haku.SUMI, 0.12) if paper else face, true, -1, true)
	canvas.draw_arc(stick, 6.0, 0, TAU, 20, Color(Haku.SUMI, 0.45) if paper else Color(Kit.PAPER_DIM, 0.45), 1.0, true)

## 快捷键 (menu_view.HOTKEYS): a keycap and what it does in each cell, three cells a row.
func _hotkeys(canvas: Control, top: float) -> void:
	var x := LEFT.position.x
	_caption(canvas, "快捷键", Rect2(x, top, LEFT.size.x, CAPTION))
	var hotkeys: Array = menu.HOTKEYS.duplicate(true)
	if OS.has_feature("macos"):
		for item: Array in hotkeys:
			if item[0] in ["F1", "F2", "F3"]:
				item[0] = "fn+" + item[0]
			elif item[0] == "Backspace":
				item[0] = "delete"
	var gap := 8.0
	var w := (LEFT.size.x - gap * 2) / 3.0
	for i in range(hotkeys.size()):
		var rect := Rect2(x + (i % 3) * (w + gap), top + CAPTION + int(i / 3.0) * HOTKEY_PITCH, w, HOTKEY_ROW)
		var mid := rect.get_center().y
		var at := rect.position.x + 14 + _key(canvas, hotkeys[i][0], Vector2(rect.position.x + 14, mid), 24) + 10
		Kit.text(canvas, body_font, hotkeys[i][1], Vector2(at, baseline(mid, body_font, 15)), 15, ink_soft, outline)

## Groups of term and detail rows down a column, from its top, the details of all on one line.
## Returns where the next would start.
func _groups(canvas: Control, groups: Array, column: Rect2, row: float = RULE_ROW, pitch: float = RULE_PITCH) -> float:
	var y := column.position.y
	var room := TERM_WIDTH
	for group: Array in groups:
		for entry: Array in group[1]:
			room = maxf(room, ceilf(Kit.width(title_font, entry[0], TERM_FONT)) + 26.0)
	for group: Array in groups:
		_caption(canvas, group[0], Rect2(column.position.x, y, column.size.x, CAPTION))
		y = _terms(canvas, group[1], Vector2(column.position.x, y + CAPTION), column.size.x, row, pitch, room)
		y += GROUP_GAP - (pitch - row)
		if group.size() > 2:
			_note(canvas, group[2], Vector2(column.position.x + 36, y + 10))
			y += NOTE_ROOM
	return y

## Term and detail rows from `at`; returns the line under the last.
func _terms(canvas: Control, rows: Array, at: Vector2, width: float, row: float, pitch: float, room: float = TERM_WIDTH) -> float:
	var y := at.y
	for entry: Array in rows:
		var rect := Rect2(at.x, y, width, row)
		_rule(canvas, rect)
		var mid := rect.get_center().y
		Kit.text(canvas, title_font, entry[0], Vector2(at.x + 22, baseline(mid, title_font, TERM_FONT)), TERM_FONT, ink, outline)
		var detail_x := at.x + 22 + room
		_divider(canvas, detail_x - 14, mid)
		_detail(canvas, entry[1], Vector2(detail_x, mid), rect.end.x - 16 - detail_x)
		y += pitch
	return y

## A detail from `at` (its left end, on the row's middle): its words, and every {input} among them as
## glyphs; the whole set smaller if it would pass `limit`. Returns the width drawn.
func _detail(canvas: Control, value: String, at: Vector2, limit: float) -> float:
	var parts := value.replace("}", "{").split("{")
	var wide := 0.0
	for i in range(parts.size()):
		wide += Glyphs.measure(parts[i], RULE_GLYPH, numeric_font) if i % 2 == 1 else Kit.width(body_font, parts[i], RULE_FONT)
	var scale := minf(1.0, limit / maxf(1.0, wide))
	var size := int(RULE_FONT * scale)
	var x := at.x
	for i in range(parts.size()):
		if i % 2 == 1:
			x += Glyphs.paint(canvas, numeric_font, parts[i], Vector2(x, at.y), RULE_GLYPH * scale, 1.0, paper)
		else:
			x += Kit.text_aligned(canvas, body_font, parts[i], Vector2(x, baseline(at.y, body_font, size)), size, ink_soft, 0, outline)
	return x - at.x

# --- 新手入门 -------------------------------------------------------------------------------------

func _start(canvas: Control) -> void:
	_groups(canvas, START_RULES, LEFT, WIDE_ROW, WIDE_PITCH)
	var y := _reading(canvas, RIGHT.position)
	_groups(canvas, [FIRST_STEPS], Rect2(RIGHT.position.x, y, RIGHT.size.x, 0), WIDE_ROW, WIDE_PITCH)

## 指令读法: the digits a move is written with, laid out as on a number pad with the way each points
## beside it, then a few inputs read out. Returns where the next group starts.
func _reading(canvas: Control, at: Vector2) -> float:
	_caption(canvas, "指令读法", Rect2(at.x, at.y, RIGHT.size.x, CAPTION))
	var top := at.y + CAPTION + 8.0
	for i in range(9):
		var digit: int = [7, 8, 9, 4, 5, 6, 1, 2, 3][i]
		var cell := Rect2(Vector2(at.x + 22, top) + Vector2(i % 3, i / 3) * (PAD_CELL + Vector2(PAD_GAP, PAD_GAP)), PAD_CELL)
		_pad_cell(canvas, cell, digit)
	var x := at.x + 22 + PAD_CELL.x * 3 + PAD_GAP * 2 + 24
	var high := PAD_CELL.y * 3 + PAD_GAP * 2
	var pitch := high / READING.size()
	for i in range(READING.size()):
		var row := Rect2(x, top + pitch * i, at.x + RIGHT.size.x - x, pitch - 4.0)
		if i < READING.size() - 1:
			_rule(canvas, row)
		var mid := row.get_center().y
		_seal(canvas, Rect2(x + 6, mid - 12, 52, 24), READING[i][0], Kit.GOLD)
		_detail(canvas, READING[i][1], Vector2(x + 74, mid), row.end.x - 8 - (x + 74))
	_note(canvas, READING_NOTE, Vector2(at.x + 36, top + high + 22))
	return top + high + 30 + GROUP_GAP

## One key of the number pad: the digit and the way it points (5 a dot: no direction).
func _pad_cell(canvas: Control, cell: Rect2, digit: int) -> void:
	var face := Kit.chamfer(cell, 4.0)
	if paper:
		canvas.draw_colored_polygon(face, Color(Haku.PAPER_HI, 0.55))
		canvas.draw_polyline(Kit.closed(face), Color(Haku.SUMI, 0.34), 1.0, true)
	else:
		Kit.gradient_fill(canvas, face, Color(Kit.INK_600, 0.6), Color(Kit.INK_800, 0.7))
		canvas.draw_polyline(Kit.closed(face), Color(Kit.GOLD, 0.34), 1.0, true)
	var mid := cell.get_center().y
	Kit.text_aligned(canvas, numeric_font, str(digit), Vector2(cell.position.x + 16, baseline(mid, numeric_font, 19)), 19, ink, 1, outline)
	Glyphs.paint(canvas, numeric_font, str(digit), Vector2(cell.end.x - 31, mid), 23, 1.0, paper)

# --- 模式说明 -------------------------------------------------------------------------------------

func _modes(canvas: Control) -> void:
	_groups(canvas, MODES, LEFT, WIDE_ROW, WIDE_PITCH)
	var x := RIGHT.position.x
	var y := RIGHT.position.y
	_caption(canvas, "天梯段位", Rect2(x, y, RIGHT.size.x, CAPTION))
	y += CAPTION
	_ranks(canvas, Rect2(x, y, RIGHT.size.x, RANK_STRIP))
	y = _terms(canvas, RANKED_RULES, Vector2(x, y + RANK_STRIP + WIDE_PITCH - WIDE_ROW), RIGHT.size.x, WIDE_ROW, WIDE_PITCH)
	y += GROUP_GAP - (WIDE_PITCH - WIDE_ROW)
	_caption(canvas, "联机", Rect2(x, y, RIGHT.size.x, CAPTION))
	y += CAPTION
	_signals(canvas, Vector2(x + 22 + TERM_WIDTH, y + WIDE_ROW * 0.5))
	_terms(canvas, LINK_RULES, Vector2(x, y), RIGHT.size.x, WIDE_ROW, WIDE_PITCH)

## The six ranks, lowest first: each crest over its name and the points it starts at.
func _ranks(canvas: Control, area: Rect2) -> void:
	_rule(canvas, area)
	var cell := (area.size.x - 24.0) / RankArt.NAMES.size()
	for rank in range(RankArt.NAMES.size()):
		var center := area.position.x + 12.0 + cell * (rank + 0.5)
		RankArt.crest(canvas, Vector2(center, area.position.y + 24), 15.0, rank)
		var name_wide := Kit.width(title_font, RankArt.NAMES[rank], 15)
		var points := str(RankArt.THRESHOLDS[rank])
		var left := center - (name_wide + 6.0 + Kit.width(numeric_font, points, 14)) * 0.5
		var line := area.position.y + 58.0
		Kit.text(canvas, title_font, RankArt.NAMES[rank], Vector2(left, baseline(line, title_font, 15)), 15, RankArt.tint(rank, paper), outline)
		Kit.text(canvas, numeric_font, points, Vector2(left + name_wide + 6.0, baseline(line, numeric_font, 14)), 14, ink_soft, outline)

## 信号's detail: the three grades in their bars and colours, each with what it means.
func _signals(canvas: Control, at: Vector2) -> void:
	var x := at.x
	for grade: Array in SIGNALS:
		x += NetSignal.draw(canvas, Vector2(x, baseline(at.y, body_font, RULE_FONT)), grade[0], "", numeric_font, RULE_FONT, paper, 1.0, outline) + 8.0
		x += Kit.text_aligned(canvas, body_font, grade[1], Vector2(x, baseline(at.y, body_font, RULE_FONT)), RULE_FONT, ink_soft, 0, outline) + 28.0

# --- The character pages ----------------------------------------------------------------------

## 普通技: the ground normals in the left column, the air normals in the right one; each row is the
## notation seal, the name (and 扫倒 for a sweep) and, at the right end, how it is blocked.
func _normals(canvas: Control, definition: Resource) -> void:
	var accent: Color = definition.accent
	var keys: Array = definition.normals.keys()
	var ground := keys.filter(func(key: String) -> bool: return not key.begins_with("j"))
	var air := keys.filter(func(key: String) -> bool: return key.begins_with("j"))
	_normal_group(canvas, "地面", ground, definition, accent, LEFT.position)
	_normal_group(canvas, "空中", air, definition, accent, RIGHT.position)

## One column of normals under its caption.
func _normal_group(canvas: Control, caption: String, keys: Array, definition: Resource, accent: Color, at: Vector2) -> void:
	var x := at.x
	var y := at.y
	var width := LEFT.size.x
	_caption(canvas, caption, Rect2(x, y, width, CAPTION))
	y += CAPTION
	for key: String in keys:
		var move: Resource = definition.normals[key]
		var rect := Rect2(x, y, width, NORMAL_ROW)
		_rule(canvas, rect)
		var mid := rect.get_center().y
		_seal(canvas, Rect2(x + 14, mid - 12, 46, 24), key, accent)
		var name_x := x + 78
		Kit.text(canvas, title_font, move.display_name, Vector2(name_x, baseline(mid, title_font, 17)), 17, ink, outline)
		if move.knockdown:
			_tag(canvas, "扫倒", Vector2(name_x + Kit.width(title_font, move.display_name, 17) + 12, mid))
		_guard(canvas, move.level, rect.end.x - 22, mid)
		y += NORMAL_PITCH

## How a normal is blocked, ending at `right`: 站防 in gold, 蹲防 in pink; a move blocked either way
## shows both, each in its own colour, joined by the gold slash of the input notation (A / C).
func _guard(canvas: Control, level: String, right: float, mid: float) -> void:
	var parts: Array = [GUARDS[level]] if GUARDS.has(level) else ["站防", "蹲防"]
	var x := right
	for i in range(parts.size() - 1, -1, -1):
		var label: String = parts[i]
		x -= Kit.width(title_font, label, 15)
		var tone: Color = (Haku.PAD if label == "站防" else Haku.SHU) if paper else (Kit.GOLD_HI if label == "站防" else LOW)
		Kit.text(canvas, title_font, label, Vector2(x, baseline(mid, title_font, 15)), 15, tone, outline)
		if i > 0:
			x -= SLASH
			Kit.text_aligned(canvas, numeric_font, "/", Vector2(x + SLASH * 0.5, baseline(mid, numeric_font, 15)), 15, Haku.SUMI_DIM if paper else Kit.GOLD, 1)

## A small crimson tag after a name (扫倒).
func _tag(canvas: Control, label: String, at: Vector2) -> void:
	var w := Kit.width(title_font, label, 12) + 14
	var chip := Rect2(at.x, at.y - 9, w, 18)
	if paper:
		canvas.draw_colored_polygon(Kit.slant(chip, 4), Haku.SHU)
	else:
		canvas.draw_colored_polygon(Kit.slant(chip, 4), Color(Kit.CRIMSON_DEEP, 0.95))
		canvas.draw_polyline(Kit.closed(Kit.slant(chip, 4)), Color(Kit.CRIMSON, 0.9), 1.0, true)
	Kit.text_aligned(canvas, title_font, label, Vector2(chip.get_center().x, baseline(at.y, title_font, 12)), 12, Haku.PAPER_HI if paper else Kit.GOLD_HI, 1)

## 特殊技·派生: the command normals and target combos, then the sample combos.
func _specials(canvas: Control, definition: Resource) -> void:
	var x := TABLE.position.x
	var y := TABLE.position.y
	_caption(canvas, "特殊技与派生", Rect2(x, y, TABLE.size.x, CAPTION))
	y += CAPTION
	var rows := mini(5, definition.advanced_list.size())
	if rows == 0:
		Kit.text(canvas, body_font, "该角色的特殊技与派生连续技将在后续版本加入。", Vector2(x + 22, y + 28), 16, ink_soft, 0 if paper else 2)
		y += MOVE_PITCH
	for i in range(rows):
		var row: Dictionary = definition.advanced_list[i]
		_move_line(canvas, Rect2(x, y, TABLE.size.x, MOVE_ROW), row.input, row.name, row.description)
		y += MOVE_PITCH
	y += MOVE_GROUP_GAP - (MOVE_PITCH - MOVE_ROW)
	var legend := Kit.width(body_font, COMBO_LEGEND, 14)
	_caption(canvas, "连段示例", Rect2(x, y, TABLE.size.x, CAPTION), 16, 1.0, TABLE.size.x - legend - 24)
	Kit.text_aligned(canvas, body_font, COMBO_LEGEND, Vector2(x + TABLE.size.x - 4, baseline(y + CAPTION * 0.5 + 2, body_font, 14)), 14, Haku.SUMI_SOFT if paper else Kit.PAPER_DIM, 2, 0 if paper else 2)
	y += CAPTION
	for combo: String in definition.combos:
		_combo(canvas, Rect2(x, y, TABLE.size.x, COMBO_ROW), combo, definition.accent)
		y += COMBO_PITCH

## One sample combo: each step a notation seal (normals) or glyphs (motions), joined by arrows.
func _combo(canvas: Control, rect: Rect2, combo: String, accent: Color) -> void:
	_rule(canvas, rect)
	var mid := rect.get_center().y
	var x := rect.position.x + 20
	var steps := combo.split("→")
	for i in range(steps.size()):
		x += _step(canvas, steps[i].strip_edges(), Vector2(x, mid), accent)
		if i < steps.size() - 1:
			var tail := Vector2(x + 12, mid)
			var tip := tail + Vector2(16, 0)
			var tone := Haku.SUMI_DIM if paper else Color(Kit.GOLD, 0.75)
			canvas.draw_line(tail, tip, tone, 1.5, true)
			canvas.draw_polyline(PackedVector2Array([tip + Vector2(-5, -4), tip, tip + Vector2(-5, 4)]), tone, 1.5, true)
			x += 40

## Draws a combo step at `at` (left edge, centred) and returns its width: a normal ("2B", "j.C")
## as a notation seal like the frame table's, a motion ("236A", "236236AC") as glyphs.
func _step(canvas: Control, step: String, at: Vector2, accent: Color) -> float:
	var normal := RegEx.create_from_string("^(j\\.)?[1-9]?[ABCD]$")
	if normal.search(step) != null:
		var w := maxf(44.0, Kit.width(numeric_font, step, 15) + 20)
		_seal(canvas, Rect2(at.x, at.y - 11, w, 22), step, accent)
		return w
	var motion := RegEx.create_from_string("^(j\\.)?([1-9]{2,})([ABCD]+)$").search(step)
	if motion != null:
		var buttons := PackedStringArray()
		for button in motion.get_string(3):
			buttons.append(button)
		return Glyphs.paint(canvas, numeric_font, motion.get_string(1) + motion.get_string(2) + " + " + "+".join(buttons), at, 22, 1.0, paper)
	return Kit.text_aligned(canvas, body_font, step, Vector2(at.x, baseline(at.y, body_font, 16)), 16, ink, 0, outline)

## 必杀与奥义: the specials (ground and air), then the super, the MAX and the awakening with their
## cost as gauge stocks, and how they work while awakened.
func _moves(canvas: Control, definition: Resource) -> void:
	var x := TABLE.position.x
	var y := TABLE.position.y
	var specials: Array = definition.move_list.filter(func(row: Dictionary) -> bool: return not str(row.input).begins_with("236236"))
	var supers: Array = definition.move_list.filter(func(row: Dictionary) -> bool: return str(row.input).begins_with("236236"))
	_caption(canvas, "必杀技", Rect2(x, y, TABLE.size.x, CAPTION))
	y += CAPTION
	for row: Dictionary in specials:
		_move_line(canvas, Rect2(x, y, TABLE.size.x, MOVE_ROW), row.input, row.name, row.description)
		y += MOVE_PITCH
	y += MOVE_GROUP_GAP - (MOVE_PITCH - MOVE_ROW)
	_caption(canvas, "超杀与觉醒", Rect2(x, y, TABLE.size.x, CAPTION))
	y += CAPTION
	for row: Dictionary in supers:
		var cost := split_cost(row.description)
		var input: String = row.input
		_move_line(canvas, Rect2(x, y, TABLE.size.x, MOVE_ROW), input, row.name, cost[0], maxi(1, cost[1]), input.contains("A+C"))
		y += MOVE_PITCH
	var awakening: Resource = definition.awakening
	if awakening != null:
		_move_line(canvas, Rect2(x, y, TABLE.size.x, MOVE_ROW), "B+C", awakening.display_name, awakening.effect_summary(), 2, false)
		y += MOVE_PITCH
	_note(canvas, SUPER_NOTE, Vector2(x + 36, y + 14))

## A super's description without its cost, and the cost: ["多段水龙斩", 1, true] from
## "多段水龙斩 · 1格"; [description, 0, false] when it names none. The third item says MAX.
static func split_cost(description: String) -> Array:
	var found := RegEx.create_from_string("\\s*·\\s*(\\d)\\s*格\\s*(MAX)?\\s*$").search(description)
	if found == null:
		return [description, 0, false]
	return [description.substr(0, found.get_start()), int(found.get_string(1)), not found.get_string(2).is_empty()]

## One move on one line of a character page: the input as glyphs, the name, then past a gold
## tick the description, and with `stocks` the cost at the right end as gauge stocks (MAX when
## `max_tag`).
func _move_line(canvas: Control, rect: Rect2, input: String, title: String, description: String, stocks: int = 0,
		max_tag: bool = false) -> void:
	_rule(canvas, rect)
	var mid := rect.get_center().y
	Glyphs.paint(canvas, numeric_font, input, Vector2(rect.position.x + 18, mid), 22, 1.0, paper)
	var name_x := rect.position.x + 18 + GLYPH_WIDTH
	var name_size := Kit.fitted(title_font, title, 18, NAME_WIDTH - 24)
	Kit.text(canvas, title_font, title, Vector2(name_x, baseline(mid, title_font, name_size)), name_size, ink, outline)
	var detail_x := name_x + NAME_WIDTH
	_divider(canvas, detail_x - 14, mid)
	var limit := rect.end.x - 16 - (COST_WIDTH if stocks > 0 else 0.0) - detail_x
	var size := Kit.fitted(body_font, description, 15, limit)
	Kit.text(canvas, body_font, description, Vector2(detail_x, baseline(mid, body_font, size)), size, ink_soft, 0 if paper else 2)
	if stocks > 0:
		var label := "MAX" if max_tag else "%d 格" % stocks
		var face: Font = numeric_font if max_tag else title_font
		var label_width := Kit.width(face, label, 15)
		var radius := 4.5
		var drawn := 2 * radius * 2.7 + radius * 2.0
		var start := rect.end.x - 16 - COST_WIDTH * 0.5 - (drawn + 8 + label_width) * 0.5
		if paper:
			Haku.stocks(canvas, Vector2(start + radius, mid), stocks, 3)
			Kit.text(canvas, face, label, Vector2(start + drawn + 8, baseline(mid, face, 15)), 15, Haku.SHU if max_tag else ink)
		else:
			Kit.stocks(canvas, Vector2(start + radius, mid), stocks, 3, radius)
			Kit.text(canvas, face, label, Vector2(start + drawn + 8, baseline(mid, face, 15)), 15, Kit.GOLD_HI if max_tag else Kit.PAPER, 3)

## One move of the pause menu's 招式速查 above its hairline: the input as glyphs, then the name
## over the description, the two lines further apart as the row grows. `faces` are the title,
## body and numeral fonts; `paper` draws it in ink (破墨宿命's sheet).
static func move_row(canvas: CanvasItem, faces: Array[Font], rect: Rect2, input: String, title: String, description: String,
		glyph_width: float = GLYPH_WIDTH, glyph_height: float = 22.0, paper: bool = false) -> void:
	var title_face: Font = faces[0]
	var body_face: Font = faces[1]
	var numeral_face: Font = faces[2]
	if paper:
		Haku.row_rule(canvas, rect)
	else:
		Kit.row_rule(canvas, rect)
	var mid := rect.get_center().y
	Glyphs.paint(canvas, numeral_face, input, Vector2(rect.position.x + 18, mid), glyph_height, 1.0, paper)
	var tx := rect.position.x + 18 + glyph_width
	var limit := rect.end.x - 16 - tx
	var name_size := Kit.fitted(title_face, title, 18, limit)
	# The name's baseline and the description's: the pair centred on the row.
	var gap := clampf(rect.size.y * 0.4, 19.0, 23.0)
	var top := mid - (gap - 10.0) * 0.5
	Kit.text(canvas, title_face, title, Vector2(tx, top), name_size, Haku.SUMI if paper else Kit.PAPER, 0 if paper else 3)
	var description_size := Kit.fitted(body_face, description, 15, limit)
	Kit.text(canvas, body_face, description, Vector2(tx, top + gap), description_size, Haku.SUMI_DIM if paper else Kit.PAPER_DIM, 0 if paper else 2)
