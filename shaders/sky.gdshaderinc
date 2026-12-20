// Wallpaper style 9, Horizon: a clean, deep sky with soft, sunlit clouds
// drifting past over a green hill and a still lake that mirrors them.
// A nod to the old rolling-hill desktop, in Oazy's palette and light.
//
// Included by wall.gdshaderinc. Clouds, grass and water all live in one
// world seen from a low camera: x across, z away, heights up. The clouds lie
// in a layer overhead and the lake's waves on the water plane, so both shrink
// toward the horizon the way real ones do. Noise repeats every SKY_PER cells
// across and everything travels whole repeats an hour, so Godot's hourly
// TIME wrap never shows.

// Horizon's own light, from the SkyClouds autoload: the time-of-day
// palette blended so in-between hours keep their colour instead of going
// grey, and how much of each mood is in it (x noon, y golden hour, z night).
global uniform vec4 hz_base;
global uniform vec4 hz_a;
global uniform vec4 hz_b;
global uniform vec4 hz_c;
global uniform vec4 hz_glow;
global uniform vec4 sky_mood;

const float SKY_PER = 64.0;      // noise cells before it repeats sideways
const float SKY_FREQ = 3.0;      // cloud noise cells per world unit
const float SKY_HZ = 0.72;       // eye level, as a share of the screen height
const float SKY_CAM = 0.05;      // eye height above the lake
const vec2 SKY_SUN = vec2(0.84, -0.06);

// GPUs compute pow(x, y) as exp2(y * log2(x)): a negative x, even one a
// rounding error below zero, gives NaN, which draws black. So squares are
// multiplied out and every other base is clamped to 0..1 first.
float sky_sq(float x) {
	return x * x;
}

float sky_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Gradient noise, 0..1 around 0.5, repeating every `per` cells along x.
// Smoother and rounder than value noise: no blocky grid in the clouds.
float sky_noise(vec2 p, float per) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float x0 = mod(i.x, per);
	float x1 = mod(i.x + 1.0, per);
	float ha = sky_hash(vec2(x0, i.y)) * 6.2831853;
	float hb = sky_hash(vec2(x1, i.y)) * 6.2831853;
	float hc = sky_hash(vec2(x0, i.y + 1.0)) * 6.2831853;
	float hd = sky_hash(vec2(x1, i.y + 1.0)) * 6.2831853;
	float a = dot(vec2(cos(ha), sin(ha)), f);
	float b = dot(vec2(cos(hb), sin(hb)), f - vec2(1.0, 0.0));
	float c = dot(vec2(cos(hc), sin(hc)), f - vec2(0.0, 1.0));
	float d = dot(vec2(cos(hd), sin(hd)), f - vec2(1.0, 1.0));
	return 0.5 + 0.75 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float sky_fbm(vec2 p, float per, int octaves) {
	float s = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < octaves; i++) {
		s += amp * sky_noise(p, per);
		norm += amp;
		// Doubling keeps the repeat whole; the shift hides the lattice.
		p = p * 2.0 + vec2(0.0, 17.31);
		per *= 2.0;
		amp *= 0.5;
	}
	return s / norm;
}

// Puffy noise: rounded swells with soft creases between them.
float sky_billow(vec2 p, float per, int octaves) {
	float s = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < octaves; i++) {
		float b = sky_noise(p, per) * 2.0 - 1.0;
		s += amp * (1.0 - b * b);
		norm += amp;
		p = p * 2.0 + vec2(0.0, 17.31);
		per *= 2.0;
		amp *= 0.5;
	}
	return s / norm;
}

// Drift in noise cells: `per_hour` whole repeats an hour.
float sky_drift(float ph, float per_hour) {
	return ph / 6.2831853 * wall_cycles(per_hour) * SKY_PER;
}

vec2 sky_warp(vec2 w, float ph) {
	// Travels with the clouds, so their shapes hold as they pass.
	vec2 q = w * SKY_FREQ * 0.5 + vec2(sky_drift(ph, 1.0) * 0.5, 0.0);
	return (vec2(sky_fbm(q + vec2(0.0, 3.7), SKY_PER * 0.5, 2), sky_fbm(q + vec2(5.0, 9.1), SKY_PER * 0.5, 2)) - 0.5) * 0.35;
}

// The cloud cover at world point w (x across, z away), 0 (clear) to 1.
// `fine` is how many octaves of billows carve its edges; light tests and
// far clouds use fewer.
float sky_cover(vec2 w, vec2 warp, float ph, int fine) {
	vec2 q = w * SKY_FREQ + vec2(sky_drift(ph, 1.0), 0.0) + warp;
	// Fewer clouds right overhead keep the top of the sky clean and deep.
	float lo = 0.5 + 0.15 * smoothstep(1.4, 0.5, w.y) + 0.03 * smoothstep(3.0, 9.0, w.y);
	float n = sky_noise(q, SKY_PER);
	// The first octave alone rules out most clear sky cheaply.
	if ((n * 0.5 + 0.32) / 0.875 + (fine > 0 ? 0.08 : 0.0) < lo) {
		return 0.0;
	}
	float d = (n * 0.5 + sky_noise(q * 2.0 + vec2(0.0, 17.31), SKY_PER * 2.0) * 0.25
		+ sky_noise(q * 4.0 + vec2(0.0, 51.93), SKY_PER * 4.0) * 0.125) / 0.875;
	float c = smoothstep(lo, lo + 0.22, d);
	if (fine > 0 && c > 0.0) {
		// Billows eat into the thin edges far more than into the cores, so
		// each cloud keeps a solid body under a crisp, cauliflower outline.
		// They turn over slowly, a little faster than the clouds drift.
		vec2 r = q * 2.6 + vec2(sky_drift(ph, 1.0) * 2.6, 31.7);
		float b = sky_billow(r, SKY_PER * 2.6, fine);
		c = clamp((c - (1.0 - b) * 0.32 * (1.0 - c * 0.7)) / 0.85, 0.0, 1.0);
	}
	return c;
}

// For the hill's cloud shadows: is there cloud above this point?
float sky_cloud(vec2 w, float ph, int fine) {
	return sky_cover(w, sky_warp(w, ph), ph, fine);
}

// How much daylight the palette holds: 1 at noon, ~0 at night.
float sky_day() {
	return smoothstep(0.12, 0.72, dot(hz_c.rgb, vec3(0.299, 0.587, 0.114)));
}

