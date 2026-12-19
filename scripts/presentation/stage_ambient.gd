extends RefCounted

## Anything drawn outside this screen rect (plus margin) is skipped.
const VIEW := Rect2(-96, -96, 1472, 912)
const SPRITE := 0
const LINE := 1
const DOT := 2
const STREAKS := 3
const POLY := 4
const FLAKES := 5

var texture: Texture2D
var atlas_path: String = ""
var atlas_scale: float = 1.0
var render_size := Vector2(3168, 792)
## name -> {"region": Rect2, "pivot": Vector2}
var sprites: Dictionary = {}
var actors: Array[Dictionary] = []
var lights: Array[Dictionary] = []
var occluders: Array[Dictionary] = []
var weather: Dictionary = {}
var ready: bool = false
## Set while an additive actor (a hologram, a lit vehicle) emits: its sprites go to glows...
var _additive: bool = false
## ...or to back_glows, when that actor is on layer 0.
var _back: bool = false
# Weather particles, seeded once (see _prepare_weather).
var _weather_kind: String = ""
var _parallax: float = 0.5
var _slant: float = 0.18
var _wind: float = 24.0
var _weather_color := Color.WHITE
var _seed_x := PackedFloat32Array()
var _seed_y := PackedFloat32Array()
var _seed_speed := PackedFloat32Array()
var _seed_size := PackedFloat32Array()
var _seed_depth := PackedFloat32Array()
var _seed_colors := PackedColorArray()
## Filled by frame(): what the normal-blend layer draws, in order...
var items: Array = []
## Weather (rain, splashes, snow) goes here instead of into `items` when the stage draws it on a
## layer of its own: a depth stage puts it in front of its floor, above the far layer's life.
var separate_weather: bool = false
var weather_items: Array = []
## ...and the additive glows ([rect, color]).
var glows: Array = []
## The light of additive actors on layer 0 (holograms on the painting): drawn on the painting
## before everything else, so that the actors in front, such as flying cars, cover it.
var back_glows: Array = []
# The clock and origin items and glows were last built for: the stage asks twice a frame
# (its own _process, then world_view after the camera moves), usually with the same values.
var _framed: bool = false
var _framed_t: float = 0.0
var _framed_origin := Vector2.ZERO

static func manifest(directory: String) -> Dictionary:
	var path := directory + "ambient.json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

## Loads the manifest and atlas; false when the stage has none or the atlas is missing.
func load_from(directory: String, panorama_size: Vector2) -> bool:
	var info := manifest(directory)
	if info.is_empty():
		return false
	atlas_path = directory + str(info.get("atlas", "ambient.png"))
	return configure(info, load(atlas_path) if ResourceLoader.exists(atlas_path) else null, panorama_size)

## Builds the layer from a parsed manifest and its atlas (tests pass synthetic ones).
func configure(info: Dictionary, atlas: Texture2D, panorama_size: Vector2) -> bool:
	render_size = panorama_size
	texture = atlas
	atlas_scale = float(info.get("atlas_scale", 1.0))
	for name: String in info.get("sprites", {}):
		var entry: Dictionary = info.sprites[name]
		var region: Array = entry.region
		var pivot: Array = entry.get("pivot", [region[2] * 0.5, region[3]])
		sprites[name] = {"region": Rect2(region[0], region[1], region[2], region[3]), "pivot": Vector2(pivot[0], pivot[1])}
	for raw: Dictionary in info.get("actors", []):
		actors.append(_actor(raw))
	for raw: Dictionary in info.get("lights", []):
		lights.append({"at": _vec(raw.at), "size": _vec(raw.get("size", [24, 24])), "color": _color(raw.get("color", [1, 0.8, 0.5, 0.3])),
			"pattern": str(raw.get("pattern", "lantern")), "phase": float(raw.get("phase", 0.0)), "rate": float(raw.get("rate", 1.0)),
			"every": float(raw.get("every", 9.0)), "orbit": _vec3(raw.get("orbit", [0, 0, 0])),
			"behind": float(raw.get("behind", 0.0))})
	for raw: Dictionary in info.get("occluders", []):
		occluders.append({"sprite": sprites.get(str(raw.sprite), {}), "at": _vec(raw.at), "color": _color(raw.get("tint", [1, 1, 1, 1]))})
	weather = info.get("weather", {})
	_prepare_weather()
	_framed = false
	ready = texture != null and not _missing_sprite()
	return ready

func _missing_sprite() -> bool:
	for actor in actors:
		for group: Array in [actor.frames, actor.alt_frames, actor.fly_frames]:
			for sprite in group:
				if sprite.is_empty():
					return true
	for occluder in occluders:
		if occluder.sprite.is_empty():
			return true
	return false

func _vec3(value: Variant) -> Vector3:
	return Vector3(value[0], value[1], value[2]) if value is Array and value.size() > 2 else Vector3.ZERO

func _vec(value: Variant) -> Vector2:
	return Vector2(value[0], value[1]) if value is Array else Vector2.ZERO

func _color(value: Variant) -> Color:
	if value is Array:
		return Color(value[0], value[1], value[2], value[3] if value.size() > 3 else 1.0)
	return Color.WHITE

func _frames(names: Variant) -> Array:
	var result: Array = []
	if names is Array:
		for name in names:
			result.append(sprites.get(str(name), {}))
	return result

