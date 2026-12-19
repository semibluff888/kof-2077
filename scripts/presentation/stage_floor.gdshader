shader_type canvas_item;
// The floor of a depth stage (stage_depth.gd): a horizontal plane seen in true perspective,
// plus the scenery's reflection on its wet patches.
//
// A pixel on screen row y lies at distance focal / s on the plane, s = (y - horizon) /
// (feet - horizon), and moves sideways at s times the fighters' speed: 1 on the row they
// stand on, slower towards the back edge, faster towards the bottom of the screen. The
// material is a top-down tile sampled at the plane coordinate, so nothing stretches.
//
// The reflection is not painted into the material. Each scenery layer is sampled at the
// point mirrored about the row its objects stand on (the horizon for the far city, the
// floor's back edge for the railing), so a light's streak stays under the light when the
// camera moves.
//
// The material's alpha is its wetness. Standing water (alpha near 1) is a fairly sharp, flat
// mirror; damp concrete is rough: its reflection is blurred, drawn out and broken sideways by
// the grain of the concrete (the slope of the material's brightness stands in for its bumps).

const int MAX_LAYERS = 6;
uniform sampler2D albedo : repeat_enable, filter_linear_mipmap_anisotropic; // rgb, a = wetness
uniform sampler2D layers[MAX_LAYERS] : repeat_disable, filter_linear_mipmap;
uniform vec4 rects[MAX_LAYERS];   // screen rect of each layer without shake: x, y, w, h
uniform float axes[MAX_LAYERS];   // screen row the layer mirrors about
uniform float repeats[MAX_LAYERS]; // width of one repeat in screen px; 0 = no repeat
uniform int count = 0;
uniform float horizon = 424.0;
uniform float feet = 594.0;
uniform float back_edge = 530.0;
uniform float focal = 800.0;
uniform float camera = 0.0;       // camera offset on the feet row, px
uniform vec2 tile = vec2(1024.0); // one material repeat, in feet-row px
uniform vec2 shift = vec2(0.0);   // where the material starts on the plane
uniform vec3 tint : source_color = vec3(1.0); // the night's ambient light on the concrete
uniform float bounce = 0.0;       // the neon around, washed over the concrete as coloured light
uniform float wet_darkening = 0.72; // wet concrete is darker than dry concrete
uniform float contrast = 1.0;     // above 1 the lights stay in the reflection and the dim sky drops out
uniform float reflection = 0.9;   // on a fully wet patch at the back edge
uniform float near_reflection = 0.45; // the same at the bottom of the screen
uniform float dry_reflection = 0.12;  // share a dry patch keeps
uniform float streak = 14.0;      // vertical smear of a reflection, px
uniform float ripple = 7.0;       // sideways break-up, px
uniform float puddle_blur = 1.5;  // reflection mip level in standing water, at the back edge
uniform float damp_blur = 1.5;    // the same on damp concrete
uniform float roughness = 0.0;    // px a unit of grain slope bends the reflection on damp concrete
// The light of the far layer's background life (cars, holograms, beacons), drawn additively into a
// small buffer over `life_rect` of the screen by stage_view.gd: reflected like the far layer.
uniform sampler2D life : hint_default_black, filter_linear, repeat_disable;
uniform vec4 life_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float life_axis = 0.0;
uniform float life_gain = 0.0;
uniform float time = 0.0;         // the stage clock
uniform float rain = 0.0;         // drizzle: rings spreading in the wet patches, 0..1
varying vec2 pos;

void vertex() {
	pos = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

vec4 scenery(vec2 at, float y, float lod) {
	vec3 colour = vec3(0.0);
	float cover = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 rect = rects[i];
		vec2 uv = (vec2(at.x, 2.0 * axes[i] - y) - rect.xy) / rect.zw;
		if (repeats[i] > 0.0) {
			uv.x = fract(uv.x * rect.z / repeats[i]);
		}
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			continue;
		}
		vec4 texel = textureLod(layers[i], uv, lod);
		colour = mix(colour, texel.rgb, texel.a);
		cover = max(cover, texel.a);
	}
	return vec4(colour, cover);
}

float luma(vec3 colour) {
	return dot(colour, vec3(0.299, 0.587, 0.114));
}

