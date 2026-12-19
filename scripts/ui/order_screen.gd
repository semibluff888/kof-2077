extends "res://scripts/ui/figure_scene.gd"
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const GradientText = preload("res://scripts/ui/gradient_text.gd")
const CurtainOpen = preload("res://scripts/ui/curtain_open.gd")
const Order = preload("res://scripts/ui/order_controller.gd")
const Selection = preload("res://scripts/ui/selection_controller.gd")
const Flow = preload("res://scripts/round_flow.gd")
const LadderRank = preload("res://scripts/ui/ladder_rank.gd")
const INK_SPRITE = preload("res://scripts/ui/shaders/ink_sprite.gdshader")
const STROKE := "res://art/ui/ink/stroke.png"
## The line-up tokens under each side's tag (_draw_strip()): their size and top, and how long a
## side's take to go once it is ordered (and to come back if it takes a place back).
const STRIP_TOKEN := 46.0
const STRIP_TOP := 148.0
const STRIP_FADE := 0.25
## 天梯匹配's two players at the reveal: the nickname over the rank and the points, low by each
## screen edge (P1's left end; P2 mirrors), coming in RIVAL_AT into it as the tags go.
const RIVAL := Vector2(44, 678)
const RIVAL_AT := 0.25

signal member_pointed(slot: int, id: String)
signal member_pressed(slot: int, id: String)

## P1's places, the first to fight first: where the feet stand (below the bottom edge, so the
## figures are framed from the knees up) and the drawn height of the tallest fighter. P2 mirrors.
const PLACES := [
	{"feet": Vector2(404, 884), "tall": 700.0},
	{"feet": Vector2(248, 798), "tall": 556.0},
	{"feet": Vector2(112, 744), "tall": 468.0},
]
## A covered side's row, in pick order from the screen edge (P1; P2 mirrors).
const ROW := [Vector2(112, 846), Vector2(258, 846), Vector2(404, 846)]
const ROW_TALL := 560.0
## The pointed member rises this much.
const LIFT := 12.0
## How quickly figures settle into a new place (per second, exponential).
const SETTLE := 13.0
const LOOKS := {
	"kinbyobu": {
		"places": [{"grade": 0.0, "ink": 0.0, "rim": 1.2, "width": 0.0035},
			{"grade": 0.1, "ink": 0.0, "rim": 1.2, "width": 0.006},
			{"grade": 0.18, "ink": 0.0, "rim": 1.2, "width": 0.007}],
		"tentative": {"grade": 0.22, "ink": 0.0},
		"covered": {"grade": 0.94, "ink": 0.0, "rim": 1.9, "width": 0.007},
		"shade": Color(0.03, 0.035, 0.07),
	},
	"hakuboku": {
		"places": [{"grade": 0.0, "ink": 0.0, "rim": 0.0, "width": 0.003},
			{"grade": 0.0, "ink": 0.1, "rim": 0.0, "width": 0.003},
			{"grade": 0.0, "ink": 0.18, "rim": 0.0, "width": 0.003}],
		"tentative": {"grade": 0.0, "ink": 0.3},
		"covered": {"grade": 0.92, "ink": 0.0, "rim": 0.0, "width": 0.003},
		"shade": Color(0.05, 0.05, 0.06),
	},
}
## Small copies of the stage thumbnails for the backdrop, by stage id (kept for the session).
static var _stage_copies: Dictionary = {}

