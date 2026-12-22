// Shapes, erodes and lights the mountains and hills across Horizon's lake.
//
// Two heightfields: a mountain range (ridged noise worn down by simulated
// rain, so it has true ridges and gullies) and low green hills in front with
// woods on them. Seen from the wallpaper's fixed camera they make two strips
// the wallpaper lights live (see sky_back.gdshader):
//   colour: the land's own colour, coverage in alpha
//   light:  noon sun, low sun, open sky, distance
//
//   g++ -O3 -march=native -fopenmp range.cpp -o range && ./range <out.raw>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <random>
#include <vector>
using namespace std;
struct V { float x, y, z; };
static V norm(V a) { float k = 1 / sqrtf(a.x * a.x + a.y * a.y + a.z * a.z); return {a.x * k, a.y * k, a.z * k}; }
static float ss(float a, float b, float x) { x = min(max((x - a) / (b - a), 0.f), 1.f); return x * x * (3 - 2 * x); }
static float vn(float x, float y) {
	int X = floorf(x), Y = floorf(y); x -= X; y -= Y;
	auto g = [](int a, int b, float dx, float dy) { uint32_t h = a * 374761393u + b * 668265263u + 77; h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16; float t = (h & 0xffff) * 9.5874e-5f; return cosf(t) * dx + sinf(t) * dy; };
	float u = x * x * x * (x * (x * 6 - 15) + 10), v = y * y * y * (y * (y * 6 - 15) + 10);
	float a = g(X, Y, x, y), b = g(X + 1, Y, x - 1, y), c = g(X, Y + 1, x, y - 1), d = g(X + 1, Y + 1, x - 1, y - 1);
	return (a + (b - a) * u) + ((c + (d - c) * u) - (a + (b - a) * u)) * v;
}
static float fbm(float x, float y, int o) { float s = 0, a = 1; for (int i = 0; i < o; i++) { s += a * vn(x, y); float t = x * 1.6f - y * 1.2f; y = x * 1.2f + y * 1.6f + 3.1f; x = t; a *= .5f; } return s; }

struct Grid {
	int w, h; float x0, z0, cell; vector<float> d;
	float at(float x, float z) const {
		x = min(max((x - x0) / cell, 0.f), w - 1.01f); z = min(max((z - z0) / cell, 0.f), h - 1.01f);
		int X = x, Z = z; x -= X; z -= Z; const float* p = &d[size_t(Z) * w + X];
		return (p[0] * (1 - x) + p[1] * x) * (1 - z) + (p[w] * (1 - x) + p[w + 1] * x) * z;
	}
};

static void rain(Grid& g, int drops) {
	mt19937 r(5); int w = g.w, h = g.h; auto& m = g.d;
	auto U = [&] { return float(r() >> 8) / 16777216.f; };
	for (int n = 0; n < drops; n++) {
		float x = U() * (w - 3) + 1, y = U() * (h - 3) + 1, dx = 0, dy = 0, sp = 1, wa = 1, se = 0;
		for (int i = 0; i < 60; i++) {
			int X = x, Y = y; float u = x - X, v = y - Y; size_t k = size_t(Y) * w + X;
			float a = m[k], b = m[k + 1], c = m[k + w], d = m[k + w + 1];
			float gx = (b - a) * (1 - v) + (d - c) * v, gy = (c - a) * (1 - u) + (d - b) * u;
			dx = dx * .1f - gx * .9f; dy = dy * .1f - gy * .9f; float l = sqrtf(dx * dx + dy * dy); if (l < 1e-7f) break; dx /= l; dy /= l;
			float h0 = a * (1 - u) * (1 - v) + b * u * (1 - v) + c * (1 - u) * v + d * u * v;
			x += dx; y += dy; if (x < 1 || y < 1 || x >= w - 2 || y >= h - 2) break;
			int X1 = x, Y1 = y; float u1 = x - X1, v1 = y - Y1; size_t k1 = size_t(Y1) * w + X1;
			float dh = m[k1] * (1 - u1) * (1 - v1) + m[k1 + 1] * u1 * (1 - v1) + m[k1 + w] * (1 - u1) * v1 + m[k1 + w + 1] * u1 * v1 - h0;
			float cap = max(-dh, .01f) * sp * wa * 4;
			if (se > cap || dh > 0) {
				float q = dh > 0 ? min(dh, se) : (se - cap) * .3f; se -= q;
				m[k] += q * (1 - u) * (1 - v); m[k + 1] += q * u * (1 - v); m[k + w] += q * (1 - u) * v; m[k + w + 1] += q * u * v;
			} else {
				float q = min((cap - se) * .3f, -dh); se += q;
				static const float B[9] = {.06f, .12f, .06f, .12f, .28f, .12f, .06f, .12f, .06f};
				int cx = u > .5f ? X + 1 : X, cy = v > .5f ? Y + 1 : Y;
				for (int j = 0; j < 9; j++) m[size_t(min(max(cy + j / 3 - 1, 0), h - 1)) * w + min(max(cx + j % 3 - 1, 0), w - 1)] -= q * B[j];
			}
			sp = sqrtf(max(sp * sp - dh * .05f, 0.f)); wa *= .985f;
		}
	}
}

