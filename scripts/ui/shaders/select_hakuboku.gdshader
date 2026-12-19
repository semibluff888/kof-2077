shader_type canvas_item;
uniform sampler2D ink : filter_linear;
uniform float phase = 0.0;
uniform vec4 left_color : source_color = vec4(0.1, 0.3, 0.4, 1.0);
uniform vec4 right_color : source_color = vec4(0.45, 0.1, 0.16, 1.0);
uniform float aspect = 1.7778;
// The slash's centre line: x = seam.x + seam.y * y (UV).
uniform vec2 seam = vec2(0.6226, -0.2523);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 5; i++) {
		value += amplitude * noise(p);
		p = p * 2.02 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return value;
}

void fragment() {
	float tick = floor(phase * 8.0);
	vec2 boil = (vec2(hash(vec2(tick, 1.3)), hash(vec2(tick, 7.1))) - 0.5) * 0.0025;
	float stroke = texture(ink, UV + boil).r;
	float s = UV.x - (seam.x + seam.y * UV.y);
	float side = smoothstep(-0.004, 0.004, s);
	vec3 base = mix(left_color.rgb, right_color.rgb, side);
	// Deeper toward the bottom and the far corners.
	float outer = abs(s) * 1.6;
	vec3 col = base * (0.62 + 0.5 * (1.0 - UV.y) * 0.6 + 0.25 * smoothstep(0.0, 0.5, outer));
	// Broken ink: two washes of diluted ink, the second wetter, pooling toward the outer
	// corners; soft edges with a darker rim where each wash dried.
	vec2 px = UV * vec2(1280.0, 720.0);
	vec2 p = vec2(UV.x * aspect, UV.y) * 2.2;
	float reach = smoothstep(0.1, 0.8, outer * 0.85 + UV.y * 0.4);
	float wash1 = fbm(p + vec2(phase * 0.012, -phase * 0.008));
	float wash2 = fbm(p * 1.7 + vec2(5.2, 1.3) - vec2(phase * 0.018, 0.0));
	float pool1 = smoothstep(0.62 - reach * 0.3, 0.7 - reach * 0.3, wash1);
	float pool2 = smoothstep(0.6 - reach * 0.22, 0.66 - reach * 0.22, wash2) * reach;
	float rim = smoothstep(0.02, 0.0, abs(wash1 - (0.66 - reach * 0.3))) * reach;
	col = mix(col, base * 0.5, pool1 * 0.55);
	col = mix(col, base * 0.28, pool2 * 0.6);
	col = mix(col, base * 0.22, rim * 0.35);
	// Speed lines radiating from the centre, drifting round.
	vec2 c = (UV - vec2(0.5, 0.46)) * vec2(aspect, 1.0);
	float angle = atan(c.y, c.x);
	float lines = hash(vec2(floor(angle * 64.0 / 6.2832 + phase * 0.6), 3.0));
	lines = step(0.82, lines) * smoothstep(0.35, 0.9, length(c));
	col = mix(col, col * 1.35 + vec3(0.04), lines * 0.35);
	// The slash in ink, a faint wet sheen where it lies thickest.
	float wet = fbm(px * 0.012 + vec2(tick * 0.37, 0.0));
	vec3 sumi = vec3(0.025, 0.025, 0.035) + vec3(0.05) * smoothstep(0.92, 1.0, stroke) * smoothstep(0.55, 0.75, wet);
	col = mix(col, sumi, stroke);
	COLOR = vec4(col, 1.0);
}