var look: String = "kinbyobu"
var order: RefCounted
var roll: RefCounted
var stages: Dictionary = {}
var stage_id: String = ""
## The tags over each side (P1, AI, P2).
var names: Array[String] = ["P1", "AI"]
## Online, who plays each side (its nickname, between the tag and its state; "" offline).
var players: Array[String] = ["", ""]
## 天梯匹配: main.ladder_ratings(), each player's rank and points; without it none show.
var ladder: Callable
## The side the mouse orders (the first player's), or -1.
var pointer_slot: int = 0
## Plays a UI cue (menu_view._ui_cue).
var cue: Callable
var _members: Array = [[], []]
var _glows: Array[TextureRect] = []
var _stand: Control
var _chrome: Control
## Each side's line-up tokens, and how far they are shown (0..1: gone once the side is ordered).
var _strips: Array[Control] = []
var _strip_shown: Array[float] = [1.0, 1.0]
## Each player's rank beside the tag, and the larger one under the nickname at the reveal.
var _ranks: Array[LadderRank] = []
var _rivals: Array[LadderRank] = []
var _slash: TextureRect
var _slash_paint: ShaderMaterial
var _vs: Node2D
var _flash: ColorRect
var _curtain: ColorRect
var _hop: int = -1
var _landed: bool = false
## Seconds since the stage roll landed (the name's pop and the flash).
var _land_time: float = 10.0
var _shown_stage: String = ""
var _cued: Dictionary = {}
var _hover: String = ""
## The line-up drawn here: the faces its tokens flick through, the last one shown, and how many
## tokens have landed.
var _faces: Array[Texture2D] = []
var _draw_step: int = -1
var _drawn: int = 0

func _init() -> void:
	super()
	name = "OrderScreen"
	live = true
	mouse_filter = Control.MOUSE_FILTER_PASS

func setup(visuals: RefCounted, look_name: String, order_state: RefCounted, roll_state: RefCounted,
		stage_ids: Dictionary, current_stage: String, tags: Array[String], ui_cue: Callable) -> void:
	catalog = visuals
	look = look_name if LOOKS.has(look_name) else "kinbyobu"
	order = order_state
	roll = roll_state
	stages = stage_ids
	stage_id = current_stage
	names = tags
	cue = ui_cue
	if order.draws:
		for id: String in catalog.characters:
			_faces.append(SelectStyle.card(id))
		_drawn = _landed_tokens()
	_build()
	_update(0.0)

func _process(delta: float) -> void:
	super(delta)
	_update(delta)

# --- Building ------------------------------------------------------------------------------

func _build() -> void:
	var night := look == "kinbyobu"
	_painter(func(canvas: Control): canvas.draw_rect(Rect2(Vector2.ZERO, size), Kit.INK_900 if night else Kit.PAPER))
	_shown_stage = roll.shown() if roll.active else stage_id
	_stage_backdrop(_stage_copy(_shown_stage), Kit.GOLD, 0.0 if night else 0.9, true)
	for slot in range(2):
		var center := _mirror(slot, Vector2(404, 420))
		var glow := _glow(center, Vector2(330, 400), Color(1, 1, 1, 0.55 if night else 0.3), night)
		_glows.append(glow)
	if not night:
		# 留白: the ink-washed stage fades into blank paper at the top, under the header.
		_painter(func(canvas: Control):
			Kit.shade(canvas, Rect2(0, 0, 1280, 200), Kit.PAPER, func(_u: float, v: float) -> float:
				return 0.9 * (1.0 - smoothstep(0.0, 1.0, v))))
	# The crimson slash of the reveal runs behind the line-ups, between the two first members.
	_slash = _picture(load(STROKE), Rect2(-60, 318, 1400, 200))
	_slash.pivot_offset = _slash.size * 0.5
	_slash.rotation = -0.27
	_slash.modulate = Color(Kit.CRIMSON, 0.95)
	_slash_paint = ShaderMaterial.new()
	_slash_paint.shader = INK_SPRITE
	_slash_paint.set_shader_parameter("reveal", 0.0)
	_slash_paint.set_shader_parameter("seed", 3.0)
	_slash.material = _slash_paint
	_slash.visible = false
	_stand = Control.new()
	_stand.name = "Figures"
	_stand.size = size
	_stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stand)
	for slot in range(2):
		for id: String in order.picks[slot]:
			_members[slot].append(_member(slot, id))
	if night:
		_painter(func(canvas: Control):
			Kit.shade(canvas, Rect2(0, 0, 1280, 170), Kit.INK_900, func(_u: float, v: float) -> float:
				return 0.85 * (1.0 - smoothstep(0.0, 1.0, v)))
			Kit.shade(canvas, Rect2(0, 470, 1280, 250), Kit.INK_900, func(_u: float, v: float) -> float:
				return 0.92 * smoothstep(0.0, 1.0, v)))
	else:
		_painter(func(canvas: Control):
			Kit.shade(canvas, Rect2(0, 500, 1280, 220), Kit.PAPER, func(_u: float, v: float) -> float:
				return 0.94 * smoothstep(0.0, 1.0, v)))
	_chrome = _painter(_draw_chrome)
	for slot in range(2):
		_strips.append(_painter(_draw_strip.bind(slot)))
	for slot in range(2):
		_ranks.append(_rank(slot, 16))
		var rival := _rank(slot, 20)
		rival.edged = true
		rival.draw.connect(_draw_rival.bind(rival, slot))
		_rivals.append(rival)
	_vs = GradientText.new()
	_vs.setup(catalog.numeric_font, "VS", 132)
	_vs.skew = -0.2
	_vs.outline = 12
	_vs.position = Vector2(640, 452)
	_vs.visible = false
	add_child(_vs)
	_flash = ColorRect.new()
	_flash.size = size
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(Kit.GOLD_HI if night else Kit.PAPER, 0.0)
	add_child(_flash)
	_curtain = ColorRect.new()
	_curtain.name = "Curtain"
	_curtain.size = size
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.material = CurtainOpen.paint()
	# Over the header and the buttons too (menu_view adds them after this screen).
	_curtain.z_index = 100
	_curtain.visible = false
	add_child(_curtain)

