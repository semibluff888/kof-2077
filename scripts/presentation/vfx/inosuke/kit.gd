extends RefCounted
## Shared constants for Inosuke's effects after the Hinokami Chronicles 兽之呼吸:
## thick cyan crescents painted with black ink along their outer edge and tail, white
## speed streaks behind his dashes, yellow-white cross flashes with
## orange sparks, white manga impact stars ringed with black ink spikes, white
## pressure arcs, khaki dust and grey rock. In 漆之型·空间识觉 the blade light
## turns a paler, colder ice cyan and pale sense ripples run along the floor.

## Layers in draw order. FLOOR sits under both fighters (craters, floor scars, the
## back row of broken slabs); SIGIL is additive light under them (the sense
## ripples, a floor glow); GLOW is soft additive light one z under EffectsView so a
## struck fighter stays readable; FRONT carries the solid shapes (blade arcs, ink,
## impact stars, pressure arcs, dust, rock); LIGHT is additive light over
## everything (arc cores, sparks, cross flashes, the start-up light).
enum {FLOOR, SIGIL, GLOW, FRONT, LIGHT}

const WHITE := Color(0.97, 1.0, 1.0)
## Blade light: body and deep edge, normal and in 空间识觉.
const CYAN := Color(0.12, 0.72, 0.9)
const CYAN_DEEP := Color(0.03, 0.3, 0.44)
const ICE := Color(0.45, 0.88, 1.0)
const ICE_DEEP := Color(0.1, 0.44, 0.72)
## The pale start-up light round his body.
const DAWN := Color(0.78, 0.94, 1.0)
## Black ink of the hairs along the blade arcs and the flecks.
const INK := Color(0.02, 0.035, 0.06)
## The yellow-white cross flash and its gold rays; the orange sparks round it.
const FLASH := Color(1.0, 0.95, 0.7)
const GOLD := Color(1.0, 0.8, 0.36)
const EMBER := Color(1.0, 0.56, 0.16)
## Rock, multiplied over the grey chunks of art/effects/akaza/rocks.png; dust and
## crater dirt.
const ROCK := Color(0.36, 0.34, 0.31)
const ROCK_LIGHT := Color(0.62, 0.6, 0.55)
const DUST := Color(0.6, 0.56, 0.47)
const CRATER := Color(0.09, 0.08, 0.07)
## Floor ellipses (rings, craters, ripples) are seen from the side, this flat.
const FLOOR_SQUASH := 0.26

## Blade light colour: cyan normally, ice in 空间识觉.
static func tone(awakened: bool) -> Color:
	return ICE if awakened else CYAN

## The deep inner edge of the blade light.
static func deep(awakened: bool) -> Color:
	return ICE_DEEP if awakened else CYAN_DEEP
