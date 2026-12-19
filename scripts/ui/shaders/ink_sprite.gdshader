shader_type canvas_item;
// A sumi stroke texture (white with the ink as alpha, art/ui/ink/) tinted by the vertex colour and
// painted in along its UV.x with a ragged front: `reveal` 0 shows nothing, 1 the whole stroke.
// A flipped draw (negative width) paints it in from the other side.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	float front = reveal * 1.16 - 0.08 * noise(vec2(UV.y * 11.0, seed * 3.1));
	float shown = 1.0 - smoothstep(front - 0.07, front, UV.x);
	COLOR = vec4(COLOR.rgb * ink.rgb, COLOR.a * ink.a * shown);
}