// The three moods the hours blend through: high noon, the golden hours
// either side, and moonlit night.
float sky_night() {
	return sky_mood.z;
}

float sky_gold() {
	return sky_mood.y;
}

float sky_noon() {
	return sky_mood.x;
}

// Where the light comes from: the sun high to the right by day, low over
// the right of the lake at dawn and dusk, the moon by night.
vec3 sky_light_dir() {
	vec3 low = normalize(vec3(0.45, 0.1, 0.85));
	vec3 high = normalize(vec3(0.38, 0.82, 0.28));
	// The moon sits up between the clock and the cards, where the desktop
	// leaves it in view.
	vec3 moon = normalize(vec3(-0.07, 0.5, 0.85));
	return normalize(mix(mix(low, high, sky_noon()), moon, sky_night()));
}

vec3 sky_light_col() {
	vec3 noon = vec3(1.0, 0.975, 0.92);
	vec3 gold = mix(hz_glow.rgb, vec3(1.0, 0.62, 0.34), 0.5) * 1.12;
	vec3 moon = vec3(0.6, 0.7, 0.9) * 0.75;
	return mix(mix(gold, noon, sky_noon()), moon, sky_night());
}

// The sun's (or moon's) place on screen. By day it sits just above the top
// right; otherwise where its direction points.
vec2 sky_sun_uv() {
	vec3 d = sky_light_dir();
	vec2 proj = vec2(0.5 + d.x / d.z / (aspect * 0.9), SKY_HZ - d.y / d.z);
	return mix(proj, SKY_SUN, sky_noon());
}

vec3 sky_zenith() {
	vec3 noon = mix(hz_base.rgb, hz_a.rgb, 0.18) * vec3(0.88, 0.96, 1.1);
	vec3 gold = mix(hz_a.rgb, hz_base.rgb, 0.3) * vec3(0.95, 0.9, 1.15);
	vec3 night = mix(hz_base.rgb, hz_a.rgb, 0.42);
	return mix(mix(gold, noon, sky_noon()), night, sky_night());
}

vec3 sky_horizon() {
	vec3 noon = mix(mix(hz_c.rgb, hz_a.rgb, 0.25), hz_glow.rgb, 0.5);
	vec3 gold = mix(mix(hz_c.rgb, vec3(1.0, 0.62, 0.4), 0.45), hz_glow.rgb, 0.35);
	vec3 night = mix(hz_a.rgb, hz_b.rgb, 0.35) * 1.35 + hz_glow.rgb * 0.06;
	return mix(mix(gold, noon, sky_noon()), night, sky_night());
}

vec3 sky_air(vec2 uv) {
	float e = SKY_HZ - uv.y;
	float el = clamp(e / SKY_HZ, 0.0, 1.0);
	vec3 col = mix(sky_horizon(), sky_zenith(), pow(el, 0.55));
	// In the golden hours a rose band lies between the warm horizon and
	// the deepening blue above.
	float gold = sky_gold();
	if (gold > 0.001) {
		vec3 rose = mix(hz_c.rgb, vec3(0.86, 0.48, 0.55), 0.35);
		float band = exp(-sky_sq((el - 0.22) / 0.16));
		col = mix(col, rose, band * 0.55 * gold);
	}
	// A pale band right on the horizon, as real air thickens there.
	col = mix(col, sky_horizon() * 1.04, exp(-max(e, 0.0) * 40.0) * 0.35);
	// The sun (or moon) warms its part of the sky; wider and stronger when
	// it's low, a soft halo by night.
	vec2 s = (uv - sky_sun_uv()) * vec2(aspect, 1.0);
	float sd = length(s);
	vec3 lc = mix(hz_glow.rgb, sky_light_col(), 0.6 * (1.0 - sky_noon()));
	float night = sky_night();
	col = mix(col, lc, exp(-sd * mix(2.2, 1.6, gold)) * mix(0.38, 0.6, gold) * (1.0 - 0.75 * night));
	col += lc * exp(-sd * mix(9.0, 6.0, gold)) * mix(0.25, 0.45, gold) * (1.0 - 0.4 * night);
	return col;
}

// The clouds are real volumes: a layer of cumulus overhead, raymarched in
// 3D with light gathered toward the sun (Beer's law, powder, a forward
// scattering lobe for the silver rims). That's too heavy to run per screen
// pixel, so the SkyClouds autoload renders it into a small texture (`sky_clouds`,
// half the screen each way) with sky_clouds.gdshader, and everything
// here just reads it: the wallpaper, its reflection in the lake, the glass.
global uniform sampler2D sky_clouds : filter_linear, repeat_disable;

const float SKY_BASE = 0.3;
const float SKY_THICK = 0.16;
const int SKY_STEPS = 22;

float sky_hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// 3D value noise, repeating every `per` cells along x.
float sky_noise3(vec3 p, float per) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, per);
	float x1 = mod(i.x + 1.0, per);
	float a = mix(sky_hash3(vec3(x0, i.y, i.z)), sky_hash3(vec3(x1, i.y, i.z)), u.x);
	float b = mix(sky_hash3(vec3(x0, i.y + 1.0, i.z)), sky_hash3(vec3(x1, i.y + 1.0, i.z)), u.x);
	float c = mix(sky_hash3(vec3(x0, i.y, i.z + 1.0)), sky_hash3(vec3(x1, i.y, i.z + 1.0)), u.x);
	float d = mix(sky_hash3(vec3(x0, i.y + 1.0, i.z + 1.0)), sky_hash3(vec3(x1, i.y + 1.0, i.z + 1.0)), u.x);
	return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}