func _rank(slot: int, font_size: int) -> LadderRank:
	var rank := LadderRank.new()
	rank.setup(slot, ladder, catalog.title_font, catalog.numeric_font, font_size, look == "hakuboku")
	rank.visible = false
	add_child(rank)
	return rank

func _member(slot: int, id: String) -> Dictionary:
	var texture: Texture2D = catalog.characters[id].victory_art()
	var node := TextureRect.new()
	node.name = "Figure_%d_%s" % [slot, id]
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.flip_h = slot == 1
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = FIGURE
	paint.set_shader_parameter("shade", LOOKS[look].shade)
	paint.set_shader_parameter("paper", Kit.PAPER)
	node.material = paint
	_stand.add_child(node)
	var member := {"id": id, "slot": slot, "node": node, "paint": paint, "texture": texture}
	var target := _target(slot, id)
	for key: String in target:
		member[key] = target[key]
	return member

## The stage art shrunk and mipmapped for the backdrop (made once per stage).
func _stage_copy(id: String) -> Texture2D:
	if not _stage_copies.has(id):
		var visual = stages.get(id)
		_stage_copies[id] = small_copy(visual.thumbnail if visual != null else null)
	return _stage_copies[id]

# --- Layout --------------------------------------------------------------------------------

func _mirror(slot: int, point: Vector2) -> Vector2:
	return point if slot == 0 else Vector2(1280.0 - point.x, point.y)

func _covered_now(slot: int, id: String) -> bool:
	if not order.covered[slot]:
		return false
	if not order.revealing():
		return true
	return order.lit_time(order.place_of(slot, id)) < 0.0

