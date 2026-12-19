extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const TextField = preload("res://scripts/ui/text_field.gd")
## A confirm card: its width, its height without and with the line under the question, and the
## buttons' size and gap.
const CONFIRM_WIDTH := 480.0
const CONFIRM_HEIGHT := 216.0
const CONFIRM_BODY := 40.0
## The second, smaller line under the first (`note`: 天梯匹配's rules).
const CONFIRM_NOTE := 30.0
const BUTTON_SIZE := Vector2(200, 50)
const BUTTON_GAP := 16.0
## A card's text field: its height, where it starts under the line, and the room it adds.
const FIELD_HEIGHT := 46.0
const FIELD_TOP := 152.0
const FIELD_ROOM := 64.0
## A warning in the line (warn()).
const ERROR := Color("ff8197")
const LIST_WIDTH := 300.0
const LIST_ROW := Vector2(212, 44)
const LIST_PITCH := 52.0
const LIST_TOP := 120.0
const LIST_FOOT := 34.0
const LIST_FONT := 20

## What it is ("menu", "quit", ...), for the layer and the tests.
var id: String = ""
var heading: String = ""
var body: String = ""
var note: String = ""
var details: Array = []
var progress := -1.0
var list: bool = false
var card: Rect2
var buttons: Array[Button] = []
## What Esc / B does; null closes the dialog.
var cancel: Callable
## The card's text field (text_field.gd), null without one, and whether the line warns.
var field: Control = null
var warning: bool = false
## The line as the spec gave it, back once the text changes after a warning.
var _calm: String = ""
## Seconds after opening during which a press is not taken.
var guard: float = 0.0
## Seconds it stays up (negative: until answered) and what runs when they are out.
var countdown: float = -1.0
var timeout: Callable
var time: float = 0.0
var menu: Control
var _fired: bool = false

func _init() -> void:
	name = "SystemDialog"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP

## Builds the dialog `spec` describes inside `host` (a MenuView, whose button() makes the buttons):
## id, heading, body, note, list (bool), buttons ([id, label, callback]), focus (the button that
## opens with the focus), cancel, guard, countdown, elapsed (seconds of it already gone: a dialog
## taking another's place goes on with its countdown), timeout and field: {id, text, placeholder,
## max_length, submit (Enter in it), edit (opens with the focus in it, typing)}.
func build(host: Control, spec: Dictionary) -> void:
	menu = host
	id = str(spec.get("id", ""))
	heading = str(spec.get("heading", ""))
	body = str(spec.get("body", ""))
	note = str(spec.get("note", ""))
	details = spec.get("details", [])
	progress = float(spec.get("progress", -1.0))
	_calm = body
	list = bool(spec.get("list", false))
	cancel = spec.get("cancel", Callable())
	guard = float(spec.get("guard", 0.0))
	countdown = float(spec.get("countdown", -1.0))
	timeout = spec.get("timeout", Callable())
	time = float(spec.get("elapsed", 0.0))
	var entries: Array = spec.get("buttons", [])
	var asks: Dictionary = spec.get("field", {})
	var brush := Haku.active()
	if list:
		var height := LIST_TOP + LIST_PITCH * entries.size() - (LIST_PITCH - LIST_ROW.y) + LIST_FOOT
		card = Rect2(640.0 - LIST_WIDTH * 0.5, roundf(360.0 - height * 0.5), LIST_WIDTH, height)
	else:
		var lined := not body.is_empty() or not asks.is_empty()
		var height := CONFIRM_HEIGHT + (CONFIRM_BODY if lined else 0.0) + (FIELD_ROOM if not asks.is_empty() else 0.0) \
			+ (CONFIRM_NOTE if not note.is_empty() else 0.0)
		card = Rect2(640.0 - CONFIRM_WIDTH * 0.5, roundf(360.0 - height * 0.5), CONFIRM_WIDTH, height)
		if id == "update":
			height += 30.0 * details.size() + (32.0 if progress >= 0.0 else 0.0)
			card = Rect2(310, roundf(360 - height * 0.5), 660, height)
	host.add_child(self)
	if not asks.is_empty() and not list:
		_add_field(host, asks)
	var total := BUTTON_SIZE.x * entries.size() + BUTTON_GAP * (entries.size() - 1)
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var node: Button
		if list:
			var bounds := Rect2(Vector2(640.0 - LIST_ROW.x * 0.5, card.position.y + LIST_TOP + i * LIST_PITCH), LIST_ROW)
			node = host.button(entry[0], entry[1], bounds, entry[2], false, false, LIST_FONT)
			node.list_row = true
		else:
			var x := 640.0 - total * 0.5 + i * (BUTTON_SIZE.x + BUTTON_GAP)
			var bounds := Rect2(Vector2(x, card.end.y - 34.0 - BUTTON_SIZE.y), BUTTON_SIZE)
			node = host.button(entry[0], entry[1], bounds, entry[2], false, false, 20)
		# 破墨宿命's card is paper (ink buttons); 金屏雪月's is ink.
		node.on_ink = not brush
		host.remove_child(node)
		add_child(node)
		buttons.append(node)
	_link()
	var focus := clampi(int(spec.get("focus", 0)), 0, maxi(buttons.size() - 1, 0))
	if field != null and bool(asks.get("edit", false)):
		field.start_typing()
	elif not buttons.is_empty():
		buttons[focus].grab_focus()
	# The host stays quiet through the build (no tick for the first focus), then moves sound.
	host.call_deferred("_unquiet")

