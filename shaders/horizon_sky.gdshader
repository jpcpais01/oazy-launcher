// Horizon's sky: clear air, high thin cirrus, and by night the stars and the
// moon. Clouds and mountains are drawn over it (see the SkyClouds autoload).
shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/horizon.gdshaderinc"

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = hz_air(uv);
	float e = max(HZ_EYE - uv.y, 0.0);
	// Cirrus: a high, flat sheet in perspective, combed into fine strands.
	vec2 w = vec2((uv.x - 0.5) * hz_aspect, 1.0) / (e + 0.22);
	vec2 q = vec2(w.x * 0.085 - hz_scroll(1.0), w.y * 0.11);
	float body = smoothstep(0.5, 0.95, texture(hz_noise, q * vec2(0.8, 1.0) + 0.1).r);
	float strand = texture(hz_noise, vec2(q.x * 1.3 + q.y * 0.9, q.y * 3.0 - q.x * 0.7)).b;
	float ci = body * smoothstep(0.1, 1.0, strand) * smoothstep(0.1, 0.35, e);
	vec3 ci_col = hz_low * mix(1.0, 0.85, hz_mood.y);
	col = mix(col, ci_col, ci * mix(0.26, 0.12, hz_mood.z));

	float night = hz_mood.z;
	if (night > 0.01) {
		vec2 g = uv * vec2(hz_aspect, 1.0) * 190.0;
		vec2 cell = floor(g);
		float h = hash(cell + 3.1);
		if (h > 0.955) {
			vec2 o = (vec2(hash(cell + 7.7), hash(cell + 1.9)) - 0.5) * 0.7;
			float d = length(fract(g) - 0.5 - o);
			float b = (h - 0.955) / 0.045;
			b = 0.12 + 0.88 * b * b * b;
			float rate = floor(60.0 + 160.0 * hash(cell + 5.5));
			float tw = 0.78 + 0.22 * sin(6.2831853 * (hz_scroll(rate) + h * 9.0));
			vec3 tint = mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.9, 0.76), hash(cell + 9.3));
			col += tint * smoothstep(0.16, 0.0, d) * b * tw * night * smoothstep(0.03, 0.3, e) * (1.0 - ci);
		}
		vec2 m = (uv - hz_sun_uv) * vec2(hz_aspect, 1.0);
		float r = 0.024;
		float md = length(m);
		float seas = texture(hz_noise, m * 7.0 + 0.4).r * 0.6 + texture(hz_noise, m * 13.0).g * 0.4;
		vec3 mc = vec3(0.86, 0.9, 1.0) * mix(0.5, 1.0, smoothstep(0.3, 0.62, seas));
		col = mix(col, mc, smoothstep(r + 0.0009, r - 0.0009, md) * night * hz_orb);
		col += vec3(0.3, 0.42, 0.75) * (exp(-md * 26.0) * 0.16 + exp(-md * 7.0) * 0.07) * night * hz_orb;
	}
	// The low sun itself.
	float gold = hz_mood.y;
	if (gold > 0.01) {
		float sd = length((uv - hz_sun_uv) * vec2(hz_aspect, 1.0));
		col += hz_sun * (smoothstep(0.021, 0.016, sd) * 1.5 + exp(-sd * 34.0) * 0.6) * gold * hz_orb;
	}
	col = hz_srgb(hz_tone(col));
	// A hair of dither: long gradients never band.
	col += (hash(floor(FRAGCOORD.xy)) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
