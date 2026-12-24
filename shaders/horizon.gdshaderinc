// Shared by everything in the Horizon scene (see the SkyClouds autoload,
// which sets these): the hour's light, the camera and the shape of the hill.
// Colours are linear light until hz_tone and hz_srgb; ALBEDO wants the latter
// (the Compatibility renderer takes it as sRGB, even unshaded).

uniform bool hz_clear = false;
uniform vec3 hz_zenith;
uniform vec3 hz_mid;
uniform vec3 hz_low;            // the sky right at the horizon
uniform vec3 hz_sun;            // sunlight (or moonlight)
uniform vec3 hz_amb;            // light from the open sky
uniform vec3 hz_mood = vec3(1.0, 0.0, 0.0); // noon, golden hour, night
uniform vec3 hz_sun_dir = vec3(0.42, 0.78, 0.46); // toward it, -z is ahead
uniform vec2 hz_sun_uv = vec2(1.0, 0.0);
uniform float hz_orb = 1.0;       // how present the sun or moon is, 0 as they trade places
uniform float hz_aspect = 1.7778;
uniform float hz_t = 0.0;       // seconds, wraps at HZ_WRAP
// Tiling noise: r soft swells, g finer swells, b long streaks, a ripples.
uniform sampler2D hz_noise : filter_linear_mipmap, repeat_enable;

const float HZ_WRAP = 1024.0;
const float HZ_K = 0.85;        // screen height at distance 1
const float HZ_EYE = 0.70;      // eye level, down the screen
const float HZ_CAM = 3.0;       // eye height above the lake, in metres

// GPUs compute pow(x, y) through log2(x): a negative x gives NaN, which
// draws black. Every base here is squared by hand or clamped first.
float hz_sq(float x) {
	return x * x;
}

// Whole tiles a wrap, so scrolling never jumps.
float hz_scroll(float tiles) {
	return fract(hz_t / HZ_WRAP * tiles);
}

// Leaves colours alone up to a point, then rolls highlights off softly.
vec3 hz_tone(vec3 c) {
	c = max(c, vec3(0.0));
	vec3 over = max(c - 0.6, vec3(0.0));
	return min(c, vec3(0.6)) + 0.4 * (1.0 - exp(-over * 1.7));
}

