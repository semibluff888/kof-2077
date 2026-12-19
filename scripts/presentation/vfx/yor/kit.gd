extends RefCounted
## Shared constants for Yor's effects (荆棘公主): thin gold-white needles of light where
## her stilettos thrust (a white-hot point, a faint wine haze), crimson-to-wine crescents
## under her kicks, gold four-pointed needle stars and crimson rose petals where she
## strikes, the flying stiletto with a thin gold trail, roses of light on the supers'
## finishes and thorn vines for 血蔷薇 and the MAX. In 血蔷薇 the needle light turns a
## crimson gold and the crescents a brighter blood red.

## Layers in draw order. FLOOR sits under both fighters (craters, floor thorns, the back
## of coils); SIGIL is additive light under them (the floor ring, the roses behind her);
## GLOW is soft additive light one z under EffectsView so a struck fighter stays
## readable; FRONT carries the solid shapes (crescents, needles, petals, the stiletto,
## dust); LIGHT is additive light over everything (needle cores, stars, sparks, blooms).
enum {FLOOR, SIGIL, GLOW, FRONT, LIGHT}

const WHITE := Color(1.0, 0.98, 0.94)
## Needle light: gold normally, a crimson gold in 血蔷薇; the hot white of its point.
const GOLD := Color(1.0, 0.8, 0.34)
const GOLD_BLOOD := Color(1.0, 0.5, 0.4)
const HOT := Color(1.0, 0.95, 0.74)
const AMBER := Color(0.95, 0.55, 0.18)
## Kick crescents and petals: crimson, the brighter blood red of 血蔷薇, the wine of
## their outer edge and haze, the rose of their inner edge.
const CRIMSON := Color(0.78, 0.07, 0.17)
const BLOOD := Color(0.96, 0.14, 0.24)
const WINE := Color(0.42, 0.02, 0.09)
const ROSE := Color(1.0, 0.5, 0.58)
## Rock (multiplied over art/effects/akaza/rocks.png), dust and crater dirt.
const ROCK := Color(0.36, 0.34, 0.31)
const ROCK_LIGHT := Color(0.62, 0.6, 0.55)
const DUST := Color(0.6, 0.56, 0.5)
## Floor ellipses (rings, craters, the thorn ring) are seen from the side, this flat.
const FLOOR_SQUASH := 0.26

## Needle light colour.
static func tone(awakened: bool) -> Color:
	return GOLD_BLOOD if awakened else GOLD

## Crescent and petal colour.
static func red(awakened: bool) -> Color:
	return BLOOD if awakened else CRIMSON