## Normalizes one manifest actor: defaults, uv paths turned into render-pixel polylines.
func _actor(raw: Dictionary) -> Dictionary:
	var actor := {
		"kind": str(raw.get("kind", "idle")), "layer": int(raw.get("layer", 1)),
		"frames": _frames(raw.get("frames", [])), "fps": float(raw.get("fps", 0.0)),
		"scale": _vec(raw.get("scale", [1.0, 1.0])) if raw.get("scale") is Array else Vector2.ONE * float(raw.get("scale", 1.0)),
		"color": _color(raw.get("tint", [1, 1, 1, 1])), "phase": float(raw.get("phase", 0.0)),
		"period": float(raw.get("period", 10.0)), "flip": bool(raw.get("flip", false)),
		"at": _vec(raw.get("at", [0.5, 0.5])),
		"breathe": float(raw.get("breathe", 0.0)), "breathe_period": float(raw.get("breathe_period", 4.0)),
		"sway": float(raw.get("sway", 0.0)), "sway_period": float(raw.get("sway_period", 6.0)),
		"alt_frames": [], "alt_every": 0.0, "alt_hold": 0.0, "alt_phase": 0.0,
		"fly_frames": _frames(raw.get("fly_frames", [])),
		"speed": float(raw.get("speed", 30.0)), "stride": float(raw.get("stride", 60.0)),
		"direction": int(raw.get("direction", 0)), "fade": float(raw.get("fade", 0.0)),
		"bob": float(raw.get("bob", 0.0)), "wave": _vec(raw.get("wave", [0, 1])),
		# A pingpong mover waits `dwell` seconds at each end, or [at the start, at the end].
		"travel": float(raw.get("travel", 4.0)), "dwell": _vec(raw.dwell) if raw.get("dwell") is Array else Vector2.ONE * float(raw.get("dwell", 0.0)),
		"pingpong": bool(raw.get("pingpong", false)),
		"sit": float(raw.get("sit", 8.0)), "fly": float(raw.get("fly", 4.0)), "loop": _vec(raw.get("loop", [60, 40])),
		"hold": float(raw.get("hold", 7.0)), "glitch": float(raw.get("glitch", 0.25)), "rect": Rect2(),
		"glitch_jitter": float(raw.get("glitch_jitter", 0.12)),
		"scan": float(raw.get("scan", 0.0)), "glow": _color(raw.get("glow", [0, 0, 0, 0])),
		"lights": [], "rope": {}, "variants": [],
		"blend": bool(raw.get("blend", false)), "clip": Rect2(), "additive": bool(raw.get("additive", false)),
		"puffs": int(raw.get("puffs", 5)), "rise": float(raw.get("rise", 120.0)), "drift": float(raw.get("drift", 40.0)),
		"puff_size": _vec(raw.get("puff_size", [60, 40])),
		"pause": _vec(raw.get("pause", [0, 0])), "pause_frame": int(raw.get("pause_frame", 0)),
		"pause_chance": float(raw.get("pause_chance", 1.0)),
		"align": bool(raw.get("align", false)), "hover": _vec(raw.get("hover", [0, 1])),
		"flicker": float(raw.get("flicker", 0.0)), "mesh": float(raw.get("mesh", 0.0)),
		"angle": float(raw.get("angle", -90.0)), "swing": float(raw.get("swing", 20.0)),
		"reach": float(raw.get("reach", 400.0)), "spread": float(raw.get("spread", 80.0)),
		"soft": bool(raw.get("soft", false)), "near": float(raw.get("near", 0.0)),
	}
	if raw.has("clip"):
		var c: Array = raw.clip
		actor.clip = Rect2(Vector2(c[0], c[1]) * render_size, Vector2(c[2] - c[0], c[3] - c[1]) * render_size)
	if raw.has("alt"):
		var alt: Dictionary = raw.alt
		actor.alt_frames = _frames(alt.get("frames", []))
		actor.alt_every = float(alt.get("every", 9.0))
		actor.alt_hold = float(alt.get("hold", 1.0))
		actor.alt_phase = float(alt.get("phase", 0.0))
	for frames in raw.get("variants", []):
		actor.variants.append(_frames(frames))
	var quad := PackedVector2Array()
	for corner in raw.get("quad", []):
		quad.append(Vector2(corner[0], corner[1]) * render_size)
	actor.quad = quad
	if raw.has("rect"):
		var rect: Array = raw.rect
		actor.rect = Rect2(rect[0], rect[1], rect[2], rect[3])
	for light: Dictionary in raw.get("lights", []):
		actor.lights.append({"offset": _vec(light.get("offset", [0, 0])), "size": _vec(light.get("size", [24, 24])), "color": _color(light.get("color", [1, 1, 1, 0.3]))})
	if raw.has("rope"):
		actor.rope = {"top": _vec(raw.rope.top), "offset": _vec(raw.rope.get("offset", [0, 0])), "color": _color(raw.rope.get("color", [0.1, 0.1, 0.1, 0.8])), "width": float(raw.rope.get("width", 1.5))}
	var path := PackedVector2Array()
	for point in raw.get("path", []):
		path.append(Vector2(point[0], point[1]) * render_size)
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		lengths.append(lengths[i - 1] + path[i].distance_to(path[i - 1]))
	actor.path = path
	actor.lengths = lengths
	actor.length = lengths[-1] if not lengths.is_empty() else 0.0
	# hide = [[i, j], ...]: path vertices between which a walker is out of sight (a landing
	# the painting hides behind a roof), as arc-length spans; it fades over `fade` around them.
	var hidden := PackedFloat32Array()
	for span in raw.get("hide", []):
		hidden.append(lengths[clampi(int(span[0]), 0, lengths.size() - 1)])
		hidden.append(lengths[clampi(int(span[1]), 0, lengths.size() - 1)])
	actor.hidden = hidden
	var depth: Variant = raw.get("depth_scale", null)
	actor.depth = _vec(depth) if depth is Array else Vector2.ONE
	return actor

