// The meadow's grass: real blades, each standing in the 3D scene and bent by
// the wind where it grows. Which blade this is (INSTANCE_ID) decides all of
// it, nearest first, so nothing is stored or updated per blade.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/horizon.gdshaderinc"

uniform float blades = 100000.0;
uniform float px = 0.0007;      // one pixel, at distance 1

varying vec3 tint;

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
	float h4 = hash(id, 4.0);
	// Evenly spread over the screen's width, thinning with distance.
	float u = (id + h1) / blades;
	float d = 3.6 * pow(24.0, pow(u, 0.86));
	// Only as far right as there's land to stand on.
	float edge = hz_aspect * HZ_K * 0.5 + 0.08;
	vec2 g = vec2(mix(-edge, min(edge, hz_shore(d) / d), h2) * d, d);
	vec3 n = hz_hill_normal(g);
	vec3 root = vec3(g.x, hz_hill(g), -d);

	float s = UV.y;                 // 0 root, 1 tip
	float clump = textureLod(hz_noise, g / 5.5, 0.0).g;
	float tall = mix(0.17, 0.34, h3 * h3) * mix(0.75, 1.3, clump) * smoothstep(0.1, 0.9, hz_grows(g, root.y));
	float gust = hz_gust(g);
	// Rests with its own lean; a gust lays it over, stiff blades less, and
	// it quivers at its own pace, harder the harder it blows.
	float stiff = mix(0.65, 1.1, h4);
	float turn = 6.2831853 * h1;
	float rate = floor(mix(700.0, 1500.0, h3));
	float quiver = sin(6.2831853 * (hz_scroll(rate) + h2 * 7.0) + g.x * 0.8);
	float slow = sin(6.2831853 * (hz_scroll(floor(rate * 0.37)) + h4 * 5.0));
	vec2 lean = vec2(cos(turn), sin(turn)) * 0.3;
	lean += vec2(1.0, 0.25) * (0.1 + 0.68 * gust) * stiff;
	lean += vec2(quiver, slow * 0.6) * (0.035 + 0.1 * gust);
	float bend = length(lean);
	float reach = bend / sqrt(1.0 + bend * bend); // never longer than itself
	vec2 along = lean / max(bend, 0.001) * reach;
	vec3 pos = root;
	pos.xz += vec2(along.x, -along.y) * tall * s * s;
	pos.y += tall * s * (1.0 - 0.45 * reach * reach * s);
	// Never thinner than most of a pixel, so far blades don't sparkle.
	float w = max(0.0105 * mix(0.8, 1.25, h1), px * d * 1.1) * (1.0 - s * s * 0.92) * step(0.001, tall);
	float face = (h4 - 0.5) * 1.6;
	pos += vec3(cos(face), 0.0, sin(face)) * (UV.x - 0.5) * w;
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;

	// It takes its light from the hill it stands on, so the meadow reads as
	// one smooth, clean surface with fine blades in it.
	vec3 view = normalize(pos - vec3(0.0, HZ_CAM, 0.0));
	vec3 col = hz_meadow(g) * mix(0.9, 1.12, h3);
	col = mix(col, col * vec3(1.35, 1.12, 0.8), s * s * (0.25 + 0.35 * h2));
	float near = 1.0 - smoothstep(12.0, 70.0, d);
	float open = mix(mix(0.8, 0.42, near), 1.04, smoothstep(0.0, 0.9, s));
	vec3 nn = normalize(n + vec3(along.x, 0.0, -along.y) * 0.22 * s);
	vec3 lit = hz_grass_light(col, nn, view, hz_cloud_shade(g), open);
	// Laid over by a gust, blades flash their glossy side.
	lit += (hz_sun * 0.05 + hz_amb * 0.04) * gust * s * s * hz_cloud_shade(g);
	tint = hz_srgb(hz_tone(hz_haze(lit, d)));
}

void fragment() {
	ALBEDO = tint;
}
