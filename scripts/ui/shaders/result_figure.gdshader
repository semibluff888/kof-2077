shader_type canvas_item;
// A fighter on the result screen (scripts/ui/result_screen.gd). The winner is drawn as is with a
// rim of light; the teammates are graded back: `ink` washes the colours toward sumi on paper
// (破墨宿命: a light colour wash), `grade` sinks them into `shade` (金屏雪月: a silhouette),
// and `rim` lights the edge of the silhouette, strongest from `rim_dir`.
uniform float grade = 0.0;
uniform vec4 shade : source_color = vec4(0.03, 0.035, 0.07, 1.0);
uniform float ink = 0.0;
uniform vec4 paper : source_color = vec4(0.953, 0.918, 0.827, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float rim = 0.0;
uniform float rim_width = 0.006;
uniform vec2 rim_dir = vec2(0.0, -1.0);
uniform float opacity = 1.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 col = c.rgb;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	if (ink > 0.0) {
		// Line art stays black; colours become greys of thinned ink on the paper.
		vec3 wash = mix(vec3(0.06, 0.06, 0.07), paper.rgb, pow(clamp(lum, 0.0, 1.0), 0.8));
		col = mix(col, wash, ink);
	}
	col = mix(col, shade.rgb * (0.55 + 0.9 * lum), grade);
	if (rim > 0.0) {
		// Edge light inside the silhouette: how much of the outside lies within rim_width,
		// sampled at three depths so it fades inward.
		vec2 reach = rim_width * vec2(TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y, 1.0);
		vec2 toward = normalize(rim_dir);
		float edge = 0.0;
		for (int i = 0; i < 8; i++) {
			float angle = float(i) * 0.785398;
			vec2 d = vec2(cos(angle), sin(angle));
			float facing = 0.2 + 0.8 * max(0.0, dot(d, toward));
			float e = (1.0 - texture(TEXTURE, UV + d * reach * 0.3).a) * 0.5;
			e += (1.0 - texture(TEXTURE, UV + d * reach * 0.65).a) * 0.3;
			e += (1.0 - texture(TEXTURE, UV + d * reach).a) * 0.2;
			edge = max(edge, e * facing);
		}
		col += rim_color.rgb * edge * rim * c.a;
	}
	COLOR = vec4(col, c.a * opacity) * tint;
}