func _add_field(host: Control, asks: Dictionary) -> void:
	field = TextField.new()
	field.name = str(asks.get("id", "dialog_field"))
	field.font = host.catalog.body_font
	field.font_size = 20
	field.position = Vector2(card.position.x + 30, card.position.y + FIELD_TOP)
	field.size = Vector2(card.size.x - 60, FIELD_HEIGHT)
	field.edit.text = str(asks.get("text", ""))
	field.edit.placeholder_text = str(asks.get("placeholder", ""))
	field.edit.max_length = int(asks.get("max_length", 0))
	var submit: Callable = asks.get("submit", Callable())
	if submit.is_valid():
		field.submitted.connect(func(_text: String) -> void: submit.call())
	add_child(field)
	host.actions[field.name] = field.edit

## The line under the heading says what is wrong (in the error colour) until the text changes.
func warn(text: String) -> void:
	body = text
	warning = true
	queue_redraw()
	if field != null and not field.edit.text_changed.is_connected(_unwarn):
		field.edit.text_changed.connect(_unwarn)

func _unwarn(_text: String) -> void:
	if warning:
		warning = false
		body = _calm
		queue_redraw()

## Links only once every button sits in the dialog (paths taken mid-move would point at the old
## spot): a list is a ring up and down, a confirm row a ring across; a field sits above the row.
func _link() -> void:
	for i in range(buttons.size()):
		var node := buttons[i]
		var previous := buttons[posmod(i - 1, buttons.size())]
		var next := buttons[(i + 1) % buttons.size()]
		node.focus_previous = node.get_path_to(previous)
		node.focus_next = node.get_path_to(next)
		if list:
			node.focus_neighbor_top = node.get_path_to(previous)
			node.focus_neighbor_bottom = node.get_path_to(next)
			node.focus_neighbor_left = node.get_path_to(node)
			node.focus_neighbor_right = node.get_path_to(node)
		else:
			node.focus_neighbor_left = node.get_path_to(previous)
			node.focus_neighbor_right = node.get_path_to(next)
			node.focus_neighbor_top = node.get_path_to(previous)
			node.focus_neighbor_bottom = node.get_path_to(next)
	if field == null or buttons.is_empty():
		return
	var edit: LineEdit = field.edit
	edit.focus_neighbor_top = edit.get_path_to(edit)
	edit.focus_neighbor_left = edit.get_path_to(edit)
	edit.focus_neighbor_right = edit.get_path_to(edit)
	edit.focus_neighbor_bottom = edit.get_path_to(buttons[0])
	edit.focus_next = edit.get_path_to(buttons[0])
	edit.focus_previous = edit.get_path_to(buttons[buttons.size() - 1])
	buttons[0].focus_previous = buttons[0].get_path_to(edit)
	buttons[buttons.size() - 1].focus_next = buttons[buttons.size() - 1].get_path_to(edit)
	for node in buttons:
		node.focus_neighbor_top = node.get_path_to(edit)
		node.focus_neighbor_bottom = node.get_path_to(node)

## Seconds left on the countdown (0 without one).
func seconds_left() -> int:
	return maxi(0, ceili(countdown - time)) if countdown >= 0.0 else 0

