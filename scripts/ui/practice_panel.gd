extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Row = preload("res://scripts/ui/settings_row.gd")
const Cycler = preload("res://scripts/ui/option_cycler.gd")
## Choices as [value, label]: practice_controller.guard_mode (named as the HUD's practice line
## names it, hud_view.GUARD_NAMES), meter_mode (in meter order; 2 格 is mode 4),
## awakening_infinite and the HUD's practice_details.
const GUARDS := [[0, "站立不防"], [1, "站立防御"], [2, "蹲下防御"], [3, "首击后防"]]
const METERS := [[0, "0 格"], [1, "1 格"], [4, "2 格"], [2, "3 格"], [3, "无限"]]
const AWAKENING := [[false, "正常"], [true, "无限"]]
const SWITCH := [[false, "关"], [true, "开"]]
## The card, centred, and the margin of the list inside it.
const CARD := Rect2(340, 120, 600, 480)
const CARD_PAD := 32.0
const ROW := 44.0
const PITCH := 48.0
const CAPTION := 32.0
const GROUP_GAP := 14.0
## The row's labels take this much; the chips line up right of it, flush with the card's margin.
const LABEL_WIDTH := 120.0
const BUTTON := 48.0
const PAIR_WIDTH := 176.0
const PAIR_GAP := 20.0
## 破墨宿命: the plates cast a shadow, so the pair stands further apart.
const INK_PAIR_GAP := 48.0
## 恢复默认: a small button fitted to its label, at the card's top right on the title's line.
const DEFAULTS := Vector2(116, 36)
const DEFAULTS_FONT := 16
## The title's centre line from the card's top (its baseline sits 14 lower).
const TITLE_MID := 56.0
var menu: Control
var app: Node
var _y: float = 0.0
var _left: float = 0.0
var _width: float = 0.0
var _rows: int = 0

func build(owner: Control) -> void:
	menu = owner
	app = menu.app
	menu.paint(CARD, _draw_card)
	_left = CARD.position.x + CARD_PAD
	_width = CARD.size.x - CARD_PAD * 2
	_y = CARD.position.y + 112
	var controller = app.practice_controller
	_caption("木桩")
	var guard := _choice("practice_guard", "防御", GUARDS, controller.guard_mode, func(mode: Variant) -> void:
		controller.guard_mode = int(mode)
		controller.first_hit = false)
	_y += GROUP_GAP
	_caption("辅助")
	var meter := _choice("practice_meter", "呼吸槽", METERS, controller.meter_mode, func(mode: Variant) -> void:
		controller.meter_mode = int(mode)
		controller.apply_meter(app.combat))
	var awakening := _choice("practice_awakening", "觉醒时间", AWAKENING, controller.awakening_infinite, func(on: Variant) -> void:
		controller.awakening_infinite = on
		app.combat.awakening_infinite = on)
	var details := _choice("practice_details", "输入指导", SWITCH, app.view.hud.practice_details, func(on: Variant) -> void:
		app.view.hud.practice_details = on)
	var corner := Vector2(CARD.end.x - CARD_PAD - DEFAULTS.x, CARD.position.y + TITLE_MID - DEFAULTS.y * 0.5)
	var defaults: Button = menu.button("practice_defaults", "恢复默认", Rect2(corner, DEFAULTS), _restore, false, false, DEFAULTS_FONT)
	var top := _y + 18.0
	var gap := INK_PAIR_GAP if Haku.active() else PAIR_GAP
	var start := CARD.position.x + roundf((CARD.size.x - PAIR_WIDTH * 2.0 - gap) * 0.5)
	var resume: Button = menu.button("resume", "继续练习", Rect2(start, top, PAIR_WIDTH, BUTTON), func(): app.set_paused(false), false, false, 20)
	resume.main_action = true
	var reset: Button = menu.button("practice_reset", "重置练习", Rect2(start + PAIR_WIDTH + gap, top, PAIR_WIDTH, BUTTON),
		func(): app.reset_practice(); app.set_paused(false), false, false, 20)
	menu.reveal()
	_link(defaults, [guard, meter, awakening, details], resume, reset)
	resume.grab_focus()

## 恢复默认: the practice options back to their defaults, applied at once and shown in the rows.
func _restore() -> void:
	var controller = app.practice_controller
	controller.restore_defaults(app.combat)
	app.view.hud.practice_details = false
	var shown := {"practice_guard": controller.guard_mode, "practice_meter": controller.meter_mode,
		"practice_awakening": controller.awakening_infinite, "practice_details": app.view.hud.practice_details}
	for id: String in shown:
		var option: Control = menu.actions[id]
		for index in range(option.item_count):
			if option.get_item_metadata(index) == shown[id]:
				option.select(index)

