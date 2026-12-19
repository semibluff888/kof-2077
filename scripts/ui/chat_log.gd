extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const EdgeFade = preload("res://scripts/ui/shaders/edge_fade.gdshader")

signal name_picked(row: Dictionary)
signal pressed
## The reader moved (the wheel, the thumb, the keys), or came back to the newest message.
signal moved

const TEXT_SIZE := 16
const TIME_SIZE := 13
## A line's height, the room between messages and between a name and its text.
const LINE := 22.0
const SPACING := 4.0
const NAME_GAP := 10.0
## After this player's own name; its brackets' blank halves are tucked in by SELF_TUCK on either side.
const SELF := "（我）"
const SELF_SIZE := 13
const SELF_TUCK := 4.0
## The times' column, and the strip right of it where the thumb runs.
const TIME_ROOM := 50.0
const THUMB_ROOM := 12.0
const THUMB := 3.0
## Toward an edge with more beyond it the lines grow faint as they come within FADE of it, whole
## lines at a time down to FAINT; one the edge has begun to cut is gone by the time it has taken CUT
## pixels of it, and the last few pixels (SOFT) dissolve. Under 新消息 (lobby_chat_panel.gd) the edge
## is PILL_ROOM short of the foot.
const FADE := 34.0
const FAINT := 0.38
const CUT := 9.0
const SOFT := 6.0
const PILL_ROOM := 30.0
## One notch of the wheel.
const NOTCH := 48.0
## Characters that never start a line, and those that never end one.
const CLOSING := "，。！？、；：）】》」』”’…～·,.!?;:)]}%"
const OPENING := "（【《「『“‘([{"

class Entry:
	var seq := 0
	var row := {}
	var mine := false
	var clock := ""
	var lines := PackedStringArray()
	## The name's width, and the same with what follows it (SELF).
	var said_width := 0.0
	var name_width := 0.0
	## Where it lies in the whole log, and how tall it is (its spacing included).
	var top := 0.0
	var height := 0.0
	## 0..1: how far a new message has come in.
	var shown := 1.0

var name_font: Font
var font: Font
var paper := false
var entries: Array[Entry] = []
## How tall all the messages are, and how far the foot of the view is from the newest (0: there).
var content := 0.0
var scroll := 0.0
## Messages by others that came while reading back.
var unread := 0
## The scroll as drawn (it eases to `scroll`), and how far the log still has to rise for a message
## that has just come.
var _shown := 0.0
var _rise := 0.0
## The foot cleared for 新消息, 0..1.
var _cleared := 0.0
var _hover: Entry
## Where the mouse is over the log, on the screen (INF: elsewhere): the lines move under it.
var _mouse := Vector2.INF
## The thumb is held.
var dragging := false
var _thumb_light := 0.0
var _filled := false

func _init() -> void:
	name = "Messages"
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void:
		_mouse = Vector2.INF
		_point())
	var fade := ShaderMaterial.new()
	fade.shader = EdgeFade
	material = fade

# --- The messages --------------------------------------------------------------------------------

## Shows `rows` (lobby_chat.gd's: seq, id, name, text, time), oldest first; `me` is this player's
## number, `bias` the local time zone's minutes. `fresh`: another feed, so nothing is carried over.
func set_rows(rows: Array, me: int, bias: int, fresh := false) -> void:
	var known := {}
	if not fresh:
		for entry in entries:
			known[entry.seq] = entry
	# Reading back: the message at the foot of the view, and how much of it shows there.
	var foot := content - scroll
	var anchor: Entry = null
	var held := 0.0
	if scroll >= 1.0 and not fresh:
		for entry in entries:
			if entry.top + entry.height >= foot:
				anchor = entry
				held = foot - entry.top
				break
	var newest: int = entries[-1].seq if not entries.is_empty() and not fresh else -1
	var before := content
	entries.clear()
	content = 0.0
	var added := 0.0
	for row: Dictionary in rows:
		var entry: Entry = known.get(row.seq)
		if entry == null or entry.row.name != row.name or entry.mine != (row.id == me):
			entry = _entry(row, row.id == me, bias)
			if _filled and not fresh and int(row.seq) > newest:
				entry.shown = 0.0
				added += entry.height
				if anchor != null and not entry.mine:
					unread += 1
		entry.top = content
		content += entry.height
		entries.append(entry)
	if anchor != null:
		# It stays there (or the next one still here, when it is gone).
		for entry in entries:
			if entry.seq >= anchor.seq:
				var at := entry.top + (minf(held, entry.height) if entry.seq == anchor.seq else 0.0)
				var moved_by := content - at - scroll
				scroll += moved_by
				_shown += moved_by
				break
	elif added > 0.0:
		_rise = minf(_rise + added, size.y)
	if fresh or anchor == null:
		unread = 0
		scroll = 0.0
		if fresh or before <= 0.0:
			_shown = 0.0
			_rise = 0.0
	_filled = true
	_settle()
	_point()
	queue_redraw()