// Cloud density at world point p (y up). The cover map says where clouds
// gather and how tall they grow; a rounded height profile gives them flat
// bases and domed tops; 3D noise inside shapes the billows, the way cumulus
// are built (only its peaks survive near a cloud's edges, nearly all of it
// in the core). `detail` adds finer puffs for the main march; light tests
// skip them.
float sky_density(vec3 p, vec2 warp, float ph, bool detail) {
	float hn = (p.y - SKY_BASE) / SKY_THICK;
	if (hn < 0.0 || hn > 1.0) {
		return 0.0;
	}
	float c = sky_cover(p.xz, warp, ph, 0);
	if (c <= 0.0) {
		return 0.0;
	}
	// Taller where the cover is thicker: thin cover makes low, flat puffs.
	float top = mix(0.35, 1.0, c);
	float hg = smoothstep(0.0, 0.08, hn) * smoothstep(top, top * 0.45, hn);
	float shape = c * hg;
	if (shape <= 0.02) {
		return 0.0;
	}
	// Scales are chosen so every repeat stays a whole number of cells, or
	// the hourly wrap would show.
	vec3 q = p * SKY_FREQ * vec3(1.75, 2.6, 1.75) + vec3(sky_drift(ph, 1.0) * 1.75 + warp.x, 0.0, warp.y);
	// Billowed noise: rounded lobes with creases between them, so a cloud
	// is a heap of puffs rather than one blob.
	float n0 = sky_noise3(q, SKY_PER * 1.75);
	float n1 = abs(sky_noise3(q * 2.0 + vec3(0.0, 3.3, 7.1), SKY_PER * 3.5) * 2.0 - 1.0);
	float n = n0 * 0.55 + n1 * 0.6;
	float d = (n - (1.0 - shape)) / max(shape, 0.06);
	if (detail && d > -0.25 && d < 0.7) {
		// Cauliflower: two finer octaves bite into the edges, turning over
		// a little faster than the cloud drifts.
		vec3 r = q * 4.0 + vec3(sky_drift(ph, 2.0) * 7.0, 0.0, 0.0);
		float m = abs(sky_noise3(r, SKY_PER * 7.0) * 2.0 - 1.0) * 0.55
			+ abs(sky_noise3(r * 2.0 + 5.1, SKY_PER * 14.0) * 2.0 - 1.0) * 0.3
			+ sky_noise3(r * 4.0 + 9.7, SKY_PER * 28.0) * 0.15;
		m = min(m * 1.35, 1.0);
		d -= (1.0 - m) * 0.8 * (1.0 - clamp(d, 0.0, 1.0));
	}
	return clamp(d * 4.5, 0.0, 1.0);
}

// A cheap stand-in for the density, for light marched toward the sun.
float sky_density_lo(vec3 p, vec2 warp, float ph) {
	float hn = (p.y - SKY_BASE) / SKY_THICK;
	if (hn < 0.0 || hn > 1.0) {
		return 0.0;
	}
	float c = sky_cover(p.xz, warp, ph, 0);
	float top = mix(0.35, 1.0, c);
	return clamp((c * smoothstep(top, top * 0.45, hn) - 0.25) * 1.6, 0.0, 1.0);
}

// The cloud layer as seen at a screen point: premultiplied-free colour in
// rgb, coverage in a. Run by sky_clouds.gdshader at low resolution.
vec4 sky_cloud_pass(vec2 uv, float ph, float jit) {
	float e = SKY_HZ - uv.y;
	if (e <= 0.002) {
		return vec4(sky_horizon(), 0.0);
	}
	vec3 dir = normalize(vec3((uv.x - 0.5) * aspect * 0.9, e, 1.0));
	float t0 = SKY_BASE / dir.y;
	float t1 = (SKY_BASE + SKY_THICK) / dir.y;
	float z0 = t0 * dir.z;
	float haze = exp(-z0 * 0.16);
	if (haze < 0.08) {
		return vec4(sky_horizon(), 0.0);
	}
	// Far off the layer is crossed at a slant: cap how far we march.
	t1 = min(t1, t0 + 2.5);
	vec2 warp = sky_warp(dir.xz * t0, ph);
	float noon = sky_noon();
	vec3 sun_col = sky_light_col();
	vec3 amb = mix(sky_zenith(), sky_horizon(), 0.55);
	// Shade by day is a soft blue-grey; at other hours it takes the sky's
	// own colour (violet at dusk, deep blue by night).
	vec3 amb_low = mix(amb * mix(0.7, 0.8, noon), vec3(0.6, 0.67, 0.74), 0.6 * noon);
	vec3 amb_top = mix(amb * 1.05, vec3(0.78, 0.85, 0.95), 0.5 * noon);
	vec3 sun_dir = normalize(mix(sky_light_dir(), normalize(vec3(0.3, 0.85, 0.45)), noon));
	// Forward scattering: rims glow when the sun is behind the cloud.
	float mu = dot(dir, sun_dir);
	float g = 0.55;
	float hg = (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * mu, 1e-4), 1.5) / 12.566;
	float phase = mix(0.9, 1.0, 0.0) * (0.75 + hg * 5.5);
	float dt = (t1 - t0) / float(SKY_STEPS);
	vec3 acc = vec3(0.0);
	float trans = 1.0;
	float t = t0 + dt * jit;
	for (int i = 0; i < SKY_STEPS; i++) {
		vec3 p = dir * t;
		float dens = sky_density(p, warp, ph, true);
		if (dens > 0.003) {
			// Light: one close look with the full detail (so each lobe shades
			// the creases next to it), then a few longer, cheaper steps.
			float od = sky_density(p + sun_dir * 0.012, warp, ph, false) * 1.1;
			for (int k = 1; k <= 3; k++) {
				od += sky_density_lo(p + sun_dir * (0.02 * float(k * k)), warp, ph) * float(k);
			}
			// Light scattered many times inside the cloud: a dimmer, longer
			// reach on top of the direct beam keeps the cores soft and bright
			// while the bases still fall into shade.
			float beer = exp(-od * 0.9) + 0.45 * exp(-od * 0.25) + 0.2 * exp(-od * 0.08);
			float powder = 1.0 - exp(-dens * 3.0 - od * 0.6);
			float hn = clamp((p.y - SKY_BASE) / SKY_THICK, 0.0, 1.0);
			vec3 amb_c = mix(amb_low, amb_top, smoothstep(0.0, 1.0, hn));
			vec3 c = amb_c * mix(0.3, 0.62, hn) + sun_col * beer * mix(0.5, 1.0, powder) * phase * 0.95;
			float a = 1.0 - exp(-dens * dt * 170.0);
			acc += c * a * trans;
			trans *= 1.0 - a;
			if (trans < 0.015) {
				break;
			}
		}
		t += dt;
	}
	float cover = 1.0 - trans;
	if (cover < 0.001) {
		return vec4(sky_horizon(), 0.0);
	}
	vec3 cloud = acc / cover;
	cloud = mix(sky_horizon() * 1.03, cloud, haze);
	return vec4(cloud, cover * smoothstep(0.08, 0.35, haze));
}

