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

const float SKY_PER = 64.0;      // noise cells before it repeats sideways
const float SKY_FREQ = 4.2;      // cloud noise cells per world unit
const float SKY_HZ = 0.72;       // eye level, as a share of the screen height
const float SKY_SHORE = 0.86;    // where the hill meets the near lake
const vec2 SKY_SUN = vec2(0.84, -0.06);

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
	float lo = 0.5 + 0.06 * smoothstep(1.3, 0.45, w.y) + 0.03 * smoothstep(3.0, 9.0, w.y);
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

vec3 sky_zenith() {
	return mix(wall_base.rgb, wall_a.rgb, 0.18) * vec3(0.88, 0.96, 1.1);
}

vec3 sky_horizon() {
	return mix(mix(wall_c.rgb, wall_a.rgb, 0.25), wall_glow.rgb, 0.5);
}

// How much daylight the palette holds: 1 at noon, ~0 at night.
float sky_day() {
	return smoothstep(0.12, 0.72, dot(wall_c.rgb, vec3(0.299, 0.587, 0.114)));
}

vec3 sky_air(vec2 uv) {
	float e = SKY_HZ - uv.y;
	vec3 col = mix(sky_horizon(), sky_zenith(), pow(clamp(e / SKY_HZ, 0.0, 1.0), 0.55));
	// A pale band right on the horizon, as real air thickens there.
	col = mix(col, sky_horizon() * 1.04, exp(-max(e, 0.0) * 40.0) * 0.35);
	// The sun, just above the top right, warms its corner of the sky.
	vec2 s = (uv - SKY_SUN) * vec2(aspect, 1.0);
	float sd = length(s);
	col = mix(col, wall_glow.rgb, exp(-sd * 2.2) * 0.38);
	col += wall_glow.rgb * exp(-sd * 9.0) * 0.25;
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
const float SKY_THICK = 0.13;
const int SKY_STEPS = 30;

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
	float n1 = 1.0 - abs(sky_noise3(q * 2.0 + vec3(0.0, 3.3, 7.1), SKY_PER * 3.5) * 2.0 - 1.0);
	float n = n0 * 0.5 + n1 * 0.5;
	float d = (n - (1.0 - shape)) / max(shape, 0.06);
	if (detail && d > -0.25 && d < 0.7) {
		// Cauliflower: two finer octaves bite into the edges, turning over
		// a little faster than the cloud drifts.
		vec3 r = q * 4.0 + vec3(sky_drift(ph, 2.0) * 7.0, 0.0, 0.0);
		float m = sky_noise3(r, SKY_PER * 7.0) * 0.62 + sky_noise3(r * 2.0 + 5.1, SKY_PER * 14.0) * 0.38;
		d -= (1.0 - m) * 0.65 * (1.0 - clamp(d, 0.0, 1.0));
	}
	return clamp(d * 3.6, 0.0, 1.0);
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
	float haze = exp(-z0 * 0.085);
	if (haze < 0.08) {
		return vec4(sky_horizon(), 0.0);
	}
	// Far off the layer is crossed at a slant: cap how far we march.
	t1 = min(t1, t0 + 2.5);
	vec2 warp = sky_warp(dir.xz * t0, ph);
	float day = sky_day();
	vec3 sun_col = mix(wall_glow.rgb, vec3(1.0, 0.985, 0.95), 0.5 * day) * mix(0.45, 1.0, day);
	vec3 amb = mix(sky_zenith(), sky_horizon(), 0.55);
	vec3 amb_low = mix(amb * 0.8, vec3(0.6, 0.67, 0.74) * mix(0.2, 1.0, day), 0.6);
	vec3 amb_top = mix(amb, vec3(0.78, 0.85, 0.95) * mix(0.2, 1.0, day), 0.5);
	vec3 sun_dir = normalize(vec3(0.3, 0.85, 0.45));
	// Forward scattering: rims glow when the sun is behind the cloud.
	float mu = dot(dir, sun_dir);
	float g = 0.55;
	float hg = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5) / 12.566;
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
			float od = sky_density(p + sun_dir * 0.012, warp, ph, true) * 1.1;
			for (int k = 1; k <= 3; k++) {
				od += sky_density_lo(p + sun_dir * (0.02 * float(k * k)), warp, ph) * float(k);
			}
			float beer = exp(-od * 0.45);
			float powder = 1.0 - exp(-dens * 3.0 - od * 0.6);
			float hn = clamp((p.y - SKY_BASE) / SKY_THICK, 0.0, 1.0);
			vec3 amb_c = mix(amb_low, amb_top, smoothstep(0.0, 1.0, hn));
			vec3 c = amb_c * 0.6 + sun_col * beer * mix(0.6, 1.0, powder) * phase * 1.0;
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