func _entry(row: Dictionary, mine: bool, bias: int) -> Entry:
	var entry := Entry.new()
	entry.seq = int(row.seq)
	entry.row = row
	entry.mine = mine
	entry.clock = Time.get_time_string_from_unix_time(int(row.time) + bias * 60).left(5)
	entry.said_width = Kit.width(name_font, str(row.name), TEXT_SIZE)
	entry.name_width = entry.said_width
	if mine:
		entry.name_width += Kit.width(name_font, SELF, SELF_SIZE) - SELF_TUCK * 2.0
	var room := column() - TIME_ROOM
	entry.lines = break_lines(font, str(row.text), TEXT_SIZE, room - entry.name_width - NAME_GAP, room)
	entry.height = entry.lines.size() * LINE + SPACING
	return entry

## The width the messages and their times share (the thumb runs right of it).
func column() -> float:
	return size.x - THUMB_ROOM

## `text` in lines no wider than `rest` (the first one `first`, after the name): broken between
## Chinese characters and at spaces, a word whole unless it is longer than a line.
static func break_lines(face: Font, text: String, font_size: int, first: float, rest: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	var used := 0.0
	var room := first
	var i := 0
	while i < text.length():
		var piece := text[i]
		var wide := _advance(face, piece, font_size)
		var word := piece.unicode_at(0) < 0x2E80 and piece != " "
		i += 1
		while word and i < text.length() and text.unicode_at(i) < 0x2E80 and text[i] != " ":
			var next := _advance(face, text[i], font_size)
			if wide + next > rest:
				break
			piece += text[i]
			wide += next
			i += 1
		var hangs: bool = piece == " " or CLOSING.contains(piece[0])
		if used + wide > room and not line.is_empty() and not hangs:
			var carried := ""
			if line.length() > 1 and OPENING.contains(line[-1]):
				carried = line[-1]
				line = line.left(-1)
			lines.append(line.strip_edges(false, true))
			line = carried
			used = _advance(face, carried, font_size) if not carried.is_empty() else 0.0
			room = rest
		elif used + wide > room and line.is_empty() and lines.is_empty() and room < rest:
			# A long first word after a long name starts on the next line.
			lines.append("")
			room = rest
		line += piece
		used += wide
	lines.append(line)
	return lines

static func _advance(face: Font, character: String, font_size: int) -> float:
	return face.get_char_size(character.unicode_at(0), font_size).x

## What is shown, a line per message (the tests read it): the name, the text and the time.
func text() -> String:
	var said := PackedStringArray()
	for entry in entries:
		said.append("%s%s %s %s" % [entry.row.name, SELF if entry.mine else "", entry.row.text, entry.clock])
	return "\n".join(said)

# --- Reading back --------------------------------------------------------------------------------

## How far back the log goes from the newest message.
func reach() -> float:
	return maxf(0.0, content - size.y)

## Whether the newest message is in view.
func at_end() -> bool:
	return scroll < 1.0

## Reads `distance` pixels further back (negative: toward the newest).
func nudge(distance: float) -> void:
	scroll = clampf(scroll + distance, 0.0, reach())
	_settle()
	moved.emit()
	queue_redraw()

## Back to the newest message, at once or easing down.
func to_end(now := false) -> void:
	scroll = 0.0
	if now:
		_shown = 0.0
	_settle()
	moved.emit()
	queue_redraw()

func _settle() -> void:
	scroll = clampf(scroll, 0.0, reach())
	if at_end():
		unread = 0

func _process(delta: float) -> void:
	var busy := false
	if scroll > reach():
		# The view grew over the messages it was held at.
		_settle()
	if absf(_shown - scroll) > 0.2:
		_shown = lerpf(_shown, scroll, 1.0 - exp(-delta * 20.0))
		busy = true
	elif _shown != scroll:
		_shown = scroll
		busy = true
	if _rise > 0.0:
		_rise = lerpf(_rise, 0.0, 1.0 - exp(-delta * 14.0))
		if _rise < 0.3:
			_rise = 0.0
		busy = true
	for entry in entries:
		if entry.shown < 1.0:
			entry.shown = minf(1.0, entry.shown + delta / 0.28)
			busy = true
	var room := 1.0 if unread > 0 else 0.0
	if _cleared != room:
		_cleared = move_toward(_cleared, room, delta * 6.0)
		busy = true
	var wanted := 1.0 if reach() > 1.0 and (dragging or (_pointed() and scroll > 0.0)) else 0.0
	if _thumb_light != wanted:
		_thumb_light = move_toward(_thumb_light, wanted, delta * 6.0)
		busy = true
	if busy:
		_point()
		queue_redraw()

func _pointed() -> bool:
	return get_viewport().gui_get_hovered_control() == self

# --- The mouse -----------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = get_global_transform() * event.position
		if dragging:
			_drag_to(event.position.y)
		else:
			_point()
		return
	if event is InputEventPanGesture:
		nudge(-event.delta.y * NOTCH * 0.5)
		accept_event()
		return
	if event is not InputEventMouseButton:
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				nudge((NOTCH if event.button_index == MOUSE_BUTTON_WHEEL_UP else -NOTCH) * maxf(event.factor, 0.2))
		MOUSE_BUTTON_LEFT:
			if not event.pressed:
				dragging = false
			elif event.position.x > column() and reach() > 1.0:
				dragging = true
				_drag_to(event.position.y)
			else:
				var entry := name_at(event.position)
				if entry != null:
					name_picked.emit(entry.row)
				else:
					pressed.emit()
		_:
			return
	accept_event()

func _drag_to(y: float) -> void:
	var tall := _thumb_height()
	var along := clampf((y - tall * 0.5) / maxf(1.0, size.y - tall), 0.0, 1.0)
	scroll = reach() * (1.0 - along)
	_shown = scroll
	_settle()
	moved.emit()
	queue_redraw()

## The message whose name (another player's) is at `at`, or null.
func name_at(at: Vector2) -> Entry:
	for entry in entries:
		if not entry.mine and name_rect(entry).has_point(at):
			return entry
	return null

## Where `entry`'s name stands in the view.
func name_rect(entry: Entry) -> Rect2:
	return Rect2(0.0, size.y + _shown + _rise - content + entry.top, entry.name_width, LINE)

## Lights the name the mouse is on.
func _point() -> void:
	var entry := name_at(get_global_transform().affine_inverse() * _mouse) if _mouse != Vector2.INF else null
	if entry == _hover:
		return
	_hover = entry
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if entry != null else Control.CURSOR_ARROW
	queue_redraw()

func _get_tooltip(at: Vector2) -> String:
	return "点击屏蔽" if name_at(at) != null else ""

# --- Drawing -------------------------------------------------------------------------------------

func _thumb_height() -> float:
	return maxf(22.0, size.y * size.y / maxf(content, 1.0))

func _draw() -> void:
	var right := column()
	var foot := size.y + _shown + _rise
	# Whether more lies beyond each edge: only then do the lines dissolve toward it.
	var above := clampf((content - size.y - _shown) / LINE, 0.0, 1.0)
	var below := clampf(_shown / LINE, 0.0, 1.0)
	var edge := size.y - PILL_ROOM * Kit.ease_out(_cleared)
	material.set_shader_parameter("head", Vector2(above - 1.0, above) * SOFT)
	material.set_shader_parameter("foot", Vector2(edge - below * SOFT, edge + (1.0 - below) * SOFT))
	var ink := Haku.SUMI if paper else Kit.PAPER
	var dim := Haku.SUMI_DIM if paper else Kit.PAPER_DIM
	var outline := 0 if paper else 3
	var baseline := (LINE + font.get_ascent(TEXT_SIZE) - font.get_descent(TEXT_SIZE)) * 0.5
	for i in range(entries.size() - 1, -1, -1):
		var entry := entries[i]
		var top := foot - content + entry.top
		if top >= size.y:
			continue
		if top + entry.height <= 0.0:
			break
		var come := Kit.ease_out(entry.shown)
		for k in range(entry.lines.size()):
			var y := top + k * LINE
			if y >= size.y or y + LINE <= 0.0:
				continue
			var mid := y + LINE * 0.5
			var a := come * lerpf(1.0, FAINT, above * (1.0 - smoothstep(0.0, FADE, mid))) \
				* lerpf(1.0, FAINT, below * (1.0 - smoothstep(0.0, FADE, edge - mid))) \
				* (1.0 - smoothstep(2.0, CUT, maxf(-y, y + LINE - edge)))
			if a <= 0.004:
				continue
			var x := -10.0 * (1.0 - come)
			if k == 0:
				var tone := _name_color(entry)
				Kit.text(self, name_font, str(entry.row.name), Vector2(x, y + baseline), TEXT_SIZE, Color(tone, a), outline)
				if entry.mine:
					Kit.text(self, name_font, SELF, Vector2(x + entry.said_width - SELF_TUCK, y + baseline - 1.0), SELF_SIZE, Color(tone, a), outline)
				if entry == _hover:
					draw_line(Vector2(0, y + LINE - 1.5), Vector2(entry.name_width, y + LINE - 1.5), Color(tone, 0.7 * a), 1.0, true)
				Kit.text_aligned(self, font, entry.clock, Vector2(right, y + baseline - 1.0), TIME_SIZE, Color(dim, 0.62 * a), 2, outline)
				x += entry.name_width + NAME_GAP
			Kit.text(self, font, entry.lines[k], Vector2(x, y + baseline), TEXT_SIZE, Color(ink, a), outline)
	if _thumb_light > 0.0:
		var tall := _thumb_height()
		var at := (size.y - tall) * (1.0 - _shown / maxf(1.0, reach()))
		draw_rect(Rect2(size.x - THUMB, at, THUMB, tall), Color(Haku.SUMI if paper else Kit.GOLD, 0.45 * _thumb_light))

func _name_color(entry: Entry) -> Color:
	var tone: Color
	if entry.mine:
		tone = Haku.P1 if paper else Kit.P1
	else:
		tone = Haku.SHU_DEEP if paper else Kit.GOLD
	if entry == _hover:
		tone = Haku.SHU if paper else Kit.GOLD_HI
	return tone
