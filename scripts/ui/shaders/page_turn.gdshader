shader_type canvas_item;
// 破墨宿命's screen change, the page turn: the screen is a page of a thread-bound book, bound on
// the right as the old Chinese ones are, and a screen change turns it. Going deeper, the old
// screen (TEXTURE, the capture) lifts at its lower-left corner and turns over towards the
// binding, uncovering the new screen live under it (screen_texture). Going back runs the same
// turn backwards with the new screen as the page: it comes back over from the binding and settles
// on the old one.
//
// The page is ray traced from an eye `eye` px above the page's centre. Where it bends it wraps a
// cylinder of `radius` lying along the fold line; past the bend it runs on flat, rising at `lift`
// towards the binding. Its face (the screen) shows inside the bend, its back (washi, `paper`)
// outside it, the face's ink showing through mirrored and softened. Light from the upper left
// shades the bend and gives the paper a faint sheen. A lamp above the upper left (`lamp`) casts
// the bend's and the turned stretch's shadows onto whatever lies flat under them, the penumbra
// widening with height, and the bend darkens the paper at its foot (occlusion). The page's turned
// edges are deckled with a lit rim. Every value comes from script (page_turn.gd); nothing here
// keeps time.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform sampler2D paper : source_color, filter_linear_mipmap;
// The washi's clean inside within the sheet (origin and size in UV), past its deckled border.
uniform vec4 paper_rect = vec4(0.04, 0.055, 0.92, 0.89);
uniform bool has_old = true;
uniform bool backward = false;
uniform vec2 page_size = vec2(1280.0, 720.0);
// The fold: the corner it starts from, its normal (towards that corner, the side that turns) and
// how far it has travelled past the corner; the bend's radius and the turned stretch's rise.
uniform vec2 corner = vec2(0.0, 720.0);
uniform vec2 fold_normal = vec2(-0.77, 0.64);
uniform float fold = 0.0;
uniform float radius = 60.0;
uniform float lift = 0.5;
uniform float eye = 2600.0;
// The light shading the paper (a direction), and the lamp casting the shadows (its offset from
// the page's centre and its height).
uniform vec3 light = vec3(-0.3, -0.45, 1.0);
uniform vec3 lamp = vec3(-380.0, -620.0, 2600.0);
// How much of the face's ink shows through the back; the shadows' strength, penumbra (px per px
// of height) and warmth; the occlusion at the bend's foot.
uniform float show_through = 0.16;
uniform float shadow = 0.36;
uniform float penumbra = 0.14;
uniform vec3 shadow_tint = vec3(1.0, 0.9, 0.78);
uniform float contact = 0.34;
uniform float seed = 0.0;

// Shading never drops past this: the paper's ambient light.
const float AMBIENT = 0.46;

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(i), hash(i + 1.0), f);
}

// Signed distance (px) from a point of the page to its edge, negative inside. The edge is
// deckled: it eats up to ~3 px into the page, with a few longer fibres.
float page_edge(vec2 q) {
	vec2 outside = max(-q, q - page_size);
	float along = outside.x > outside.y ? q.y : q.x;
	float rag = noise1(along * 0.09 + seed * 17.0) * 1.5 + noise1(along * 0.43 + seed * 5.0) * 0.8
		+ pow(noise1(along * 1.9 + seed * 3.0), 7.0) * 1.8;
	return max(outside.x, outside.y) + rag;
}

vec3 washi(vec2 q) {
	return textureLod(paper, paper_rect.xy + clamp(q / page_size, 0.0, 1.0) * paper_rect.zw, 0.0).rgb;
}

// 1.0 for paper lying flat; darker as it turns away from the light, a touch brighter towards it.
float lit(vec3 normal, vec3 towards) {
	return mix(AMBIENT, 1.0, max(dot(normal, towards), 0.0) / towards.z);
}

float sheen(vec3 normal, vec3 towards) {
	vec3 half_way = normalize(towards + vec3(0.0, 0.0, 1.0));
	return 0.075 * pow(max(dot(normal, half_way), 0.0), 28.0);
}

// The bend's foot: the cosine-weighted share of the sky an edge `height` above, `away` px off to
// the side, hides.
float occluded(float away, float height) {
	return 0.5 * (1.0 - away * inversesqrt(away * away + height * height + 1e-4));
}

