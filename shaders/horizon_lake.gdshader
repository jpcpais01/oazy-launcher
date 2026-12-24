// The lake, as a body of water. Real waves roll through its surface; the sky,
// clouds and island are mirrored in them; and where the eye looks down into
// it, the light is followed under the surface: bent, coloured by the depth,
// gathered by the waves into shafts and a dancing net on the sand.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D sky_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D mirror_tex : filter_linear, repeat_disable; // the island, seen from under the lake
uniform bool ocean = false;
uniform float px = 0.0007;      // one pixel, at distance 1

// The mirror's window: the lowest view slope it holds, and how many.
const float MIRROR_LOW = -0.02;
const float MIRROR_TALL = 0.32;

varying vec2 flat_at;

// Direction (across, ahead), wavelength and height in metres; how many pass
// in a wrap of the clock (long waves run faster, as real ones do).
const int WAVES = 6;
const vec4 WAVE[6] = {vec4(0.35, -0.94, 11.0, 0.040), vec4(-0.42, -0.91, 6.7, 0.024), vec4(0.78, -0.62, 4.3, 0.015),
	vec4(-0.80, -0.60, 2.9, 0.008), vec4(0.12, -0.99, 1.9, 0.005), vec4(0.62, 0.78, 1.25, 0.003)};
const float PASSES[6] = {386.0, 494.0, 617.0, 751.0, 928.0, 1144.0};

// Height, and slope across and ahead. Waves too fine for this distance
// flatten out before they could shimmer.
vec3 waves(vec2 p, float foot) {
	// Swells never march in ranks: their crests wander, and the breeze
	// ruffles some stretches more than others.
	vec2 w = texture(hz_noise, p / 97.0 + vec2(hz_scroll(3.0), 0.0)).rg;
	float ruffle = mix(0.45, 1.25, smoothstep(0.3, 0.7, w.x));
	vec3 s = vec3(0.0);
	for (int i = 0; i < WAVES; i++) {
		float k = 6.2831853 / WAVE[i].z;
		float a = dot(WAVE[i].xy, p) * k - 6.2831853 * hz_scroll(PASSES[i]) + (w.y - 0.5) * 9.0;
		float amp = WAVE[i].w * ruffle * (1.0 - smoothstep(0.15, 0.5, foot / WAVE[i].z));
		// Sharper crests over long, round troughs.
		float c = sin(a);
		s += vec3(c + 0.22 * (c * c - 0.5) * 2.0, WAVE[i].xy * k * cos(a) * (1.0 + 0.88 * c)) * amp;
	}
	return s;
}

void vertex() {
	// Rows spaced evenly down the screen, from just below it to the horizon.
	float down = mix(0.31, 0.0004, UV.y);
	float d = HZ_CAM / down;
	flat_at = vec2((UV.x - 0.5) * (hz_aspect * HZ_K + 0.12) * d, d);
	float h = waves(flat_at, px * d * d / HZ_CAM).x;
	// It lies still where it meets the land.
	if (!ocean) {
		h *= smoothstep(0.0, 1.2, -hz_hill(flat_at));
	}
	VERTEX = (VIEW_MATRIX * vec4(flat_at.x, h, -d, 1.0)).xyz;
}

// Fine ripples: slope across and ahead from a sheet of noise.
vec2 ripple(vec2 p, float size, vec2 tiles, float foot) {
	float fade = 1.0 - smoothstep(0.02, 0.10, foot / size);
	vec2 q = p / size + vec2(hz_scroll(tiles.x), hz_scroll(tiles.y));
	float e = 0.006;
	float h = texture(hz_noise, q).a;
	return vec2(texture(hz_noise, q + vec2(e, 0.0)).a - h, texture(hz_noise, q + vec2(0.0, e)).a - h) * fade;
}

// Sunlight gathered by the waves overhead: bright threads, dark between.
float net(vec2 q) {
	float a = texture(hz_noise, q / 15.0 + vec2(hz_scroll(37.0), hz_scroll(23.0))).a;
	float b = texture(hz_noise, q.yx / 18.0 - vec2(hz_scroll(29.0), hz_scroll(41.0))).a;
	float t = 1.0 - smoothstep(0.0, 0.16, abs(a - b));
	return t * t;
}

