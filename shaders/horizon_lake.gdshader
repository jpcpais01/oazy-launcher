// The lake: a near-still mirror of the sky and mountains, its reflection
// drawn out by ripples too fine to see, with breaths of wind roughening it.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D sky_tex : filter_linear, repeat_disable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = max(-wpos.z, 1.0);
	vec2 p = vec2(wpos.x, d);
	float down = HZ_CAM / d;                 // slope of the view ray
	// Ripples, fading as they get finer than a pixel.
	float px = d * d / HZ_CAM * HZ_K / 1440.0;
	float r1 = texture(hz_noise, p / vec2(26.0, 9.0) + vec2(-hz_scroll(90.0), hz_scroll(31.0))).a - 0.5;
	float r2 = texture(hz_noise, p / vec2(61.0, 23.0) + vec2(hz_scroll(37.0), hz_scroll(19.0))).a - 0.5;
	r1 *= 1.0 - smoothstep(0.15, 0.7, px / 1.2);
	r2 *= 1.0 - smoothstep(0.15, 0.7, px / 3.2);
	float breeze = smoothstep(0.45, 0.75, texture(hz_noise, vec2(p.x / 900.0 - hz_scroll(5.0), log(d) * 0.55)).r);
	float slope = (r1 * 0.6 + r2) * mix(0.012, 0.03, breeze);
	float e = down + slope * 2.0;
	float x = wpos.x / d + r2 * 0.01;
	// Several looks up and down the reflection stand in for the ripples too
	// small to draw: a smooth, glassy smear instead of stripes.
	float spread = 0.006 + 0.10 * down + 0.03 * breeze;
	vec3 refl = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = (float(i) - 3.0) / 5.0;
		float w = exp(-k * k * 1.6);
		vec2 uv = vec2(0.5 + x / (hz_aspect * HZ_K), HZ_EYE - max(e + k * spread, 0.0015) / HZ_K);
		refl += hz_linear(texture(sky_tex, clamp(uv, vec2(0.002), vec2(0.998))).rgb) * w;
		total += w;
	}
	refl /= total;
	float c = down / sqrt(1.0 + down * down);
	float f = clamp(1.0 - c, 0.0, 1.0);
	float fres = 0.02 + 0.98 * f * f * f * f * f;
	fres = clamp(fres * 1.05 - breeze * 0.12, 0.0, 1.0);
	vec3 deep = vec3(0.012, 0.12, 0.17) * (hz_sun * 0.55 + hz_amb);
	vec3 col = mix(deep, refl, fres);
	// The low sun's path across the water.
	float side = (x - (hz_sun_uv.x - 0.5) * hz_aspect * HZ_K);
	float path = exp(-hz_sq(side / (0.035 + down * 0.35)));
	float glint = smoothstep(0.02, 0.2, r1 + r2 + 0.06);
	col += hz_sun * path * mix(0.22, glint, 0.6) * (0.4 * hz_mood.y + 0.12 * hz_mood.z);
	ALBEDO = hz_srgb(hz_tone(col));
}
