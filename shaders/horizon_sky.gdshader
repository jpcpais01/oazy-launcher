// Horizon's sky: clear air, and by night the stars and the
// moon. The clouds are drawn over it (see the SkyClouds autoload).
shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D cirrus : filter_linear_mipmap, repeat_enable;
uniform float span = 3.2;
uniform float phase = 0.5;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = hz_air(uv);
	float e = max(HZ_EYE - uv.y, 0.0);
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
			col += tint * smoothstep(0.16, 0.0, d) * b * tw * night * smoothstep(0.03, 0.3, e);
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
	// Ice crystals stay sunlit high above the lower clouds. Dissolve
	// them into the haze before their texture reaches the horizon.
	float v = clamp(uv.y / HZ_EYE, 2.0 * fwidth(uv.y), 1.0);
	float ice = texture(cirrus, vec2((uv.x - 0.5) * min(hz_aspect / span, 1.0) + phase, v)).r;
	vec3 veil = hz_sun * (0.65 - 0.23 * night) + hz_amb * 0.55;
	col = mix(col, veil, ice * smoothstep(0.10, 0.54, e) * (0.235 - 0.11 * night));
	col = hz_srgb(hz_tone(col));
	// A hair of dither: long gradients never band.
	col += (hash(floor(FRAGCOORD.xy)) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
