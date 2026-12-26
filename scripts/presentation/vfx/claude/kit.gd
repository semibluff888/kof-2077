extends RefCounted
## Shared constants for Claude's effects (言灵): brush strokes of terracotta ink that run dry
## into fine hairs, white-gold light where the quill writes, lines of glowing handwriting, old
## parchment, ivory crescents under her kicks. In 言灵·长思 the ink turns to gold.

## Layers in draw order. FLOOR sits under both fighters (the MAX's dusk and book, the dark
## under a line of writing on the floor); AURA is the awakened outline (a flat silhouette under
## her, only its rim shows); SIGIL is additive light under them (the far half of her rings of
## writing, the glow on the book); GLOW is soft additive light one z under EffectsView, so a
## struck fighter stays readable; FRONT carries the solid shapes (ink, paper, the quill); LIGHT
## is additive light over everything (written light, glints, gold dust).
enum {FLOOR, AURA, SIGIL, GLOW, FRONT, LIGHT}

const WHITE := Color(1.0, 0.98, 0.93)
const INK := Color(0.8, 0.33, 0.17)
const GOLD := Color(1.0, 0.8, 0.44)
const AMBER := Color(1.0, 0.56, 0.22)
const PAPER := Color(1.0, 0.95, 0.85)
## Ink dried on paper: the writing in the MAX's book, and the dark under light writing.
const SEPIA := Color(0.3, 0.15, 0.09)
## The MAX's dusk over the stage.
const DUSK := Color(0.1, 0.045, 0.03)
const DUST := Color(0.68, 0.62, 0.56)
## Floor ellipses (her rings of writing) are seen from the side, this flat.
const FLOOR_SQUASH := 0.26

## Her ink: terracotta, gold while she is awakened.
static func ink(awakened: bool) -> Color:
	return Color(0.98, 0.72, 0.3) if awakened else INK

## The soft light round her strokes.
static func tone(awakened: bool) -> Color:
	return GOLD if awakened else AMBER
