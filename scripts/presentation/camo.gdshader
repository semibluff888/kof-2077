shader_type canvas_item;
render_mode unshaded;
// Optical camouflage (Lucy's 214 / j.214, FighterView's camo layer): the fighter's drawing
// almost vanishes; what is left is a thin rim along its edges, cyan on one side and magenta on
// the other where the light bends round it, faint scan lines rolling down it and a flicker.
// Display only. It reads only the fighter's own drawing (no screen texture), sampling
// neighbours within 2 texels clamped to the drawing's region of the atlas page (`region`, in
// UV), so a neighbouring drawing on the page never bleeds in. `clock` is the fighter's own
// presentation clock (it stops with hitstop and pause), not TIME, so captures repeat exactly.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float clock = 0.0;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 fringe_a : source_color = vec4(0.44, 0.95, 1.0, 1.0);
uniform vec4 fringe_b : source_color = vec4(0.88, 0.25, 0.98, 1.0);
// How much of the body is left at full strength.
uniform float body_alpha = 0.1;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec2 step_x = vec2(TEXTURE_PIXEL_SIZE.x * 2.0, 0.0);
	vec2 step_y = vec2(0.0, TEXTURE_PIXEL_SIZE.y * 2.0);
	float left = texture(TEXTURE, clamp(UV - step_x, region.xy, region.zw)).a;
	float right = texture(TEXTURE, clamp(UV + step_x, region.xy, region.zw)).a;
	float up = texture(TEXTURE, clamp(UV - step_y, region.xy, region.zw)).a;
	float down = texture(TEXTURE, clamp(UV + step_y, region.xy, region.zw)).a;
	float inner = min(min(left, right), min(up, down));
	float rim = clamp(source.a - inner, 0.0, 1.0);
	float cyan = clamp(source.a - left, 0.0, 1.0);
	float magenta = clamp(source.a - right, 0.0, 1.0);
	float row = UV.y / TEXTURE_PIXEL_SIZE.y;
	float scan = 0.5 + 0.5 * sin(row * 0.8 - clock * 20.0);
	float roll = smoothstep(0.93, 1.0, sin(row * 0.03 - clock * 5.0));
	float flicker = 0.82 + 0.18 * sin(clock * 47.0) * sin(clock * 13.0 + 1.3);
	// What is left of the body: a cool, faint ghost with scan lines.
	vec3 body = mix(source.rgb, vec3(0.62, 0.78, 1.0), 0.65);
	float body_a = source.a * (body_alpha * (0.6 + 0.4 * scan) + 0.22 * roll);
	vec3 edge = fringe_a.rgb * cyan + fringe_b.rgb * magenta + vec3(0.9, 0.95, 1.0) * rim * 0.5;
	float edge_a = clamp(cyan + magenta + rim * 0.45, 0.0, 1.0) * flicker;
	float cloaked_a = clamp(body_a + edge_a, 0.0, 1.0);
	vec3 cloaked = (body * body_a + edge * edge_a) / max(body_a + edge_a, 0.001);
	vec3 rgb = mix(source.rgb, cloaked, strength);
	float a = mix(source.a, cloaked_a, strength);
	COLOR = vec4(rgb, a) * tint;
}
