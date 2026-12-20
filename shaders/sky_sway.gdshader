// Horizon's grass, alive (see sky_sway_pass in sky.gdshaderinc): the baked
// meadow with its blades bending in the wind and the clouds' shadows over
// it, drawn by the SkyClouds autoload once a cloud frame into `sky_sway`,
// which the wallpaper and every glass panel then just read.
shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/wall.gdshaderinc"

// The whole target, in pixels.
uniform vec2 target_px = vec2(1920.0, 1080.0);

void fragment() {
	COLOR = sky_sway_pass(FRAGCOORD.xy, target_px, TIME * (6.2831853 / 3600.0));
}
