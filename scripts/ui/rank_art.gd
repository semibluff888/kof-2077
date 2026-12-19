extends RefCounted
## Profile presentation shared by the nameplate, personal page and results.
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const DIR := "res://art/ui/avatars/"
const THRESHOLDS := [0, 900, 1100, 1300, 1500, 1700]
const NAMES := ["青铜", "白银", "黄金", "白金", "钻石", "大师"]
const COLORS := ["c58859", "d2dce7", "f8c65b", "61dbc9", "80c8ff", "ff644e"]
const Profile = preload("res://scripts/profile.gd")
## How far a crest's wings reach to each side, in its radius.
const WINGS := 1.24
static var ids: Array = Profile.avatars

static func portrait(c: CanvasItem, texture: Texture2D, rect: Rect2, border: Color) -> void:
	c.draw_rect(rect.grow(1), border, false, 1.0)
	c.draw_texture_rect(texture, rect, false, Color(Color.WHITE, border.a))

static func face(id: String) -> Texture2D:
	return load(DIR + (id if ids.has(id) else str(ids[0])) + ".webp") as Texture2D

## An avatar for drawing far under its own size: with mipmaps, which the files are imported without
## (draw it with TEXTURE_FILTER_LINEAR_WITH_MIPMAPS).
static func small(id: String) -> Texture2D:
	var image := face(id).get_image()
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## A round picture in a ring, as the system icons are (system_corner.gd).
static func medallion(c: CanvasItem, texture: Texture2D, center: Vector2, radius: float, ring: Color) -> void:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in range(64):
		var way := Vector2.from_angle(TAU * i / 64.0)
		points.append(center + way * (radius - 0.75))
		uvs.append(Vector2(0.5, 0.5) + way * 0.5)
	c.draw_colored_polygon(points, Color.WHITE, uvs, texture)
	c.draw_arc(center, radius, 0, TAU, 64, ring, 2.0, true)

static func tier(rating: int) -> int:
	return THRESHOLDS.bsearch(rating, false) - 1

static func title(stats: Dictionary) -> String:
	return NAMES[tier(int(stats.rating))] if stats.games > 0 else "未定级"

static func tint(rank: int, paper: bool) -> Color:
	var color := Color(COLORS[rank]) if rank >= 0 else Color("9998a2")
	return color.darkened(0.47) if paper else color

static func progress(c: Control, area: Rect2, points: int, rank: int, paper: bool) -> void:
	if rank >= THRESHOLDS.size() - 1:
		return
	var lower := int(THRESHOLDS[rank])
	var width := clampf(float(points - lower) / (int(THRESHOLDS[rank + 1]) - lower), 0.0, 1.0)
	c.draw_rect(area, Color(Haku.SUMI if paper else Kit.PAPER, 0.14))
	area.size.x *= width
	c.draw_rect(area, tint(rank, paper))

## Cut facets and feathered wings, with one extra feather on every other rank. Placed in pixels, not
## through a scaled transform, so that its edges stay smooth at the nameplate's size too.
static func crest(c: Control, center: Vector2, radius: float, rank: int) -> void:
	var k := radius / 50.0
	var metal := Color(COLORS[rank]) if rank >= 0 else Color("90909b")
	var edge := Color("ffcf76") if rank == 5 else metal.lightened(0.38)
	var dark := metal.darkened(0.72)
	for direction in [-1, 1]:
		var d := float(direction)
		for i in range(1 + maxi(0, rank) / 2):
			var y := float(i * 12)
			_facet(c, center, k, [Vector2(d*23,-18+y),Vector2(d*(62-i*5),-38+y),
				Vector2(d*(50-i*5),-19+y),Vector2(d*20,9+y)],dark)
			_facet(c, center, k, [Vector2(d*24,-16+y),Vector2(d*(58-i*5),-34+y),
				Vector2(d*(49-i*5),-21+y),Vector2(d*22,4+y)],metal)
	var hull := PackedVector2Array([Vector2(0,-48), Vector2(34,-18), Vector2(27,18), Vector2(0,47),
		Vector2(-27,18), Vector2(-34,-18), Vector2(0,-48)])
	for i in range(hull.size()):
		hull[i] = hull[i] * k
	var at := Transform2D(0.0, center)
	c.draw_colored_polygon(at * hull.slice(0,6),dark)
	c.draw_polyline(at * hull,edge,maxf(1.0,2.0*k),true)
	for i in range(6):
		c.draw_colored_polygon(at * PackedVector2Array([Vector2.ZERO, hull[i]*0.86, hull[i+1]*0.86]),
			metal.darkened([0.12, 0.42, 0.28, 0.16, 0.34, 0.0][i]))
	_facet(c, center, k, [Vector2(0,-26), Vector2(17,0), Vector2(0,27), Vector2(-17,0)],dark)
	_facet(c, center, k, [Vector2(0,-17), Vector2(10,1), Vector2(0,17), Vector2(-10,1)],edge)

## One cut of the crest, `k` times its drawn size, with a smooth edge.
static func _facet(c: Control, center: Vector2, k: float, corners: Array, color: Color) -> void:
	var shape := PackedVector2Array()
	for corner: Vector2 in corners:
		shape.append(center + corner * k)
	c.draw_colored_polygon(shape, color)
	c.draw_polyline(Kit.closed(shape), color, 0.8, true)