static func hash01(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 78.233) * 43758.5453, 1.0)

## Point and direction along a render-pixel polyline at arc length d.
func _along(actor: Dictionary, d: float) -> Array:
	var path: PackedVector2Array = actor.path
	var lengths: PackedFloat32Array = actor.lengths
	if path.size() < 2:
		return [path[0] if path.size() == 1 else Vector2.ZERO, Vector2.RIGHT, 0.0]
	d = clampf(d, 0.0, actor.length)
	var i := 1
	while i < path.size() - 1 and lengths[i] < d:
		i += 1
	var span := maxf(lengths[i] - lengths[i - 1], 0.001)
	var s := (d - lengths[i - 1]) / span
	return [path[i - 1].lerp(path[i], s), (path[i] - path[i - 1]).normalized(), d / maxf(actor.length, 0.001)]

## Recomputes items and glows for stage time t with the panorama's screen origin.
func frame(t: float, origin: Vector2) -> void:
	if _framed and t == _framed_t and origin == _framed_origin:
		return
	_framed = true
	_framed_t = t
	_framed_origin = origin
	items.clear()
	glows.clear()
	back_glows.clear()
	weather_items.clear()
	if not ready:
		return
	for layer in range(3):
		for actor in actors:
			if actor.layer == layer:
				_emit(actor, t, origin)
		if layer == 1:
			for occluder in occluders:
				_sprite(occluder.sprite, origin + occluder.at * render_size, Vector2.ONE, false, occluder.color)
	for light in lights:
		var k := light_level(light.pattern, t * light.rate + light.phase, light.every)
		var center: Vector2 = origin + light.at * render_size
		var orbit: Vector3 = light.orbit
		if orbit.z > 0.0:
			# A glint running round a ring of light: orbit = [radius x, radius y, seconds per lap]
			# about `at`. The far half (above the centre) is dimmer, and hidden within `behind`
			# pixels of the centre line, where the tower the ring circles stands in front.
			var angle: float = TAU * (t + light.phase) / orbit.z
			var offset := Vector2(cos(angle) * orbit.x, sin(angle) * orbit.y)
			if offset.y < 0.0:
				if absf(offset.x) < light.behind:
					continue
				k *= 0.4
			center += offset
		_glow(Rect2(center - light.size * 0.5, light.size), Color(light.color, light.color.a * k))
	if not weather.is_empty():
		_weather(t, origin)

## Brightness factor of a light pattern at local time x (0..~1.1).
static func light_level(pattern: String, x: float, every: float = 9.0) -> float:
	match pattern:
		"torch":
			return 0.78 + 0.12 * sin(x * 7.1) + 0.07 * sin(x * 12.9 + 1.3) + 0.04 * sin(x * 23.3 + 0.4)
		"neon":
			# Steady, with a short stutter once per `every` seconds.
			var cycle := fposmod(x, every)
			if cycle < 0.55 and hash01(floorf(x * 14.0)) < 0.55:
				return 0.22
			return 1.0
		"pulse":
			return 0.6 + 0.4 * sin(x * TAU * 0.5)
		"twinkle":
			# Mostly dark, with a brief glint (sunlight on water, a warning beacon).
			return pow(maxf(0.0, sin(x * 3.1)), 24.0)
		"strike":
			# Dark, then a flash once per `every` seconds that dies away (a biwa note).
			var since := fposmod(x, every)
			return since / 0.06 if since < 0.06 else exp(-(since - 0.06) * 2.4)
		"steady":
			return 1.0
		_:
			return 0.84 + 0.1 * sin(x * 1.3) + 0.06 * sin(x * 3.7 + 1.7)

func _emit(actor: Dictionary, t: float, origin: Vector2) -> void:
	_additive = actor.additive
	_back = actor.additive and actor.layer == 0
	_dispatch(actor, t, origin)
	_additive = false
	_back = false

## Where the light being emitted goes (see back_glows).
func _light() -> Array:
	return back_glows if _back else glows

func _dispatch(actor: Dictionary, t: float, origin: Vector2) -> void:
	match actor.kind:
		"idle":
			_idle(actor, t, origin)
		"walker":
			_walker(actor, t, origin)
		"flyer":
			_flyer(actor, t, origin)
		"perch":
			_perch(actor, t, origin)
		"mover":
			_mover(actor, t, origin)
		"screen":
			_screen(actor, t, origin)
		"smoke":
			_smoke(actor, t, origin)
		"beam":
			_beam(actor, t, origin)

func _pick(frames: Array, t: float, fps: float) -> Dictionary:
	if frames.is_empty():
		return {}
	return frames[int(floorf(t * fps)) % frames.size()] if fps > 0.0 else frames[0]

