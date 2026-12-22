// One cumulus cloud. Its texture was sculpted and path traced offline (see
// tools/horizon/cloud.cpp) and holds, square-rooted: noon sun, low sun, sky
// light, coverage. Here they're tinted by the hour and added up, so the
// same cloud is lit truly at noon, at sunset and by the moon.
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/horizon.gdshaderinc"

// How much air is in front of it, and a slow shift of its own shape.
uniform float air = 0.1;
uniform float seed = 0.0;

varying vec2 screen;

void vertex() {
	screen = VERTEX;
}

void fragment() {
	vec2 uv = UV;
	// Clouds never hold still: their edges slowly billow as they drift.
	vec2 n1 = texture(hz_noise, uv * vec2(1.6, 0.8) + vec2(seed, -hz_scroll(13.0))).rg - 0.5;
	vec2 n2 = texture(hz_noise, uv * vec2(4.0, 2.0) + vec2(seed * 1.7 + hz_scroll(11.0), -hz_scroll(29.0))).rg - 0.5;
	uv += (n1 * vec2(0.012, 0.022) + n2 * vec2(0.004, 0.008)) * smoothstep(0.0, 0.25, 1.0 - UV.y);
	vec4 t = texture(TEXTURE, uv);
	vec3 l = t.rgb * t.rgb * 2.0;
	float noon = hz_mood.x;
	vec3 col = hz_sun * (l.r * 0.62 * noon + l.g * (1.0 - noon) * mix(0.95, 1.5, hz_mood.z));
	col += hz_amb * l.b * mix(1.05, 0.95, noon);
	col = mix(col, hz_low, air);
	float a = t.a * mix(1.0, 0.75, smoothstep(0.3, 0.8, air));
	COLOR = vec4(hz_srgb(hz_tone(col)), a);
}