vec3 lit(vec2 at, float y) {
	vec2 uv = (vec2(at.x, 2.0 * life_axis - y) - life_rect.xy) / life_rect.zw;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec3(0.0);
	}
	return texture(life, uv).rgb * life_gain;
}

// A drizzle ring on the plane: one per 70-unit cell at a time, born at a random moment of its
// cycle and spreading out as it fades. The plane is foreshortened on screen, so the rings are
// flat ellipses, flatter towards the back. `width` is the ring's half-width in plane units.
float drops(vec2 plane, float width) {
	vec2 cell = floor(plane / 70.0);
	float seed = hash(cell);
	vec2 centre = (cell + 0.2 + 0.6 * vec2(hash(cell + 7.1), hash(cell + 3.7))) * 70.0;
	float period = 0.8 + 1.4 * seed;
	float age = fract(time / period + seed);
	float radius = 3.0 + age * 24.0;
	float d = abs(length(plane - centre) - radius) / width;
	return exp(-d * d) * (1.0 - age) * (1.6 / width);
}

void fragment() {
	float s = max((pos.y - horizon) / (feet - horizon), 0.02);
	vec2 plane = vec2(camera + (pos.x - 640.0) / s, focal / s);
	vec2 uv = (plane - shift) / tile;
	vec4 material = texture(albedo, uv);
	float depth = clamp((pos.y - back_edge) / (720.0 - back_edge), 0.0, 1.0);
	// Damp concrete is rough; standing water is flat.
	float rough = 1.0 - smoothstep(0.55, 0.9, material.a);
	// The grain: how the concrete's brightness changes over one screen pixel.
	vec2 footprint = fwidth(uv);
	float here = luma(material.rgb);
	vec2 grain = vec2(luma(texture(albedo, uv + vec2(footprint.x, 0.0)).rgb) - here,
		luma(texture(albedo, uv + vec2(0.0, footprint.y)).rgb) - here);
	// Rougher, wider streaks close to the camera and on damp concrete; a tighter mirror at
	// grazing angles and in puddles.
	float reach = streak * mix(0.6, 1.6, depth) * mix(1.0, 1.5, rough);
	float lod = mix(puddle_blur, damp_blur, rough) + depth * 1.5;
	// The surface's unevenness lives on the plane, so it slides past with the floor.
	float wobble = (noise(plane * vec2(0.03, 0.012)) - 0.5) * ripple * 2.0 + grain.x * roughness * rough;
	float lift = grain.y * roughness * rough;
	// Drizzle rings in the wet patches bend the reflection and catch a little light. A ring no
	// thinner than the pixel it falls on, so the far rows do not sparkle.
	vec2 spread = fwidth(plane);
	float ring = rain > 0.0 ? drops(plane, max(1.6, max(spread.x, spread.y))) * rain * smoothstep(0.35, 0.8, material.a) : 0.0;
	wobble += ring * 5.0;
	vec3 mirrored = vec3(0.0);
	float total = 0.0;
	for (int n = -3; n <= 3; n++) {
		float weight = exp(-float(n * n) * 0.22);
		float y = pos.y + lift + float(n) * reach;
		vec3 seen = scenery(vec2(pos.x + wobble, pos.y), y, lod).rgb;
		if (life_gain > 0.0) {
			seen += lit(vec2(pos.x + wobble, pos.y), y);
		}
		mirrored += seen * weight;
		total += weight;
	}
	mirrored *= 1.0 + ring * 0.8;
	mirrored = pow(mirrored / total, vec3(contrast));
	// A very blurred view of the same scenery lights the concrete with the colours around it,
	// so the slabs, cracks and markings stay readable under the reflection.
	vec3 glow = pow(scenery(vec2(pos.x, pos.y), pos.y + reach * 3.0, 5.5).rgb, vec3(contrast));
	float wet = mix(dry_reflection, 1.0, material.a);
	float amount = mix(reflection, near_reflection, pow(depth, 0.7)) * wet;
	vec3 ground = material.rgb * (tint + glow * bounce) * mix(1.0, wet_darkening, material.a);
	COLOR = vec4(ground + mirrored * amount, 1.0);
}