## Where and how `id` of `slot` should stand now.
func _target(slot: int, id: String) -> Dictionary:
	var style: Dictionary = LOOKS[look]
	var accent_color := accent(id)
	var night := look == "kinbyobu"
	var result := {}
	if _covered_now(slot, id):
		var index: int = order.picks[slot].find(id)
		var covered: Dictionary = style.covered
		result = {"feet": _mirror(slot, ROW[index]), "tall": ROW_TALL, "grade": covered.grade, "ink": covered.ink,
			"rim": covered.rim, "width": covered.width, "rim_color": accent_color.lerp(Color.WHITE, 0.2), "depth": index}
	else:
		var place: int = clampi(order.place_of(slot, id), 0, PLACES.size() - 1)
		var spot: Dictionary = PLACES[place]
		var shown: Dictionary = style.places[place]
		var feet: Vector2 = _mirror(slot, spot.feet)
		var tall: float = spot.tall
		var grade: float = shown.grade
		var ink: float = shown.ink
		if order.revealing():
			# Lit as equals: the haze of depth lifts.
			grade = 0.0
			ink = 0.0
		elif order.ordering() and not order.is_placed(slot, id):
			grade = minf(1.0, grade + float(style.tentative.grade))
			ink = minf(1.0, ink + float(style.tentative.ink))
		result = {"feet": feet, "tall": tall, "grade": grade, "ink": ink, "rim": shown.rim, "width": shown.width,
			"rim_color": accent_color.lerp(Color.WHITE, 0.3), "depth": 10 - place}
	var pointed: bool = order.can_order(slot) and order.cursor[slot] == id and _player_side(slot) and not order.remote[slot]
	result.lift = LIFT if pointed else 0.0
	if pointed:
		result.rim = maxf(float(result.rim), 1.6) if night else 0.0
		result.rim_color = Kit.player_color(slot).lerp(Color.WHITE, 0.25)
		result.grade = maxf(0.0, float(result.grade) - 0.2)
		result.ink = maxf(0.0, float(result.ink) - 0.2)
	return result

## A player orders `slot` (not the CPU).
func _player_side(slot: int) -> bool:
	return not order.cpu[slot]

# --- Frame update --------------------------------------------------------------------------

func _update(delta: float) -> void:
	if order == null:
		return
	var settle := 1.0 - exp(-SETTLE * delta) if delta > 0.0 else 1.0
	var depths: Array = []
	for slot in range(2):
		for member: Dictionary in _members[slot]:
			_settle(member, settle)
			depths.append(member)
	# The front of each side draws last; covered rows by their order on screen.
	depths.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.depth) < float(b.depth))
	for index in range(depths.size()):
		var node: Control = depths[index].node
		if node.get_index() != index:
			_stand.move_child(node, index)
	_update_glows(settle)
	_update_stage(delta)
	_update_draw()
	_update_reveal()
	_update_strips(delta)
	_update_ranks()
	_chrome.queue_redraw()

func _settle(member: Dictionary, amount: float) -> void:
	var slot: int = member.slot
	var target := _target(slot, member.id)
	for key in ["grade", "ink", "rim", "width", "tall", "lift"]:
		member[key] = lerpf(float(member[key]), float(target[key]), amount)
	member.feet = (member.feet as Vector2).lerp(target.feet, amount)
	member.rim_color = (member.rim_color as Color).lerp(target.rim_color, amount)
	member.depth = target.depth
	# Lighting up at the reveal: a flash of rim light as the colour comes in.
	var place: int = order.place_of(slot, member.id)
	var flare := 0.0
	if order.covered[slot] and order.revealing():
		var lit: float = order.lit_time(place)
		if lit >= 0.0 and lit < 0.3:
			flare = 2.4 * (1.0 - lit / 0.3)
	# Entry: each side slides in from its edge, the front first; a member drawn here as its token lands,
	# with the same flash.
	var since: float = minf(time - 0.05 * place, order.drawn_for(slot, order.picks[slot].find(member.id)))
	if order.drawing(slot) and since >= 0.0 and since < 0.3:
		flare = 2.4 * (1.0 - since / 0.3)
	var entry := Kit.ease_out_expo(clampf(since / 0.5, 0.0, 1.0))
	var shift := (-1.0 if slot == 0 else 1.0) * 150.0 * (1.0 - entry)
	var feet: Vector2 = member.feet + Vector2(shift, -float(member.lift))
	var node: TextureRect = member.node
	var bounds := figure_rect(member.texture, member.id, feet, float(member.tall), slot == 1)
	node.position = bounds.position
	node.size = bounds.size
	node.modulate.a = entry
	var paint: ShaderMaterial = member.paint
	paint.set_shader_parameter("grade", member.grade)
	paint.set_shader_parameter("ink", member.ink)
	paint.set_shader_parameter("rim", float(member.rim) + flare)
	paint.set_shader_parameter("rim_width", member.width)
	var rim_dir := Vector2(0.6 if slot == 0 else -0.6, -1.0)
	paint.set_shader_parameter("rim_dir", Vector2(-rim_dir.x, rim_dir.y) if slot == 1 else rim_dir)
	paint.set_shader_parameter("rim_color", member.rim_color)