void fragment() {
	vec2 p = flat_at;
	float d = p.y;
	float foot = px * d * d / HZ_CAM; // one pixel on the water, front to back
	float depth = ocean ? 100.0 : max(-hz_hill(p), 0.0);
	float open = smoothstep(0.0, 1.2, depth);
	vec3 wave = waves(p, foot);
	vec2 slope = wave.yz * open;
	slope += (ripple(p, 7.0, vec2(-61.0, 47.0), foot) + ripple(p.yx + 3.7, 4.3, vec2(83.0, 71.0), foot).yx) * mix(0.12, 0.28, open);
	vec3 n = normalize(vec3(-slope.x, 1.0, slope.y));
	vec3 view = normalize(vec3(p.x, -HZ_CAM, -d));
	float facing = clamp(dot(-view, n), 0.0, 1.0);
	float g = 1.0 - facing;
	float fres = clamp(0.02 + 0.98 * g * g * g * g * g, 0.0, 1.0);
	float shade = hz_cloud_shade(p);

	// The mirror. Ripples too small to draw still blur it, more up and down
	// than across, so a few looks are spread along the ripple.
	vec3 r = reflect(view, n);
	float ahead = max(-r.z, 0.05);
	vec2 to = vec2(r.x, max(r.y, 0.004)) / ahead;
	vec2 calm = vec2(p.x, HZ_CAM) / d;
	// The island is near, so its image shifts less than the sky's.
	vec2 land = mix(to, calm, clamp(d / 50.0, 0.0, 1.0));
	// Tilt never shows a gap between the land and its image.
	land.y = max(land.y, min(calm.y, 0.08));
	float blur = 0.026 + 0.04 * smoothstep(0.0, 0.5, foot);
	vec3 refl = vec3(0.0);
	float total = 0.0;
	float hidden = 0.0;
	for (int i = 0; i < 7; i++) {
		float k = (float(i) - 3.0) / 3.0;
		float wt = exp(-k * k * 1.6);
		float up = max(to.y + k * blur, 0.004);
		vec2 uv = vec2(0.5 + to.x / (hz_aspect * HZ_K), HZ_EYE - up / HZ_K);
		vec3 c = hz_linear(textureLod(sky_tex, clamp(uv, vec2(0.002), vec2(0.998)), 1.0).rgb);
		vec2 muv = vec2(0.5 + (land.x + k * 0.016) / (hz_aspect * HZ_K), 1.0 - (max(land.y + k * blur * 0.35, 0.078) - MIRROR_LOW) / MIRROR_TALL);
		if (!ocean && d < 60.0) {
			vec4 m = texture(mirror_tex, clamp(muv, vec2(0.002), vec2(0.998)));
			hidden += m.a * wt;
			c = mix(c, hz_linear(m.rgb / max(m.a, 0.01)), m.a);
		}
		refl += c * wt;
		total += wt;
	}
	refl /= total;
	hidden /= total;

	// Into the water: the ray bends down and is followed to the bed, taking
	// up light scattered on the way. Red goes first, then the rest.
	vec3 bent = refract(view, n, 0.752);
	float fall = max(-bent.y, 0.3);
	float path = min(depth / fall, 14.0);
	// A low sun, or the moon, mostly glances off the top.
	float enters = 1.0 - 0.5 * hz_mood.y - 0.4 * hz_mood.z;
	vec3 light = hz_sun * shade + hz_amb * 0.9;
	vec2 sun_lean = hz_sun_dir.xz / max(hz_sun_dir.y, 0.45) * 0.6;
	const vec3 TAKES = vec3(0.46, 0.105, 0.070);
	float beams = 0.55 * hz_mood.x + 0.4 * hz_mood.y + 0.12 * hz_mood.z;
	vec3 body = vec3(0.0);
	float sharp = 1.0 - smoothstep(0.08, 0.5, foot);
	for (int i = 0; i < 7; i++) {
		float t = (float(i) + 0.5) / 7.0 * path;
		float z = t * fall;
		vec2 at = p + vec2(bent.x, -bent.z) * t;
		float shaft = net((at + vec2(sun_lean.x, -sun_lean.y) * z) * 0.8);
		body += (hz_sun * enters * shade * mix(1.0, 0.38 + 2.9 * shaft, sharp * beams) + hz_amb * 0.9) * exp(-TAKES * (t + z * 0.9));
	}
	body *= vec3(0.006, 0.050, 0.068) * path / 7.0;
	vec3 under = body;
	if (!ocean) {
		vec2 bed_at = p + vec2(bent.x, -bent.z) * path;
		float bed_z = path * fall;
		float ribs = texture(hz_noise, bed_at / vec2(17.0, 9.0) + (texture(hz_noise, bed_at / 31.0).rg - 0.5) * 0.25).a;
		vec3 bed = hz_sand(bed_at, 0.0) * 1.35 * (0.82 + 0.36 * ribs);
		float threads = net(bed_at + vec2(sun_lean.x, -sun_lean.y) * bed_z);
		bed *= hz_sun * enters * shade * (0.55 + 1.35 * threads * sharp * (1.0 - 0.8 * hz_mood.z)) + hz_amb * 0.9;
		under += bed * exp(-TAKES * (path + bed_z * 0.9));
	}
	// Low light shines through the thin tops of the waves.
	float crest = smoothstep(0.02, 0.14, wave.x) * open * sharp;
	under += vec3(0.02, 0.20, 0.19) * light * crest * (0.35 + 0.5 * hz_mood.y);
	under = hz_moonlit(under, 0.55);

	vec3 col = mix(under, refl, fres);

	if (!ocean) {
		// Lace along the beach, washing in and out.
		float wob = texture(hz_noise, p / 23.0).g * 3.0;
		float lap = 0.5 + 0.5 * sin(6.2831853 * (hz_scroll(150.0) + wob) + depth * 9.0);
		float lace = texture(hz_noise, p / 5.0 + hz_scroll(17.0)).g;
		float foam = exp(-depth * 7.0) * (0.35 + 0.65 * lap * lap) * smoothstep(0.25, 0.7, lace + 0.25 * lap);
		col = mix(col, vec3(0.80, 0.86, 0.88) * light * 0.75, clamp(foam, 0.0, 0.85));
	}

	// The sun or moon broken up on the waves: true glints where a facet
	// throws it at the eye, an even shimmer where facets are too fine.
	vec2 aim = (hz_sun_uv - vec2(0.5, HZ_EYE)) * vec2(hz_aspect * HZ_K, -HZ_K);
	float side = to.x - aim.x;
	float across = exp(-hz_sq(side / (0.05 + 0.30 * HZ_CAM / d)));
	vec2 fine = ripple(p + 1.3, 2.3, vec2(-131.0, 157.0), foot) + ripple(p.yx, 1.7, vec2(171.0, -113.0), foot);
	float facet = smoothstep(0.03, 0.13, slope.y + fine.y * 0.9 + fine.x * 0.5);
	facet = mix(facet, 0.22, smoothstep(0.03, 0.2, foot));
	float low = hz_mood.y + 0.9 * hz_mood.z;
	// The rendered sky already accounts for clouds crossing the sun or moon.
	float visibility = 1.0;
	if (!hz_clear && low > 0.0) {
		float disc = textureLod(sky_tex, hz_sun_uv, 0.0).b;
		visibility = mix(0.15, 1.0, smoothstep(0.67, 0.93, disc));
	}
	col += hz_sun * hz_orb * visibility * across * facet * low * 1.3 * open * (1.0 - hidden);
	float spark = smoothstep(0.15, 0.30, slope.y + fine.y * 1.2 + fine.x) * exp(-hz_sq(side / 0.6));
	col += hz_sun * spark * 0.8 * hz_mood.x * shade * open;

	col = hz_tone(col);
	// Match the actual sky colour, including the sunward glow at the horizon.
	if (d > 100.0) {
		vec2 horizon_uv = vec2(SCREEN_UV.x, HZ_EYE);
		vec3 haze = hz_linear(textureLod(sky_tex, horizon_uv, 0.0).rgb);
		col = mix(col, haze, 1.0 - exp(-(d - 100.0) * 0.0015));
	}
	// The very edge is a wet sheen over sand, not a cut.
	ALPHA = smoothstep(0.0, 0.05, depth + 0.012);
	ALBEDO = hz_srgb(col);
}
