shader_type canvas_item;
// The scene change between rounds and into the result screen (KOF style; round_flow.gd
// CURTAIN_*, world_view.gd and ui/curtain_open.gd). Closing (`closing` >= 0, ticks into it):
// `rows` rows of black bars shoot in from both sides and meet in the middle, the top and
// bottom rows first and each next row in `stagger` ticks later, each in `travel` ticks
// (Flow.curtain_bar() is the same curve); a thin gold tip rides each bar's leading edge and
// is gone once it meets its partner, leaving the screen black. Opening (`closing` < 0): a
// gold hairline is drawn across the middle of the black (`line`, from the middle out), then
// the black splits along it and slides up and down (`shut`: how much is still black), the
// hairline riding both edges and fading as they open. The scene underneath is untouched.
uniform float closing = -1.0;
uniform float rows = 12.0;
uniform float stagger = 1.4;
uniform float travel = 18.0;
uniform float shut : hint_range(0.0, 1.0) = 1.0;
uniform float line : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ink : source_color = vec4(0.024, 0.031, 0.051, 1.0);
uniform vec4 gold : source_color = vec4(0.878, 0.706, 0.376, 1.0);

const float PX = 1.0 / 1280.0;
const float PY = 1.0 / 720.0;

void fragment() {
	vec3 colour = ink.rgb;
	float alpha;
	if (closing >= 0.0) {
		float row = floor(UV.y * rows);
		float from_edge = (rows * 0.5 - 0.5) - abs(row + 0.5 - rows * 0.5);
		float t = clamp((closing - from_edge * stagger) / travel, 0.0, 1.0);
		float come = 1.0 - (1.0 - t) * (1.0 - t);
		// Each bar reaches a hair past the middle, so no seam of scene shows once they meet.
		float behind = come * (0.5 + PX) - min(UV.x, 1.0 - UV.x);
		alpha = smoothstep(-0.75 * PX, 0.75 * PX, behind) * step(0.0005, come);
		float tip = (1.0 - smoothstep(1.5 * PX, 3.0 * PX, behind)) * (1.0 - smoothstep(0.9, 1.0, come));
		colour = mix(ink.rgb, gold.rgb, tip);
	} else {
		// Distance into the black from the split along the middle.
		float behind = abs(UV.y - 0.5) - (1.0 - shut) * (0.5 + PY);
		alpha = max(smoothstep(-0.75 * PY, 0.75 * PY, behind), step(0.9999, shut));
		float edge = 1.0 - smoothstep(1.0 * PY, 2.5 * PY, behind);
		// The hairline: drawn across from the middle, then riding both edges as they part.
		float across = 1.0 - smoothstep(0.5 * line - 4.0 * PX, 0.5 * line, abs(UV.x - 0.5));
		float rim = edge * step(0.0, behind + 0.75 * PY) * across * (1.0 - smoothstep(0.25, 0.75, 1.0 - shut));
		colour = mix(ink.rgb, gold.rgb, rim);
	}
	COLOR = vec4(colour, alpha);
}