## The light behind each side takes the colour of its first member (a covered side's stays dim
## gold until the reveal lights it).
func _update_glows(amount: float) -> void:
	for slot in range(2):
		var glow := _glows[slot]
		var front: String = str(order.lineups[slot][0]) if not order.lineups[slot].is_empty() else ""
		var color := Color(Kit.GOLD, 0.35)
		if not front.is_empty() and not _covered_now(slot, front):
			color = accent(front)
		glow.self_modulate = glow.self_modulate.lerp(color, amount)
		glow.modulate.a = Kit.ease_out(clampf(time / 0.6, 0.0, 1.0))

## The random stage roll cuts the backdrop through the stages and lands on the rolled one.
func _update_stage(delta: float) -> void:
	_land_time += delta
	if not roll.active:
		return
	var hop: int = roll.hop_count()
	var landed: bool = roll.landed()
	if hop == _hop and landed == _landed:
		return
	var first := _hop < 0
	_hop = hop
	_shown_stage = roll.shown()
	if _backdrop != null:
		_backdrop.texture = _stage_copy(_shown_stage)
	if landed and not _landed:
		_landed = true
		_land_time = 0.0
		_cue("ui.lock")
	elif not first and not landed:
		_cue("ui.roulette")

## How many tokens of the line-up drawn here have landed.
func _landed_tokens() -> int:
	var landed := 0
	while landed < order.size(1) and order.drawn_for(1, landed) >= 0.0:
		landed += 1
	return landed

## The sounds of the line-up's draw: a lock as each token lands, and the roulette's ticks while they
## spin (the stage roll's own, when it runs too).
func _update_draw() -> void:
	if not order.draws:
		return
	var landed := _landed_tokens()
	if landed > _drawn:
		_drawn = landed
		_cue("ui.lock")
	if landed >= order.size(1) or roll.active:
		return
	var step := _draw_face(landed)
	if step != _draw_step:
		if _draw_step >= 0:
			_cue("ui.roulette")
		_draw_step = step

## The face (into _faces, counted on) token `index` shows while it spins.
func _draw_face(index: int) -> int:
	return Selection.reel_step(order.clock, Order.DRAW_LANDS[index], index * 3)

func _update_reveal() -> void:
	var r: float = order.reveal_clock
	_slash.visible = r >= Order.VS_AT - 0.06
	if _slash.visible:
		_slash_paint.set_shader_parameter("reveal", Kit.ease_out_expo(clampf((r - Order.VS_AT + 0.06) / 0.2, 0.0, 1.0)))
	_vs.visible = r >= Order.VS_AT
	if _vs.visible:
		var pop := Kit.ease_out_back(clampf((r - Order.VS_AT) / 0.3, 0.0, 1.0), 2.0)
		_vs.scale = Vector2.ONE * lerpf(1.9, 1.0, pop)
		_vs.modulate.a = clampf((r - Order.VS_AT) / 0.12, 0.0, 1.0)
		if not _cued.has("vs"):
			_cued.vs = true
			_cue("ui.vs")
	var flash := 0.0
	if r >= Order.VS_AT:
		flash = 0.32 * pow(1.0 - clampf((r - Order.VS_AT) / 0.25, 0.0, 1.0), 2.0)
	if _land_time < 0.4:
		flash = maxf(flash, 0.16 * pow(1.0 - _land_time / 0.4, 2.0))
	_flash.color.a = flash
	if order.revealing() and order.covered.has(true) and not _cued.has("lit") and r >= 0.0:
		_cued.lit = true
		_cue("ui.lock")
	_curtain.visible = order.closing()
	if _curtain.visible:
		var left := maxi(1, Flow.CURTAIN_CLOSE - int(order.close_clock * 60.0))
		CurtainOpen.present(_curtain.material, CurtainOpen.closing_state(left))

func _cue(id: String) -> void:
	if cue.is_valid():
		cue.call(id)

