shader_type canvas_item;
render_mode blend_add, unshaded;
// The super / MAX activation (after KOF's super flash): through the super freeze energy
// gathers into a ball at the fighter's chest. Thin streaks of light and sparks rush in from
// all round while a soft glow contracts round a white-hot core; as the move is released the
// ball flashes and spreads out with a short level flare. No rings: no ring closing in, no
// bubble rim, no shockwave. Sizes are screen pixels (UV spans the rect, `extent` is its half
// size); the clock is the combat presentation clock, so freezes and pause hold it.
uniform vec4 tint : source_color = vec4(0.4, 0.8, 1.0, 1.0);
// Seconds since the activation, and seconds of gathering (the super freeze).
uniform float age = 0.0;
uniform float gather = 0.2;
// 1: super, 2: MAX (a larger ball, more and longer streaks).
uniform float tier = 1.0;
uniform float seed = 0.0;
uniform float extent = 320.0;
// Seconds the release lasts.
const float RELEASE = 0.3;

float sq(float x) {
	return x * x;
}

float hash(float n) {
	return fract(sin(n * 91.3458 + seed * 47.853) * 43758.5453);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7)) + seed) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)) + seed) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)) + seed) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7)) + seed) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * extent;
	float r = length(p);
	float a = atan(p.y, p.x);
	float big = step(1.5, tier);
	float g = clamp(age / max(gather, 0.001), 0.0, 1.0);
	float rel = max(age - gather, 0.0);
	float k = clamp(rel / RELEASE, 0.0, 1.0);
	float released = step(gather, age);
	float appear = smoothstep(0.0, 0.05, age);
	vec3 white = vec3(1.0, 0.98, 0.94);
	vec3 hot = mix(tint.rgb, white, 0.55);
	vec3 col = vec3(0.0);

	// The ball: a soft glow contracting round a white-hot core, energy churning inside it.
	float ball = mix(50.0 + 16.0 * big, 22.0 + 6.0 * big, g * g) * (1.0 + 0.4 * k);
	float fade = 1.0 - smoothstep(0.3, 1.0, k);
	float churn = noise(vec2(a * 2.6 + age * 9.0 + r * 0.03, r * 0.07 - age * 15.0));
	float body = exp(-sq(r / ball) * 2.2);
	col += tint.rgb * body * (0.5 + 0.4 * churn) * (0.75 + 0.5 * g) * appear * fade;
	float core_size = mix(6.0, 12.0 + 4.0 * big, g) * (1.0 + 1.4 * k);
	float flash = 1.0 + 1.0 * (1.0 - smoothstep(0.0, 0.08, rel)) * released;
	col += white * exp(-sq(r / core_size) * 1.5) * (0.65 + 0.6 * g) * flash * appear * fade;

	// Streaks rushing in from all round, quicker as they near the ball (bright at the head,
	// fading along the tail), and a spark riding each lane; they keep coming until the
	// release.
	float lanes = 40.0 + 24.0 * big;
	float slot = (a / TAU + 0.5) * lanes;
	float lane = floor(slot);
	float across = abs(fract(slot) - 0.5) / lanes * TAU * r;
	float period = mix(0.15, 0.24, hash(lane + 17.0));
	float phase = fract(age / period + hash(lane));
	float start = mix(170.0, 250.0, hash(lane + 5.0)) * (1.0 + 0.2 * big);
	float head = mix(start, ball * 0.55, phase * phase);
	float span = mix(30.0, 70.0, hash(lane + 9.0)) * (1.0 - 0.45 * phase);
	float along = smoothstep(head - 2.0, head + 3.0, r) * (1.0 - smoothstep(head, head + span, r));
	along *= 1.0 - 0.7 * clamp((r - head) / span, 0.0, 1.0);
	float width = mix(1.0, 2.2, hash(lane + 3.0)) * (1.0 + 0.3 * big);
	float line = 1.0 - smoothstep(width * 0.35, width, across);
	float live = step(0.25, hash(lane + 29.0)) * (1.0 - released) * smoothstep(0.0, 0.04, age);
	float clear = smoothstep(ball * 0.5, ball * 1.2, r);
	col += hot * line * along * live * clear * (0.7 + 0.6 * phase);
	float spark_phase = fract(age / (period * 1.3) + hash(lane + 41.0));
	float spark_at = mix(start * 0.85, ball * 0.6, spark_phase * spark_phase);
	float spark_angle = (lane + 0.5) / lanes * TAU - PI;
	float spark = exp(-dot(p - vec2(cos(spark_angle), sin(spark_angle)) * spark_at, p - vec2(cos(spark_angle), sin(spark_angle)) * spark_at) / sq(1.6 + 0.8 * big));
	col += white * spark * step(0.5, hash(lane + 53.0)) * (1.0 - released) * clear * smoothstep(0.0, 0.04, age) * 0.9;

	// The release: the ball flashes and spreads (above), a level flare and a bloom, all
	// gone within RELEASE.
	if (released > 0.5) {
		float flare = exp(-sq(p.y / (2.0 + 2.0 * big))) * exp(-abs(p.x) / (90.0 + 70.0 * big));
		col += hot * flare * (1.0 - smoothstep(0.0, 0.6, k)) * 1.2;
		col += white * exp(-sq(r / (32.0 + 12.0 * big))) * (1.0 - smoothstep(0.0, 0.45, k)) * 0.5;
	}
	col *= 1.0 - smoothstep(extent * 0.9, extent, r);
	COLOR = vec4(col, 1.0);
}