int main(int, char** argv) {
	const float K = .85f;               // the camera: screen height at distance 1
	const int W = 3456, H = 320, PX = 1440;
	// The range: 30 km across, 9 to 23 km away. Heights in metres.
	Grid mt{1536, 720, -15000, 9000, 19.6f, {}}; mt.d.resize(size_t(mt.w) * mt.h);
	#pragma omp parallel for
	for (int j = 0; j < mt.h; j++) for (int i = 0; i < mt.w; i++) {
		float x = mt.x0 + i * mt.cell, z = mt.z0 + j * mt.cell, a = x / z;
		float wx = x + 900 * fbm(x / 5200 + 3, z / 5200, 3), wz = z + 900 * fbm(x / 5200, z / 5200 + 9, 3);
		float r = 0, am = 1, f = 1 / 5200.f, w = 1;
		for (int o = 0; o < 7; o++) { float n = 1 - fabsf(vn(wx * f + o * 7.3f, wz * f + o * 3.1f)) * 1.7f; n = max(n, 0.f); n = n * n * (.45f + .55f * n); r += n * am * w; w = min(max(n * 1.6f, 0.f), 1.f); am *= .40f; f *= 2.05f; }
		// Where it stands tall on the screen: one great massif right of
		// centre, shoulders falling away, a lower chain to the left.
		float env = .30f + .85f * expf(-powf((a - .33f) / .11f, 2)) + .55f * expf(-powf((a - .52f) / .22f, 2)) + .30f * expf(-powf((a - .16f) / .10f, 2)) + .34f * expf(-powf((a + .30f) / .30f, 2));
		float deep = ss(9000, 13500, z) * (1 - .6f * ss(17000, 23000, z));
		mt.d[size_t(j) * mt.w + i] = r * 1250 * env * deep;
	}
	rain(mt, 650000);
	// The near hills: soft, green, 1.4 to 6 km away.
	Grid hl{2400, 1150, -5600, 1300, 4.6f, {}}; hl.d.resize(size_t(hl.w) * hl.h); Grid wood = hl;
	#pragma omp parallel for
	for (int j = 0; j < hl.h; j++) for (int i = 0; i < hl.w; i++) {
		float x = hl.x0 + i * hl.cell, z = hl.z0 + j * hl.cell, a = x / z;
		float n = .5f + fbm(x / 1500 + 5, z / 1500 + 2, 5) * .85f;
		float env = .35f + .75f * ss(.12f, .75f, a) + .5f * ss(.0f, -.45f, a);
		float shore = ss(1500 + 700 * vn(x / 900, 3) + 1500 * expf(-powf((a - .12f) / .22f, 2)), 3600, z);
		float hgt = max(n, 0.f) * 250 * env * shore - 6 * (1 - shore);
		float t = ss(-.02f, .1f, fbm(x / 520 + 11, z / 520, 4) + .1f * ss(40, 160, hgt) - .06f) * ss(3, 9, hgt);
		wood.d[size_t(j) * hl.w + i] = t;
		// Tree tops: rounded bumps.
		hl.d[size_t(j) * hl.w + i] = hgt + t * (9 + 7 * fbm(x / 16, z / 16, 2));
	}
	vector<float> out(size_t(W) * H * 8);
	V sun[2] = {norm({.42f, .78f, -.46f}), norm({.86f, .17f, .30f})};
	// Far mountains then hills, nearest wins. Height above the lake: 10 m.
	auto hit = [&](const Grid& g, float dx, float dy, float zmax) {
		float t = g.z0;
		while (t < zmax) {
			float y = 10 + dy * t, h = g.at(dx * t, t);
			if (y < h) { float lo = t - 40, hi = t; for (int k = 0; k < 9; k++) { float m = (lo + hi) / 2; (10 + dy * m < g.at(dx * m, m) ? hi : lo) = m; } return hi; }
			t += min(max((y - h) * .35f, g.cell * .4f), 40.f);
		}
		return -1.f;
	};
	#pragma omp parallel for schedule(dynamic, 2)
	for (int py = 0; py < H; py++) for (int px = 0; px < W; px++) {
		float acc[8] = {0};
		const int S = 3;
		for (int s = 0; s < S * S; s++) {
			float dx = (px + (s % S + .5f) / S - W * .5f) / PX * K, dy = (H - py - (s / S + .5f) / S) / PX * K;
			bool far = false; const Grid* g = &hl; float t = hit(hl, dx, dy, 6400);
			if (t < 0) { g = &mt; far = true; t = hit(mt, dx, dy, 22800); }
			if (t < 0) continue;
			float x = dx * t, y = 10 + dy * t, z = t, e = far ? 14 : 5;
			V n = norm({(g->at(x - e, z) - g->at(x + e, z)) / (2 * e), 1, (g->at(x, z - e) - g->at(x, z + e)) / (2 * e)});
			float li[2];
			for (int L = 0; L < 2; L++) {
				li[L] = max(n.x * sun[L].x + n.y * sun[L].y + n.z * sun[L].z, 0.f);
				float sh = 1;
				for (float q = e * 2; q < (far ? 5000 : 900) && sh > 0; q *= 1.13f) sh = min(sh, 1 + (y + 2 + sun[L].y * q - g->at(x + sun[L].x * q, z + sun[L].z * q)) / (q * .05f));
				li[L] *= max(sh, 0.f);
			}
			float ao = 1;
			for (int k = 1; k < 4; k++) { float r = e * 3 * k, m = (g->at(x - r, z) + g->at(x + r, z) + g->at(x, z - r) + g->at(x, z + r)) / 4; ao -= min(max((m - g->at(x, z)) / r, 0.f), .8f) * .3f; }
			ao = max(ao, .3f) * (.6f + .4f * n.y);
			V c;
			if (far) {
				float v = fbm(x / 700, z / 700, 4), rock = ss(.80f, .62f, n.y), snow = ss(760, 1150, y + v * 420) * ss(.36f, .58f, n.y);
				c = {.115f, .165f, .085f};
				float bare = max(rock, ss(500, 1000, y + v * 380));
				c = {c.x + (.26f - c.x) * bare, c.y + (.25f - c.y) * bare, c.z + (.24f - c.z) * bare};
				c = {c.x + (.86f - c.x) * snow, c.y + (.89f - c.y) * snow, c.z + (.94f - c.z) * snow};
			} else {
				float w = wood.at(x, z), v = fbm(x / 340 + 4, z / 340, 3);
				c = {.17f + .07f * v, .30f + .07f * v, .065f};
				c = {c.x + (.035f - c.x) * w, c.y + (.085f - c.y) * w, c.z + (.035f - c.z) * w};
				float sand = ss(5.f, 1.5f, y); c = {c.x + (.42f - c.x) * sand, c.y + (.38f - c.y) * sand, c.z + (.27f - c.z) * sand};
			}
			float v[8] = {c.x, c.y, c.z, 1, li[0], li[1], ao, t / 23000};
			for (int k = 0; k < 8; k++) acc[k] += v[k];
		}
		float* o = &out[(size_t(py) * W + px) * 8]; float a = acc[3];
		for (int k = 0; k < 8; k++) o[k] = a > 0 ? acc[k] / (k == 3 ? S * S : a) : 0;
	}
	FILE* f = fopen(argv[1], "wb"); fwrite(out.data(), 4, out.size(), f); fclose(f);
}