// The sky at a screen point above eye level, clouds and all: the offscreen
// pass has already drawn both.
vec3 sky_sky(vec2 uv, float ph) {
	return texture(sky_clouds, uv).rgb;
}

// The land: a real heightfield. A broad, grassy hill rises out of the lake
// on the left and rolls down to the right; low hills line the far shore.
// Where it dips under the water it makes the shoreline.
//
// The camera never moves, so the land is marched and lit once, not every
// frame: the SkyClouds autoload bakes it (sky_land.gdshader) into four
// textures, a few strips a frame whenever the light changes. What moves is
// drawn over it offscreen once a cloud frame (the grass swaying in the wind
// and cloud shadows, into sky_sway), so the wallpaper and glass only read
// textures, plus the ripples that break up the reflection.
//   sky_ground  the bare meadow as seen, premultiplied, its coverage in alpha
//   sky_mirror  the land as the still lake mirrors it, premultiplied (half size)
//   sky_depth   how far away each is, 16 bits each (rg: land, ba: mirror)
global uniform sampler2D sky_ground : filter_linear, repeat_disable;
global uniform sampler2D sky_mirror : filter_linear, repeat_disable;
global uniform sampler2D sky_depth : filter_nearest, repeat_disable;
//   sky_growth  how much grass grows on the land seen there (r)
//   sky_sway    the land as seen with its grass blades swaying, drawn every
//               cloud frame by the SkyClouds autoload (sky_sway_pass)
global uniform sampler2D sky_growth : filter_nearest, repeat_disable;
global uniform sampler2D sky_sway : filter_linear, repeat_disable;

// The grass: how tall its tallest blades stand.
const float SKY_GRASS_H = 0.0065;

float sky_land_base(vec2 p) {
	// The big hill, its crest left of centre, a long shoulder easing down
	// toward the right, and a lower rise behind it.
	float h = 0.25 * exp(-sky_sq((p.x + 0.42) / 0.85) - sky_sq((p.y - 1.6) / 0.7));
	h += 0.1 * exp(-sky_sq((p.x - 0.35) / 0.6) - sky_sq((p.y - 1.45) / 0.5));
	h += 0.12 * exp(-sky_sq((p.x - 1.1) / 0.9) - sky_sq((p.y - 3.4) / 0.8));
	// The far shore.
	h += 0.13 * exp(-sky_sq((p.x - 3.6) / 1.8) - sky_sq((p.y - 9.0) / 1.4));
	h += 0.08 * exp(-sky_sq((p.x - 7.0) / 1.2) - sky_sq((p.y - 8.0) / 1.2));
	return h - 0.045;
}

// `oct` octaves of rolls and hummocks on top: more for shading up close.
float sky_land(vec2 p, int oct) {
	float h = sky_land_base(p);
	if (oct > 0) {
		float roll = sky_fbm(p * vec2(2.2, 2.8) + vec2(7.0, 3.0), 1e4, oct) - 0.5;
		h += roll * 0.05 * smoothstep(-0.02, 0.05, h);
	}
	return h;
}

// How much grass grows at ground height h: none on the sand or under water.
float sky_grows(float h) {
	return smoothstep(0.0015, 0.007, h);
}

// March a ray from `ro` along `rd` to the land (`lift` above it, where grass
// grows). Returns the distance, or -1.
float sky_land_hit(vec3 ro, vec3 rd, float tmax, int steps, int oct, float lift) {
	float t = 0.02;
	float prev_t = t;
	for (int i = 0; i < steps; i++) {
		vec3 p = ro + rd * t;
		float g = sky_land(p.xz, oct);
		float d = p.y - g - lift * sky_grows(g);
		if (d < 0.0) {
			// Narrow it down between the last point above and this one.
			float lo = prev_t;
			float hi = t;
			for (int k = 0; k < 7; k++) {
				float mid = 0.5 * (lo + hi);
				vec3 q = ro + rd * mid;
				float gq = sky_land(q.xz, oct);
				if (q.y - gq - lift * sky_grows(gq) < 0.0) {
					hi = mid;
				} else {
					lo = mid;
				}
			}
			return 0.5 * (lo + hi);
		}
		if (t > tmax || p.y > 0.4) {
			break;
		}
		prev_t = t;
		t += max(0.005 * t + 0.002, d * 0.5);
	}
	return -1.0;
}

vec3 sky_view(vec2 uv) {
	return normalize(vec3((uv.x - 0.5) * aspect * 0.9, SKY_HZ - uv.y, 1.0));
}

// The screen point a direction above the horizon falls on, for reading the
// offscreen sky.
vec2 sky_dir_uv(vec3 rd) {
	vec2 uv = vec2(0.5 + rd.x / rd.z / (aspect * 0.9), SKY_HZ - rd.y / rd.z);
	return clamp(uv, vec2(0.001), vec2(0.999, SKY_HZ - 0.002));
}

// Distances, packed into two 8-bit channels, with more steps up close.
// (1, 1) = nothing there.
vec2 sky_enc_t(float t) {
	if (t < 0.0) {
		return vec2(1.0);
	}
	float v = min(sqrt(t / 16.0), 0.98) * 255.0;
	return vec2(floor(v) / 255.0, fract(v));
}

// -1 for nothing there.
float sky_dec_t(vec2 e) {
	if (e.x > 0.99) {
		return -1.0;
	}
	float v = (e.x * 255.0 + e.y) / 255.0;
	return v * v * 16.0;
}

