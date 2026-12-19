extends RefCounted
## Optical camouflage timing (Lucy's 光学迷彩): how cloaked a fighter is on a frame of a move
## whose MovePresentation.camo names a mode. Display only: FighterView draws the fighter
## through camo.gdshader with this strength, and her effects time their shimmer and the reveal
## by it. The window comes from the move's own frame data, so a light and a heavy version
## sharing one presentation each get theirs:
## - "cross" (a pass-through, 214B/D): fades in over the first frames, stays through the dash
##   and the pass, fades out just before the second blow so the back kick is seen. A blocked or
##   whiffed dash jumps to its recovery, past the window: she reappears at once.
## - "dive" (j.214B/D): fades in over the first frames and out over the last frames of the
##   start-up, so the dive itself is seen.

## Frames the cloak takes to come on and to come off.
const IN := 3.0
const OUT := 3.0

## 0 (seen) .. 1 (cloaked) on move frame `frame` of `move`.
static func strength(move: Resource, frame: float) -> float:
	if move == null or move.presentation == null:
		return 0.0
	var mode: String = str(move.presentation.get("camo"))
	if mode == "cross":
		var reveal: float = float(move.hit_frames[1]) if move.hit_frames.size() > 1 else float(move.startup + move.active)
		return _window(frame, reveal)
	if mode == "dive":
		return _window(frame, float(move.startup))
	return 0.0

## On from frame 0 over IN frames, off over the OUT frames before `reveal`.
static func _window(frame: float, reveal: float) -> float:
	if frame >= reveal or frame < 0.0:
		return 0.0
	return smoothstep(0.0, IN, frame + 0.5) * (1.0 - smoothstep(reveal - OUT - 1.0, reveal - 1.0, frame))