// Top edge of the green hill (screen y) at screen x.
float sky_hill_y(float x) {
	float y = 0.625 + 0.26 * (x - 0.34) * (x - 0.34);
	float s = smoothstep(0.45, 1.1, x);
	// A gentle second swell on the way down keeps it from looking drawn.
	return y + 0.07 * s * s - 0.008 * exp(-pow((x - 0.72) / 0.07, 2.0));
}

// The crest as drawn: the hill's line plus the finest tips of grass.
float sky_crest_y(float x) {
	float tips = sky_noise(vec2(x * 1900.0, 0.5), 1e6) + 0.6 * sky_noise(vec2(x * 4100.0, 3.5), 1e6);
	return sky_hill_y(x) + 0.0012 - 0.0016 * tips;
}

// Low, hazy hills on the far shore, on the right.
float sky_far_y(float x) {
	return SKY_HZ - 0.012 - 0.024 * exp(-pow((x - 0.82) / 0.11, 2.0)) - 0.006 * sin(x * 23.0 + 1.0) - 0.01 * exp(-pow((x - 0.97) / 0.06, 2.0));
}

vec3 sky_hill(vec2 uv, float ph) {
	float top = sky_hill_y(uv.x);
	float below = max(uv.y - top, 0.0);
	float depth = clamp(below / max(SKY_SHORE - top, 0.01), 0.0, 1.0);
	float day = sky_day();
	// Where on the ground this is: the crest far off, the shore close by.
	float gz = mix(2.2, 0.55, pow(depth, 0.7));
	vec2 g = vec2((uv.x - 0.5) * aspect * gz, gz);
	// A rough surface normal: the crest faces up, the slope below turns
	// toward the viewer, and its sides follow the line of the hill.
	float slope = (sky_hill_y(uv.x + 0.004) - sky_hill_y(uv.x - 0.004)) / 0.008;
	vec3 n = normalize(vec3(-slope * 0.9, 1.0 - depth * 0.75, depth * 0.9 + 0.1));
	// Gentle rolls across the slope bend it a little more.
	float roll = sky_fbm(g * vec2(1.3, 2.6) + vec2(4.0, 1.0), 1e4, 3);
	n = normalize(n + vec3(0.0, (roll - 0.5) * 0.9, (roll - 0.5) * 0.5));
	vec3 sun_l = normalize(vec3(0.5, 0.75, -0.42));
	float lambert = clamp(dot(n, sun_l), 0.0, 1.0);
	// Lush, a little turquoise: yellow-green where the sun lands, deep
	// emerald in shade, with patches where the grass grows longer or drier.
	vec3 sunlit = vec3(0.56, 0.82, 0.24);
	vec3 shade = vec3(0.12, 0.42, 0.2);
	float patch = sky_fbm(g * 5.0 + vec2(11.0, 2.0), 1e4, 3);
	sunlit = mix(sunlit, vec3(0.42, 0.76, 0.2), smoothstep(0.4, 0.65, patch));
	vec3 col = mix(shade, sunlit, smoothstep(0.05, 0.95, lambert));
	col += vec3(0.04, 0.08, 0.06) * (1.0 - depth);
	// Wind: soft bands of sheen running over the grass as gusts pass.
	float gust = 0.5 + 0.5 * wall_wave(ph, 50.0, g.x * 5.0 + g.y * 9.0 + 1.7 * wall_wave(ph, -21.0, g.x * 1.6));
	col *= 1.0 + 0.07 * gust * gust * (0.4 + 0.6 * lambert);
	// Clumps and tufts at a few sizes, finer with distance, so the slope
	// reads as a meadow rather than paint.
	float mott = sky_fbm(g * vec2(16.0, 30.0) + vec2(3.0, 9.0), 1e5, 3);
	col *= 0.86 + 0.28 * mott;
	float tuft = sky_noise(g * vec2(70.0, 140.0), 1e6) * 0.6 + sky_noise(g * vec2(150.0, 320.0) + 5.0, 1e6) * 0.4;
	col *= 0.9 + 0.2 * tuft * (0.4 + 0.6 * depth);
	// Blades: fine vertical streaks, shorter with distance.
	vec2 bp = vec2(uv.x * aspect * 900.0, uv.y * 900.0 / (2.0 + 9.0 * depth));
	float blades = sky_noise(bp, 1e6) * 0.6 + sky_noise(bp * vec2(2.3, 1.7) + 7.0, 1e6) * 0.4;
	col *= 0.92 + 0.16 * blades;
	// Sunlit tips catch the light on the brighter side of each tuft.
	col += vec3(0.1, 0.12, 0.02) * smoothstep(0.62, 0.9, blades * 0.5 + tuft * 0.5) * lambert * day;
	// Cloud shadows sliding over the grass.
	vec2 cs = vec2((uv.x - 0.5) * aspect * 0.7, 0.9 + below * 1.8);
	float shadow = smoothstep(0.0, 1.0, sky_cloud(cs + vec2(-0.3, -0.2), ph, 0));
	col *= 1.0 - 0.16 * shadow * day;
	// Sun through the blades along the crest: a warm, backlit glow.
	col += vec3(0.32, 0.36, 0.08) * exp(-below * 90.0) * (0.35 + 0.65 * lambert) * day;
	// Sky haze over the far crest, then the palette's light.
	col = mix(col, sky_horizon(), 0.2 * exp(-below * 26.0));
	col *= mix(vec3(0.2, 0.24, 0.36), vec3(1.0), day * day * day);
	col = mix(col, col * (wall_c.rgb * 1.5 + 0.3), 0.5 * (1.0 - day * day));
	// Damp, darker grass right at the water.
	col *= 1.0 - 0.22 * smoothstep(0.8, 1.0, depth);
	return col;
}

