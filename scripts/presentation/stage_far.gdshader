shader_type canvas_item;
// The far layer of a depth stage (stage_depth.gd) with a river painted below its waterline. The
// painting stays the picture: its colours, its columns of reflected neon and their ripples. This
// sets that water moving the way a river seen from an embankment at night moves:
//  - waves roll in from the far bank towards the deck, in bands thin at the far bank and wider by
//    the deck (perspective). Their slopes push the painted reflection sideways (and a little up
//    and down), so every column of light wriggles;
//  - facets turned towards the lights flash and those turned away go dark (shimmer), and the
//    crests running through a column catch a brighter glint (sparkle);
//  - the painted ripples themselves are carried slowly towards the deck (flow), sampled at two
//    phases half a cycle apart and blended, with the phase varying across the water, so the
//    painting drifts without ever jumping back;
//  - on the near water, drizzle drops land now and then: a faint glint, then a flat ring spreading
//    out (squashed by the grazing view) that bends the reflection where it passes. Both are lit by
//    the reflection they fall on, so they show in the columns of light and barely in the dark.
//    Towards the far bank they fade out: a drizzle's drops are too small to see that far away.
// Above the waterline the plate is drawn as it is. The waves lie on the water's plane: they slide
// past with the camera at the speed of their depth (fast by the deck, still at the far bank) while
// the painted reflections stay under the lights that cast them. The clock is the stage's, so a
// freeze holds the water still.

uniform float time = 0.0;
uniform float waterline = 1.0;  // fraction of the plate's height where the water starts
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0); // the plate's screen rect without shake
uniform float camera = 0.0;     // camera offset on the fighters' row, px
uniform float speed = 0.05;     // the plate's share of the camera pan (the far bank's)
uniform float edge = 533.0;     // the deck's far edge; the water below it is hidden
uniform float unit_row = 700.0; // the row where the water would move at the fighters' speed
uniform vec2 band = vec2(3.0, 9.0);   // px from crest to crest at the far bank and at the deck's edge
uniform vec2 dash = vec2(16.0, 48.0); // px a crest runs along the bank, far and near
uniform float wiggle = 0.0;     // px of sideways wiggle at the deck's edge
uniform float heave = 0.0;      // px of up-and-down push at the deck's edge (less than a tenth of a crest's spacing)
uniform float roll = 0.8;       // crests per second rolling in towards the deck
uniform float shimmer = 0.0;    // 0..1: how far a facet brightens or darkens the reflection
uniform float sparkle = 0.0;    // glints on the crests in the light
uniform float flow = 0.0;       // px the painted ripples travel per cycle at the deck's edge
uniform float flow_period = 2.4; // seconds per flow cycle
uniform float rain = 0.0;       // raindrops: 0 none, 1 a steady rain
uniform vec2 drop_cell = vec2(9.0, 22.0); // px per raindrop cell along the bank, far and near
uniform float drop_ring = 6.0;  // px a ring spreads to at the deck's edge
uniform vec2 drop_near = vec2(0.35, 0.7); // the way from the far bank to the deck over which drops fade in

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

// The water's height at q = (crest lengths along the bank, crests out from the far bank). Crests
// parallel to the bank roll in; a slow warp bends them into irregular arcs and a finer chop
// roughens them. `fine` fades the parts that would be thinner than the pixels they fall on.
float height(vec2 q, float t, float fine) {
	float warp = noise(vec2(q.x * 0.45 + t * 0.06, q.y * 0.23 - t * 0.05)) - 0.5;
	float p = q.y - t * roll;
	// Two trains rolling in at different speeds beat against each other, so no row sways in step.
	float swell = sin(TAU * (p + warp * 1.5) + q.x * 0.9);
	float second = sin(TAU * ((q.y - t * roll * 1.43) * 0.77 + warp * 1.1) - q.x * 2.2 + 2.3);
	float cross = sin(TAU * (p * 1.31 + warp * 0.9) - q.x * 1.7 + 1.7);
	float chop = noise(vec2(q.x * 1.8 - t * 0.35, p * 1.7 + 4.0)) - 0.5;
	return swell * 0.38 + second * 0.3 + (cross * 0.24 + chop * 0.8) * fine;
}