# --- Chrome: tags, countdown, line-up tokens, stage name -------------------------------------

func _draw_chrome(canvas: Control) -> void:
	var night := look == "kinbyobu"
	var fade := 1.0 - clampf(order.reveal_clock / 0.2, 0.0, 1.0) if order.revealing() else 1.0
	var entry := Kit.ease_out(clampf((time - 0.1) / 0.35, 0.0, 1.0))
	var alpha := fade * entry
	if alpha > 0.0:
		for slot in range(2):
			_draw_tag(canvas, slot, alpha)
			_draw_cursor(canvas, slot, alpha)
		_draw_timer(canvas, alpha, night)
	_draw_stage_name(canvas, entry)

func _tag_chip(slot: int) -> Rect2:
	return Rect2(40 if slot == 0 else 1176, 110, 64, 26)

## The ranks go with the tags, after the nicknames; at the reveal the players come back low by the
## screen edges, sliding in, and stay until the bars close.
func _update_ranks() -> void:
	var tags := Kit.ease_out(clampf((time - 0.1) / 0.35, 0.0, 1.0))
	var rivals := 0.0
	if order.revealing():
		tags *= 1.0 - clampf(order.reveal_clock / 0.2, 0.0, 1.0)
		rivals = Kit.ease_out(clampf((order.reveal_clock - RIVAL_AT) / 0.3, 0.0, 1.0))
	for slot in range(2):
		var way := 1.0 if slot == 0 else -1.0
		var chip := _tag_chip(slot)
		var rank := _ranks[slot]
		rank.modulate.a = tags * rank.entered()
		rank.visible = rank.modulate.a > 0.0
		var named := Kit.width(catalog.title_font, players[slot], 18)
		rank.position = Vector2((chip.end.x if slot == 0 else chip.position.x) + way * (12.0 + named + 14.0), chip.end.y - 6)
		var rival := _rivals[slot]
		rival.modulate.a = rivals * rival.entered()
		rival.visible = rival.modulate.a > 0.0
		rival.position = _mirror(slot, RIVAL) - Vector2(way * 40.0 * (1.0 - rivals), 0)

## A player's nickname over the rank at the reveal (drawn with the rank, on its baseline).
func _draw_rival(canvas: LadderRank, slot: int) -> void:
	if canvas.rating == null:
		return
	Kit.text_aligned(canvas, catalog.title_font, players[slot], Vector2(0, -32), 28, Kit.INK_900 if canvas.paper else Kit.PAPER,
		0 if slot == 0 else 2, canvas.outline_width(6), canvas.outline_color())

func _draw_tag(canvas: Control, slot: int, alpha: float) -> void:
	var chip := _tag_chip(slot)
	Kit.side_tag(canvas, catalog.numeric_font, chip, names[slot], slot, 16, alpha)
	var state := "已就绪" if order.done(slot) else ("排序中…" if order.cpu[slot] or _ordering_now(slot) else "")
	if order.drawing(slot):
		state = "选择中…"
	var at := Vector2(chip.end.x + 12, chip.end.y - 6) if slot == 0 else Vector2(chip.position.x - 12, chip.end.y - 6)
	if not players[slot].is_empty():
		var ink: Color = Kit.PAPER if look == "kinbyobu" else Kit.INK_900
		var named := Kit.text_aligned(canvas, catalog.title_font, players[slot], at + Vector2(0, 1), 18, Color(ink, alpha), 0 if slot == 0 else 2,
			4 if look == "kinbyobu" else 0)
		# The rank stands between the two (_update_ranks()).
		var rank := _ranks[slot]
		at.x += (named + 14.0 + (rank.wide() + 14.0) * rank.entered()) * (1.0 if slot == 0 else -1.0)
	if look == "kinbyobu":
		Kit.text_aligned(canvas, catalog.title_font, state, at, 16, Color(Kit.player_color(slot) if order.done(slot) else Kit.PAPER_DIM, alpha), 0 if slot == 0 else 2, 4)
	else:
		# Ink on the paper; a finished side in a deep shade of its colour.
		var ink := Kit.player_color(slot).darkened(0.45) if order.done(slot) else Color(Kit.INK_900, 0.7)
		Kit.text_aligned(canvas, catalog.title_font, state, at, 16, Color(ink, alpha * ink.a), 0 if slot == 0 else 2)