vec3 sky_far(vec2 uv, float ph) {
	float k = clamp((uv.y - sky_far_y(uv.x)) / 0.03, 0.0, 1.0);
	vec3 land = mix(vec3(0.24, 0.5, 0.42), wall_a.rgb, 0.35) * mix(0.25, 1.0, sky_day());
	vec3 col = mix(sky_horizon(), land, 0.36 + 0.1 * k);
	return mix(col, sky_horizon(), smoothstep(SKY_HZ - 0.02, SKY_HZ, uv.y) * 0.3);
}

// Everything above the water at a screen point.
vec3 sky_scene(vec2 uv, float ph) {
	if (uv.y >= sky_crest_y(uv.x) && uv.y < SKY_SHORE) {
		return sky_hill(uv, ph);
	}
	if (uv.y >= sky_far_y(uv.x)) {
		return sky_far(uv, ph);
	}
	return sky_sky(uv, ph);
}

// The lake's surface at a world point: slope (d/dx, d/dz) of a few long
// swells and many small ripples, each a whole number of cycles an hour.
vec2 sky_waves(vec2 p, float ph, float z) {
	vec2 sl = vec2(0.0);
	// direction (x, z), wavenumber, height
	vec4 wv[6] = {
		vec4(0.25, 1.0, 22.0, 0.012), vec4(-0.6, 0.8, 37.0, 0.006), vec4(0.85, 0.5, 61.0, 0.0035),
		vec4(-0.2, 1.0, 97.0, 0.0022), vec4(0.55, -0.83, 151.0, 0.0013), vec4(-0.9, 0.42, 233.0, 0.0008)};
	float per_hour[6] = {60.0, -75.0, 96.0, -120.0, 150.0, -190.0};
	for (int i = 0; i < 6; i++) {
		vec2 d = normalize(wv[i].xy);
		float k = wv[i].z;
		// Ripples too fine to see at this distance would only shimmer.
		float fade = exp(-z * k * 0.018);
		if (fade < 0.02) {
			continue;
		}
		float n = max(1.0, floor(abs(per_hour[i]) * speed + 0.5)) * sign(per_hour[i]);
		float a = dot(d, p) * k + ph * n + float(i) * 1.7;
		sl += d * k * wv[i].w * cos(a) * fade;
	}
	return sl;
}

