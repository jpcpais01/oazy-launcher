// Wallpaper style 9, Horizon: a meadow above a still lake, mountains across
// the water and tall sunlit clouds. A nod to the old rolling-hill desktop.
//
// The SkyClouds autoload draws the whole scene offscreen (sky and clouds,
// then the lake, the hill and its grass in 3D); the wallpaper and every glass
// panel that mirrors it just read the finished picture.
global uniform sampler2D sky_frame : filter_linear, repeat_disable;

vec3 wall_sky(vec2 uv, float ph) {
	vec3 col = texture(sky_frame, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	// A soft, wide shade behind the clock and date keeps white type legible
	// when a bright cloud drifts past.
	vec2 sc = (uv - vec2(0.13, 0.22)) / vec2(0.3, 0.26);
	col *= 1.0 - 0.27 * exp(-dot(sc, sc));
	// And only the brightest cloud is held back where the row labels sit.
	float row = (uv.y - 0.505) / 0.07;
	return col * (1.0 - 0.28 * exp(-row * row) * smoothstep(0.55, 0.95, dot(col, vec3(0.3, 0.6, 0.1))));
}
