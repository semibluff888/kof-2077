shader_type canvas_item;
render_mode blend_add;
// Light shaped only by the drawn texture's alpha: a fighter's drawing becomes a
// flat silhouette in its draw colour (the awakened outline, which would otherwise
// light only the bright parts of a dark costume), and soft glow sprites keep
// their falloff.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a);
}
