// A few small daisies and buttercups in loose drifts among the grass,
// nodding in the same wind.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/horizon.gdshaderinc"

varying vec3 lit;
varying float kind;

float hash(float n, float k) {
	vec3 q = fract(vec3(n * 0.1031, floor(n / 512.0) * 0.1030 + k * 0.713, n * 0.0973 + k));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float id = float(INSTANCE_ID);
	float h1 = hash(id, 1.0);
	float h2 = hash(id, 2.0);
	float h3 = hash(id, 3.0);
	float d = 5.0 * pow(5.0, h1);
	vec2 g = vec2(mix(-0.5 * hz_aspect * HZ_K - 0.05, min(0.5 * hz_aspect * HZ_K, hz_shore(d) / d), h2) * d, d);
	// Only where they gather.
	float drift = textureLod(hz_noise, g / vec2(19.0, 23.0) + 0.45, 0.0).g;
	float grows = smoothstep(0.53, 0.63, drift + (h3 - 0.5) * 0.08);
	// Far off they'd only be specks.
	grows *= 1.0 - smoothstep(17.0, 25.0, d);
	grows *= step(1.6, hz_hill(g));
	kind = step(0.72, hash(id, 5.0));
	float gust = hz_gust(g);
	float sway = sin(6.2831853 * (hz_scroll(floor(500.0 + 500.0 * h3)) + h2 * 5.0));
	float tall = mix(0.24, 0.34, h3);
	vec3 pos = vec3(g.x, hz_hill(g) + tall * (1.0 - 0.12 * gust), -d);
	pos.x += tall * (0.1 + 0.55 * gust + 0.06 * sway * (0.4 + gust));
	// The face tips up and toward the eye.
	float size = mix(0.030, 0.021, kind) * mix(0.8, 1.2, h2) * grows;
	vec2 q = (UV - 0.5) * 2.0;
	float tip = 0.45 + 0.35 * h3;
	pos += vec3(q.x + (h1 - 0.5) * q.y * 0.4, q.y * tip, -q.y * (1.0 - tip)) * size;
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 white = hz_sun * hz_cloud_shade(g) * 0.62 + hz_amb * 0.75;
	lit = white * mix(vec3(1.0), vec3(0.85), hz_mood.z);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float petals = mix(0.78 + 0.2 * abs(cos(a * 5.5)), 0.84 + 0.12 * abs(cos(a * 2.5)), kind);
	if (r > petals) {
		discard;
	}
	vec3 gold = vec3(0.95, 0.56, 0.03);
	vec3 col = mix(vec3(0.95, 0.96, 0.93) * (0.8 + 0.2 * r), vec3(1.0, 0.72, 0.04), kind);
	col = mix(gold, col, smoothstep(0.26, 0.36, r + kind * 0.2));
	ALBEDO = hz_srgb(hz_tone(hz_moonlit(col * lit, 0.7)));
}
