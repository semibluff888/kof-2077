shader_type canvas_item;
uniform bool has_old = false;
uniform float cover : hint_range(0.0, 1.0) = 1.0;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform float direction = 1.0;
uniform float seed = 0.0;
uniform vec4 ink : source_color = vec4(0.024, 0.031, 0.051, 1.0);
uniform vec4 ink_light : source_color = vec4(0.078, 0.102, 0.153, 1.0);
uniform vec4 crimson : source_color = vec4(0.816, 0.169, 0.247, 1.0);
uniform vec4 gold : source_color = vec4(0.878, 0.706, 0.376, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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

void fragment() {
	vec2 uv = UV;
	if (direction < 0.0) {
		uv.x = 1.0 - uv.x;
	}
	// Square units: x runs 0..1.78 across the 16:9 canvas.
	vec2 p = vec2(uv.x * 1.7778, uv.y);
	float s = p.x + (0.5 - uv.y) * 0.32;
	// The ink itself: deep, with a faint wash of lighter ink and paper grain.
	float wash = fbm(p * 2.6 + vec2(seed * 3.1, seed * 1.7));
	float grain = hash(floor(UV * vec2(640.0, 360.0)) + seed);
	vec3 body = mix(ink.rgb, ink_light.rgb, smoothstep(0.45, 0.85, wash) * 0.7) * (0.96 + 0.08 * grain);

	vec4 result;
	if (reveal <= 0.0) {
		// Cover: the stroke's front, ragged by bristle streaks running along it.
		float front = mix(-0.45, 2.25, cover);
		float streak = noise(vec2(p.x * 2.2 + seed * 5.0, uv.y * 70.0 + seed * 9.0));
		float rag = (streak - 0.5) * 0.1 + (fbm(vec2(uv.y * 5.0, seed * 2.3)) - 0.5) * 0.14;
		float behind = front - (s + rag);
		float stroke = smoothstep(0.0, 0.012, behind);
		// Dry gaps near the front of the stroke, where the brush runs out of ink.
		float dry = smoothstep(0.32, 0.62, noise(vec2(p.x * 3.0 + seed, uv.y * 46.0 + seed * 3.0)));
		stroke *= mix(dry, 1.0, smoothstep(0.03, 0.16, behind));
		// Spatters flung ahead of the front.
		vec2 cell = floor(p * vec2(42.0, 42.0));
		vec2 local = fract(p * vec2(42.0, 42.0)) - 0.5;
		float pick = hash(cell + seed * 7.0);
		float ahead = -behind;
		float spatter = step(0.93, pick) * step(0.0, ahead) * (1.0 - smoothstep(0.02, 0.12, ahead));
		spatter *= 1.0 - smoothstep(0.12, 0.3 * pick, length(local));
		float mask = clamp(stroke + spatter, 0.0, 1.0);
		// A crimson wet edge just behind the front.
		float wet = (1.0 - smoothstep(0.0, 0.09, behind)) * step(0.0, behind);
		vec3 painted = mix(body, crimson.rgb * 0.75, wet * 0.55);
		vec4 old = has_old ? vec4(texture(TEXTURE, UV).rgb, 1.0) : vec4(body, 1.0);
		result = vec4(mix(old.rgb, painted, mask), 1.0);
	} else {
		// Reveal: the ink pulls away, its edge feathered like ink soaking into paper.
		vec2 warp = vec2(fbm(p * 1.8 + seed), fbm(p * 1.8 + seed + 4.7));
		float bleed = fbm(p * 2.3 + warp * 0.9 + seed * 1.3);
		float front = mix(-0.6, 2.35, reveal);
		float edge = s + (bleed - 0.5) * 0.55;
		float remain = smoothstep(front - 0.012, front + 0.012, edge);
		// The gold rim sits on the ink's own edge, thin and soft.
		float rim = 1.0 - smoothstep(0.0, 0.0055, abs(edge - front - 0.01));
		float halo = (1.0 - smoothstep(0.0, 0.2, front - edge)) * step(edge, front) * 0.34;
		vec3 colour = mix(body, gold.rgb * 1.08, rim * 0.85);
		float alpha = max(remain, halo * (1.0 - reveal * 0.6));
		alpha = max(alpha, rim * 0.85);
		result = vec4(colour, alpha);
	}
	COLOR = result;
}