func _idle(actor: Dictionary, t: float, origin: Vector2) -> void:
	var sprite := _pick(actor.frames, t + actor.phase, actor.fps)
	var clip: Rect2 = actor.clip
	if clip.has_area():
		clip.position += origin
	var feet: Vector2 = origin + actor.at * render_size
	feet.x += actor.sway * sin(TAU * (t + actor.phase) / actor.sway_period)
	# A floating figure (a hologram) bobs: hover = [pixels, period].
	var hover: Vector2 = actor.hover
	feet.y += hover.x * sin(TAU * (t + actor.phase) / maxf(hover.y, 0.01))
	var stretch: float = 1.0 + actor.breathe * sin(TAU * (t + actor.phase) / actor.breathe_period)
	var scale := Vector2(actor.scale.x, actor.scale.y * stretch)
	var tint: Color = actor.color
	if actor.flicker > 0.0:
		# A projection that stutters once per `flicker` seconds, like a neon tube.
		tint.a *= light_level("neon", t + actor.phase, actor.flicker)
	if actor.blend and actor.fps > 0.0 and actor.frames.size() > 1:
		# Hold each pose, then cross-fade into the next (slow shadow play).
		var clock: float = (t + actor.phase) * actor.fps
		var index := int(floorf(clock))
		var mix := smoothstep(0.55, 1.0, clock - floorf(clock))
		var count: int = actor.frames.size()
		_sprite(actor.frames[index % count], feet, scale, actor.flip, Color(tint, tint.a * (1.0 - mix)), clip)
		if mix > 0.0:
			_sprite(actor.frames[(index + 1) % count], feet, scale, actor.flip, Color(tint, tint.a * mix), clip)
		return
	if not actor.alt_frames.is_empty():
		var cycle := fposmod(t + actor.alt_phase, actor.alt_every)
		if cycle < actor.alt_hold:
			var count: int = actor.alt_frames.size()
			sprite = actor.alt_frames[mini(int(cycle / actor.alt_hold * count), count - 1)]
	_sprite(sprite, feet, scale, actor.flip, tint, clip)

## Passers-by: one pass along the path every `period` seconds, alternating direction unless
## `direction` is fixed; walk frames advance with distance so feet do not slide.
func _walker(actor: Dictionary, t: float, origin: Vector2) -> void:
	var speed: float = maxf(actor.speed, 1.0)
	var cycle := floorf((t + actor.phase) / actor.period)
	# Some passes stop part-way to watch (pause = [fraction of the path, seconds]).
	var pause: Vector2 = actor.pause
	var stops: bool = pause.y > 0.0 and hash01(cycle * 5.31 + actor.phase) < actor.pause_chance
	var hold: float = pause.y if stops else 0.0
	var duration: float = actor.length / speed + hold
	var local := fposmod(t + actor.phase, actor.period)
	if local > duration:
		return
	var forward: bool = actor.direction > 0 or (actor.direction == 0 and int(cycle) % 2 == 0)
	var stop_at: float = actor.length * pause.x
	var travelled := local * speed
	var standing := false
	if stops and travelled > stop_at:
		standing = local * speed < stop_at + hold * speed
		travelled = stop_at if standing else (local - hold) * speed
	var along := _along(actor, travelled if forward else actor.length - travelled)
	var frames: Array = actor.frames
	if not actor.variants.is_empty():
		frames = actor.variants[int(hash01(cycle * 3.17 + actor.phase) * actor.variants.size()) % actor.variants.size()]
	var count := frames.size()
	if count == 0:
		return
	var sprite: Dictionary = frames[int(floorf(travelled / actor.stride * count)) % count]
	if standing:
		sprite = frames[actor.pause_frame % count]
	var heading: Vector2 = along[1] if forward else -along[1]
	var depth: Vector2 = actor.depth
	var scale: Vector2 = actor.scale * lerpf(depth.x, depth.y, along[2])
	var feet: Vector2 = origin + along[0]
	if not standing:
		feet.y -= absf(sin(PI * 2.0 * travelled / actor.stride)) * actor.bob
	var color: Color = actor.color
	if actor.fade > 0.0:
		color.a *= clampf(minf(travelled, actor.length - travelled) / actor.fade, 0.0, 1.0)
	var hidden: PackedFloat32Array = actor.hidden
	if not hidden.is_empty():
		var at: float = travelled if forward else actor.length - travelled
		var soft: float = maxf(actor.fade, 1.0)
		for i in range(0, hidden.size(), 2):
			color.a *= clampf(maxf(hidden[i] - at, at - hidden[i + 1]) / soft, 0.0, 1.0)
	_sprite(sprite, feet, scale, heading.x < 0.0, color)

func _flyer(actor: Dictionary, t: float, origin: Vector2) -> void:
	var speed: float = maxf(actor.speed, 1.0)
	var duration: float = actor.length / speed
	var local := fposmod(t + actor.phase, actor.period)
	if local > duration:
		return
	var along := _along(actor, local * speed)
	var wave: Vector2 = actor.wave
	var point: Vector2 = origin + along[0] + Vector2(0, wave.x * sin(TAU * local / maxf(wave.y, 0.01)))
	var depth: Vector2 = actor.depth
	_sprite(_pick(actor.frames, local, actor.fps), point, actor.scale * lerpf(depth.x, depth.y, along[2]), along[1].x < 0.0, actor.color)