// How much of the lamp the turned page hides from the flat page point `frag` (at `uq` across the
// fold): the ray towards the lamp, u = uq + k z, against the bend and the turned stretch, soft
// at their edges by a penumbra widening with the height the ray meets them at.
float cast_shadow(vec2 frag, float uq, vec2 n, float r, float sa, float ca, float theta_end) {
	vec3 bulb = vec3(page_size * 0.5 + lamp.xy, lamp.z);
	float k = (dot(bulb.xy - corner, n) + fold - uq) / bulb.z;
	// The bend: the ray's hits on the cylinder where the page wraps it. A miss collapses both to
	// the ray's closest approach, where the outline's penumbra takes over.
	float a = 1.0 + k * k;
	float b = 2.0 * (uq * k - r);
	float root = sqrt(max(b * b - 4.0 * a * uq * uq, 0.0));
	float z_far = (-b + root) / (2.0 * a);
	float z_near = uq * uq / (a * max(z_far, 1e-4));
	float soft = 1.5 + r * penumbra;
	float bend = 0.0;
	for (int i = 0; i < 2; i++) {
		float z = i == 0 ? z_near : z_far;
		float u = uq + k * z;
		float theta = atan(max(u, 0.0), r - z);
		if (u < -0.5 || theta > theta_end) {
			continue;
		}
		vec2 xy = frag + (bulb.xy - frag) * z / bulb.z;
		bend = max(bend, 1.0 - smoothstep(-soft, soft, page_edge(xy + n * (r * theta - u))));
	}
	bend *= smoothstep(-soft, soft, r - abs(uq + k * r) * inversesqrt(a));
	// The stretch: the plane leaving the bend at theta_end.
	float au = r * sa;
	float az = r * (1.0 + ca);
	float zs = (sa * (au - uq) + ca * az) / (k * sa + ca);
	float us = uq + k * zs;
	float s = -ca * (us - au) + sa * (zs - az);
	vec2 xys = frag + (bulb.xy - frag) * zs / bulb.z;
	vec2 qs = xys + n * (r * theta_end + s - us);
	float soft_s = 1.5 + zs * penumbra;
	float stretch = (zs > 0.0 && zs < bulb.z) ? 1.0 - smoothstep(-soft_s, soft_s, max(page_edge(qs), -s)) : 0.0;
	return max(bend, stretch);
}

// The turning page's face at page point q: the old screen going deeper (a blank washi leaf when
// there is no capture), the new one going back.
#define FACE(q) (backward ? textureLod(screen_texture, suv + ((q) - frag) * suv_px, 0.0).rgb : (has_old ? textureLod(TEXTURE, (q) / page_size, 0.0).rgb : washi(q)))
#define INK(q) dot(FACE(q), vec3(0.299, 0.587, 0.114))
// The page's back at page point q: washi with the face's ink coming through, softened.
#define BACK(q) (washi(q) * (1.0 - show_through * (1.0 - 0.25 * (INK((q) + vec2(2.5, 0.0)) + INK((q) - vec2(2.5, 0.0)) + INK((q) + vec2(0.0, 2.5)) + INK((q) - vec2(0.0, 2.5))))))

