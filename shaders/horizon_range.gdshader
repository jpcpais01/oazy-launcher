// The mountains and hills across the lake, eroded and shadowed offline (see
// tools/horizon/range.cpp) and lit here by the hour, with the air between.
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 l = texture(light_tex, UV);
	vec3 col = c.rgb * c.rgb * (hz_sun * mix(l.g * 1.3, l.r, hz_mood.x) * 1.1 + hz_amb * l.b);
	float km = l.a * 23.0;
	float up = 1.0 - UV.y;
	// Blue air with distance, and a soft mist pooling along the valley.
	float haze = 1.0 - exp(-km * 0.06);
	float mist = exp(-up * 9.0) * smoothstep(3.0, 11.0, km) * mix(0.6, 0.45, hz_mood.x);
	vec3 air = mix(hz_low, hz_mid, mix(0.4, 0.72, hz_mood.y));
	col = mix(col, air, haze);
	col = mix(col, hz_low, mist);
	COLOR = vec4(hz_srgb(hz_tone(col)), c.a);
}
