// The lake: clear turquoise shallows over sand along the shore, deepening to
// blue, under a gently rippled mirror of the sky, clouds and mountains.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D sky_tex : filter_linear, repeat_disable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// A sheet of ripples: height around zero, gone before it's too fine to draw.
float sheet(vec2 p, vec2 size, vec2 tiles, float px) {
	float fade = 1.0 - smoothstep(0.12, 0.6, px / (size.y * 0.13));
	return (texture(hz_noise, p / size + vec2(hz_scroll(tiles.x), hz_scroll(tiles.y))).a - 0.5) * fade;
}

void fragment() {
	float d = max(-wpos.z, 1.0);
	vec2 p = vec2(wpos.x, d);
	float down = HZ_CAM / d;                 // slope of the view ray
	float px = d * d / HZ_CAM * HZ_K / 1440.0; // one pixel, front to back
	float r1 = sheet(p, vec2(17.0, 8.0), vec2(-61.0, 74.0), px);
	float r2 = sheet(p + 3.7, vec2(43.0, 19.0), vec2(29.0, 37.0), px);
	float r3 = sheet(p.yx, vec2(9.0, 7.0), vec2(83.0, -47.0), px);
	float breeze = smoothstep(0.42, 0.78, texture(hz_noise, vec2(p.x / 700.0 - hz_scroll(6.0), log(d) * 0.5)).r);
	float depth = max(-hz_hill(p), 0.0);
	float calm = smoothstep(0.0, 1.2, depth);
	float slope = (r1 * 0.5 + r2 * 0.6 + r3 * 0.35) * mix(0.05, 0.12, breeze) * mix(0.35, 1.0, calm);

	// Several looks up and down the reflection stand in for the ripples too
	// small to draw: a smooth, glassy smear instead of stripes.
	float e = down + slope * (0.35 + down * 1.6);
	float x = wpos.x / d + (r2 + r3 * 0.5) * 0.03 * down;
	float spread = 0.005 + 0.085 * down + 0.02 * breeze;
	vec3 refl = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = (float(i) - 3.5) / 5.0;
		float w = exp(-k * k * 1.8);
		// Each look also strays sideways, so peaks don't smear into columns.
		float stray = (fract(float(i) * 0.618) - 0.5) * (0.002 + 0.05 * down);
		vec2 uv = vec2(0.5 + (x + stray) / (hz_aspect * HZ_K), HZ_EYE - max(e + k * spread, 0.0015) / HZ_K);
		refl += hz_linear(texture(sky_tex, clamp(uv, vec2(0.002), vec2(0.998))).rgb) * w;
		total += w;
	}
	refl /= total;
	float c = clamp(down / sqrt(1.0 + down * down) + slope * 0.8, 0.0, 1.0);
	float f = 1.0 - c;
	float fres = clamp(0.04 + 0.96 * f * f * f * f, 0.0, 1.0);

	// Under the surface: sand seen through water that takes the red first,
	// with sunlight netted across it by the ripples.
	vec2 q = p + vec2(r1 + r3, r2) * min(depth, 2.0) * 1.3;
	float shade = hz_cloud_shade(p);
	vec3 light = hz_sun * 0.8 * shade + hz_amb;
	float n1 = texture(hz_noise, q / 11.0 + vec2(hz_scroll(37.0), hz_scroll(23.0))).a;
	float n2 = texture(hz_noise, q / 13.0 - vec2(hz_scroll(29.0), hz_scroll(41.0))).a;
	float net = 1.0 - smoothstep(0.0, 0.11, abs(n1 - n2));
	net *= smoothstep(0.05, 0.5, depth) * (1.0 - smoothstep(1.2, 4.0, depth)) * (1.0 - smoothstep(0.1, 0.45, px));
	vec3 bed = hz_sand(q, 0.10) * 1.1 * (light + hz_sun * net * 0.42 * shade * hz_mood.x);
	// The way down to it is slanted, and longer the flatter the look.
	float through = depth * 1.9;
	vec3 clear = exp(-through * vec3(0.55, 0.05, 0.06));
	vec3 body = mix(vec3(0.03, 0.47, 0.50), vec3(0.008, 0.13, 0.26), smoothstep(0.8, 9.0, depth)) * light;
	vec3 col = mix(body, bed * clear, exp(-through * 0.34));
	col = mix(hz_moonlit(col, 0.6), refl, fres * calm);

	// Small waves lapping in: a thin, broken line of foam that comes and goes.
	float wob = texture(hz_noise, p / 14.0).g * 2.4;
	float lap = sin(6.2831853 * (hz_scroll(170.0) + wob) + depth * 13.0);
	float foam = smoothstep(0.75, 1.0, lap) * exp(-depth * 6.5) * 0.6 + exp(-depth * 22.0) * 0.6;
	foam *= smoothstep(0.2, 0.7, texture(hz_noise, p / 4.7 + hz_scroll(21.0)).g + 0.12);
	col = mix(col, vec3(0.86, 0.92, 0.93) * light * 0.72, clamp(foam, 0.0, 0.8) * smoothstep(0.0, 0.012, depth));

	// The low sun's (or moon's) path across the water.
	float side = x - (hz_sun_uv.x - 0.5) * hz_aspect * HZ_K;
	float path = exp(-hz_sq(side / (0.04 + down * 0.45)));
	float r4 = sheet(p + 9.1, vec2(3.1, 1.5), vec2(-131.0, 97.0), px);
	float r5 = sheet(p.yx * 1.3, vec2(1.9, 2.3), vec2(151.0, 109.0), px);
	float glint = smoothstep(0.02, 0.42, r4 * 0.8 + r5 * 0.8 + (r1 + r2) * 0.45);
	// Seen from above, close by, fewer facets catch it.
	glint *= mix(1.0, 0.35, smoothstep(0.18, 0.5, down));
	// Where facets are too fine to draw they blend into an even shimmer.
	glint = mix(glint, 0.3, smoothstep(0.15, 0.5, px));
	col += hz_sun * path * hz_orb * glint * (0.6 * hz_mood.y + 0.9 * hz_mood.z) * calm;
	// By day, a scatter of sparkles.
	col += hz_sun * smoothstep(0.36, 0.5, r4 + r5 * 0.9 + r2 * 0.4) * 0.15 * hz_mood.x * calm * shade;
	ALBEDO = hz_srgb(hz_tone(col));
}