// The grass at p, lit, with the air between it and the eye (distance t).
// Baked, so it can afford to be thorough. `su` is the screen point (for the
// blades, which stand up facing the still camera); `fine` adds them.
vec3 sky_grass(vec3 p, vec3 rd, float t, vec2 su, bool fine) {
	float day = sky_day();
	int oct = fine ? 4 : 3;
	float e = 0.001 + 0.0012 * t;
	float h = sky_land(p.xz, oct);
	vec3 n = normalize(vec3(sky_land(p.xz - vec2(e, 0.0), oct) - sky_land(p.xz + vec2(e, 0.0), oct), 2.0 * e,
		sky_land(p.xz - vec2(0.0, e), oct) - sky_land(p.xz + vec2(0.0, e), oct)));
	vec3 sun = sky_light_dir();
	// Grass scatters light: a softened, wrapped Lambert.
	float ndl = dot(n, sun);
	float lit = clamp((ndl + 0.3) / 1.3, 0.0, 1.0);
	lit *= lit;
	// Meadow colour in big soft drifts: deep and cool where it's lush,
	// fresher green, and warm, drier patches.
	float patch = sky_fbm(p.xz * vec2(3.0, 4.5) + vec2(11.0, 2.0), 1e4, 4);
	float dry = sky_fbm(p.xz * vec2(6.0, 9.0) + vec2(3.0, 9.0), 1e4, 4);
	vec3 lush = vec3(0.1, 0.25, 0.075);
	vec3 fresh = vec3(0.24, 0.45, 0.1);
	vec3 warm = vec3(0.4, 0.45, 0.17);
	vec3 albedo = mix(lush, fresh, smoothstep(0.32, 0.66, patch));
	albedo = mix(albedo, warm, smoothstep(0.56, 0.8, dry) * 0.5);
	// Clumps: darker hollows between tufts, at a few sizes.
	float clump = sky_fbm(p.xz * vec2(38.0, 52.0) + vec2(1.3, 7.7), 1e5, 3);
	albedo *= 0.8 + 0.4 * clump;
	if (fine) {
		// Up close the grass grows a fine, upright grain; farther off it
		// melts into the colour.
		vec2 b = vec2(p.x, p.z * 0.35 + p.y * 2.5) / (0.0012 + 0.0008 * t);
		float g = sky_noise(b, 1e6) * 0.6 + sky_noise(b * 2.1 + 3.7, 1e6) * 0.4;
		albedo *= 1.0 + (g - 0.5) * 0.16 * smoothstep(3.0, 0.4, t);
	}
	// Wet, darker grass right at the water, then a thin line of sand.
	float wet = 1.0 - smoothstep(0.0, 0.006, h);
	albedo *= 1.0 - 0.3 * wet;
	float sand = (1.0 - smoothstep(0.0004, 0.0016, h + (clump - 0.5) * 0.002));
	albedo = mix(albedo, vec3(0.62, 0.58, 0.44), sand * 0.8);
	// Hollows gather less sky.
	float ao = clamp(0.7 + (h - sky_land(p.xz, 1)) * 16.0, 0.5, 1.0);
	ao *= 0.82 + 0.18 * clump;
	float night = sky_night();
	float gold = sky_gold();
	vec3 sun_col = sky_light_col();
	vec3 sky_col = mix(sky_horizon(), sky_zenith(), 0.6);
	vec3 col = albedo * (sun_col * lit * 1.7 + sky_col * (0.22 + 0.16 * n.y) * ao * mix(1.0, 2.6, night) * (1.0 + 0.3 * gold));
	// Low sun or moon catches the crests and the slopes turned its way.
	float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0) * max(ndl + 0.2, 0.0);
	col += albedo * sun_col * rim * (1.2 * gold + 0.8 * night) * (1.0 - sand);
	// Light through the blades on slopes turned from the sun, and a soft
	// sheen on grass seen edge-on.
	float back = pow(clamp(dot(rd, sun) * 0.5 + 0.5, 0.0, 1.0), 4.0);
	col += vec3(0.2, 0.32, 0.04) * back * 0.35 * day * (1.0 - sand);
	float edge = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 5.0);
	col += vec3(0.32, 0.4, 0.16) * edge * 0.28 * day * (1.0 - sand);
	// By night colours fade toward moonlit blue, as eyes see them.
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, lum * vec3(0.55, 0.78, 1.05) * 1.25, 0.55 * night);
	return col;
}

// Air between the land and the eye: farther hills go pale and blue.
vec3 sky_haze(vec3 col, float t) {
	return mix(col, sky_horizon() * 0.97, 1.0 - exp(-t * 0.18));
}

// One texel of a bake. mode 0: the bare meadow, four samples a pixel for
// clean edges (the blades are drawn live on top, see sky_sway_pass). 1: the
// land as the lake mirrors it. 2: distances. 3: how much grass grows.
vec4 sky_bake(vec2 uv, int mode, vec2 px) {
	vec3 ro = vec3(0.0, SKY_CAM, 0.0);
	if (mode == 0) {
		vec3 acc = vec3(0.0);
		float cov = 0.0;
		vec2 offs[4] = {vec2(-0.125, -0.375), vec2(0.375, -0.125), vec2(0.125, 0.375), vec2(-0.375, 0.125)};
		for (int i = 0; i < 4; i++) {
			vec2 u = uv + offs[i] * px;
			vec3 rd = sky_view(u);
			if (rd.y > 0.2) {
				continue;
			}
			float tl = sky_land_hit(ro, rd, 16.0, 110, 4, 0.0);
			float tw = rd.y < 0.0 ? SKY_CAM / -rd.y : 1e9;
			if (tl > 0.0 && tl < tw) {
				vec3 p = ro + rd * tl;
				vec3 c = sky_haze(sky_grass(p, rd, tl, u, true), tl);
				// Never let a stray NaN through: it would bake a black dot.
				if (any(isnan(c)) || any(isinf(c))) {
					c = sky_horizon() * 0.5;
				}
				acc += max(c, vec3(0.0));
				cov += 1.0;
			}
		}
		return vec4(acc * 0.25, cov * 0.25);
	}
	if (mode == 1) {
		// The mirror: the same land seen from as far below the water as the
		// eye is above it. Four samples a texel, so its edge stays smooth.
		vec3 acc = vec3(0.0);
		float cov = 0.0;
		vec2 offs[4] = {vec2(-0.125, -0.375), vec2(0.375, -0.125), vec2(0.125, 0.375), vec2(-0.375, 0.125)};
		for (int i = 0; i < 4; i++) {
			vec2 u = uv + offs[i] * px;
			vec3 rd = sky_view(u);
			if (rd.y >= 0.0) {
				continue;
			}
			float tw = SKY_CAM / -rd.y;
			vec3 mrd = vec3(rd.x, -rd.y, rd.z);
			vec3 wp = vec3(0.0, -SKY_CAM, 0.0) + mrd * tw;
			float tr = sky_land_hit(wp + vec3(0.0, 0.0005, 0.0), mrd, 12.0, 80, 3, SKY_GRASS_H * 0.6);
			if (tr > 0.0) {
				vec3 c = sky_haze(sky_grass(wp + mrd * tr, mrd, tw + tr, u, false) * 0.85, tw + tr);
				if (!(any(isnan(c)) || any(isinf(c)))) {
					acc += max(c, vec3(0.0));
					cov += 1.0;
				}
			}
		}
		return vec4(acc * 0.25, cov * 0.25);
	}
	vec3 rd = sky_view(uv);
	float tl = -1.0;
	float tm = -1.0;
	if (rd.y < 0.2) {
		tl = sky_land_hit(ro, rd, 16.0, 110, 4, 0.0);
		if (rd.y < 0.0 && tl > SKY_CAM / -rd.y) {
			tl = -1.0;
		}
	}
	if (mode == 3) {
		float g = tl > 0.0 ? sky_grows(sky_land((ro + rd * tl).xz, 4)) : 0.0;
		return vec4(g, 0.0, 0.0, 1.0);
	}
	if (rd.y < 0.0) {
		// How far the mirrored land is, for its cloud shadows.
		float tw = SKY_CAM / -rd.y;
		vec3 mrd = vec3(rd.x, -rd.y, rd.z);
		vec3 wp = vec3(0.0, -SKY_CAM, 0.0) + mrd * tw;
		float tr = sky_land_hit(wp + vec3(0.0, 0.0005, 0.0), mrd, 12.0, 80, 3, SKY_GRASS_H * 0.6);
		if (tr > 0.0) {
			tm = tw + tr;
		}
	}
	return vec4(sky_enc_t(tl), sky_enc_t(tm));
}

