// The baked volume stores the square roots of noon, low sun and skylight
// in RGB, and coverage in alpha. Relight it as the hour changes.
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D band : filter_linear_mipmap, repeat_enable;
uniform float air = 0.1;        // fraction of intervening haze
uniform float span = 3.2;       // width in screen heights
uniform float phase = 0.0;

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * min(hz_aspect / span, 1.0) + phase, UV.y);
	// Let tufts shear slowly in the breeze. Both the panorama and
	// the clock must wrap without a jump.
	vec2 gust = texture(hz_noise, p * vec2(5.0, 0.8) + vec2(hz_scroll(3.0), hz_scroll(2.0))).rg - 0.5;
	p += gust * vec2(0.002, 0.009) * (1.0 - air);
	// Clamp vertically even at the coarser mip levels used by previews.
	float edge = max(1.0 / float(textureSize(band, 0).y), fwidth(UV.y) * 1.5);
	vec4 t = texture(band, vec2(p.x, clamp(p.y, edge, 1.0 - edge)));
	vec3 l = t.rgb * t.rgb * 2.0;

	float noon = hz_mood.x;
	float night = hz_mood.z;
	float height = HZ_EYE - SCREEN_UV.y;
	float haze = air + (1.0 - air) * 0.76 * (1.0 - smoothstep(0.0, 0.19, height));
	float sun_dist = length((SCREEN_UV - hz_sun_uv) * vec2(hz_aspect, 1.0));
	// Forward scattering brightens sun-facing rims and thin edges.
	float glow = hz_orb / (1.0 + 26.0 * sun_dist * sun_dist);
	float direct = mix(l.g * mix(0.64, 0.86, night), l.r * 0.68, noon);
	vec3 col = hz_sun * (direct + glow * (0.26 * direct + 0.55 * (1.0 - t.a)));
	col += hz_amb * l.b * mix(0.70, 0.51, noon);
	// Distant banks share the same atmospheric light as the sky behind them.
	col = mix(col, hz_air(SCREEN_UV), haze);
	COLOR = vec4(hz_srgb(hz_tone(col)), t.a);
}
