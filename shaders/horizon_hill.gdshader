// The hill under the grass. Its grid is flat; the shape comes from hz_hill.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/horizon.gdshaderinc"

varying vec2 ground;

void vertex() {
	// Across in view angle, ahead in even steps of distance.
	float d = mix(38.0, 96.0, UV.y * mix(0.7, 1.0, UV.y));
	ground = vec2((UV.x - 0.5) * (hz_aspect * HZ_K + 0.3) * d, d);
	VERTEX = (VIEW_MATRIX * vec4(ground.x, hz_hill(ground), -d, 1.0)).xyz;
}

void fragment() {
	vec3 p = vec3(ground.x, hz_hill(ground), -ground.y);
	// The mirror looks up from under the lake: neither the bed nor
	// the far slope's underside belongs in it.
	if (CAMERA_POSITION_WORLD.y < 0.0 && (p.y < 0.0 || dot(p + vec3(0.0, HZ_CAM, 0.0), hz_hill_normal(ground)) > 0.0)) {
		discard;
	}
	vec3 view = normalize(p - vec3(0.0, HZ_CAM, 0.0));
	// Between the blades up close; the same tone as the whole sward far off.
	float open = mix(0.42, 0.86, smoothstep(38.0, 85.0, ground.y));
	vec3 col = hz_grass_light(hz_meadow(ground), hz_hill_normal(ground), view, hz_cloud_shade(ground), open);
	float grows = hz_grows(ground, p.y);
	if (grows < 1.0) {
		float l = clamp((dot(hz_hill_normal(ground), hz_sun_dir) + 0.2) / 1.2, 0.0, 1.0);
		vec3 sand = hz_sand(ground, p.y) * (hz_sun * l * 0.85 * hz_cloud_shade(ground) + hz_amb * 0.9);
		col = mix(hz_moonlit(sand, 0.6), col, grows);
	}
	ALBEDO = hz_srgb(hz_tone(hz_haze(col, ground.y)));
}
