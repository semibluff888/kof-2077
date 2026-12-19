shader_type canvas_item;
// Pause veil: softened, desaturated battle frame under a cool ink wash; with `paper` (the
// 破墨宿命 look) the frame in hard greys printed into the washi and half washed out by it.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float paper : hint_range(0.0, 1.0) = 0.0;
uniform vec3 paper_color : source_color = vec3(0.929, 0.894, 0.82);
uniform vec2 texel = vec2(0.0016, 0.0028);

void fragment() {
	vec3 sum = vec3(0.0);
	float total = 0.0;
	if (paper > 0.5) {
		// A wide even disc (golden-angle spiral): a coarse grid doubled the HUD's hard lines.
		for (int i = 0; i < 56; i++) {
			float r = sqrt((float(i) + 0.5) / 56.0);
			float turn = float(i) * 2.39996;
			float weight = 1.0 - 0.7 * r * r;
			sum += texture(screen_texture, SCREEN_UV + vec2(cos(turn), sin(turn)) * r * texel * 8.0).rgb * weight;
			total += weight;
		}
	} else {
		for (int x = -2; x <= 2; x++) {
			for (int y = -2; y <= 2; y++) {
				float weight = 1.0 / (1.0 + float(x * x + y * y));
				sum += texture(screen_texture, SCREEN_UV + vec2(float(x), float(y)) * texel * 1.6).rgb * weight;
				total += weight;
			}
		}
	}
	vec3 color = sum / total;
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(color, vec3(luma), 0.7 * amount);
	color = mix(color, color * vec3(0.72, 0.8, 1.0), 0.6 * amount) * mix(1.0, 0.46, amount);
	vec3 printed = mix(vec3(0.30, 0.25, 0.20), paper_color, clamp((luma - 0.5) * 1.2 + 0.5, 0.0, 1.0));
	printed = mix(printed, paper_color, 0.3) * 0.86;
	COLOR = vec4(mix(color, printed, paper * amount), 1.0);
}