void fragment() {
	vec2 gx = dFdx(UV);
	vec2 gy = dFdy(UV);
	vec4 painted = textureGrad(TEXTURE, UV, gx, gy);
	vec2 screen = rect.xy + UV * rect.zw;
	float bank = rect.y + waterline * rect.w;  // the far waterline's row
	float r = screen.y - bank;                  // rows below it
	float reach = max(edge - bank, 1.0);
	if (r > 0.0 && screen.y < edge + 16.0) {
		float near = r / reach;
		// Where the water lies: bands counted out from the far bank (each `thick` px here), and
		// crest lengths along it, sliding with the camera at this depth's speed.
		float thick = mix(band.x, band.y, near);
		float w = reach / (band.y - band.x) * log(1.0 + (band.y - band.x) / band.x * near);
		float depth_speed = max(r / max(unit_row - bank, 1.0), speed);
		float along = screen.x - 640.0 + camera * depth_speed;
		vec2 q = vec2(along / mix(dash.x, dash.y, near), w);
		float fine = smoothstep(2.6, 4.5, thick);
		float t = time;
		float h = height(q, t, fine);
		float e = 0.06;
		float slope_x = (height(q + vec2(e, 0.0), t, fine) - h) / e;          // per crest length
		float slope_y = (height(q + vec2(0.0, e), t, fine) - h) / (e * TAU);  // per crest spacing
		float amp = mix(0.3, 1.0, min(near, 1.0));
		// The up-and-down push stays a fraction of the crest spacing: any more and rows would
		// fold over each other into hard horizontal lines.
		vec2 push = vec2(clamp(slope_x * 0.55, -1.6, 1.6) * wiggle * amp, slope_y * heave * thick / band.y);
		// Raindrops: one per cell (a crest band tall, drop_cell px along the bank) now and then, on
		// the near water only.
		float lit_drop = 0.0;
		float seen = smoothstep(drop_near.x, drop_near.y, near);
		if (rain > 0.0 && seen > 0.0) {
			float cw = mix(drop_cell.x, drop_cell.y, near);
			vec2 at = vec2(along / cw, w);
			vec2 id = floor(at);
			vec2 local = fract(at);
			float period = mix(1.6, 3.6, hash(id + 3.1)) / rain;
			float phase = t / period + hash(id);
			float round_id = floor(phase);
			float age = fract(phase) * period / 0.6;  // in drop lifetimes (0.6 s)
			if (age < 1.0 && hash(id + round_id * 1.73) < 0.7) {
				vec2 centre = vec2(0.3 + 0.4 * hash(id + round_id * 0.37 + 5.0), 0.5);
				vec2 off = vec2((local.x - centre.x) * cw, (local.y - centre.y) * thick);
				float radius = mix(0.5, drop_ring * min(near, 1.0), sqrt(age));
				float squash = max(radius * mix(0.06, 0.2, min(near, 1.0)), 0.6);
				float d = length(vec2(off.x / radius, off.y / squash));
				float ring = exp(-pow((d - 1.0) * radius / 0.9, 2.0)) * pow(1.0 - age, 1.5);
				// Where it lands, a faint point of light for a moment.
				float point = exp(-dot(off, off) * 1.2) * (1.0 - smoothstep(0.0, 0.2, age));
				push.x += ring * sign(off.x) * seen;
				lit_drop = (ring * 0.6 + point * 0.8) * seen;
			}
		}
		// The painted ripples drift towards the deck: two samples half a cycle apart, each
		// carried down by its phase, blended so neither is seen when it jumps back.
		float travel = flow * pow(min(near, 1.2), 1.6);
		float phase = t / flow_period + noise(q * vec2(0.3, 0.12)) * 1.7;
		float f1 = fract(phase);
		float f2 = fract(phase + 0.5);
		float blend = abs(f1 * 2.0 - 1.0);
		vec2 shift = push / rect.zw;
		float floor_v = waterline + 0.5 / rect.w;
		vec2 uv_a = UV + shift - vec2(0.0, f1 * travel / rect.w);
		vec2 uv_b = UV + shift - vec2(0.0, f2 * travel / rect.w);
		vec3 a = textureGrad(TEXTURE, vec2(uv_a.x, max(uv_a.y, floor_v)), gx, gy).rgb;
		vec3 b = textureGrad(TEXTURE, vec2(uv_b.x, max(uv_b.y, floor_v)), gx, gy).rgb;
		vec3 colour = mix(a, b, blend);
		// The reflection's light here, blurred, lights the glints and the raindrops.
		vec3 glow = textureLod(TEXTURE, vec2(UV.x, max(UV.y, floor_v)), 3.0).rgb;
		float facing = clamp(slope_y * 0.9, -1.0, 1.0);
		colour *= 1.0 + shimmer * facing * amp;
		float crest = smoothstep(0.55, 1.0, h) * (0.5 + 0.5 * facing);
		vec3 hot = mix(glow, vec3(dot(glow, vec3(0.3, 0.55, 0.15))), 0.35);
		colour += hot * crest * sparkle * amp;
		colour += (hot * 1.2 + vec3(0.04, 0.045, 0.055)) * lit_drop;
		painted.rgb = colour;
	}
	COLOR = painted;
}