## A bird that sits (pecking with its alt frames) for `sit` seconds, then flies one loop of
## `loop` (radius x, height) and lands back on the same perch.
func _perch(actor: Dictionary, t: float, origin: Vector2) -> void:
	var cycle_length: float = actor.sit + actor.fly
	var local := fposmod(t + actor.phase, cycle_length)
	var perch: Vector2 = origin + actor.at * render_size
	if local < actor.sit or actor.fly_frames.is_empty():
		_idle(actor, t, origin)
		return
	var s: float = (local - actor.sit) / actor.fly
	var loop: Vector2 = actor.loop
	var point := perch + Vector2(loop.x * sin(TAU * s), -loop.y * (1.0 - cos(TAU * s)) * 0.5)
	var heading: float = cos(TAU * s) * (-1.0 if actor.flip else 1.0)
	_sprite(_pick(actor.fly_frames, local, actor.fps), point, actor.scale, heading < 0.0, actor.color)

## Lifts, trains, flying cars: one leg per `travel` seconds; pingpong movers wait `dwell`
## at each end, the others pass once per `period` and are hidden in between. `sway` swings the
## mover sideways, more the further along its path it is (a spider hanging on its thread), and
## `fade` fades it in and out over that many pixels at the ends of its path (a glint on silk).
func _mover(actor: Dictionary, t: float, origin: Vector2) -> void:
	var s := 0.0
	var forward := true
	var local: float = t + actor.phase
	if actor.pingpong:
		var dwell: Vector2 = actor.dwell
		var out_leg: float = dwell.x + actor.travel
		var cycle := fposmod(local, out_leg + dwell.y + actor.travel)
		forward = cycle < out_leg
		var x: float = clampf((cycle - dwell.x if forward else cycle - out_leg - dwell.y) / actor.travel, 0.0, 1.0)
		s = x * x * (3.0 - 2.0 * x)
		if not forward:
			s = 1.0 - s
	else:
		var within := fposmod(local, actor.period)
		if within > actor.travel:
			return
		s = within / actor.travel
	var along := _along(actor, s * actor.length)
	var point: Vector2 = origin + along[0]
	if actor.sway != 0.0:
		point.x += actor.sway * s * sin(TAU * (t + actor.phase) / actor.sway_period)
	var color: Color = actor.color
	var shown := 1.0
	if actor.fade > 0.0:
		shown = clampf(minf(s, 1.0 - s) * actor.length / actor.fade, 0.0, 1.0)
		color.a *= shown
	var depth: Vector2 = actor.depth
	var scale: Vector2 = actor.scale * lerpf(depth.x, depth.y, s)
	var flip: bool = actor.flip != (not actor.pingpong and along[1].x < 0.0)
	if not actor.rope.is_empty():
		var top: Vector2 = origin + actor.rope.top * render_size
		items.append([LINE, top, point + actor.rope.offset, actor.rope.color, actor.rope.width])
	# `align` tilts the drawing with the path (a train on a viaduct seen in perspective).
	var heading: Vector2 = along[1]
	var angle := 0.0
	if actor.align:
		angle = atan2(-heading.y, -heading.x) if flip else atan2(heading.y, heading.x)
	var sprite := _pick(actor.frames, local, actor.fps)
	if angle != 0.0 and not _additive:
		_turned(sprite, point, scale, flip, color, angle)
	else:
		_sprite(sprite, point, scale, flip, color)
	for light: Dictionary in actor.lights:
		var offset: Vector2 = light.offset * scale
		if flip:
			offset.x = -offset.x
		offset = offset.rotated(angle)
		var size: Vector2 = light.size * scale
		_glow(Rect2(point + offset - size * 0.5, size), Color(light.color, light.color.a * shown))

## A billboard: holds each ad for `hold` seconds, breaking into slices for the last
## `glitch` seconds. `glitch_jitter` sets their horizontal offset span as a fraction of
## the panel width. Optional scanlines and an additive screen glow. A
## `quad` ([u, v] corners TL, TR, BR, BL) maps the ads onto a panel seen at an angle; without
## frames only the scanlines and glow play over the painted panel.
func _screen(actor: Dictionary, t: float, origin: Vector2) -> void:
	var frames: Array = actor.frames
	var local: float = t + actor.phase
	var index: int = int(floorf(local / actor.hold))
	var within: float = fposmod(local, actor.hold)
	var corners: PackedVector2Array = actor.quad
	var quad := PackedVector2Array()
	if corners.size() == 4:
		for corner in corners:
			quad.append(origin + corner)
	else:
		var rect: Rect2 = actor.rect
		var at := origin + rect.position * render_size
		quad = PackedVector2Array([at, at + Vector2(rect.size.x, 0), at + rect.size, at + Vector2(0, rect.size.y)])
	var bounds := Rect2(quad[0], Vector2.ZERO)
	for corner in quad:
		bounds = bounds.expand(corner)
	if not VIEW.intersects(bounds):
		return
	var color: Color = actor.color
	if not frames.is_empty():
		var aspect := quad[0].distance_to(quad[1]) / maxf(quad[0].distance_to(quad[3]), 1.0)
		var current := _cover(frames[index % frames.size()].region, aspect)
		var next := _cover(frames[(index + 1) % frames.size()].region, aspect)
		if within < actor.hold - actor.glitch:
			_panel(quad, current, 0.0, 1.0, 0.0, color)
		else:
			# Six slices, each showing the old or new ad with a jittered offset and a tint.
			var step := floorf(local * 24.0)
			var slices := 6
			for i in range(slices):
				var pick := hash01(step * 7.0 + i * 1.31 + index)
				var region: Rect2 = next if pick < (within - (actor.hold - actor.glitch)) / actor.glitch + 0.2 else current
				var jitter := (hash01(step + i * 3.7) - 0.5) * bounds.size.x * float(actor.glitch_jitter)
				var tint := Color(color.r * (0.7 + hash01(i + step) * 0.6), color.g * 0.85, color.b * (0.8 + hash01(step - i) * 0.4), color.a)
				_panel(quad, region, float(i) / slices, float(i + 1) / slices, jitter, tint)
	if actor.scan > 0.0:
		var lines := PackedVector2Array()
		var span := maxf(quad[0].distance_to(quad[3]), 1.0)
		var s := fposmod(t * 6.0, 3.0) / span
		while s < 1.0:
			lines.append(quad[0].lerp(quad[3], s))
			lines.append(quad[1].lerp(quad[2], s))
			s += 3.0 / span
		items.append([STREAKS, lines, Color(0, 0, 0, actor.scan), 1.0])
	if actor.mesh > 0.0:
		# Fixed vertical gaps between LED columns; with the scanlines they make a fine grid.
		var columns := PackedVector2Array()
		var across := maxf(quad[0].distance_to(quad[1]), 1.0)
		var u := 1.5 / across
		while u < 1.0:
			columns.append(quad[0].lerp(quad[1], u))
			columns.append(quad[3].lerp(quad[2], u))
			u += 3.0 / across
		items.append([STREAKS, columns, Color(0, 0, 0, actor.mesh), 1.0])
	if actor.glow.a > 0.0:
		var grow := bounds.grow(maxf(bounds.size.x, bounds.size.y) * 0.35)
		_glow(grow, Color(actor.glow, actor.glow.a * (0.85 + 0.15 * sin(t * 2.3 + actor.phase))))