// How hard the wind blows over the grass at world point p, 0 (still) to 1
// (a strong gust). Gusts roll across the hill with the breeze, left to
// right, as big slow swells with quicker puffs carried inside them, both
// travelling at the breeze's speed. Whole repeats an hour, like everything.
float sky_gust(vec2 p, float ph) {
	float k = ph / 6.2831853;
	float swell = sky_noise(vec2(p.x * 2.4 - k * wall_cycles(12.0) * 64.0, p.y * 3.2 + p.x * 0.7), 64.0);
	float puff = sky_noise(vec2(p.x * 8.0 - k * wall_cycles(24.0) * 128.0, p.y * 10.0 + 5.3), 128.0);
	return smoothstep(0.32, 0.86, swell * 0.72 + puff * 0.28 + 0.03);
}

// The same wind as a lean, -0.15..0.85, for the sheen in the reflection.
float sky_wind(vec2 p, float ph) {
	return sky_gust(p, ph) - 0.15;
}

// What moves over the baked land each frame at world point p, distance t:
// the shadows of the real clouds overhead, cast along the sunlight, and
// gusts of wind: leaning grass shows its paler, sunnier side.
vec3 sky_land_light(vec3 p, float t, float ph, float wind) {
	float day = sky_day();
	vec3 sun = sky_light_dir();
	vec2 cp = p.xz + sun.xz / sun.y * (SKY_BASE + SKY_THICK * 0.4 - p.y);
	float cloud = smoothstep(0.0, 1.0, sky_cloud(cp, ph, 0));
	float near = exp(-t * 0.18);
	float k = 1.0 - 0.42 * cloud * near * (1.0 - sky_night()) * mix(0.6, 1.0, day);
	float sheen = max(wind, 0.0) * near * mix(0.35, 1.0, day);
	return k * mix(vec3(1.0), vec3(1.32, 1.28, 1.02), sheen);
}

// The lake's surface at a world point: its slope (d/dx, d/dz). A calm lake
// is mostly fine ripples, in two sheets of noise sliding past each other,
// over a couple of faint, long swells. Everything moves whole repeats an
// hour.
// `w` weighs the two sheets, so either can fade out on its own.
float sky_ripple_h(vec2 p, float ph, vec2 w) {
	float k = ph / 6.2831853;
	return sky_noise(p * vec2(45.0, 110.0) + vec2(k * wall_cycles(8.0) * 512.0, 0.0), 512.0) * 0.6 * w.x
		+ sky_noise(p * vec2(90.0, 200.0) - vec2(k * wall_cycles(6.0) * 1024.0, -13.7), 1024.0) * 0.4 * w.y;
}

// How much of the lake one screen pixel spans, front to back, at distance
// z: the water is seen at a glance, so this grows fast. A ripple finer than
// a couple of pixels can't be drawn, only aliased into hard stripes, so
// each fades out before it gets there.
float sky_lake_px(float z) {
	return z * z / SKY_CAM / 1200.0;
}

float sky_resolve(float px, float freq) {
	return 1.0 - smoothstep(0.12, 0.4, px * freq);
}

vec2 sky_waves(vec2 p, float ph, float z) {
	vec2 sl = vec2(0.0);
	float px = sky_lake_px(z);
	vec2 w = vec2(sky_resolve(px, 110.0), sky_resolve(px, 200.0));
	if (w.x + w.y > 0.01) {
		float e = 0.0018;
		float h0 = sky_ripple_h(p, ph, w);
		sl += vec2(sky_ripple_h(p + vec2(e, 0.0), ph, w) - h0, sky_ripple_h(p + vec2(0.0, e), ph, w) - h0) / e * 0.00035;
	}
	// direction (x, z), wavenumber, slope
	vec4 wv[3] = {vec4(0.2, 1.0, 26.0, 0.007), vec4(-0.5, 0.85, 43.0, 0.005), vec4(0.7, 0.6, 71.0, 0.004)};
	float per_hour[3] = {40.0, -55.0, 70.0};
	for (int i = 0; i < 3; i++) {
		vec2 d = normalize(wv[i].xy);
		float a = dot(d, p) * wv[i].z + ph * wall_cycles(abs(per_hour[i])) * sign(per_hour[i]) + float(i) * 1.7;
		sl += d * wv[i].w * cos(a) * sky_resolve(px, wv[i].z * abs(d.y) / 6.2831853);
	}
	return sl;
}

