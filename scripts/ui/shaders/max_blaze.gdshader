shader_type canvas_item;
render_mode blend_premul_alpha;
// MAX breath gauge, look 「金焰」: cel-shaded anime fire licking up off the full gauge and the
// crest, the tongues drifting toward the inner end; three hard bands (deep red, orange, white
// gold) like the game's fire techniques, a white-hot light running along the gauge and embers
// rising. The flames' body is drawn opaque enough to read on a bright floor, the light is added.
// One quad round P1's gauge (P2 flips the UVs), in that quad's pixel space. `intensity` fades
// the effect, `burst` (1 -> 0) plays the moment the third stock fills: the fire flares up, a
// flash runs from the crest to the tip.
uniform float phase = 0.0;
uniform float intensity = 1.0;
uniform float burst = 0.0;
uniform vec2 size = vec2(500.0, 134.0);
// The gauge's cells (x, y, w, h) and the crest's centre and radius, in the quad's pixels.
uniform vec4 gauge = vec4(98.0, 68.0, 330.0, 14.0);
uniform vec3 crest = vec3(52.0, 74.0, 30.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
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
	for (int i = 0; i < 4; i++) {
		value += amplitude * noise(p);
		p *= 2.03;
		amplitude *= 0.5;
	}
	return value;
}

float box(vec2 p, vec2 center, vec2 half_size) {
	vec2 d = abs(p - center) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Adds one cel-shaded flame layer of strength `f` (premultiplied) to `acc`.
vec4 flame(vec4 acc, float f, float hot) {
	float outer = smoothstep(0.16, 0.2, f);
	float mid = smoothstep(0.4, 0.44, f);
	float core = smoothstep(0.66, 0.7, f);
	vec3 color = mix(vec3(0.62, 0.08, 0.04), vec3(1.0, 0.45, 0.08), mid);
	color = mix(color, mix(vec3(1.0, 0.86, 0.4), vec3(1.0, 0.98, 0.88), hot), core);
	float alpha = outer * (0.78 + 0.22 * mid);
	return vec4(acc.rgb * (1.0 - alpha) + color * alpha, acc.a + alpha * (1.0 - acc.a));
}

void fragment() {
	vec2 p = UV * size;
	// Fade out toward the quad's edges so nothing ends on a straight line.
	float edge = smoothstep(0.0, 14.0, min(p.x, size.x - p.x)) * smoothstep(0.0, 12.0, min(p.y, size.y - p.y));
	vec2 g0 = gauge.xy;
	vec2 g1 = gauge.xy + gauge.zw;
	float along = clamp((p.x - g0.x) / gauge.z, 0.0, 1.0);
	float d = box(p, (g0 + g1) * 0.5, gauge.zw * 0.5);
	float dc = length(p - crest.xy) - crest.z;
	// A soft heat shadow behind the gauge keeps the fire legible on a bright floor.
	vec4 acc = vec4(0.0, 0.0, 0.0, 0.32 * exp(-max(min(d, dc), 0.0) / 16.0) * smoothstep(-1.0, 2.0, min(d, dc)));
	// Gauge flames: tall tongues (noise stretched upward), scrolling up and inward.
	float span = smoothstep(g0.x - 6.0, g0.x + 18.0, p.x) * (1.0 - smoothstep(g1.x - 22.0, g1.x + 4.0, p.x));
	float above = g0.y + 5.0 - p.y;
	vec2 q = vec2(p.x / 18.0 - phase * 0.45, p.y / 34.0 + phase * 1.8);
	float n = fbm(q);
	float n2 = fbm(q * 2.1 + vec2(4.3, phase * 0.6));
	// Each stretch of the gauge has its own height that swells and dies down, so a few tall
	// tongues rise over a lower fire.
	float column = fbm(vec2(p.x / 26.0 - phase * 0.7, phase * 0.9));
	column = smoothstep(0.3, 0.75, column);
	float reach = (16.0 + 46.0 * column) * (0.85 + 0.3 * along) * (1.0 + 0.6 * burst);
	float f = 1.0 - above / reach + (n - 0.5) * 1.05 + (n2 - 0.5) * 0.45;
	f *= span * smoothstep(-3.0, 1.0, above);
	acc = flame(acc, f, 0.5 + 0.5 * burst);
	// Crest flames, biased upward.
	float up = clamp((crest.y - p.y) / crest.z, 0.0, 1.0);
	float angle = atan(p.y - crest.y, p.x - crest.x);
	float nc = fbm(vec2(angle * 3.0 + 11.0, dc / 14.0 + phase * 1.9));
	float fc = 1.0 - max(dc, 0.0) / ((3.0 + 30.0 * up * up) * (1.0 + 0.5 * burst)) + (nc - 0.5) * 0.8;
	fc *= smoothstep(-4.0, 0.0, dc);
	acc = flame(acc, fc, 0.3);
	// White-hot light running along the gauge, and the fill's flash from the crest to the tip.
	float run = fract(phase * 0.45);
	float runner = mix(g0.x - 30.0, g1.x + 30.0, run) + (p.y - g0.y) * 0.6;
	vec3 light = vec3(1.0, 0.96, 0.84) * exp(-pow((p.x - runner) / 12.0, 2.0)) * exp(-max(d, 0.0) / 5.0) * 0.8;
	float shock_at = mix(crest.x, g1.x + 40.0, 1.0 - burst);
	light += vec3(1.0, 0.95, 0.8) * exp(-pow((p.x - shock_at) / 20.0, 2.0)) * exp(-max(d, 0.0) / 12.0) * burst * 1.8;
	light += vec3(1.0, 0.8, 0.45) * burst * burst * 0.6 * exp(-max(min(d, dc), 0.0) / 26.0);
	// Embers rising off the fire.
	vec2 cell = vec2(p.x / 17.0, (p.y + phase * 40.0) / 17.0);
	vec2 id = floor(cell);
	vec2 local = fract(cell) - 0.5 - (vec2(hash(id), hash(id + 3.7)) - 0.5) * 0.6;
	float ember = smoothstep(0.1, 0.02, length(local)) * step(0.8, hash(id + 11.3));
	ember *= span * smoothstep(10.0, 22.0, above) * (1.0 - smoothstep(48.0, 64.0, above));
	light += vec3(1.0, 0.75, 0.35) * ember * (0.7 + 0.3 * sin(phase * 9.0 + hash(id) * 6.28));
	COLOR = vec4((acc.rgb + light) * intensity * edge, acc.a * intensity * edge);
}
