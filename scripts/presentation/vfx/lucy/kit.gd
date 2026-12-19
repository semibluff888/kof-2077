extends RefCounted
## Shared constants for Lucy's effects (网络行者): the monowire out of her wrist (a hair-thin
## white core in an iridescent glow running from cyan at her hand through violet to magenta at
## its head), lavender-silver crescents under her kicks, electric cyan and magenta sparks with
## hexagonal glitch shards where she strikes, data streams, holographic hex rings, and the full
## moon of 月面之约. In 网络行者·深潜 the iridescence runs hotter, toward magenta.

## Layers in draw order. FLOOR sits under both fighters (the MAX's night and moon, the dark
## ink of the hex rings, floor scars); AURA is the awakened outline (a flat silhouette under
## her, only its rim shows); SIGIL is additive light under them (hex ring light, the moon's
## halo, data streams behind her); GLOW is soft additive light one z under EffectsView so a
## struck fighter stays readable; FRONT carries the solid shapes (the wire's colour, kick
## crescents, dust); LIGHT is additive light over everything (the wire's white core and head,
## sparks, shards, pulses, glitch slices).
enum {FLOOR, AURA, SIGIL, GLOW, FRONT, LIGHT}

const WHITE := Color(1.0, 0.99, 1.0)
## The wire's iridescence: cyan at the hand, violet, magenta at the head; 深潜 runs hotter.
const CYAN := Color(0.44, 0.95, 1.0)
const VIOLET := Color(0.62, 0.5, 1.0)
const MAGENTA := Color(0.88, 0.25, 0.98)
const HOT := Color(0.95, 0.35, 0.85)
const HOT_VIOLET := Color(0.75, 0.32, 1.0)
## Her jacket's lavender and the silver of the kick crescents and the moon.
const LAVENDER := Color(0.72, 0.6, 1.0)
const SILVER := Color(0.88, 0.86, 0.98)
## Ink under the hex rings on the floor (pale light alone vanishes on a light floor).
const INK := Color(0.1, 0.07, 0.2)
## The MAX's night.
const NIGHT := Color(0.02, 0.035, 0.13)
const DUST := Color(0.6, 0.58, 0.62)
## Floor ellipses (hex rings) are seen from the side, this flat.
const FLOOR_SQUASH := 0.26

## The iridescence at `u` along the wire (0 = her hand, 1 = its head).
static func iris(awakened: bool, u: float) -> Color:
	var near: Color = HOT_VIOLET if awakened else CYAN
	var middle: Color = HOT if awakened else VIOLET
	var far: Color = HOT if awakened else MAGENTA
	u = clampf(u, 0.0, 1.0)
	return near.lerp(middle, u * 2.0) if u < 0.5 else middle.lerp(far, u * 2.0 - 1.0)

## The main colour of a burst or glow.
static func tone(awakened: bool) -> Color:
	return HOT if awakened else VIOLET

## The second colour of a burst (sparks alternate between the two).
static func accent(awakened: bool) -> Color:
	return HOT_VIOLET if awakened else CYAN
