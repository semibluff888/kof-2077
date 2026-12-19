shader_type canvas_item;
// A stage thumbnail printed in ink on paper (破墨宿命's stage list, scripts/ui/stage_card.gd):
// `ink` 0 is the picture as it is; toward 1 its colours give way to thinned sumi on `paper`, the
// dark passages grey ink, the light ones the paper itself, so a list of them reads as ink prints
// with only the chosen one in colour.
uniform float ink = 0.0;
uniform vec4 sumi : source_color = vec4(0.17, 0.16, 0.15, 1.0);
uniform vec4 paper : source_color = vec4(0.929, 0.894, 0.82, 1.0);

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 wash = mix(sumi.rgb, paper.rgb, pow(clamp(lum * 1.2, 0.0, 1.0), 0.7));
	COLOR = vec4(mix(c.rgb, wash, ink), c.a) * tint;
}
