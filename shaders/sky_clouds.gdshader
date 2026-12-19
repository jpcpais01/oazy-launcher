// Horizon's sky and clouds (see sky.gdshaderinc), rendered by the SkyClouds
// autoload into a small texture that the wallpaper and glass read as
// `sky_clouds`. The march starts at a slightly different depth every frame
// and each frame is blended into the last, so its grain averages away into
// smooth cloud; they drift far too slowly for the blend to smear them.
shader_type canvas_item;
render_mode blend_mix;

#include "res://shaders/wall.gdshaderinc"

// How much of this frame goes in: 1 to start fresh, small to accumulate.
uniform float accum = 1.0;

void fragment() {
	vec2 px = floor(FRAGCOORD.xy);
	float ign = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
	float jit = fract(ign + fract(TIME * 37.0820393));
	vec3 col = sky_air(UV);
	// Sky the hill hides needs no clouds.
	if (texture(sky_ground, UV).a < 0.999) {
		vec4 c = sky_cloud_pass(UV, TIME * (6.2831853 / 3600.0), jit);
		col = mix(col, c.rgb, c.a);
	}
	COLOR = vec4(col, accum);
}