// The lake at a screen point below eye level: the sky and the land
// mirrored in its ripples, over clear water.
vec3 sky_lake(vec2 uv, vec3 rd, float ph) {
	float day = sky_day();
	float tw = SKY_CAM / -rd.y;
	vec3 p = vec3(0.0, SKY_CAM, 0.0) + rd * tw;
	vec2 sl = sky_waves(p.xz, ph, p.z);
	vec3 nrm = normalize(vec3(-sl.x, 1.0, -sl.y));
	vec3 rr = reflect(rd, nrm);
	rr.y = max(rr.y, 0.002);
	vec3 refl = sky_sky(sky_dir_uv(rr), ph);
	// The mirrored land, read where the rippled reflection points.
	vec2 muv = vec2(0.5 + rr.x / rr.z / (aspect * 0.9), SKY_HZ + rr.y / rr.z);
	vec4 m = texture(sky_mirror, muv);
	if (m.a > 0.002) {
		float t = sky_dec_t(texture(sky_depth, muv).ba);
		vec3 k = vec3(1.0);
		if (t > 0.0) {
			vec3 v = sky_view(muv);
			vec3 mp = vec3(0.0, -SKY_CAM, 0.0) + vec3(v.x, -v.y, v.z) * t;
			k = sky_land_light(mp, t, ph, sky_wind(mp.xz, ph));
		}
		refl = refl * (1.0 - m.a) + m.rgb * k;
	}
	// Fresnel: a mirror at a glance far off, clear water underfoot.
	float cos_v = clamp(dot(-rd, nrm), 0.0, 1.0);
	float fres = 0.04 + 0.96 * pow(1.0 - cos_v, 5.0);
	fres = mix(fres, 1.0, 0.25);
	// What's under the surface: deep teal far out, turquoise shallows over
	// pale sand around the shore, with drifting caustic light on the bottom.
	float depth = clamp(-sky_land_base(p.xz), 0.0, 0.05);
	float shallow = 1.0 - smoothstep(0.0, 0.025, depth);
	vec3 deep_col = mix(hz_b.rgb, hz_a.rgb, 0.45) * 0.55;
	vec3 shallow_col = mix(mix(hz_b.rgb, hz_c.rgb, 0.4), mix(vec3(0.6, 0.9, 0.84), accent.rgb, 0.2), 0.45) * 1.1;
	vec3 under = mix(deep_col, shallow_col, shallow);
	vec2 cq = p.xz * 60.0;
	float ca = wall_wave(ph, 37.0, cq.x + wall_wave(ph, 23.0, cq.y * 0.8) * 1.2);
	float cb = wall_wave(ph, -29.0, cq.y * 1.3 + wall_wave(ph, -17.0, cq.x * 0.7) * 1.2);
	under += shallow_col * pow(clamp(1.0 - abs(ca + cb) * 0.5, 0.0, 1.0), 8.0) * 0.25 * shallow * day;
	under *= mix(0.4, 1.0, day);
	vec3 col = mix(under, refl, clamp(fres, 0.0, 1.0));
	// Sun glitter on the tiniest facets, under the sun.
	vec3 sun_v = normalize(mix(sky_light_dir(), normalize(vec3(0.42, 0.42, 1.0)), sky_noon()));
	float spec = pow(clamp(dot(rr, sun_v), 0.0, 1.0), mix(160.0, 420.0, sky_noon()));
	if (spec > 0.001) {
		float glint = smoothstep(0.62, 0.8, sky_noise(p.xz * vec2(260.0, 520.0) + vec2(ph / 6.2831853 * wall_cycles(1.0) * 512.0, 0.0), 512.0));
		spec *= mix(0.2, glint, sky_resolve(sky_lake_px(p.z), 520.0));
	}
	col += mix(hz_glow.rgb, sky_light_col(), 0.5) * spec * mix(1.6, 2.4, day) * (1.0 + 1.5 * sky_gold());
	// A lap of light where the water meets the shore.
	float lap = smoothstep(0.004, 0.0, depth) * (0.6 + 0.4 * wall_wave(ph, 40.0, p.x * 80.0 + p.z * 40.0));
	col += vec3(0.9, 0.97, 1.0) * lap * 0.18 * day;
	return col;
}

// By night: stars and the moon, crisp at full resolution, hidden where
// clouds drift over them.
vec3 sky_night_sky(vec2 uv, vec3 col, float ph) {
	float n = sky_night();
	if (n < 0.01) {
		return col;
	}
	// How clear the sky is here: the cloud pass's colour against bare air.
	float clear = 1.0 - clamp(length(col - sky_air(uv)) * 7.0, 0.0, 1.0);
	float above = smoothstep(0.0, 0.1, SKY_HZ - uv.y);
	vec2 g = uv * vec2(aspect, 1.0) * 240.0;
	vec2 cell = floor(g);
	float h = sky_hash(cell + 3.1);
	if (h > 0.962) {
		vec2 o = vec2(sky_hash(cell + 7.7), sky_hash(cell + 1.9)) - 0.5;
		float d = length(fract(g) - 0.5 - o * 0.6);
		float b = (h - 0.962) / 0.038;
		b = 0.25 + 0.75 * b * b;
		float tw = 0.7 + 0.3 * wall_wave(ph, 500.0 + 900.0 * sky_hash(cell + 5.5), h * 40.0);
		vec3 tint = mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.92, 0.8), sky_hash(cell + 9.3));
		col += tint * smoothstep(0.2, 0.0, d) * b * tw * n * clear * above;
	}
	// The moon: a soft-edged disc with faint seas, and a halo.
	vec2 m = (uv - sky_sun_uv()) * vec2(aspect, 1.0);
	float md = length(m);
	float r = 0.021;
	float disc = smoothstep(r, r * 0.88, md);
	float seas = sky_fbm(m * 120.0 + 4.0, 1e4, 3);
	vec3 mc = vec3(0.93, 0.95, 1.0) * (0.8 + 0.2 * smoothstep(0.35, 0.65, seas));
	col = mix(col, mc, disc * n * mix(0.3, 1.0, clear));
	col += vec3(0.55, 0.65, 0.9) * exp(-md * 30.0) * 0.18 * n * mix(0.5, 1.0, clear);
	return col;
}