## One horizontal band (fractions a..b of the height) of an ad region onto the panel: a
## plain rect when the panel is axis-aligned, else a textured quad.
func _panel(quad: PackedVector2Array, region: Rect2, a: float, b: float, jitter: float, color: Color) -> void:
	var band := Rect2(region.position.x, region.position.y + region.size.y * a, region.size.x, region.size.y * (b - a))
	var shift := Vector2(jitter, 0)
	var top_left := quad[0].lerp(quad[3], a) + shift
	var top_right := quad[1].lerp(quad[2], a) + shift
	var bottom_right := quad[1].lerp(quad[2], b) + shift
	var bottom_left := quad[0].lerp(quad[3], b) + shift
	if is_equal_approx(top_left.y, top_right.y) and is_equal_approx(top_left.x, bottom_left.x) and is_equal_approx(top_right.x, bottom_right.x):
		items.append([SPRITE, band, Rect2(top_left, bottom_right - top_left), color, false])
		return
	var size := texture.get_size()
	var uvs := PackedVector2Array([band.position / size, Vector2(band.end.x, band.position.y) / size, band.end / size, Vector2(band.position.x, band.end.y) / size])
	items.append([POLY, PackedVector2Array([top_left, top_right, bottom_right, bottom_left]), uvs, color])

## The centred part of an ad with the screen's aspect (cover fit, no stretching).
static func _cover(region: Rect2, aspect: float) -> Rect2:
	if region.size.x / region.size.y > aspect:
		var width := region.size.y * aspect
		return Rect2(region.position.x + (region.size.x - width) * 0.5, region.position.y, width, region.size.y)
	var height := region.size.x / aspect
	return Rect2(region.position.x, region.position.y + (region.size.y - height) * 0.5, region.size.x, height)

func _sprite(sprite: Dictionary, feet: Vector2, scale: Vector2, flip: bool, color: Color, clip: Rect2 = Rect2()) -> void:
	if sprite.is_empty() or color.a <= 0.003:
		return
	var region: Rect2 = sprite.region
	var size: Vector2 = region.size * scale / atlas_scale
	var pivot: Vector2 = sprite.pivot * scale / atlas_scale
	var left := feet.x - (size.x - pivot.x if flip else pivot.x)
	var rect := Rect2(left, feet.y - pivot.y, size.x, size.y)
	if clip.has_area():
		var shown := rect.intersection(clip)
		if not shown.has_area():
			return
		# The matching part of the source (mirrored horizontally when flipped).
		var x0 := (shown.position.x - rect.position.x) / rect.size.x
		var x1 := (shown.end.x - rect.position.x) / rect.size.x
		var y0 := (shown.position.y - rect.position.y) / rect.size.y
		var y1 := (shown.end.y - rect.position.y) / rect.size.y
		if flip:
			var mirrored := 1.0 - x1
			x1 = 1.0 - x0
			x0 = mirrored
		region = Rect2(region.position + Vector2(x0, y0) * region.size, Vector2(x1 - x0, y1 - y0) * region.size)
		rect = shown
	if VIEW.intersects(rect):
		if _additive:
			_light().append([rect, color, region, flip])
		else:
			items.append([SPRITE, region, rect, color, flip])

