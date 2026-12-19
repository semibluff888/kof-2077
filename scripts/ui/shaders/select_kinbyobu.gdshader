shader_type canvas_item;
// Select screen kinbyobu (gold screen, moonlit night): the gold-leaf folding screen painting. A slow sheen glides over
// the gold only, the moon's halo breathes, gold dust twinkles on the lacquer, and the two
// fighters' accents glow faintly in from the outer edges. Time comes from the script.
uniform sampler2D art : source_color, filter_linear_mipmap;
uniform float phase = 0.0;
uniform vec4 tint_left : source_color = vec4(0.0);
uniform vec4 tint_right : source_color = vec4(0.0);
uniform float tint_strength = 0.6;
uniform vec2 moon = vec2(0.5, 0.086);
uniform float moon_radius = 0.049;
uniform float aspect = 1.7778;
uniform vec3 lacquer_lift : source_color = vec3(0.085, 0.058, 0.036);
uniform vec3 candle : source_color = vec3(1.0, 0.6, 0.26);
uniform float candle_strength = 0.2;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = texture(art, UV).rgb;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	// Lacquer lift and candlelight, on the dark ground only (the gold keeps its own tone).
	float ground = 1.0 - smoothstep(0.04, 0.3, lum);
	float side_l = exp(-pow((UV.x - 0.13) / 0.2, 2.0));
	float side_r = exp(-pow((UV.x - 0.87) / 0.2, 2.0));
	float rise_up = smoothstep(0.05, 1.0, UV.y);
	float flicker = 0.94 + 0.06 * sin(phase * 2.3) * sin(phase * 1.7 + 1.3);
	float candlelight = (side_l + side_r) * rise_up * candle_strength * flicker;
	col += ground * (lacquer_lift * (0.75 + 0.5 * (side_l + side_r)) + candle * candlelight);
	float gold = smoothstep(0.08, 0.3, col.r - col.b) * smoothstep(0.12, 0.42, lum);
	// Sheen: a diagonal band of light crosses the screen every 9 s.
	float sweep = fract(phase / 9.0) * 1.8 - 0.4;
	float along = (UV.x * aspect + (1.0 - UV.y) * 0.7) / (aspect + 0.7);
	float band = exp(-pow((along - sweep) / 0.05, 2.0)) + 0.35 * exp(-pow((along - sweep + 0.09) / 0.02, 2.0));
	col += gold * band * vec3(1.0, 0.85, 0.55) * 0.5;
	// Moon halo.
	vec2 d = (UV - moon) * vec2(aspect, 1.0);
	float r = length(d);
	float halo = exp(-max(r - moon_radius, 0.0) * 16.0) * smoothstep(moon_radius * 0.96, moon_radius * 1.02, r);
	col += vec3(1.0, 0.92, 0.72) * halo * (0.13 + 0.05 * sin(phase * 1.2));
	// The fighters' accents rise from the outer edges, under the gold.
	float left = smoothstep(0.42, 0.0, UV.x);
	float right = smoothstep(0.58, 1.0, UV.x);
	float rise = smoothstep(0.15, 0.85, UV.y);
	col += (tint_left.rgb * left + tint_right.rgb * right) * tint_strength * 0.62 * rise * (1.0 - gold * 0.7);
	// Gold dust: sparse cells, each twinkling on its own clock, only on dark lacquer.
	vec2 grid = UV * vec2(72.0, 40.5);
	vec2 cell = floor(grid);
	float h = hash(cell);
	vec2 at = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.6 + 0.2;
	vec2 f = (fract(grid) - at) * vec2(1.0, 1.0);
	float twinkle = pow(max(0.0, sin(phase * (0.5 + h * 0.9) + h * 40.0)), 14.0) * step(0.9, h);
	float star = exp(-dot(f, f) * 260.0) + 0.35 * exp(-abs(f.x) * 70.0 - abs(f.y) * 9.0) + 0.35 * exp(-abs(f.y) * 70.0 - abs(f.x) * 9.0);
	col += vec3(1.0, 0.84, 0.48) * star * twinkle * (1.0 - smoothstep(0.1, 0.3, lum)) * 0.9;
	// Edge falloff.
	vec2 v = (UV - 0.5) * vec2(1.0, 1.25);
	col *= clamp(1.04 - dot(v, v) * 0.25, 0.0, 1.0);
	COLOR = vec4(col, 1.0);
}
