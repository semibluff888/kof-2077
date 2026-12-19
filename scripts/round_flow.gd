extends RefCounted
## Presentation timing in unscaled 60 Hz ticks, shared by battle and demos.
const ROUND := 54
const READY := 42
const GO := 24
const INTRO := ROUND + READY
const FREEZE := 9
const SLOW := 30
const SETTLE := 51
const RESULT_AT := FREEZE + SLOW + SETTLE
const RESULT := 120
const OUTRO := RESULT_AT + RESULT
const ACTOR_INTRO := 120
const OPENING := ACTOR_INTRO + INTRO
## The round_victory clip's default length; the last drawing holds for the rest of RESULT.
const VICTORY_CLIP := RESULT - 15
const VOICE_GAP := 15
const VOICE_TAIL := 18
const WIN_TAIL := 24
const PERFECT_CALL := 54
# Fixed presentation-only recoil; gameplay hitstun and damage are unchanged.
const KO_FLIGHT := 28.0
const KO_DISTANCE := 112.0
const KO_SLIDE := 10.0
const KO_EDGE_MARGIN := 24.0
const KO_SETTLE_DRAWING := 4.0
## A knockout is called (voice and text) only once every defeated fighter lies still: after
## the flight, the landing and the defeat clip's settle drawings (its frames 6..11).
const KO_SETTLE := KO_SETTLE_DRAWING * 5.0
## How long the call holds before the winner is declared (the "K.O." line is ~1.3 s).
const KO_CALL := 90
## The scene change (presentation, KOF style; world_view.gd, round_curtain.gdshader,
## ui/curtain_open.gd). Over the last CURTAIN_CLOSE ticks before the next round, or before
## the result screen, CURTAIN_ROWS rows of black bars shoot in from both sides and meet in the
## middle, the top and bottom rows first and each next row in CURTAIN_STAGGER ticks later, each
## in CURTAIN_TRAVEL ticks, so the picture shrinks to a diamond that closes on the middle line;
## the screen is black for the last CURTAIN_SHUT. The next round, or the
## result screen, starts black: CURTAIN_DARK ticks, a hairline drawn across the middle in the
## last CURTAIN_LINE of them, then the black splits along it, up and down, until
## CURTAIN_OPEN. The fighters' opening starts CURTAIN_LEAD ticks in, as the split clears them,
## and a press cannot skip it before the screen is open. The first round has none (the page
## turn brings it in).
const CURTAIN_CLOSE := 30
const CURTAIN_SHUT := 6
const CURTAIN_ROWS := 12
const CURTAIN_STAGGER := 1.4
const CURTAIN_TRAVEL := 18.0
const CURTAIN_DARK := 12
const CURTAIN_LINE := 5
const CURTAIN_OPEN := 40
const CURTAIN_LEAD := 24
## The knockout that wins the match ends it like the close of a film (KOF): no call and no
## winner banner. The blow holds for FREEZE ticks, then everything runs at FINALE_SPEED
## while the screen fades to white (from FINALE_WHITE_FROM, fully white at
## FINALE_WHITE_FULL = 3 s; the loser lands in the fade); the paper holds FINALE_PAPER
## ticks, the curtain closes over it, and the match ends FINALE ticks after the blow.
const FINALE_SPEED := 0.25
const FINALE_WHITE_FROM := FREEZE
const FINALE_WHITE_FULL := 180
const FINALE_PAPER := 12
const FINALE := FINALE_WHITE_FULL + FINALE_PAPER + CURTAIN_CLOSE

static func motion_ticks(elapsed: int, knockout: bool, finale: bool = false) -> float:
	if not knockout:
		return float(elapsed)
	if finale:
		return maxf(0, elapsed - FREEZE) * FINALE_SPEED
	return clampf(elapsed - FREEZE, 0, SLOW) * 0.25 + maxf(0, elapsed - FREEZE - SLOW)

## The first knockout tick whose motion_ticks() reaches `motion` (the inverse of the above).
static func ticks_for_motion(motion: float) -> int:
	if motion <= 0.0:
		return 0
	var slow := SLOW * 0.25
	if motion <= slow:
		return FREEZE + ceili(motion / 0.25)
	return FREEZE + SLOW + ceili(motion - slow)

static func speed(elapsed: int, knockout: bool, finale: bool = false) -> float:
	if not knockout:
		return 1.0
	if finale:
		return 0.0 if elapsed < FREEZE else FINALE_SPEED
	return 0.0 if elapsed < FREEZE else (0.25 if elapsed < FREEZE + SLOW else 1.0)

## How white the screen is `elapsed` ticks after the match-winning blow, 0..1: clear while
## the blow holds, then whitening slowly at first and ever faster, white from
## FINALE_WHITE_FULL on (presentation only).
static func finale_white(elapsed: float) -> float:
	var t := clampf((elapsed - FINALE_WHITE_FROM) / float(FINALE_WHITE_FULL - FINALE_WHITE_FROM), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

## Ticks into the closing bars with `left` ticks to go (CURTAIN_CLOSE..1 -> 1..CURTAIN_CLOSE).
static func curtain_close_ticks(left: int) -> float:
	return float(CURTAIN_CLOSE - left + 1)

## How far the bars of `row` (0 at the top) have come, 0..1 (they meet in the middle at 1),
## `elapsed` ticks into the close: shot in fast, settling as they meet. round_curtain.gdshader
## draws the same.
static func curtain_bar(row: int, elapsed: float) -> float:
	var from_edge := (CURTAIN_ROWS * 0.5 - 0.5) - absf(row + 0.5 - CURTAIN_ROWS * 0.5)
	var t := clampf((elapsed - from_edge * CURTAIN_STAGGER) / CURTAIN_TRAVEL, 0.0, 1.0)
	return 1.0 - (1.0 - t) * (1.0 - t)

## How much of the screen the closing bars cover with `left` ticks to go, 0..1 (more than
## CURTAIN_CLOSE: none); all of it for the last CURTAIN_SHUT ticks.
static func curtain_close(left: int) -> float:
	if left > CURTAIN_CLOSE:
		return 0.0
	var covered := 0.0
	for row in range(CURTAIN_ROWS):
		covered += curtain_bar(row, curtain_close_ticks(left))
	return covered / CURTAIN_ROWS

## How much of the screen is still black `elapsed` ticks into the next round or the result
## screen, 0..1: all of it for CURTAIN_DARK ticks (and before 0), then splitting open from
## the middle, fast at first and settling.
static func curtain_open(elapsed: float) -> float:
	var t := clampf((elapsed - CURTAIN_DARK) / float(CURTAIN_OPEN - CURTAIN_DARK), 0.0, 1.0)
	return pow(1.0 - t, 2.2)

## How far across the screen the hairline the black splits along has been drawn, 0..1,
## `elapsed` ticks into the opening (from the middle out, in the dark's last CURTAIN_LINE).
static func curtain_line(elapsed: float) -> float:
	var t := clampf((elapsed - (CURTAIN_DARK - CURTAIN_LINE)) / float(CURTAIN_LINE), 0.0, 1.0)
	return 1.0 - (1.0 - t) * (1.0 - t)