## A sprite turned by `angle` about its pivot, as a textured quad (POLY).
func _turned(sprite: Dictionary, feet: Vector2, scale: Vector2, flip: bool, color: Color, angle: float) -> void:
	if sprite.is_empty() or color.a <= 0.003:
		return
	var region: Rect2 = sprite.region
	var size: Vector2 = region.size * scale / atlas_scale
	var pivot: Vector2 = sprite.pivot * scale / atlas_scale
	var left := -(size.x - pivot.x if flip else pivot.x)
	var corners := PackedVector2Array()
	for corner in [Vector2(left, -pivot.y), Vector2(left + size.x, -pivot.y), Vector2(left + size.x, size.y - pivot.y), Vector2(left, size.y - pivot.y)]:
		corners.append(feet + corner.rotated(angle))
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for corner in corners:
		bounds = bounds.expand(corner)
	if not VIEW.intersects(bounds):
		return
	var atlas := texture.get_size()
	var a := region.position / atlas
	var b := region.end / atlas
	if flip:
		var x := a.x
		a.x = b.x
		b.x = x
	items.append([POLY, corners, PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), color])

## Soft puffs rising from `at` (chimney smoke, steam), normal blend so they read as vapour.
func _smoke(actor: Dictionary, t: float, origin: Vector2) -> void:
	var base: Vector2 = origin + actor.at * render_size
	var count: int = maxi(actor.puffs, 1)
	var puff: Vector2 = actor.puff_size
	for i in range(count):
		var age := fposmod((t + actor.phase) / actor.period + float(i) / count, 1.0)
		var center: Vector2 = base + Vector2(actor.drift * age + sin(t * 0.5 + i * 1.7) * actor.drift * 0.15, -actor.rise * age)
		var size: Vector2 = puff * (0.45 + age)
		var rect := Rect2(center - size * 0.5, size)
		var color: Color = actor.color
		color.a *= sin(age * PI)
		if color.a > 0.003 and VIEW.intersects(rect):
			items.append([DOT, rect, color])

## A searchlight: a wedge of light from `at`, `reach` pixels long and `spread` wide at its far end,
## brightest along its middle and fading towards its end and edges, swinging `swing` degrees either
## side of `angle` (degrees, -90 is straight up) once per `period` seconds. Always additive.
## A `soft` beam is a shaft of light (moonlight through trees): `near` pixels wide at its base
## and fading to nothing at both sides along its whole length, so it has no hard edges.
func _beam(actor: Dictionary, t: float, origin: Vector2) -> void:
	var base: Vector2 = origin + actor.at * render_size
	var turn := deg_to_rad(actor.swing) * sin(TAU * (t + actor.phase) / maxf(actor.period, 0.01))
	var direction := Vector2.from_angle(deg_to_rad(actor.angle) + turn)
	var side: Vector2 = direction.orthogonal() * actor.spread * 0.5
	var tip: Vector2 = base + direction * actor.reach
	var bounds := Rect2(base, Vector2.ZERO).expand(tip + side).expand(tip - side)
	var color: Color = actor.color
	if color.a <= 0.003 or not VIEW.intersects(bounds):
		return
	if actor.soft:
		var foot: Vector2 = direction.orthogonal() * actor.near * 0.5
		var shade := PackedColorArray([color, Color(color, color.a * 0.25), Color(color, 0.0), Color(color, 0.0)])
		_light().append([PackedVector2Array([base, tip, tip + side, base + foot]), shade])
		_light().append([PackedVector2Array([base, tip, tip - side, base - foot]), shade])
		return
	_light().append([PackedVector2Array([base, tip + side, tip, tip - side]), PackedColorArray([color, Color(color, 0.0), Color(color, color.a * 0.25), Color(color, 0.0)])])

func _glow(rect: Rect2, color: Color) -> void:
	if color.a > 0.003 and VIEW.intersects(rect):
		_light().append([rect, color])

## Rain streaks (one multiline) with floor splashes, or snow flakes (one batch) with ground
## drift; screen space, sliding at `parallax` of the camera pan. Per-particle constants are
## drawn once in _prepare_weather(), so a frame only advances them.
func _weather(t: float, origin: Vector2) -> void:
	var out: Array = weather_items if separate_weather else items
	var count := _seed_x.size()
	var shift := origin.x * _parallax
	var color := _weather_color
	if _weather_kind == "rain":
		var lines := PackedVector2Array()
		lines.resize(count * 2)
		for i in range(count):
			var y := fposmod(_seed_y[i] + t * _seed_speed[i], 900.0) - 90.0
			var x := fposmod(_seed_x[i] + shift + y * _slant, 1440.0) - 80.0
			lines[i * 2] = Vector2(x, y)
			lines[i * 2 + 1] = Vector2(x - _seed_size[i] * _slant, y - _seed_size[i])
		out.append([STREAKS, lines, color, float(weather.get("width", 1.0))])
		var splashes := int(weather.get("splashes", 0))
		var floor_band: Array = weather.get("splash_band", [600, 700])
		for i in range(splashes):
			var life := 0.32
			var cycle := floorf((t + hash01(i + 5.1) * 3.0) / life)
			var age := fposmod(t + hash01(i + 5.1) * 3.0, life) / life
			var at := Vector2(fposmod(hash01(cycle * 1.7 + i) * 1440.0 + shift, 1440.0) - 80.0, lerpf(float(floor_band[0]), float(floor_band[1]), hash01(cycle * 2.3 + i * 0.7)))
			var reach := 3.0 + age * 5.0
			var splash := Color(color, color.a * (1.0 - age) * 0.9)
			out.append([LINE, at, at + Vector2(-reach, -reach * 0.8), splash, 1.0])
			out.append([LINE, at, at + Vector2(reach, -reach * 0.8), splash, 1.0])
	elif _weather_kind == "snow":
		var gust := sin(t * 0.21) * 60.0 + sin(t * 0.53 + 1.1) * 25.0
		var rects := PackedVector2Array()
		rects.resize(count * 2)
		for i in range(count):
			var depth: float = _seed_depth[i]
			var y := fposmod(_seed_y[i] + t * _seed_speed[i], 860.0) - 70.0
			var drift := t * _wind * depth + gust * depth + sin(t * 0.9 + i) * 8.0
			var x := fposmod(_seed_x[i] + origin.x * _parallax * depth + drift, 1440.0) - 80.0
			var size: float = _seed_size[i]
			rects[i * 2] = Vector2(x - size, y - size)
			rects[i * 2 + 1] = Vector2(size * 2.0, size * 2.0)
		out.append([FLAKES, rects, _seed_colors])
		var drifts := int(weather.get("drifts", 0))
		var ground := float(weather.get("ground", 590.0))
		for i in range(drifts):
			var age := fposmod(t / 5.0 + hash01(i + 9.0), 1.0)
			var x := fposmod(hash01(i + 3.0) * 1440.0 + origin.x * 0.9 + age * 420.0 + gust, 1440.0) - 80.0
			out.append([DOT, Rect2(x - 70.0, ground - 10.0 - hash01(i) * 30.0, 140.0, 12.0), Color(color, 0.14 * sin(age * PI))])

