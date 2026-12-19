extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const SelectVideo = preload("res://scripts/ui/select_video.gd")
const Selection = preload("res://scripts/ui/selection_controller.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const VIDEO := Rect2(0, 144, 384, 576)
const ROULETTE := Selection.ROULETTE
## Side of a team strip token, in pixels.
const TOKEN := 40.0
## The team strip in the tag row: its top (the P1 / P2 tags stand in its middle, menu_view.SIDE_TAG)
## and its first token's left edge, just past the P1 tag (mirrored for P2).
const TOKEN_TOP := 100.0
const TOKEN_LEFT := 100.0
const TOKEN_PITCH := 48.0
## Where the strip ends, away from the screen edge (online, the nickname stands past it).
const TOKEN_END := TOKEN_LEFT + TOKEN_PITCH * 2.0 + TOKEN
## The locked character's strip, just over the name.
const LOCKED_TOP := 420.0
const LOCKED_HEIGHT := 58.0
const LOCKED_WIDTH := 400.0
## A teaser's bust: its top, its eyes clear of the strip, and what it keeps of its light.
const BUST_TOP := 176.0
const BUST_LIGHT := Color(0.62, 0.6, 0.66)
## The random roulette has stopped on the rolled character (the menu reveals it on the grid).
signal roulette_landed
## The roulette flicked to the next avatar (a tick sound; it slows down with the flicker).
signal roulette_tick
## A token of a line-up rolled at once landed before the last one (which lands with the panel).
signal reel_landed
var slot: int = 0
var kind: String = "character"
var visual: Resource
var definition: Resource
## What the strip of a character this side may not pick says: its state, then what opens it (empty:
## no strip).
var locked: Array = []
## Seconds since a pick was refused.
var refused_time: float = 10.0
var ready_state: bool = false
var active: bool = false
var rolled: bool = false
## Avatars cycled by the random emblem and the roulette (roster order).
var avatars: Array[Texture2D] = []
var display_font: Font
var title_font: Font
var body_font: Font
var time: float = 0.0
var change_time: float = 1.0
var ready_time: float = 1.0
var video: Control
var front: Control
## The menu's name Label; hidden while a random lock is still spinning.
var name_label: Label
var _roulette_step: int = -1
## Team format: the line-up picked so far (avatars, fighting order) and its full size; 0
## outside team format.
var team: Array[Texture2D] = []
var team_size: int = 0
## Seconds since the strip last grew (the newest token stamps in).
var team_time: float = 1.0
## A team pick's own roulette: each new serial restarts it (roll_time runs from 0).
var spin_serial: int = -1
var roll_time: float = 1000.0
## How many of the line-up's last members the current spin rolled together.
var reels: int = 1
var _reels_landed: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	video = SelectVideo.new()
	video.position = _video_rect().position
	add_child(video)
	front = Control.new()
	front.name = "ShowcaseFront"
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.size = size
	front.draw.connect(_draw_front)
	front.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(front)

func _ready() -> void:
	video.set_mirror(slot == 1)
	video.position = _video_rect().position

## Holds the entry slide back `delay` seconds (while a screen transition covers it).
func hold_entry(delay: float) -> void:
	change_time = minf(change_time, 0.0) - delay

func configure(next_kind: String, next_visual: Resource, next_definition: Resource, is_ready: bool, is_active: bool,
		is_rolled: bool = false, next_spin: int = -1, next_reels: int = 1) -> void:
	if next_kind != kind or (next_kind == "character" and next_visual != visual):
		change_time = 0.0
	if is_ready and not ready_state:
		ready_time = 0.0
	if next_spin > spin_serial and spin_serial >= 0:
		roll_time = 0.0
	spin_serial = next_spin
	reels = maxi(next_reels, 1)
	kind = next_kind
	visual = next_visual
	definition = next_definition
	ready_state = is_ready
	active = is_active
	rolled = is_rolled and is_ready
	_sync_video()
	if name_label != null:
		name_label.modulate.a = 0.0 if _veiled() else 1.0
	queue_redraw()
	front.queue_redraw()

## The player tried to pick the locked character shown: its strip shakes and the padlock flashes.
func refuse() -> void:
	refused_time = 0.0

## Team format: this side's line-up so far; the newest token stamps in.
func set_team(avatars_in_order: Array[Texture2D], size_of_team: int) -> void:
	if avatars_in_order.size() > team.size():
		team_time = 0.0
	team = avatars_in_order
	team_size = size_of_team
	front.queue_redraw()

func rolling() -> bool:
	return (rolled and ready_time < _roll_length()) or roll_time < _roll_length()

## How long the current spin lasts: until the last member it rolled lands.
func _roll_length() -> float:
	return Selection.land_time(reels - 1)

## The roulette's clock: a team pick's own spin, else the time since the random lock.
func _roll_clock() -> float:
	return roll_time if roll_time < _roll_length() else ready_time

## Whether line-up member `index` has landed (always, unless the current spin rolled it and
## its token is still spinning).
func member_landed(index: int) -> bool:
	var first := team.size() - reels
	if index < first or not rolling():
		return true
	return _roll_clock() >= Selection.land_time(index - first)

## How many of the members the current spin rolled together have landed (all once it is over).
func reels_landed() -> int:
	if not rolling():
		return reels
	var landed := 0
	while landed < reels and _roll_clock() >= Selection.land_time(landed):
		landed += 1
	return landed

## Whether the panel hides its pick behind the random emblem: while a spin runs, until (for a
## line-up rolled at once) its first member lands; from then on it shows the latest landed one.
func _veiled() -> bool:
	return rolling() and (reels <= 1 or reels_landed() == 0)

## Whether the current pick is shown by its clip (rather than the portrait or an emblem).
func shows_clip() -> bool:
	return kind == "character" and not _veiled() and SelectVideo.has_clip(visual)

func _sync_video() -> void:
	video.show_character(visual if shows_clip() else null)

func _process(delta: float) -> void:
	time += delta
	change_time += delta
	var was_rolling := rolling()
	ready_time += delta
	roll_time += delta
	team_time += delta
	refused_time += delta
	if was_rolling and not rolling():
		change_time = 0.0
		_sync_video()
		roulette_landed.emit()
	if rolling() and reels > 1:
		var landed := reels_landed()
		if landed > _reels_landed:
			_reels_landed = landed
			reel_landed.emit()
	else:
		_reels_landed = 0
	if rolling():
		var step := _roulette_frame()
		if step != _roulette_step:
			_roulette_step = step
			roulette_tick.emit()
	else:
		_roulette_step = -1
	var enter := Kit.ease_out(change_time / 0.28)
	video.position = _video_rect().position + Vector2((1.0 - enter) * (-40.0 if slot == 0 else 40.0), 0)
	video.modulate = Color.WHITE if active or ready_state else Color(0.86, 0.87, 0.92)
	if name_label != null:
		name_label.modulate.a = 0.0 if _veiled() else 1.0
	queue_redraw()
	front.queue_redraw()

func _video_rect() -> Rect2:
	return VIDEO if slot == 0 else Rect2(1280.0 - VIDEO.end.x, VIDEO.position.y, VIDEO.size.x, VIDEO.size.y)

func _mirror(points: PackedVector2Array) -> PackedVector2Array:
	return points if slot == 0 else Kit.mirror_x(points)

func _x(x: float) -> float:
	return x if slot == 0 else 1280.0 - x

## What the panel presents: a random lock keeps the random panel until the roulette lands.
func _shown_kind() -> String:
	return "random" if _veiled() else kind

func _accent() -> Color:
	return visual.accent if _shown_kind() == "character" and visual != null else Kit.GOLD

func _draw() -> void:
	if kind == "character" and not shows_clip() and not _veiled() and visual != null and visual.portrait != null:
		_draw_portrait()

## Fallback for characters without a select clip: the full-body portrait's upper part.
func _draw_portrait() -> void:
	var texture: Texture2D = visual.portrait
	var rect := _video_rect()
	var enter := Kit.ease_out(change_time / 0.28)
	if visual.bust_region.has_area():
		_draw_bust(texture, enter)
		return
	var height: float = texture.get_height() * 0.74
	var width: float = minf(texture.get_width(), height * rect.size.x / rect.size.y)
	var center: float = visual.menu_focus_x * texture.get_width()
	var left := clampf(center - width * 0.5, 0, texture.get_width() - width)
	var region := Rect2(left / texture.get_width(), 0, width / texture.get_width(), height / texture.get_height())
	var shown := Rect2(rect.position + Vector2((1.0 - enter) * (-40.0 if slot == 0 else 40.0), 0), rect.size)
	var fade := Color(1, 1, 1, enter) if active or ready_state else Color(0.86, 0.87, 0.92, enter)
	var corners := PackedVector2Array([shown.position, Vector2(shown.end.x, shown.position.y), shown.end, Vector2(shown.position.x, shown.end.y)])
	Kit.clipped_texture(self, texture, corners, shown, region, (slot == 0) != visual.portrait_faces_right, fade)

## A teaser's still bust, darkened, its inner side and its foot fading out: the cut-out ends there.
func _draw_bust(texture: Texture2D, enter: float) -> void:
	var rect := _video_rect()
	var region: Rect2 = visual.bust_region
	var tall := rect.size.x * (region.size.y * texture.get_height()) / (region.size.x * texture.get_width())
	var origin := Vector2(rect.position.x + (1.0 - enter) * (-40.0 if slot == 0 else 40.0), BUST_TOP)
	const STEPS := 10
	for row in range(STEPS):
		for column in range(STEPS):
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			var colors := PackedColorArray()
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var at := (Vector2(column, row) + corner) / STEPS
				# `inner` runs from the screen's edge to the grid.
				var inner := at.x if slot == 0 else 1.0 - at.x
				var alpha := clampf((1.0 - inner) / 0.3, 0, 1) * clampf((1.0 - at.y) / 0.35, 0, 1)
				points.append(origin + at * Vector2(rect.size.x, tall))
				uvs.append(region.position + Vector2(inner if visual.portrait_faces_right else 1.0 - inner, at.y) * region.size)
				colors.append(Color(BUST_LIGHT, alpha * enter))
			draw_polygon(points, colors, uvs, texture)

func _draw_front() -> void:
	var accent := _accent()
	var outer := 0.0 if slot == 0 else 1.0
	# Legibility wash under the name block: soft on every side, no box edge.
	Kit.shade(front, Rect2(0.0 if slot == 0 else 790.0, 400, 490, 320), Color(Kit.INK_900, 0.94),
		func(u: float, v: float) -> float: return clampf(v * 1.6, 0, 1) * clampf(1.25 - absf(u - outer) * 1.4, 0, 1), 10, 6)
	if _shown_kind() == "random":
		_draw_random_emblem()
	elif kind == "empty":
		_draw_empty_emblem()
	_draw_info(accent)
	if not locked.is_empty() and _shown_kind() == "character":
		_draw_locked()
	_draw_team()
	if ready_state and not rolling():
		var since := ready_time - (ROULETTE if rolled else 0.0)
		var stamp := Kit.ease_out_back(since / 0.3, 2.2)
		var scale := lerpf(1.8, 1.0, stamp)
		front.draw_set_transform(Vector2(_x(330), 236), -0.22 if slot == 0 else 0.22, Vector2.ONE * scale)
		Kit.seal(front, Rect2(-46, -46, 92, 92), display_font, "就绪", Kit.CRIMSON, Kit.PAPER, clampf(since / 0.12, 0, 1) * 0.94)
		front.draw_set_transform(Vector2.ZERO)

func _circle(center: Vector2, radius: float, steps: int = 40) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(steps):
		points.append(center + Vector2.from_angle(TAU * i / steps) * radius)
	return points

func _roulette_frame() -> int:
	return _reel_frame(_roll_length(), 0)

## The flicker frame of a reel landing at `land` seconds into the spin (Selection.reel_step()).
func _reel_frame(land: float, offset: int) -> int:
	return Selection.reel_step(_roll_clock(), land, offset)

## Ink ring with a gilt 「？」; roster avatars flicker inside. While a random lock resolves
## the flicker slows down like a roulette.
func _draw_random_emblem() -> void:
	var center := Vector2(_x(192), 340)
	var enter := Kit.ease_out(change_time / 0.28)
	front.draw_circle(center, 132, Color(Kit.INK_900, 0.55 * enter), true, -1, true)
	if not avatars.is_empty():
		var step: int
		if rolling():
			step = _roulette_frame()
		else:
			step = int(time / 0.16)
		var texture: Texture2D = avatars[posmod(step, avatars.size())]
		var face := _circle(center, 112)
		var box := Rect2(center - Vector2.ONE * 112, Vector2.ONE * 224)
		Kit.clipped_texture(front, texture, face, box, Kit.cover_region(texture, box.size, Vector2(0.5, 0.42)), slot == 1,
			Color(1, 1, 1, (0.85 if rolling() else 0.22) * enter))
	var spin := time * (5.0 if rolling() else 0.6)
	for i in range(4):
		var from := spin + i * TAU / 4.0
		front.draw_arc(center, 124, from, from + 1.1, 24, Color(Kit.GOLD, 0.7 * enter), 3.0, true)
	front.draw_arc(center, 136, 0, TAU, 72, Color(Kit.INK_900, 0.9 * enter), 6.0, true)
	if not rolling():
		Kit.text_aligned(front, display_font, "？", center + Vector2(0, 64), 180, Color(Kit.GOLD_HI, enter), 1, 8, Color(Kit.CRIMSON_DEEP, 0.9))

func _draw_empty_emblem() -> void:
	var center := Vector2(_x(192), 330)
	var enter := Kit.ease_out(change_time / 0.28)
	Kit.diamond(front, center, 96, Color(Kit.INK_900, 0.6 * enter))
	Kit.diamond(front, center, 96, Color(Kit.GOLD, 0.45 * enter), false, 1.5)
	Kit.diamond(front, center, 84, Color(Kit.GOLD, 0.2 * enter), false, 1.0)
	Kit.text_aligned(front, display_font, "待", center + Vector2(0, 30), 84, Color(Kit.PAPER_DIM, 0.75 * enter), 1)

func _draw_info(accent: Color) -> void:
	var align := 0 if slot == 0 else 2
	var x := _x(28)
	var glyph := ""
	var element := ""
	var lines: Array = []
	var shown := _shown_kind()
	match shown:
		"random":
			glyph = "随"
			element = "随机角色"
			# Once a random lock spins, what confirm would do no longer applies.
			if not rolling():
				lines = [["定位  确认后随机决定一名角色", Kit.MUTED]]
		"empty":
			glyph = "待"
			element = "尚未开放"
		_:
			if visual == null:
				return
			element = visual.element_name
			glyph = Kit.crest_glyph(element)
			if definition != null:
				var role: String = definition.get("role") if definition.get("role") != null else ""
				if not role.is_empty():
					lines.append(["定位  " + role, Kit.MUTED])
				var awakening: Resource = definition.get("awakening")
				if awakening != null:
					lines.append(["觉醒  " + str(awakening.display_name), awakening.color.lightened(0.2)])
	var seal := Rect2(x if slot == 0 else x - 26, 556, 26, 26)
	Kit.seal(front, seal, display_font, glyph, Kit.CRIMSON if shown == "character" else Kit.CRIMSON_DEEP)
	Kit.text_aligned(front, title_font, element, Vector2(x + (36 if slot == 0 else -36), 576), 16,
		accent.lightened(0.3) if shown == "character" else Kit.GOLD_HI, align, 3)
	for i in range(lines.size()):
		Kit.text_aligned(front, body_font, lines[i][0], Vector2(x, 606 + i * 22), 14, lines[i][1], align, 3)

## The locked character's strip over its name: the look's padlock, the state and what opens it, on ink
## between gold hairlines that run out towards the grid.
func _draw_locked() -> void:
	var enter := Kit.ease_out(change_time / 0.28)
	var flash := 1.0 - clampf(refused_time / 0.5, 0, 1)
	var shake := sin(refused_time * 52.0) * 7.0 * flash * flash
	var side := 1.0 if slot == 0 else -1.0
	var align := 0 if slot == 0 else 2
	var edge := _x(0.0)
	var left := func(x: float) -> float: return edge + side * (x + shake - 24.0 * (1.0 - enter))
	var rect := Rect2(0.0 if slot == 0 else 1280.0 - LOCKED_WIDTH, LOCKED_TOP, LOCKED_WIDTH, LOCKED_HEIGHT)
	Kit.shade(front, rect, Color(Kit.INK_900, 0.86 * enter),
		func(u: float, _v: float) -> float: return clampf((1.0 - (u if slot == 0 else 1.0 - u)) * 2.4, 0, 1), 12, 1)
	for y: float in [rect.position.y, rect.end.y]:
		Kit.rule_out(front, Vector2(edge, y), Vector2(edge + side * LOCKED_WIDTH, y), Color(Kit.GOLD.lerp(Kit.GOLD_HI, flash), (0.6 + 0.4 * flash) * enter))
	var middle := rect.get_center().y
	SelectStyle.look().padlock(front, Vector2(left.call(48.0), middle), 19.0, flash)
	Kit.text_aligned(front, title_font, locked[0], Vector2(left.call(80.0), middle - 4.0), 20, Color(Kit.GOLD_HI, enter), align, 3)
	Kit.text_aligned(front, body_font, locked[1], Vector2(left.call(80.0), middle + 18.0), 15, Color(Kit.PAPER, enter), align, 3)

func token_rect(index: int) -> Rect2:
	var x := TOKEN_LEFT + index * TOKEN_PITCH
	return Rect2(x if slot == 0 else 1280.0 - x - TOKEN, TOKEN_TOP, TOKEN, TOKEN)

## Team format: the line-up's tokens. Picked members show their avatar (the newest stamps in;
## while its roulette spins it flickers like the emblem, so the pick is not given away; members
## rolled together flicker together and stamp in as each lands); the next one to pick pulses in
## the player's colour while that side is picking; the rest wait as empty plates.
func _draw_team() -> void:
	if team_size <= 0:
		return
	var tint := Kit.player_color(slot)
	var pulse := 0.5 + 0.5 * sin(time * 5.0)
	var first := team.size() - reels
	for i in range(team_size):
		var rect := token_rect(i)
		var picked := i < team.size()
		var spinning := picked and not member_landed(i)
		var age := 1.0
		if picked and not spinning:
			if reels > 1 and i >= first:
				age = _roll_clock() - Selection.land_time(i - first)
			elif i == team.size() - 1 and not rolling():
				age = team_time
		if age < 0.25:
			# The newest token stamps in.
			var stamp := lerpf(1.35, 1.0, Kit.ease_out_back(clampf(age / 0.25, 0, 1), 2.0))
			rect = Rect2(rect.get_center() - rect.size * 0.5 * stamp, rect.size * stamp)
		var look := SelectStyle.look()
		if picked:
			var texture: Texture2D = team[i]
			if spinning and not avatars.is_empty():
				texture = avatars[posmod(_reel_frame(Selection.land_time(i - first), (i - first) * 3), avatars.size())]
			look.token(front, rect, texture, slot == 1, "picked", tint)
		elif i == team.size() and not ready_state and active:
			look.token(front, rect, null, slot == 1, "next", Color(tint, 0.35 + 0.55 * pulse))
		else:
			look.token(front, rect, null, slot == 1, "waiting", tint)