## 恢复默认 at the top, then down along the rows, on to the buttons and round to the top; ←/→
## between the side-by-side buttons (the rows' chips take ←/→ themselves, 恢复默认 stays).
## Tab / Shift+Tab walk everything in reading order.
func _link(defaults: Button, rows: Array[Control], resume: Button, reset: Button) -> void:
	menu.hook_controls()
	var ring: Array[Control] = [defaults]
	ring.append_array(rows)
	ring.append_array([resume, reset])
	for i in range(ring.size()):
		ring[i].focus_previous = ring[i].get_path_to(ring[posmod(i - 1, ring.size())])
		ring[i].focus_next = ring[i].get_path_to(ring[(i + 1) % ring.size()])
	_vertical(defaults, resume, rows[0])
	for i in range(rows.size()):
		_vertical(rows[i], defaults if i == 0 else rows[i - 1], resume if i == rows.size() - 1 else rows[i + 1])
	for node: Button in [resume, reset]:
		_vertical(node, rows[rows.size() - 1], defaults)
	defaults.focus_neighbor_left = defaults.get_path_to(defaults)
	defaults.focus_neighbor_right = defaults.get_path_to(defaults)
	resume.focus_neighbor_left = resume.get_path_to(resume)
	resume.focus_neighbor_right = resume.get_path_to(reset)
	reset.focus_neighbor_left = reset.get_path_to(resume)
	reset.focus_neighbor_right = reset.get_path_to(reset)

func _vertical(node: Control, above: Control, below: Control) -> void:
	node.focus_neighbor_top = node.get_path_to(above)
	node.focus_neighbor_bottom = node.get_path_to(below)

# --- Rows -------------------------------------------------------------------------------------

func _caption(text: String) -> void:
	var line := Row.new()
	line.caption = true
	line.text = text
	line.font = menu.catalog.title_font
	line.font_size = 16
	line.position = Vector2(_left, _y)
	line.size = Vector2(_width, CAPTION)
	line.intro_delay = _rows * 0.025
	menu.add_child(line)
	_rows += 1
	_y += CAPTION

## A row whose value is one of `items` ([value, label]); `changed` gets the chosen value.
func _choice(id: String, text: String, items: Array, current: Variant, changed: Callable) -> Control:
	var line := Row.new()
	line.text = text
	line.font = menu.catalog.title_font
	line.position = Vector2(_left, _y)
	line.size = Vector2(_width, ROW)
	line.intro_delay = _rows * 0.025
	menu.add_child(line)
	_rows += 1
	_y += PITCH
	var option := Cycler.new()
	option.name = id
	option.font = menu.catalog.title_font
	option.spread = true
	option.position = line.position
	option.size = line.size
	option.value_rect = Rect2(LABEL_WIDTH, 0, _width - LABEL_WIDTH, ROW)
	var values: Array = []
	for item: Array in items:
		option.add_item(item[1])
		option.set_item_metadata(option.item_count - 1, item[0])
		values.append(item[0])
	option.select(maxi(0, values.find(current)))
	option.item_selected.connect(func(index: int) -> void: changed.call(option.get_item_metadata(index)))
	menu.add_child(option)
	menu.actions[id] = option
	line.watch(option)
	return option

# --- Drawing ----------------------------------------------------------------------------------

## The exit dialog's card: ink, a gilt frame, the title over a gold rule.
func _draw_card(canvas: Control) -> void:
	var rect := Rect2(Vector2.ZERO, canvas.size)
	if Haku.active():
		Haku.leaf(canvas, rect)
		Kit.text(canvas, menu.catalog.display_font, "练习设置", Vector2(CARD_PAD, TITLE_MID + 14), 40, Haku.SUMI)
		return
	var shape := Kit.chamfer(rect, 16, 5)
	Kit.gradient_fill(canvas, shape, Color(Kit.INK_700, 0.96), Color(Kit.INK_900, 0.97))
	Kit.frame(canvas, shape, Kit.GOLD, 0.9, 2.0, 1.0)
	Kit.text(canvas, menu.catalog.display_font, "练习设置", Vector2(CARD_PAD, TITLE_MID + 14), 40, Kit.PAPER, 5)
	Kit.rule_out(canvas, Vector2(CARD_PAD, 90), Vector2(rect.size.x - CARD_PAD, 90), Color(Kit.GOLD, 0.7))
