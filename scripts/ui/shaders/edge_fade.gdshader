shader_type canvas_item;
// Dissolves what a control draws toward its top and its foot (chat_log.gd), in its own pixels: `head`
// runs from where nothing shows to where it is whole, `foot` from whole to nothing.
uniform vec2 head = vec2(-1.0, 0.0);
uniform vec2 foot = vec2(10000.0, 10001.0);
varying float at;

void vertex() {
	at = VERTEX.y;
}

void fragment() {
	COLOR.a *= smoothstep(head.x, head.y, at) * (1.0 - smoothstep(foot.x, foot.y, at));
}
