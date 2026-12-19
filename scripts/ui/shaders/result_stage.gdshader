shader_type canvas_item;
// The stage a match is fought on, out of focus (a small copy blurred further through its mipmaps):
// 金屏雪月 grades it into night with an accent at the top (the result screen, the order screen);
// with `ink` (破墨宿命, the order screen) it becomes a pale ink painting fading into the paper.
uniform vec4 accent : source_color = vec4(0.4, 0.8, 0.83, 1.0);
uniform float blur = 1.2;
uniform float darken = 0.42;
uniform float ink = 0.0;
uniform vec4 paper : source_color = vec4(0.953, 0.918, 0.827, 1.0);

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec3 c = textureLod(TEXTURE, UV, blur).rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	vec2 d = (UV - vec2(0.5, 0.45)) * vec2(1.25, 1.0);
	if (ink > 0.0) {
		// Thinned sumi: dark passages stay grey, light ones turn to paper, and the whole painting
		// fades out toward the edges.
		vec3 wash = mix(vec3(0.2, 0.19, 0.18), paper.rgb, pow(clamp(lum * 1.1, 0.0, 1.0), 0.65));
		c = mix(paper.rgb, wash, ink);
		c = mix(c, paper.rgb, smoothstep(0.3, 0.95, length(d)) * 0.75);
	} else {
		vec3 night = mix(vec3(0.05, 0.06, 0.12), vec3(0.32, 0.36, 0.5), lum);
		c = mix(c, night, 0.55) * darken;
		c += accent.rgb * 0.05 * (1.0 - UV.y);
		c *= 1.0 - smoothstep(0.25, 0.85, length(d)) * 0.7;
	}
	COLOR = vec4(c, 1.0) * tint;
}
