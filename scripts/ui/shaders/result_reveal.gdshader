shader_type canvas_item;
// Brushes an ink image in along `direction` (UV space): `reveal` 0..1 moves a soft front across.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform vec2 direction = vec2(1.0, 0.0);
uniform float softness = 0.12;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 d = normalize(direction);
	// Position along the stroke, 0 at the first corner it reaches and 1 at the last.
	float lo = min(0.0, d.x) + min(0.0, d.y);
	float hi = max(0.0, d.x) + max(0.0, d.y);
	float along = (dot(UV, d) - lo) / (hi - lo);
	float front = reveal * (1.0 + softness);
	COLOR = texture(TEXTURE, UV) * tint;
	COLOR.a *= 1.0 - smoothstep(front - softness, front, along);
}