func _prepare_weather() -> void:
	_weather_kind = str(weather.get("kind", ""))
	_parallax = float(weather.get("parallax", 0.5))
	_slant = float(weather.get("slant", 0.18))
	_wind = float(weather.get("wind", 24.0))
	_weather_color = _color(weather.get("color", [0.8, 0.85, 1.0, 0.3]))
	var count := int(weather.get("count", 60)) if _weather_kind in ["rain", "snow"] else 0
	# Rain falls at `speed` px/s in streaks `length` px long ([min, max]); drizzle is slower and finer.
	var speed: Array = weather.get("speed", [950.0, 1350.0])
	var length: Array = weather.get("length", [12.0, 26.0])
	for i in range(count):
		_seed_x.append(hash01(i) * 1440.0)
		if _weather_kind == "rain":
			_seed_y.append(hash01(i + 0.9) * 900.0)
			_seed_speed.append(lerpf(speed[0], speed[1], hash01(i + 0.3)))
			_seed_size.append(lerpf(length[0], length[1], hash01(i + 0.7)))
			_seed_depth.append(1.0)
		else:
			var near := hash01(i + 0.2) > 0.6
			_seed_y.append(hash01(i + 0.6) * 860.0)
			_seed_speed.append(lerpf(28.0, 52.0, hash01(i + 0.4)) * (1.6 if near else 1.0))
			_seed_size.append(lerpf(3.4, 5.6, hash01(i + 0.8)) * (1.6 if near else 1.0))
			_seed_depth.append(1.0 if near else 0.45)
			_seed_colors.append(Color(_weather_color, _weather_color.a * (1.0 if near else 0.65)))

## Draws the normal-blend items; `soft` is a radial glow texture for snow and drift.
func draw(canvas: CanvasItem, soft: Texture2D) -> void:
	_draw_items(canvas, soft, items)

## Draws the weather a stage keeps on its own layer (separate_weather).
func draw_weather(canvas: CanvasItem, soft: Texture2D) -> void:
	_draw_items(canvas, soft, weather_items)

func _draw_items(canvas: CanvasItem, soft: Texture2D, list: Array) -> void:
	for item in list:
		match item[0]:
			SPRITE:
				var rect: Rect2 = item[2]
				if item[4]:
					rect = Rect2(rect.position.x, rect.position.y, -rect.size.x, rect.size.y)
				canvas.draw_texture_rect_region(texture, rect, item[1], item[3])
			LINE:
				canvas.draw_line(item[1], item[2], item[3], item[4], true)
			DOT:
				canvas.draw_texture_rect(soft, item[1], false, item[2])
			STREAKS:
				if not item[1].is_empty():
					canvas.draw_multiline(item[1], item[2], item[3])
			POLY:
				canvas.draw_polygon(item[1], PackedColorArray([item[3]]), item[2], texture)
			FLAKES:
				var rects: PackedVector2Array = item[1]
				var colors: PackedColorArray = item[2]
				for i in range(colors.size()):
					canvas.draw_texture_rect(soft, Rect2(rects[i * 2], rects[i * 2 + 1]), false, colors[i])

## Draws the additive lights: soft glows, light sprites (holograms) and searchlight wedges.
func draw_glow(canvas: CanvasItem, soft: Texture2D) -> void:
	_draw_glows(canvas, soft, glows)

## Draws the light of the additive actors on layer 0, which goes under all the other life.
func draw_back_glow(canvas: CanvasItem, soft: Texture2D) -> void:
	_draw_glows(canvas, soft, back_glows)

func _draw_glows(canvas: CanvasItem, soft: Texture2D, list: Array) -> void:
	for glow in list:
		if glow[0] is PackedVector2Array:
			canvas.draw_polygon(glow[0], glow[1])
		elif glow.size() > 2:
			var rect: Rect2 = glow[0]
			if glow[3]:
				rect = Rect2(rect.position.x, rect.position.y, -rect.size.x, rect.size.y)
			canvas.draw_texture_rect_region(texture, rect, glow[2], glow[1])
		else:
			canvas.draw_texture_rect(soft, glow[0], false, glow[1])
