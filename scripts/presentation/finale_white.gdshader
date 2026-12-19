shader_type canvas_item;
// The blow that wins the match closes it like the end of an old film (combat `finale`,
// round_flow.gd): the colours drain to a warm sepia while the battle fades into paper
// (`paper`, Kit.PAPER of the 大正墨金 UI), spreading out from the blow. `amount` 0..1 is how
// far the fade has gone; `focus` is the blow, in UV. The battle underneath is read from the
// screen, so the video and the HUD fade with it.
uniform float amount = 0.0;
uniform vec2 focus = vec2(0.5, 0.5);
uniform vec4 paper : source_color = vec4(0.953, 0.918, 0.827, 1.0);
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

void fragment() {
	vec2 d = (UV - focus) * vec2(16.0 / 9.0, 1.0);
	float near = 1.0 - clamp(length(d) / 1.25, 0.0, 1.0);
	float cover = clamp(amount + near * near * amount * (1.0 - amount) * 1.4, 0.0, 1.0);
	vec3 scene = texture(screen_texture, SCREEN_UV).rgb;
	// The colours drain ahead of the paper: most of the way by the time it is 60% paper.
	float light = dot(scene, vec3(0.299, 0.587, 0.114));
	float drain = smoothstep(0.0, 0.7, cover) * 0.85;
	vec3 faded = mix(scene, light * vec3(1.0, 0.94, 0.82), drain);
	COLOR = vec4(mix(faded, paper.rgb, cover), 1.0);
}
