// Horizon's land (see sky.gdshaderinc), baked by the SkyClouds autoload a
// strip at a time into the `sky_ground`, `sky_mirror`, `sky_depth` and `sky_growth`
// textures, whenever the light changes. The camera never moves, so none of
// this needs to run every frame.
shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/wall.gdshaderinc"

// 0: the bare meadow, 1: its reflection, 2: distances, 3: grass growth.
uniform int mode = 0;
// The whole target, in pixels (the rect drawn may be one strip of it).
uniform vec2 target_px = vec2(1920.0, 1080.0);

void fragment() {
	COLOR = sky_bake(FRAGCOORD.xy / target_px, mode, 1.0 / target_px);
}
