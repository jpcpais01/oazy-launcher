// Horizon's clouds (see sky.gdshaderinc), rendered by the SkyClouds autoload into
// a small texture that the wallpaper and glass read as `sky_clouds`.
shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/wall.gdshaderinc"

void fragment() {
	vec2 px = floor(FRAGCOORD.xy);
	// A fresh jitter every frame would shimmer; a fixed one reads as grain,
	// which the upscale softens away.
	float jit = sky_hash(px + 0.5);
	COLOR = sky_cloud_pass(UV, TIME * (6.2831853 / 3600.0), jit);
}