## The member a player's cursor is on: its name over its head and a pointer in the player's
## colour, bobbing (the feet are below the screen, so the mark goes above the head).
func _draw_cursor(canvas: Control, slot: int, alpha: float) -> void:
	if not _ordering_now(slot) or order.remote[slot]:
		return
	var id: String = order.cursor[slot]
	for member: Dictionary in _members[slot]:
		var node: Control = member.node
		if member.id != id or node.size == Vector2.ZERO:
			continue
		var anchor := float(figures().get(id, {}).get("feet_x", 0.5))
		var x := node.position.x + node.size.x * (1.0 - anchor if slot == 1 else anchor)
		var tip := Vector2(x, node.position.y + node.size.y * 0.015 - 8.0 + sin(time * 5.0) * 3.0)
		var color := Kit.player_color(slot)
		var arrow := PackedVector2Array([tip, tip + Vector2(-12, -15), tip + Vector2(12, -15)])
		canvas.draw_colored_polygon(Kit.diamond_points(tip + Vector2(0, -9), 13), Color(Kit.INK_900, 0.55 * alpha))
		canvas.draw_colored_polygon(arrow, Color(color, alpha))
		var night := look == "kinbyobu"
		Kit.text_aligned(canvas, catalog.display_font, catalog.characters[id].display_name, tip + Vector2(0, -24), 28,
			Color(Kit.PAPER if night else Kit.INK_900, alpha), 1, 5 if night else 0)

## Whether `slot` is being ordered by a player right now (both sides in a local match and online;
## the first player's current side otherwise).
func _ordering_now(slot: int) -> bool:
	if not order.can_order(slot):
		return false
	return order.covered[0] or order.remote.has(true) or order.active_slot == slot

func _draw_timer(canvas: Control, alpha: float, night: bool) -> void:
	if not order.ordering():
		return
	var left: float = order.time_left()
	var value := str(ceili(left))
	var color: Color = Kit.CRIMSON if left <= 3.0 else (Kit.GOLD_HI if night else Kit.INK_900)
	var outline_color := Color(Kit.INK_900, 0.9) if night else Color(Kit.PAPER, 0.9)
	Kit.text_aligned(canvas, catalog.numeric_font, value, Vector2(640, 196), 60, Color(color, alpha), 1, 6, outline_color)

func _update_strips(delta: float) -> void:
	var entry := Kit.ease_out(clampf((time - 0.1) / 0.35, 0.0, 1.0))
	for slot in range(_strips.size()):
		var goal := 0.0 if (order.revealing() if order.named[slot] else order.done(slot)) else 1.0
		_strip_shown[slot] = goal if delta <= 0.0 else move_toward(_strip_shown[slot], goal, delta / STRIP_FADE)
		var strip := _strips[slot]
		strip.modulate.a = entry * _strip_shown[slot]
		strip.visible = strip.modulate.a > 0.0
		if strip.visible:
			strip.queue_redraw()

func _draw_strip(canvas: Control, slot: int) -> void:
	var look_script := SelectStyle.look()
	var tint := Kit.player_color(slot)
	var count: int = order.size(slot)
	for i in range(count):
		var x := 40.0 + i * (STRIP_TOKEN + 8.0)
		var rect := Rect2(x if slot == 0 else 1240.0 - x + 40.0 - STRIP_TOKEN, STRIP_TOP, STRIP_TOKEN, STRIP_TOKEN)
		if order.named[slot]:
			_draw_named(canvas, slot, i, rect)
			continue
		var id := str(order.lineups[slot][i])
		var face: bool = i < order.placed[slot] and not order.covered[slot]
		if face:
			look_script.token(canvas, rect, SelectStyle.card(id), slot == 1, "picked", tint)
		elif i < order.placed[slot]:
			look_script.token(canvas, rect, null, slot == 1, "waiting", tint)
			Kit.diamond(canvas, rect.get_center(), 9, Color(Kit.GOLD, 0.9))
		elif i == order.placed[slot] and _ordering_now(slot):
			var pulse := 0.5 + 0.5 * sin(time * 5.0)
			look_script.token(canvas, rect, null, slot == 1, "next", Color(tint, 0.35 + 0.55 * pulse))
		else:
			look_script.token(canvas, rect, null, slot == 1, "waiting", tint)

