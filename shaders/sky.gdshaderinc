// Horizon and Ocean share the moving sky. Separate frames let both
// settings cards and the desktop crossfade show the correct water.
global uniform sampler2D ocean_frame : filter_linear, repeat_disable;
global uniform sampler2D sky_frame : filter_linear, repeat_disable;

vec3 wall_sky(vec2 uv, bool ocean) {
	vec2 at = clamp(uv, vec2(0.0), vec2(1.0));
	vec3 col = ocean ? texture(ocean_frame, at).rgb : texture(sky_frame, at).rgb;
	// A soft, wide shade behind the clock and date keeps white type legible
	// when a bright cloud drifts past.
	vec2 sc = (uv - vec2(0.13, 0.22)) / vec2(0.3, 0.26);
	col *= 1.0 - 0.27 * exp(-dot(sc, sc));
	// Two more, blue so the clouds stay clean, behind the only other bare type
	// against the sky: the recent games' label and the favourites' names.
	vec2 lc = (uv - vec2(0.598, 0.505)) / vec2(0.065, 0.035);
	vec2 fc = (uv - vec2(0.13, 0.613)) / vec2(0.17, 0.035);
	return col * (1.0 - vec3(0.34, 0.27, 0.17) * max(exp(-dot(lc, lc)), exp(-dot(fc, fc))));
}
