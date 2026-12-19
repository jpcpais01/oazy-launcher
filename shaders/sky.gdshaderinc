// Wallpaper style 9, Horizon: a clean, deep sky with soft, sunlit clouds
// drifting past over a green hill and a still lake that mirrors them.
// A nod to the old rolling-hill desktop, in Oazy's palette and light.
//
// Included by wall.gdshaderinc. The clouds lie on a plane above the viewer,
// seen in perspective, so they shrink and crowd toward the horizon like real
// ones. Their noise repeats every SKY_PER cells across, and they travel a whole
// number of repeats an hour, so Godot's hourly TIME wrap never shows.

const float SKY_PER = 64.0;      // noise cells before it repeats sideways
const float SKY_FREQ = 4.2;     // noise cells per world unit
const float SKY_HZ = 0.72;       // eye level, as a share of the screen height
const float SKY_SHORE = 0.86;    // where the hill meets the lake

float sky_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Value noise that repeats every `per` cells along x.
float sky_noise(vec2 p, float per) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float x0 = mod(i.x, per);
	float x1 = mod(i.x + 1.0, per);
	float a = sky_hash(vec2(x0, i.y));
	float b = sky_hash(vec2(x1, i.y));
	float c = sky_hash(vec2(x0, i.y + 1.0));
	float d = sky_hash(vec2(x1, i.y + 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float sky_fbm(vec2 p, float per, int octaves) {
	float s = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < octaves; i++) {
		s += amp * sky_noise(p, per);
		norm += amp;
		// Doubling keeps the repeat whole; the shift hides the grid.
		p = p * 2.0 + vec2(0.0, 17.31);
		per *= 2.0;
		amp *= 0.5;
	}
	return s / norm;
}

// Puffy noise: soft creases between rounded swells.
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

// The cloud cover at world point w (x across, z away): how tall the cloud
// stands there, 0 (clear sky) to 1 (top of the layer). `fine` is how many
// octaves of small billows to add; light tests use fewer.
float sky_cover(vec2 w, vec2 warp, float ph, int fine) {
	vec2 q = w * SKY_FREQ + vec2(sky_drift(ph, 1.0), 0.0) + warp;
	// Fewer clouds right overhead keep the top of the sky clean and deep.
	float lo = 0.6 + 0.07 * smoothstep(1.3, 0.45, w.y);
	// The first octave alone can rule out most clear sky cheaply.
	float n = sky_noise(q, SKY_PER);
	if (n * 0.5714 + 0.4286 + (fine > 0 ? 0.135 : 0.0) < lo) {
		return 0.0;
	}
	float d = (n * 0.5 + sky_noise(q * 2.0 + vec2(0.0, 17.31), SKY_PER * 2.0) * 0.25
		+ sky_noise(q * 4.0 + vec2(0.0, 51.93), SKY_PER * 4.0) * 0.125) / 0.875;
	if (fine > 0) {
		// Billows, drifting a little faster than the clouds so their shapes
		// keep turning over as they pass.
		vec2 r = q * 2.0 + vec2(sky_drift(ph, 1.0) * 2.0, 31.7);
		d += (sky_billow(r, SKY_PER * 2.0, fine) - 0.55) * 0.3;
	}
	return smoothstep(lo, lo + 0.28, d);
}

vec2 sky_warp(vec2 w, float ph) {
	// Travels with the clouds, so their shapes hold as they pass.
	vec2 q = w * SKY_FREQ * 0.5 + vec2(sky_drift(ph, 1.0) * 0.5, 0.0);
	return (vec2(sky_fbm(q + vec2(0.0, 3.7), SKY_PER * 0.5, 2), sky_fbm(q + vec2(5.0, 9.1), SKY_PER * 0.5, 2)) - 0.5) * 0.7;
}

// For the hill's cloud shadows: is there cloud above this point?
float sky_cloud(vec2 w, float ph, int fine) {
	return sky_cover(w, sky_warp(w, ph), ph, fine);
}

vec3 sky_zenith() {
	return mix(wall_base.rgb, wall_a.rgb, 0.18) * vec3(0.9, 0.96, 1.08);
}

vec3 sky_horizon() {
	return mix(mix(wall_c.rgb, wall_a.rgb, 0.25), wall_glow.rgb, 0.5);
}

// How much daylight the palette holds: 1 at noon, ~0 at night.
float sky_day() {
	return smoothstep(0.12, 0.72, dot(wall_c.rgb, vec3(0.299, 0.587, 0.114)));
}

const vec2 SKY_SUN = vec2(0.84, -0.06);

vec3 sky_air(vec2 uv) {
	float e = SKY_HZ - uv.y;
	vec3 col = mix(sky_horizon(), sky_zenith(), pow(clamp(e / SKY_HZ, 0.0, 1.0), 0.55));
	// The sun, just above the top right, warms its corner of the sky.
	vec2 s = (uv - SKY_SUN) * vec2(aspect, 1.0);
	float sd = length(s);
	col = mix(col, wall_glow.rgb, exp(-sd * 2.2) * 0.38);
	col += wall_glow.rgb * exp(-sd * 9.0) * 0.25;
	return col;
}

// The sky at a screen point above eye level, clouds and all.
//
// The clouds fill a layer above the viewer: at each spot the cloud stands
// as tall as the cover there, with a soft, flat base, like fair-weather
// cumulus. A short march up through the layer gathers their light the way
// fog does (Beer's law): grey-white bellies overhead, sunlit sides and
// crowns toward the horizon, thin glowing edges.
const float SKY_BASE = 0.3;
const float SKY_THICK = 0.075;
const int SKY_STEPS = 14;

// How tall the cloud stands at w, in layer heights (0 base, 1 top).
float sky_top(vec2 w, vec2 warp, float ph, int fine) {
	return pow(sky_cover(w, warp, ph, fine), 0.7) * 1.1 - 0.06;
}

vec3 sky_sky(vec2 uv, float ph) {
	vec3 col = sky_air(uv);
	float e = max(SKY_HZ - uv.y, 0.004);
	float sx = (uv.x - 0.5) * aspect * 0.9;
	float z0 = SKY_BASE / e;
	float haze = exp(-z0 * 0.085);
	if (haze < 0.08) {
		return col;
	}
	int fine = z0 < 2.0 ? 3 : (z0 < 5.0 ? 2 : (z0 < 10.0 ? 1 : 0));
	vec2 warp = sky_warp(vec2(sx, 1.0) * z0, ph);
	float day = sky_day();
	vec3 sun_col = mix(wall_glow.rgb, vec3(1.0), 0.4 * day) * mix(0.42, 1.0, day);
	vec3 amb = mix(sky_zenith(), sky_horizon(), 0.6);
	vec3 belly_col = mix(amb * 0.85, vec3(0.66, 0.72, 0.82) * mix(0.2, 1.0, day), 0.6);
	vec2 sun_dir = normalize(vec2(0.4, 0.92));
	vec2 sv = (uv - SKY_SUN) * vec2(aspect, 1.0);
	float near_sun = exp(-length(sv) * 2.4);
	// World length of one step along the ray.
	// Eco mode takes fewer, longer steps.
	int steps = speed < 0.5 ? 9 : SKY_STEPS;
	float dl = SKY_THICK / float(steps) / e * length(vec3(sx, 1.0, e));
	// Each pixel starts its march a little further along than its
	// neighbours, so the slices blend into a fine grain instead of bands.
	vec2 fp = floor(uv * vec2(aspect, 1.0) * 1440.0);
	float jit = sky_hash(fp);
	vec3 acc = vec3(0.0);
	float trans = 1.0;
	for (int i = 0; i < steps; i++) {
		float h = (float(i) + jit) / float(steps);
		vec2 w = vec2(sx, 1.0) * ((SKY_BASE + h * SKY_THICK) / e);
		float top = sky_top(w, warp, ph, fine);
		float dens = smoothstep(-0.04, 0.24, top - h);
		if (dens <= 0.001) {
			continue;
		}
		// Cloud between here and the sun (ahead, a little right, high up).
		float ts = sky_top(w + sun_dir * 0.07, warp, ph, 0);
		float shadow = smoothstep(h - 0.05, h + 0.45, ts);
		float lit = mix(0.3, 1.0, pow(h, 0.8)) * (1.0 - 0.5 * shadow);
		vec3 c_col = mix(belly_col, sun_col * 1.05, lit);
		// Edges thin enough for light to pass glow, most of all near the sun.
		c_col += sun_col * (1.0 - dens) * (0.12 + 0.55 * near_sun);
		float a = 1.0 - exp(-dens * dl * 38.0);
		acc += c_col * a * trans;
		trans *= 1.0 - a;
		if (trans < 0.02) {
			break;
		}
	}
	float cover = 1.0 - trans;
	if (cover <= 0.001) {
		return col;
	}
	vec3 cloud = acc / cover;
	cloud = mix(sky_horizon() * 1.03, cloud, haze);
	return mix(col, cloud, cover * smoothstep(0.08, 0.35, haze));
}

// Top edge of the green hill (screen y) at screen x.
float sky_hill_y(float x) {
	float y = 0.625 + 0.26 * (x - 0.34) * (x - 0.34);
	float s = smoothstep(0.45, 1.1, x);
	// A gentle second swell on the way down keeps it from looking drawn.
	return y + 0.07 * s * s - 0.008 * exp(-pow((x - 0.72) / 0.07, 2.0));
}

// Far shore: low, hazy hills along the horizon on the right.
float sky_far_y(float x) {
	return SKY_HZ - 0.012 - 0.022 * exp(-pow((x - 0.8) / 0.11, 2.0)) - 0.006 * sin(x * 23.0 + 1.0) - 0.01 * exp(-pow((x - 0.97) / 0.06, 2.0));
}

vec3 sky_hill(vec2 uv, float ph) {
	float top = sky_hill_y(uv.x);
	float below = uv.y - top;
	float depth = clamp(below / max(SKY_SHORE - top, 0.01), 0.0, 1.0);
	float day = sky_day();
	// Lush and a little turquoise: sunlit on the crest, deeper lower down.
	vec3 lit = vec3(0.5, 0.78, 0.27);
	vec3 mid = vec3(0.24, 0.6, 0.2);
	vec3 deep = vec3(0.1, 0.4, 0.2);
	vec3 col = mix(lit, mid, smoothstep(0.0, 0.45, depth));
	col = mix(col, deep, smoothstep(0.4, 1.0, depth) * 0.8);
	float x = uv.x * aspect;
	// Broad, soft swells, and grass so fine it's more a sheen than texture,
	// its blades shorter with distance.
	float swell = sky_fbm(vec2(x * 2.4, below * 11.0 + 3.0), 1e4, 2);
	col *= 0.92 + 0.16 * swell;
	float blades = sky_noise(vec2(x * 520.0, uv.y * 140.0 / (0.3 + depth)), 1e6);
	col *= 0.97 + 0.06 * blades;
	// The slope away from the sun (right) falls into shade.
	float slope = (sky_hill_y(uv.x + 0.01) - top) / 0.01;
	col *= 1.0 - 0.16 * smoothstep(0.0, 0.7, slope) * (1.0 - depth * 0.4);
	// Cloud shadows sliding over the grass.
	vec2 g = vec2((uv.x - 0.5) * aspect * 0.7, 0.9 + below * 1.8);
	float shadow = smoothstep(0.0, 0.9, sky_cloud(g + vec2(-0.3, -0.2), ph, 0));
	col *= 1.0 - 0.15 * shadow * day;
	// Sky haze over the far crest, then the palette's light.
	col = mix(col, sky_horizon(), 0.18 * exp(-below * 30.0));
	col *= mix(vec3(0.2, 0.24, 0.36), vec3(1.0), day * day * day);
	col = mix(col, col * (wall_c.rgb * 1.5 + 0.3), 0.5 * (1.0 - day * day));
	// Sunlit rim along the crest.
	col += wall_glow.rgb * exp(-below * 380.0) * 0.07;
	// Damp, darker grass where it meets the water.
	col *= 1.0 - 0.2 * smoothstep(0.75, 1.0, depth);
	return col;
}

vec3 sky_far(vec2 uv, float ph) {
	vec3 col = mix(sky_horizon(), mix(vec3(0.2, 0.45, 0.42), wall_a.rgb, 0.4) * mix(0.25, 1.0, sky_day()), 0.42);
	return mix(col, sky_horizon(), smoothstep(SKY_HZ - 0.02, SKY_HZ, uv.y) * 0.3);
}

// Everything above the water at a screen point.
vec3 sky_scene(vec2 uv, float ph) {
	if (uv.y >= sky_hill_y(uv.x) && uv.y < SKY_SHORE) {
		return sky_hill(uv, ph);
	}
	if (uv.y >= sky_far_y(uv.x)) {
		return sky_far(uv, ph);
	}
	return sky_sky(uv, ph);
}

vec3 wall_sky(vec2 uv, float ph) {
	float top = sky_hill_y(uv.x);
	vec3 col;
	if (uv.y < SKY_HZ || (uv.y >= top && uv.y < SKY_SHORE)) {
		col = sky_scene(uv, ph);
		// Antialias the hill's crest against what's behind it.
		float px = 1.0 / 1440.0;
		float edge = uv.y - top;
		if (abs(edge) < px * 1.5 && uv.y < SKY_SHORE) {
			vec2 o = vec2(uv.x, edge < 0.0 ? top + px : top - px);
			col = mix(col, sky_scene(o, ph), 0.5 - 0.5 * abs(edge) / (px * 1.5));
		}
	} else {
		// The lake: a mirror of the scene, broken by slow ripples that grow
		// toward the viewer; deeper teal shows through up close.
		// How close the water is: 0 at the far edge of either lake (the
		// horizon, or the hill's shore), 1 at the bottom of the screen.
		float near = clamp((uv.y - SKY_HZ) / (1.0 - SKY_HZ), 0.0, 1.0);
		if (uv.y >= SKY_SHORE) {
			near = clamp((uv.y - SKY_SHORE) / (1.0 - SKY_SHORE), 0.0, 1.0);
		}
		float x = uv.x * aspect;
		float rip = wall_wave(ph, 40.0, x * 9.0 / (0.08 + near) + uv.y * 60.0) * 0.6
			+ wall_wave(ph, -31.0, x * 23.0 / (0.1 + near) - uv.y * 140.0) * 0.4;
		float sway = wall_wave(ph, 26.0, uv.y * 220.0 / (0.15 + near) + x * 3.0);
		vec2 off = vec2(sway * 0.005, rip * 0.006) * (0.2 + near);
		vec2 m;
		float shore = SKY_SHORE;
		if (uv.y >= SKY_SHORE && 2.0 * shore - uv.y + off.y >= sky_hill_y(uv.x + off.x)) {
			m = vec2(uv.x + off.x, min(2.0 * shore - uv.y + off.y, shore - 0.0005));
		} else {
			m = vec2(uv.x + off.x, min(2.0 * SKY_HZ - uv.y + off.y, SKY_HZ - 0.001));
			if (m.y >= sky_hill_y(m.x)) {
				m.y = sky_hill_y(m.x) - 0.001;
			}
		}
		vec3 refl = mix(sky_scene(m, ph), sky_zenith(), 0.12);
		float day_w = sky_day();
		// Clear oasis water: turquoise over pale sand where it's shallow.
		vec3 water = mix(mix(wall_b.rgb, wall_a.rgb, 0.4) * 0.75, mix(wall_b.rgb, wall_c.rgb, 0.35) * 1.05, near);
		water *= mix(0.4, 1.0, day_w);
		float fres = mix(0.9, mix(0.75, 0.42, day_w), pow(near, 0.7));
		col = mix(water, refl * 0.9, fres);
		// Long, slow swells: light and shade bands that stretch with distance.
		col *= 0.95 + 0.1 * rip;
		// Wave faces catching the sky, and a wet shadow along the shore.
		col += sky_horizon() * smoothstep(0.55, 1.0, rip * sway) * 0.05 * (0.3 + near);
		float under_hill = step(SKY_SHORE, uv.y) * step(sky_hill_y(uv.x), SKY_SHORE);
		col *= 1.0 - 0.18 * exp(-(uv.y - SKY_SHORE) * 160.0) * under_hill;
		// Sun glitter under the sun's side.
		float glint = pow(max(rip * 0.5 + sway * 0.5, 0.0), 24.0);
		col += wall_glow.rgb * glint * exp(-pow((uv.x - SKY_SUN.x) * 3.0, 2.0)) * 0.35 * sky_day() * (1.0 - near * 0.5);
	}
	return wall_vignette(col, uv);
}