vec3 sky_lake(vec2 uv, float ph) {
	float day = sky_day();
	float dy = max(uv.y - SKY_HZ, 0.0015);
	// The lake plane, a little below eye level.
	float z = 0.05 / dy;
	vec2 p = vec2((uv.x - 0.5) * aspect * 0.9 * z, z);
	vec2 sl = sky_waves(p, ph, z);
	vec3 nrm = normalize(vec3(-sl.x, 1.0, -sl.y));
	// How close the water is: 0 at the far edge of either lake (the
	// horizon, or the hill's shore), 1 at the bottom of the screen.
	bool front = uv.y >= SKY_SHORE;
	float near = front ? clamp((uv.y - SKY_SHORE) / (1.0 - SKY_SHORE), 0.0, 1.0)
		: clamp((uv.y - SKY_HZ) / (SKY_SHORE - SKY_HZ), 0.0, 1.0) * 0.4;
	// Reflection: mirror the scene, bent by the wave slopes (more so up
	// close, where each ripple covers more of the screen).
	vec2 bend = vec2(nrm.x, -nrm.z) * (0.06 + 0.25 * dy);
	vec2 m;
	float hy = sky_hill_y(uv.x + bend.x);
	if (front && 2.0 * SKY_SHORE - uv.y + bend.y >= hy) {
		m = vec2(uv.x + bend.x, min(2.0 * SKY_SHORE - uv.y + bend.y, SKY_SHORE - 0.0005));
	} else {
		m = vec2(uv.x + bend.x, min(2.0 * SKY_HZ - uv.y + bend.y, SKY_HZ - 0.001));
		if (m.y >= sky_hill_y(m.x)) {
			m.y = sky_hill_y(m.x) - 0.001;
		}
	}
	vec3 refl = sky_scene(m, ph);
	// Fresnel: a mirror at a glance far off, clear water underfoot.
	float cos_v = clamp(dy * 2.4 + nrm.z * 0.6, 0.0, 1.0);
	float fres = 0.3 + 0.7 * pow(1.0 - cos_v, 2.0);
	// What's under the surface: deep teal far out, turquoise shallows over
	// pale sand up close, with drifting caustic light on the bottom.
	vec3 deep = mix(wall_b.rgb, wall_a.rgb, 0.45) * 0.62;
	vec3 shallow = mix(mix(wall_b.rgb, wall_c.rgb, 0.4), mix(vec3(0.55, 0.88, 0.84), accent.rgb, 0.25), 0.35) * 1.05;
	vec3 under = mix(deep, shallow, smoothstep(0.1, 1.0, near));
	vec2 cq = p * 34.0;
	float ca = wall_wave(ph, 37.0, cq.x + wall_wave(ph, 23.0, cq.y * 0.8) * 1.2);
	float cb = wall_wave(ph, -29.0, cq.y * 1.3 + wall_wave(ph, -17.0, cq.x * 0.7) * 1.2);
	under += shallow * pow(1.0 - abs(ca + cb) * 0.5, 8.0) * 0.18 * smoothstep(0.3, 1.0, near) * day;
	under *= mix(0.4, 1.0, day);
	vec3 col = mix(under, refl * 0.94, clamp(fres, 0.0, 1.0));
	// Wave faces tilted toward the open sky pick up its blue.
	float tilt = clamp(length(sl) * 3.0, 0.0, 1.0);
	col = mix(col, mix(sky_zenith(), sky_horizon(), 0.5), tilt * 0.22 * (1.0 - near * 0.5));
	// Sun glitter where wave faces catch it, mostly under the sun.
	vec3 view = normalize(vec3((uv.x - 0.5) * aspect * 0.9, -dy, 1.0));
	vec3 sun_v = normalize(vec3(0.42, 0.42, 1.0));
	float spec = pow(max(dot(reflect(view, nrm), sun_v), 0.0), 380.0);
	// Only the tiniest facets sparkle, not whole wave faces.
	spec *= smoothstep(0.62, 0.8, sky_noise(p * vec2(260.0, 520.0) + vec2(ph * 40.0, 0.0), 1e6));
	col += wall_glow.rgb * spec * 2.2 * mix(0.3, 1.0, day) * (1.0 - smoothstep(0.1, 0.6, near)) * exp(-pow((uv.x - SKY_SUN.x) * 2.2, 2.0));
	// The hill's shadow and a wet, darker line along the shore.
	if (front) {
		float under_hill = step(sky_hill_y(uv.x), SKY_SHORE);
		col *= 1.0 - 0.16 * exp(-(uv.y - SKY_SHORE) * 140.0) * under_hill;
		// A thin lap of light where the water touches the grass.
		float lap = exp(-pow((uv.y - SKY_SHORE - 0.0025 - 0.0012 * wall_wave(ph, 40.0, uv.x * 90.0)) * 1100.0, 2.0));
		col += sky_horizon() * lap * 0.12 * under_hill;
	}
	return col;
}

vec3 wall_sky(vec2 uv, float ph) {
	float top = sky_crest_y(uv.x);
	vec3 col;
	if (uv.y < SKY_HZ || (uv.y >= top && uv.y < SKY_SHORE)) {
		col = sky_scene(uv, ph);
		// Antialias the hill's crest against what's behind it.
		float px = 1.0 / 1440.0;
		float edge = uv.y - top;
		if (abs(edge) < px && uv.y < SKY_SHORE) {
			vec2 o = vec2(uv.x, edge < 0.0 ? top + px : top - px);
			col = mix(col, sky_scene(o, ph), 0.5 - 0.5 * abs(edge) / px);
		}
	} else {
		col = sky_lake(uv, ph);
	}
	return wall_vignette(col, uv);
}
