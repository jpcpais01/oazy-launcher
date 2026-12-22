// Wallpaper style 9, Horizon: a round green island in a clear lake, under
// rows of sunlit clouds. A nod to the old rolling-hill desktop.
//
// The SkyClouds autoload draws the whole scene offscreen (sky and clouds,
// then the island, its grass and the lake in 3D); the wallpaper and every glass
// panel that mirrors it just read the finished picture.
global uniform sampler2D sky_frame : filter_linear, repeat_disable;

vec3 wall_sky(vec2 uv, float ph) {
	vec3 col = texture(sky_frame, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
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