void fragment() {
	vec2 frag = UV * page_size;
	vec2 suv = SCREEN_UV;
	// Screen UV per canvas px (the screen may be letterboxed or flipped; derivatives see both).
	vec2 suv_px = vec2(dFdx(SCREEN_UV.x) / dFdx(frag.x), dFdy(SCREEN_UV.y) / dFdy(frag.y));
	vec3 towards = normalize(light);
	vec2 n = fold_normal;
	float r = max(radius, 1.0);
	float sa = sin(lift);
	float ca = cos(lift);
	float theta_end = PI - lift;
	vec2 centre = page_size * 0.5;
	// u: across the fold, 0 on the fold line, growing towards the corner (the part that turns).
	float uq = dot(frag - corner, n) + fold;
	float ue = dot(centre - corner, n) + fold;
	// The eye's ray through this pixel runs u = uq + k z (z: height above the page).
	float k = (ue - uq) / eye;

	// The lowest layer: the page's face still lying flat, or what the turn has uncovered, in the
	// turned page's shadow; the bend darkens the paper at its foot on either side.
	vec3 colour;
	if (uq <= 0.0) {
		colour = FACE(frag);
	} else {
		colour = backward ? (has_old ? textureLod(TEXTURE, UV, 0.0).rgb : washi(frag)) : textureLod(screen_texture, suv, 0.0).rgb;
	}
	float beside = max(page_edge(frag + n * (r * PI * 0.5 - uq)), 0.0);
	float foot = occluded(length(vec2(uq > 0.0 ? max(uq - r, 0.0) : -uq, beside)), r * 0.8) * 2.0;
	float dark = 1.0 - (1.0 - cast_shadow(frag, uq, n, r, sa, ca, theta_end) * shadow) * (1.0 - foot * contact);
	colour *= mix(vec3(1.0), shadow_tint, clamp(dark * 1.4, 0.0, 1.0)) * (1.0 - dark);

	// The bend: where the eye's ray meets the cylinder, (1 + k^2) z^2 + 2 (uq k - r) z + uq^2 = 0.
	// The lower root comes from the upper one (c / (a z)): taken directly it cancels to nothing
	// on the fold line and lets the page under it through.
	vec4 low = vec4(0.0);
	vec4 high = vec4(0.0);
	float z_low = -1.0;
	float z_high = -1.0;
	float a = 1.0 + k * k;
	float b = 2.0 * (uq * k - r);
	float disc = b * b - 4.0 * a * uq * uq;
	if (disc > 0.0) {
		float z_far = (-b + sqrt(disc)) / (2.0 * a);
		float z_near = uq * uq / (a * max(z_far, 1e-4));
		// The bend's outline, antialiased: the ray's distance from the cylinder's axis.
		float outline = clamp(r - abs(uq + k * r) * inversesqrt(a) + 0.5, 0.0, 1.0);
		for (int i = 0; i < 2; i++) {
			float z = i == 0 ? z_near : z_far;
			float u = uq + k * z;
			// Clamped: a hit a hair behind the fold would wrap round to -PI and pass for the page.
			float theta = atan(max(u, 0.0), r - z);
			if (u < -0.5 || theta > theta_end) {
				continue;
			}
			vec2 xy = frag + (centre - frag) * z / eye;
			vec2 q = xy + n * (r * theta - u);
			float edge = page_edge(q);
			float cover = clamp(0.5 - edge, 0.0, 1.0) * outline;
			if (cover <= 0.0) {
				continue;
			}
			vec3 outward = vec3(n * sin(theta), -cos(theta));
			vec3 colour_here;
			if (dot(outward, vec3(centre - xy, eye - z)) > 0.0) {
				// Outside the bend: the back, lit, with a bright rim along the cut edge.
				colour_here = BACK(q) * lit(outward, towards) + sheen(outward, towards);
				colour_here += 0.09 * (1.0 - smoothstep(0.0, 2.2, -edge));
			} else {
				// Inside the bend: the face, darkening deeper in where the bend hides the sky.
				colour_here = FACE(q) * lit(-outward, towards) * (1.0 - 0.5 * smoothstep(0.2, 1.9, theta));
			}
			if (i == 0) {
				low = vec4(colour_here, cover);
				z_low = z;
			} else {
				high = vec4(colour_here, cover);
				z_high = z;
			}
		}
	}

	// The turned stretch: the plane leaving the bend at theta_end, rising at `lift`.
	vec4 stretch = vec4(0.0);
	float z_stretch = -1.0;
	{
		float au = r * sa;
		float az = r * (1.0 + ca);
		float z = (sa * (au - uq) + ca * az) / (k * sa + ca);
		float u = uq + k * z;
		float s = -ca * (u - au) + sa * (z - az);
		if (s >= 0.0 && z > 0.0 && z < eye) {
			vec2 xy = frag + (centre - frag) * z / eye;
			vec2 q = xy + n * (r * theta_end + s - u);
			float edge = page_edge(q);
			float cover = clamp(0.5 - edge, 0.0, 1.0);
			if (cover > 0.0) {
				vec3 normal = vec3(n * sa, ca);
				vec3 colour_here = BACK(q) * lit(normal, towards) + sheen(normal, towards);
				colour_here += 0.09 * (1.0 - smoothstep(0.0, 2.2, -edge));
				stretch = vec4(colour_here, cover);
				z_stretch = z;
			}
		}
	}

	// Composite from the lowest surface up (the eye looks down: a higher hit is nearer).
	if (z_stretch < z_low) {
		colour = mix(colour, stretch.rgb, stretch.a);
	}
	colour = mix(colour, low.rgb, low.a);
	if (z_stretch >= z_low && z_stretch < z_high) {
		colour = mix(colour, stretch.rgb, stretch.a);
	}
	colour = mix(colour, high.rgb, high.a);
	if (z_stretch >= z_high && z_stretch >= z_low) {
		colour = mix(colour, stretch.rgb, stretch.a);
	}
	COLOR = vec4(colour, 1.0);
}