## Token `index` of a named side: its member's face, stamped in as it lands when it is drawn here.
func _draw_named(canvas: Control, slot: int, index: int, rect: Rect2) -> void:
	var since: float = order.drawn_for(slot, index)
	var face: Texture2D = SelectStyle.card(str(order.picks[slot][index]))
	if since < 0.0 and not _faces.is_empty():
		face = _faces[posmod(_draw_face(index), _faces.size())]
	elif since < 0.25:
		var stamp := lerpf(1.35, 1.0, Kit.ease_out_back(clampf(since / 0.25, 0, 1), 2.0))
		rect = Rect2(rect.get_center() - rect.size * 0.5 * stamp, rect.size * stamp)
	SelectStyle.look().token(canvas, rect, face, slot == 1, "picked", Kit.player_color(slot))

func _draw_stage_name(canvas: Control, alpha: float) -> void:
	var visual = stages.get(_shown_stage)
	if visual == null or alpha <= 0.0:
		return
	var rolling: bool = roll.active and not roll.landed()
	var pop := 1.0
	if roll.active and roll.landed() and _land_time < 0.35:
		pop = lerpf(1.25, 1.0, Kit.ease_out_back(_land_time / 0.35, 1.6))
	var font_size := int(34 * pop)
	var night := look == "kinbyobu"
	# On 破墨宿命 the name sits on the paper margin, in ink.
	var color := Color(Kit.PAPER if night else Kit.INK_900, alpha * (0.6 if rolling else 1.0))
	Kit.text_aligned(canvas, catalog.display_font, visual.display_name, Vector2(640, 606), font_size, color, 1, 5 if night else 0)
	var w := Kit.width(catalog.display_font, visual.display_name, 34) * 0.5 + 18.0
	for side in [-1.0, 1.0]:
		Kit.diamond(canvas, Vector2(640 + side * w, 594), 4, Color(Kit.GOLD if night else Kit.CRIMSON, alpha * 0.85))
	if order.loading():
		var pulse := 0.6 + 0.4 * sin(time * 4.0)
		if night:
			Kit.text_aligned(canvas, catalog.title_font, "加载中…", Vector2(640, 640), 15, Color(Kit.PAPER_DIM, pulse), 1, 3)
		else:
			Kit.text_aligned(canvas, catalog.title_font, "加载中…", Vector2(640, 640), 15, Color(Kit.INK_700, pulse), 1)

# --- Mouse ---------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if pointer_slot < 0 or order == null or not order.ordering():
		return
	if event is InputEventMouseMotion:
		var id := member_at(pointer_slot, event.position)
		if id != _hover:
			_hover = id
			if not id.is_empty() and not order.is_placed(pointer_slot, id):
				member_pointed.emit(pointer_slot, id)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := member_at(pointer_slot, event.position)
		if not id.is_empty():
			accept_event()
			member_pressed.emit(pointer_slot, id)

## The member of `slot` under `point` (the frontmost where figures overlap), or "".
func member_at(slot: int, point: Vector2) -> String:
	var best := ""
	var best_depth := -INF
	for member: Dictionary in _members[slot]:
		var node: Control = member.node
		var body := Rect2(node.position + Vector2(node.size.x * 0.22, node.size.y * 0.04), node.size * Vector2(0.56, 0.96))
		if body.has_point(point) and float(member.depth) > best_depth:
			best = member.id
			best_depth = float(member.depth)
	return best

func member_rect(slot: int, id: String) -> Rect2:
	for member: Dictionary in _members[slot]:
		if member.id == id:
			var node: Control = member.node
			return Rect2(node.position, node.size)
	return Rect2()