vec3 hz_srgb(vec3 c) {
	c = clamp(c, vec3(0.0), vec3(1.0));
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0031308)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 hz_linear(vec3 c) {
	c = clamp(c, vec3(0.0), vec3(1.0));
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Approximate the sky dome from the camera ray. Aerosols concentrate
// near the horizon and scatter more strongly toward the light source.
vec3 hz_air(vec2 uv) {
	vec2 slope = vec2(hz_aspect, -1.0) * HZ_K;
	vec2 centre = vec2(0.5, HZ_EYE);
	vec3 ray = normalize(vec3((uv - centre) * slope, 1.0));
	vec3 sun = normalize(vec3((hz_sun_uv - centre) * slope, 1.0));
	float elevation = max(0.0, ray.y);
	float mu = clamp(dot(ray, sun), 0.0, 1.0);
	float low = hz_mood.y;
	float day = hz_mood.x;
	float night = hz_mood.z;
	float haze = exp(-elevation * mix(11.0, 7.5, low));
	vec3 dome = mix(hz_mid, hz_zenith, 1.0 - exp(-elevation * 4.65));
	dome *= 1.0 + day * (0.32 * mu * mu - 0.12);
	// The ochre belt of low sunlight narrows toward the opposite horizon.
	vec3 horizon = mix(hz_low, hz_mid, low * (1.0 - mu) * 0.66);
	vec3 col = mix(dome, horizon, haze);
	float angle = 2.0 * (1.0 - mu);
	float halo = 1.0 / (1.0 + 17.0 * angle);
	vec3 light = mix(hz_sun, hz_low, day);
	col += light * hz_orb * (halo * (0.12 + 0.18 * low) + 0.43 / (1.0 + 380.0 * angle)) * (1.0 - 0.91 * night);
	return col;
}

// The land's height over the lake, in metres; below zero is the lake bed.
// x is across, d ahead. A broad round island across the water: its crest
// left of centre, a long shoulder easing down to a low point on the right.
float hz_hill(vec2 p) {
	vec2 q = p - vec2(-7.0, 67.0);
	q.x /= q.x > 0.0 ? 45.0 : 62.0;
	q.y /= 25.5 - 5.0 * smoothstep(0.1, 1.0, q.x);
	float r = dot(q, q);
	float h = 9.6 * exp(-2.1 * r) - 1.15;
	h += 1.5 * exp(-hz_sq((p.x - 17.0) / 15.0) - hz_sq((p.y - 62.0) / 12.0));
	float up = smoothstep(0.0, 3.0, h);
	h += up * (0.24 * sin(p.x * 0.17 + p.y * 0.11 + 1.0) * sin(p.y * 0.19 - p.x * 0.05) + 0.22 * sin(p.x * 0.37 - p.y * 0.23));
	// The shore wanders a little.
	h += 0.16 * (sin(p.x * 0.31) + 0.6 * sin(p.x * 0.73 + 2.0)) * (1.0 - up);
	// Off the beach the bed falls away, then rises in bars of pale sand.
	return h - 2.9 * smoothstep(1.02, 2.6, r) + 1.5 * smoothstep(1.2, 2.2, r) * sin(p.x * 0.13 + p.y * 0.21) * sin(p.y * 0.16 - p.x * 0.07 + 0.8);
}

vec3 hz_hill_normal(vec2 p) {
	float e = 0.35;
	return normalize(vec3(hz_hill(p - vec2(e, 0.0)) - hz_hill(p + vec2(e, 0.0)), 2.0 * e,
		hz_hill(p + vec2(0.0, e)) - hz_hill(p - vec2(0.0, e))));
}

// Wind at a point on the hill, 0 calm to 1: broad gusts rolling left to
// right with smaller puffs inside them.
float hz_gust(vec2 p) {
	float a = textureLod(hz_noise, vec2(p.x / 58.0 - hz_scroll(74.0), p.y / 74.0 + p.x / 190.0), 0.0).r;
	float b = textureLod(hz_noise, vec2(p.x / 21.0 - hz_scroll(236.0), p.y / 27.0), 0.0).g;
	return smoothstep(0.3, 0.8, a * 0.72 + b * 0.28);
}

// Soft shadows of clouds passing over the hill, 1 in full sun.
float hz_cloud_shade(vec2 p) {
	if (hz_clear) return 1.0;
	float c = textureLod(hz_noise, vec2(p.x / 210.0 - hz_scroll(9.0), p.y / 230.0 + 0.37), 0.0).r;
	return 1.0 - 0.55 * smoothstep(0.52, 0.72, c) * (1.0 - hz_mood.z);
}

// The meadow's own colour at a point: fresh and even, in broad soft drifts.
vec3 hz_meadow(vec2 p) {
	float a = textureLod(hz_noise, p / vec2(46.0, 60.0) + 0.2, 0.0).r;
	float b = textureLod(hz_noise, p / vec2(17.0, 25.0) + 0.6, 0.0).g;
	vec3 c = mix(vec3(0.052, 0.165, 0.018), vec3(0.108, 0.245, 0.022), smoothstep(0.25, 0.75, a));
	return mix(c, vec3(0.165, 0.25, 0.035), smoothstep(0.5, 0.85, b) * 0.35);
}

// Under the moon, eyes lose most colour and see what's left as blue.
vec3 hz_moonlit(vec3 c, float amount) {
	float lum = dot(c, vec3(0.25, 0.65, 0.1));
	return mix(c, lum * vec3(0.42, 0.78, 1.12), amount * hz_mood.z);
}

// Light on grass standing on ground facing n: `open` is how much sky and
// sun reaches it (0 deep at the roots, 1 at the tips).
vec3 hz_grass_light(vec3 col, vec3 n, vec3 view, float shade, float open) {
	float l = clamp((dot(n, hz_sun_dir) + 0.25) / 1.25, 0.0, 1.0);
	// Sunlight coming through the blades when looking toward it.
	float through = hz_sq(clamp(dot(view, hz_sun_dir) * 0.5 + 0.5, 0.0, 1.0));
	vec3 lit = hz_sun * shade * (l * 0.95 * open + vec3(1.0, 0.95, 0.35) * through * 0.75 * open * open);
	vec3 c = col * (lit + hz_amb * (0.35 + 0.65 * open));
	return hz_moonlit(c, 0.72);
}

// Sand, darker and cooler where the water has wetted it.
vec3 hz_sand(vec2 p, float h) {
	float g = textureLod(hz_noise, p / 3.1, 0.0).g;
	vec3 dry = vec3(0.62, 0.50, 0.33) * (0.9 + 0.2 * g);
	return dry * mix(vec3(0.68, 0.67, 0.66), vec3(1.0), smoothstep(0.02, 0.22, h));
}

// How well grass grows at height h: none on the beach.
float hz_grows(vec2 p, float h) {
	return smoothstep(0.22, 0.6, h + (textureLod(hz_noise, p / 17.0, 0.0).r - 0.5) * 0.7);
}

vec3 hz_haze(vec3 col, float dist) {
	return mix(col, hz_low, 1.0 - exp(-dist * 0.0011));
}