func _process(delta: float) -> void:
	time += delta
	modulate.a = clampf(time / 0.1, 0.0, 1.0)
	if countdown >= 0.0:
		queue_redraw()
		if time >= countdown and not _fired:
			_fired = true
			if timeout.is_valid():
				timeout.call()

## The guard: a press in the first moments is dropped before the buttons see it.
func _input(event: InputEvent) -> void:
	if time >= guard or not is_visible_in_tree():
		return
	var press: bool = (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed()
	if press or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()

func _draw() -> void:
	var catalog = menu.catalog
	if Haku.active():
		draw_rect(Rect2(Vector2.ZERO, size), Color(Haku.SUMI, 0.5))
		Haku.leaf(self, card)
		if list:
			_draw_list_heading(catalog.display_font, Haku.SUMI, 0)
			return
		Kit.text(self, catalog.display_font, heading, Vector2(card.position.x + 30, card.position.y + 78), 40, Haku.SUMI)
		if not body.is_empty():
			Kit.text(self, catalog.title_font, body, Vector2(card.position.x + 32, card.position.y + 132), 18, Haku.SHU_DEEP if warning else Haku.SUMI_SOFT)
		Kit.text(self, catalog.title_font, note, Vector2(card.position.x + 32, card.position.y + 164), 15, Haku.SUMI_DIM)
		_draw_countdown(Haku.SHU, Haku.SUMI_DIM)
		_draw_update(Haku.SHU, Haku.SUMI_SOFT)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK_900, 0.72))
	var shape := Kit.chamfer(card, 16, 5)
	Kit.gradient_fill(self, shape, Color(Kit.INK_700, 0.97), Color(Kit.INK_900, 0.98))
	Kit.frame(self, shape, Kit.GOLD, 0.9, 2.0, 1.0)
	if list:
		_draw_list_heading(catalog.display_font, Kit.PAPER, 5)
		Kit.rule(self, Vector2(640.0 - LIST_ROW.x * 0.5, card.position.y + 98), Vector2(640.0 + LIST_ROW.x * 0.5, card.position.y + 98), Color(Kit.GOLD, 0.7))
		return
	Kit.text(self, catalog.display_font, heading, Vector2(card.position.x + 30, card.position.y + 78), 40, Kit.PAPER, 5)
	Kit.rule_out(self, card.position + Vector2(30, 96), card.position + Vector2(card.size.x - 30, 96), Color(Kit.GOLD, 0.7))
	if not body.is_empty():
		Kit.text(self, catalog.title_font, body, Vector2(card.position.x + 32, card.position.y + 132), 18, ERROR if warning else Kit.PAPER_DIM, 3)
	Kit.text(self, catalog.title_font, note, Vector2(card.position.x + 32, card.position.y + 164), 15, Color(Kit.GOLD, 0.85), 3)
	_draw_countdown(Kit.GOLD_HI, Kit.PAPER_DIM)
	_draw_update(Kit.GOLD_HI, Kit.PAPER)

## A list's heading in the middle of its card.
func _draw_list_heading(font: Font, ink: Color, outline: int) -> void:
	Kit.text_aligned(self, font, heading, Vector2(640, card.position.y + 80), 42, ink, 1, outline)

func _draw_update(accent: Color, ink: Color) -> void:
	if id != "update":
		return
	for i in range(details.size()):
		Kit.text(self, menu.catalog.body_font, "· " + str(details[i]), card.position + Vector2(32, 196 + 30 * i), 17, ink)
	if progress >= 0:
		var track := Rect2(card.position + Vector2(32, 186), Vector2(card.size.x - 64, 7))
		draw_rect(track, Color(ink, 0.18))
		track.size.x *= clampf(progress, 0, 1)
		draw_rect(track, accent)

## The countdown top right on the card: the seconds left inside a ring that runs down.
func _draw_countdown(lit: Color, dim: Color) -> void:
	if countdown < 0.0:
		return
	var center := Vector2(card.end.x - 46, card.position.y + 52)
	var left := clampf(1.0 - time / maxf(countdown, 0.01), 0.0, 1.0)
	draw_arc(center, 22, 0, TAU, 48, Color(dim, 0.35), 2.0, true)
	if left > 0.0:
		draw_arc(center, 22, -PI * 0.5, -PI * 0.5 + TAU * left, 48, lit, 3.0, true)
	Kit.text_aligned(self, menu.catalog.numeric_font, str(seconds_left()), center + Vector2(0, 8), 22, lit, 1)
