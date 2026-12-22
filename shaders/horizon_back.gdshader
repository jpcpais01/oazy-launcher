// The finished sky, hung behind the 3D scene.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/horizon.gdshaderinc"

uniform sampler2D sky_tex : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = texture(sky_tex, SCREEN_UV).rgb;
}
