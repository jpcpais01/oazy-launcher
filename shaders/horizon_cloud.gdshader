// One band of clouds: a whole field of them, grown and lit offline (see
// tools/horizon/field.cpp) into a texture that repeats sideways and holds,
// square-rooted: noon sun, low sun, sky light, coverage. Here they're tinted
// by the hour and added up, so the same sky is lit truly at noon, at sunset
// and by the moon.
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D band : filter_linear_mipmap, repeat_enable;
uniform float air = 0.1;        // how much of it stands in front
uniform float span = 3.2;       // the band's width, in screen heights
uniform float phase = 0.0;      // how far it has drifted, in bands

void fragment() {
	// It repeats sideways only: never let the top row bleed into the bottom.
	float edge = 1.0 / float(textureSize(band, 0).y);
	vec4 t = texture(band, vec2((UV.x - 0.5) * hz_aspect / span + phase, clamp(UV.y, edge, 1.0 - edge)));
	vec3 l = t.rgb * t.rgb * 2.0;
	float noon = hz_mood.x;
	vec3 col = hz_sun * (l.r * 0.68 * noon + l.g * (1.0 - noon) * mix(0.62, 1.1, hz_mood.z));
	col += hz_amb * l.b * 0.82;
	col = mix(col, hz_low, air);
	COLOR = vec4(hz_srgb(hz_tone(col)), t.a);
}