// The land as seen with its grass alive, drawn every cloud frame into
// `sky_sway` by sky_sway.gdshader (at `size` pixels, `frag` this pixel).
//
// The camera never moves, so each screen row of ground is a row of blades
// fixed in place, a blade every couple of pixels with its own height,
// stiffness, lean and tint. A blade rises from its row, as tall on screen as
// it really is at that distance, and bends with the wind there: the gust
// rolling across the hill lays it over (stiff blades less), and each one
// flutters at its own pace on top. A pixel looks down the rows below it,
// nearest first, for blades tall enough to reach it, and lays them over the
// bare meadow, each one's edges antialiased.
vec4 sky_sway_pass(vec2 frag, vec2 size, float ph) {
	vec2 px = 1.0 / size;
	vec2 uv = frag * px;
	vec4 own = texture(sky_ground, uv);
	// The nearest grass is about 0.67 away: no blade is taller than this.
	int reach = int(min(ceil(SKY_GRASS_H / 0.6 * size.y), 40.0));
	float own_t = own.a > 0.002 ? sky_dec_t(texture(sky_depth, uv).rg) : -1.0;
	if (own.a < 0.002) {
		// Sky or water: only blades on land just below could reach up here.
		float r = float(reach);
		float near = 0.0;
		for (int i = 1; i <= 4; i++) {
			near = max(near, texture(sky_ground, (frag + vec2(0.0, r * float(i) * 0.25)) * px).a);
		}
		if (near < 0.002) {
			return vec4(0.0);
		}
	} else if (own_t > 0.0) {
		// Rows below are nearer, so their blades stand a little taller.
		float hp = SKY_GRASS_H / (own_t * sky_view(uv).z) * size.y;
		reach = min(reach, int(ceil(hp * 1.6)) + 2);
	}
	float spacing = max(1.8, 2.4 * size.y / 1080.0);
	float day = sky_day();
	vec3 hc = sky_horizon() * 0.97;
	vec3 acc = vec3(0.0);
	float trans = 1.0;
	float y0 = floor(frag.y);
	float ref_t = own_t;
	vec2 ref_uv = uv;
	// Nearest (lowest) rows first: their blades stand in front.
	for (int j = reach; j >= 0; j--) {
		float ry = y0 + float(j);
		vec2 ruv = vec2(frag.x, ry + 0.5) * px;
		if (ruv.y >= 1.0) {
			continue;
		}
		float t = sky_dec_t(texture(sky_depth, ruv).rg);
		if (t <= 0.0) {
			continue;
		}
		if (ref_t <= 0.0) {
			ref_t = t;
			ref_uv = ruv;
		}
		float grow = texture(sky_growth, ruv).r;
		vec3 rd = sky_view(ruv);
		// The tallest blade here, in pixels; far off, blades melt into the
		// meadow's own grain.
		float hp = SKY_GRASS_H * grow / (t * rd.z) * size.y;
		float fade = smoothstep(2.0, 4.5, hp);
		if (fade <= 0.0 || hp < float(j) - 0.5) {
			continue;
		}
		vec3 p = vec3(0.0, SKY_CAM, 0.0) + rd * t;
		float gust = sky_gust(p.xz, ph);
		// The meadow colour at the root, without the air in front of it.
		vec4 g = texture(sky_ground, ruv);
		float hz = 1.0 - exp(-t * 0.18);
		vec3 base = max((g.rgb / max(g.a, 0.01) - hc * hz) / max(1.0 - hz, 0.05), vec3(0.0));
		float ci = floor(frag.x / spacing);
		// Blades lean right with the breeze, so look further left.
		int left = int(min(ceil(hp * 0.75 / spacing) + 1.0, 8.0));
		for (int k = -8; k <= 1; k++) {
			if (k < -left) {
				continue;
			}
			vec2 cell = vec2(ci + float(k), ry);
			float h1 = sky_hash(cell);
			float h2 = sky_hash(cell + 17.31);
			float h3 = sky_hash(cell + 41.07);
			float h4 = sky_hash(cell + 73.9);
			float tall = hp * (0.6 + 0.4 * h3);
			// Bend: the gust lays it over, stiffer blades less, plus its
			// own resting lean and a flutter at its own pace.
			float stiff = 0.5 + 0.5 * h4;
			float flutter = wall_wave(ph, 2200.0 + 2600.0 * h1, h2 * 6.2831853);
			float bend = (0.08 + 0.6 * gust) * stiff + 0.1 * (h2 - 0.5) + (0.03 + 0.07 * gust) * flutter;
			float ht = tall * (1.0 - 0.3 * bend * bend);
			float s = (ry + h4 - frag.y) / ht;
			if (s < 0.0 || s > 1.0) {
				continue;
			}
			float cx = (cell.x + 0.1 + 0.8 * h1) * spacing + tall * bend * s * s;
			float w = max(0.7, tall * 0.15) * (1.0 - 0.75 * s);
			float dx = cx - frag.x;
			float cov = clamp(min(0.5, dx + w * 0.5) - max(-0.5, dx - w * 0.5), 0.0, 1.0);
			cov *= clamp((1.0 - s) * ht, 0.0, 1.0) * fade * 0.96;
			if (cov <= 0.0) {
				continue;
			}
			// Softly darker low down where blades shade each other, lighter
			// tips going a touch yellow-green, kept close in tone so the
			// hill reads as one clean, smooth meadow; a blade laid
			// over by the wind turns its paler side to the light, so gusts
			// show as soft bright waves rolling over the hill.
			vec3 bc = base * mix(0.74, 1.14, pow(s, 0.8)) * (0.94 + 0.12 * h3);
			bc = mix(bc, bc * vec3(1.16, 1.1, 0.7), smoothstep(0.6, 1.0, s) * (0.1 + 0.1 * h2));
			bc *= 1.0 + 0.28 * max(bend - 0.15, 0.0) * s * mix(0.4, 1.0, day);
			acc += mix(bc, hc, hz) * cov * trans;
			trans *= 1.0 - cov;
		}
		if (trans < 0.01) {
			break;
		}
	}
	// The meadow between the blades, darker where they grow thick.
	vec3 ground = own.rgb;
	if (own_t > 0.0) {
		float grow = texture(sky_growth, uv).r;
		float hp = SKY_GRASS_H * grow / (own_t * sky_view(uv).z) * size.y;
		ground *= mix(1.0, 0.76, smoothstep(2.0, 4.5, hp));
	}
	vec4 o = vec4(acc + ground * trans, 1.0 - trans * (1.0 - own.a));
	// Shadows of the clouds overhead.
	if (ref_t > 0.0) {
		vec3 p = vec3(0.0, SKY_CAM, 0.0) + sky_view(ref_uv) * ref_t;
		o.rgb *= sky_land_light(p, ref_t, ph, 0.0);
	}
	return o;
}

vec3 wall_sky(vec2 uv, float ph) {
	vec3 rd = sky_view(uv);
	vec3 col = rd.y >= 0.0 ? sky_night_sky(uv, sky_sky(uv, ph), ph) : sky_lake(uv, rd, ph);
	// The land, its grass swaying, drawn offscreen each cloud frame.
	vec4 land = texture(sky_sway, uv);
	col = col * (1.0 - land.a) + land.rgb;
	return wall_vignette(col, uv);
}
