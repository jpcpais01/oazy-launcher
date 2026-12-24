// Horizon and Ocean share a continuous sky. Grow three depth ranges
// offline so an animated desktop only has to composite the light maps.
// The camera scans a periodic volume horizontally. Its vertical rays
// converge on the observer, with lower clouds receding to the horizon.
//
// From tools/horizon (about 9 GB peak, run the bakes sequentially):
//   g++ -O3 -march=native -fopenmp field.cpp -o field
//   for i in 0 1 2; do ./field $i 1280 /tmp/sky$i.raw; done
//   python3 pack.py clouds ../../assets/horizon /tmp/sky{0,1,2}.raw
//   python3 pack.py cirrus ../../assets/horizon
// Output: width, height, bottom and top slopes, then noon, low sun,
// skylight and coverage. pack.py prints the cropped slopes for SkyClouds.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>
#include <vector>
using namespace std;

static uint32_t SEED;
static float ss(float a, float b, float x) { x = min(max((x - a) / (b - a), 0.f), 1.f); return x * x * (3 - 2 * x); }
static inline uint32_t hsh(int x, int y, int z) {
	uint32_t h = uint32_t(x) * 374761393u + uint32_t(y) * 668265263u + uint32_t(z) * 2246822519u + SEED * 1274126177u;
	h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16; h *= 2654435769u; return h ^ (h >> 15);
}
static inline int wrap(int a, int n) { a %= n; return a < 0 ? a + n : a; }
// Gradient noise, about -0.8..0.8, repeating every `per` cells along x.
static float grad(float x, float y, float z, int per) {
	int X = floorf(x), Y = floorf(y), Z = floorf(z); x -= X; y -= Y; z -= Z;
	auto q = [](float t) { return t * t * t * (t * (t * 6 - 15) + 10); };
	float u = q(x), v = q(y), w = q(z), s = 0;
	for (int i = 0; i < 8; i++) {
		int a = i & 1, b = (i >> 1) & 1, c = i >> 2; uint32_t h = hsh(wrap(X + a, per), Y + b, Z + c);
		s += (a ? u : 1 - u) * (b ? v : 1 - v) * (c ? w : 1 - w) * ((float(h & 1023) / 511.5f - 1) * (x - a) + (float((h >> 10) & 1023) / 511.5f - 1) * (y - b) + (float((h >> 20) & 1023) / 511.5f - 1) * (z - c));
	}
	return s;
}
// Round billows with creases between, 0..1.
static float cell(float x, float y, float z, int per) {
	int X = floorf(x), Y = floorf(y), Z = floorf(z); float best = 9;
	for (int c = -1; c <= 1; c++) for (int b = -1; b <= 1; b++) for (int a = -1; a <= 1; a++) {
		uint32_t h = hsh(wrap(X + a, per), Y + b, Z + c);
		float dx = X + a + float(h & 1023) / 1023.f - x, dy = Y + b + float((h >> 10) & 1023) / 1023.f - y, dz = Z + c + float((h >> 20) & 1023) / 1023.f - z;
		best = min(best, dx * dx + dy * dy + dz * dz);
	}
	return max(0.f, 1.f - best);
}

int main(int argc, char** argv) {
	if (argc != 4) return 1;
	const int band = atoi(argv[1]), PX = atoi(argv[2]);
	if (band < 0 || band > 2 || PX < 160 || PX > 1280) return 1;
	const float K = .85f, SPAN = 3.2f;
	struct Range { int seed; float nearZ, farZ, floor, ceiling, step; };
	const Range layers[] = {
		{208, 27, 105, .70f, 6.4f, .22f},
		{379, 12, 32, 1.0f, 6.4f, .067f},
		{731, 6.2f, 14.5f, 1.36f, 6.4f, .048f}
	};
	const Range layer = layers[band];
	SEED = layer.seed;
	const float z0 = layer.nearZ, z1 = layer.farZ;
	const float zr = sqrtf(z0 * z1);
	const float base = layer.floor, thick = layer.ceiling - base;
	const float vox = zr * K / PX;
	const int W = int(SPAN * PX) / 8 * 8, NY = int(thick / vox) + 1;
	const float period = W * vox;
	const float vz = max(vox * 2, layer.step);
	const int NZ = int((z1 - z0) / vz) + 1;
	fprintf(stderr, "%d x %d x %d, period %.1f\n", W, NY, NZ, period);
	// Noise frequencies snapped so each repeats across the band.
	auto P = [&](float f) { return max(int(period * f + .5f), 1); };
	const int p1 = P(.56f), p2 = P(1.5f), p3 = P(4.2f), p4 = P(9.5f), p5 = P(21), p6 = P(46);
	const float f1 = p1 / period, f2 = p2 / period, f3 = p3 / period, f4 = p4 / period, f5 = p5 / period, f6 = p6 / period;
	const bool fine = f6 * vox < .4f, mid = f5 * vox < .4f;
	// A weather front contains multiple updrafts sharing a condensation
	// level. Their sizes, depths, tilt, degree of decay and relative ages
	// determine where they merge into banks and where gaps open up.
	struct S { float x, y, z, r, soft, base; };
	vector<S> all;
	mt19937 rng(SEED * 7919 + 13);
	auto U = [&](float a, float b) { return a + (b - a) * float(rng() >> 8) / 16777216.f; };
	auto front = [&](float centre, float width, float z, float bottom, float height, float decay, float shear) {
		const float x0 = (centre + .5f) * period;
		const float radius = width * period * .5f;
		float tilt = U(-.32f, .32f), slope = U(-.06f, .06f);
		vector<S> level;
		int towers = max(3, int(4 + 8 * radius / height));
		float peak = U(-.6f, .6f);
		for (int i = 0; i < towers; ++i) {
			float u = i ? U(-1, 1) : peak;
			float e = (1 - .63f * u*u) * U(.27f, .92f);
			if (!i) e = 1;
			float alt = bottom - base + slope * u * radius + U(-.08f, .1f);
			float depth = z + u * radius * tilt + U(-.32f, .32f)*height;
			float x = x0 + u*radius;
			float h = height * e;
			float max_radius = radius * U(.14f, .38f);
			float r = min(h * U(.29f, .58f), max_radius);
			float soft = clamp(decay + U(-.1f, .2f) + (1-e)*.18f, 0.f, 1.f);
			float y = r * .26f;
			for (int j = 0; j < 12; ++j) {
				float rr = r * U(.78f, 1.14f);
				level.push_back({x + y * shear, alt + y, depth, rr, soft, alt});
				if (y + rr >= h) break;
				y += .77f * rr;
				x += U(-.45f, .45f)*rr;
				depth += U(-.49f, .49f)*rr;
				r *= U(.86f, 1.06f);
			}
		}
		// Rising bubbles cascade down in scale. Older ones diffuse and
		// fray, while young, low-decay towers keep their illuminated rims.
		for (int lv = 0; lv <= 2; lv++) {
			all.insert(all.end(), level.begin(), level.end());
			if (lv == 2) break;
			vector<S> next;
			for (auto& q : level) for (int k = 0; k < (lv ? 6 : 10); k++) {
				float cy = U(-.36f, 1), a = U(0, 6.2832f), sy = sqrtf(1-cy*cy);
				float r = q.r * U(.19f, .56f);
				if (r < .019f) continue;
				float d = q.r * U(.71f, 1.01f);
				next.push_back({q.x + cosf(a)*sy*d, q.y + cy*d, q.z + sinf(a)*sy*d, r, q.soft, q.base});
			}
			level.swap(next);
		}
	};
	// Horizontal positions and widths are fractions of a full panorama.
	// Keep the centres of growth independent across the three depths.
	if (band == 2) {
		front(-.259f, .225f, 9.1f, 2.1f, 3.26f, .04f, .27f);
		front(-.131f, .093f, 10.6f, 2.16f, .74f, .60f, .54f);
		front( .041f, .082f, 8.7f, 3.41f, .43f, .86f, .87f);
		front( .296f, .155f, 8.2f, 3.66f, 1.58f, .52f, -.33f);
		front( .426f, .141f, 11.8f, 1.88f, 1.63f, .19f, -.31f);
		front(-.473f, .073f, 11.1f, 2.37f, .54f, .67f, .28f);
	} else if (band == 1) {
		front(-.415f, .178f, 16.9f, 2.58f, 1.33f, .58f, .40f);
		front(-.218f, .202f, 24.6f, 1.89f, 1.55f, .34f, .33f);
		front(-.085f, .059f, 18.3f, 2.07f, .76f, .58f, .62f);
		front( .072f, .182f, 25.9f, 2.22f, 1.04f, .59f, .16f);
		front( .175f, .220f, 15.9f, 1.89f, 2.18f, .18f, -.41f);
		front( .257f, .097f, 21.1f, 2.36f, 1.35f, .48f, .25f);
		front( .392f, .088f, 18.5f, 2.43f, 1.22f, .28f, .37f);
		front( .498f, .145f, 24.8f, 1.74f, 2.76f, .22f, .24f);
		// A shallow deck of older cells underneath the active updrafts.
		front( .187f, .242f, 18.1f, 1.99f, .78f, .48f, .67f);
		front( .114f, .112f, 16.3f, 1.84f, .58f, .65f, .55f);
	} else {
		for (int i = 0; i < 36; ++i) {
			float x = U(-.5f, .5f), z = U(34, 94);
			float h = U(.45f, 1.20f) + (i % 9 == 0 ? .91f : 0.f);
			// Draw separately so the sequence is independent of argument evaluation order.
			float shear = U(-.45f, .58f), decay = U(.17f, .68f);
			float bottom = U(1.05f, 2.15f), width = U(.028f, .105f);
			front(x, width, z, bottom, h, decay, shear);
		}
	}
	for (size_t i = 0, n = all.size(); i < n; ++i) {
		S q = all[i];
		q.x -= floorf(q.x / period) * period;
		all[i] = q;
		for (float offset : {-period, period}) {
			S copy = q;
			copy.x += offset;
			if (copy.x + q.r > -.4f && copy.x - q.r < period + .4f) all.push_back(copy);
		}
	}
	vector<uint8_t> den(size_t(W) * NY * NZ, 0);
	auto id = [&](int x, int y, int z) { return (size_t(z) * NY + y) * W + x; };
	// Block by block, so each voxel only asks the swells near it.
	const int B = max(int(.09f / vox), 4), BZ = max(int(.09f / vz), 2);
	#pragma omp parallel for collapse(2) schedule(dynamic, 2)
	for (int bz = 0; bz < NZ; bz += BZ) for (int bx = 0; bx < W; bx += B) {
		vector<S> col;
		float mx = (bx + B * .5f) * vox, mz = z0 + (bz + BZ * .5f) * vz, hd = hypotf(B * vox, BZ * vz) * .5f;
		for (auto& q : all) { float dx = q.x - mx, dz = q.z - mz, l = q.r + .35f + hd; if (dx * dx + dz * dz < l * l) col.push_back(q); }
		if (col.empty()) continue;
		for (int by = 0; by < NY; by += B) {
			float my = (by + B * .5f) * vox, rad = hypotf(hd, B * vox * .5f), top = -9;
			for (auto& q : col) top = max(top, q.r - sqrtf((q.x - mx) * (q.x - mx) + (q.y - my) * (q.y - my) + (q.z - mz) * (q.z - mz)));
			if (top + rad < -.35f) continue;
			vector<S> row;
			for (auto& q : col) if (q.r - sqrtf((q.x - mx) * (q.x - mx) + (q.y - my) * (q.y - my) + (q.z - mz) * (q.z - mz)) > max(top - 2 * rad - .28f, -.35f - rad)) row.push_back(q);
			for (int k = bz; k < min(bz + BZ, NZ); k++) for (int j = by; j < min(by + B, NY); j++) for (int i = bx; i < min(bx + B, W); i++) {
				float x = (i + .5f) * vox, y = (j + .5f) * vox, z = z0 + (k + .5f) * vz;
				float n1 = grad(x * f2, y * f2, z * f2, p2), n2 = grad(x * f2, y * f2 + 9, z * f2 + 4, p2);
				float roll = grad(x*f1, y*f1, z*f1, p1), curl = grad(x*f1, y*f1+4, z*f1+1, p1);
				float wx = x + .22f * roll + .115f * n1;
				float wy = y + .19f * curl + .084f * n2;
				float wz = z + .11f * roll + .14f * n2;
				float f = -.23f, soft = .3f, under = 0;
				for (auto& q : row) { float dx = wx - q.x, dy = wy - q.y, dz = wz - q.z, dd = dx * dx + dy * dy + dz * dz, l = q.r - f; if (l > 0 && dd < l * l) { f = q.r - sqrtf(dd); soft = q.soft; under = q.base; } }
				if (f < -.2f) continue;
				float up = ss(.02f, .52f, y - under) * (1 - soft);
				float n3 = grad(x * f3, y * f3 * 1.7f, z * f3, p3), n4 = grad(x * f4, y * f4 * 1.5f, z * f4, p4);
				if (f < .24f) {
					float e = (cell(wx * f3, wy * f3, wz * f3, p3) - .6f) * .075f + (cell(wx * f4, wy * f4, wz * f4, p4) - .6f) * .045f;
					float w = n3 * .10f + n4 * .075f;
					if (mid) { e += (cell(wx * f5, wy * f5, wz * f5, p5) - .6f) * .024f; w += grad(x * f5, y * f5 * 1.3f, z * f5, p5) * .05f; }
					if (fine) { e += (cell(wx * f6, wy * f6, wz * f6, p6) - .6f) * .012f; w += grad(x * f6, y * f6 * 1.2f, z * f6, p6) * .028f; }
					// Crisp billowing crowns above, torn and misty below.
					f += e * (.34f + 1.18f * up) + w * (1.31f - .79f * up) + n1*.071f;
				}
				// Flat underneath, though never ruled with a line.
				f = min(f, (y - under - .035f + curl * .15f + n1 * .15f + n3 * .085f + n4 * .04f) * .7f);
				if (f <= 0) continue;
				float t = f / (.068f + .175f * (1 - up) + soft * .18f);
				float a = .07f * ss(0, .25f, t) + .93f * ss(.05f, 1.f, t) * (1 - .78f * soft);
				den[id(i, j, k)] = uint8_t(min(a, 1.f) * 255 + .5f);
			}
		}
	}
	fprintf(stderr, "grown\n");
	// Optical depth toward each sun and straight up, slice below slice.
	const float SIG = 23;                        // per km at full density
	const float sun[2][3] = {{.64f, .70f, -.28f}, {.93f, .22f, .30f}};
	vector<float> tau[3];
	for (int L = 0; L < 3; L++) {
		auto& T = tau[L]; T.assign(den.size(), 0);
		if (L == 1) {
			// The low sun comes from the side: sweep across, twice round.
			float m = sun[1][0]; float oy = sun[1][1] / m, oz = sun[1][2] / m * vox / vz, ds = vox / m * SIG / 255.f;
			vector<float> cur(size_t(NY) * NZ, 0), nxt = cur;
			for (int r = W + W / 2; r >= 0; r--) {
				int x = r % W, xp = (r + 1) % W;
				#pragma omp parallel for
				for (int z = 0; z < NZ; z++) for (int y = 0; y < NY; y++) {
					float fy = y + oy, fz = z + oz; int Y = fy, Z = floorf(fz); fy -= Y; fz -= Z;
					auto g = [&](int a, int b) { return a >= NY || b < 0 || b >= NZ ? 0.f : cur[size_t(b) * NY + a] + den[id(xp, a, b)] * ds; };
					float v = (g(Y, Z) * (1 - fy) + g(Y + 1, Z) * fy) * (1 - fz) + (g(Y, Z + 1) * (1 - fy) + g(Y + 1, Z + 1) * fy) * fz;
					nxt[size_t(z) * NY + y] = v; if (r < W) T[id(x, y, z)] = v;
				}
				swap(cur, nxt);
			}
			continue;
		}
		float sx = L == 0 ? sun[0][0] / sun[0][1] : 0, sz = L == 0 ? sun[0][2] / sun[0][1] * vox / vz : 0, ds = (L == 0 ? vox / sun[0][1] : vox) * SIG / 255.f;
		for (int y = NY - 2; y >= 0; y--) {
			#pragma omp parallel for
			for (int z = 0; z < NZ; z++) for (int x = 0; x < W; x++) {
				float fx = x + sx, fz = z + sz; int X = fx, Z = floorf(fz); fx -= X; fz -= Z; int X0 = X % W, X1 = (X + 1) % W;
				auto g = [&](int a, int b) { if (b < 0 || b >= NZ) return 0.f; size_t i = id(a, y + 1, b); return T[i] + den[i] * ds; };
				T[id(x, y, z)] = (g(X0, Z) * (1 - fx) + g(X1, Z) * fx) * (1 - fz) + (g(X0, Z + 1) * (1 - fx) + g(X1, Z + 1) * fx) * fz;
			}
		}
	}
	fprintf(stderr, "swept\n");
	// The band's window on the screen: from its farthest base to its tops.
	const float e0 = base / z1 * .93f, e1 = min((base + thick) / z0, .70f * K);
	const int H = int((e1 - e0) / K * PX);
	vector<float> out(size_t(W) * H * 4);
	#pragma omp parallel for schedule(dynamic, 2)
	for (int r = 0; r < H; r++) {
		float e = e1 - (r + .5f) / PX * K, len = sqrtf(1 + e * e);
		for (int x = 0; x < W; x++) {
			float tr = 1, acc[3] = {0, 0, 0}; const float dz = vz * .5f;
			for (float z = max(z0, base / e); z < z1; z += dz) {
				float y = (e * z - base) / vox - .5f, q = (z - z0) / vz - .5f;
				if (y < 0) continue;
				if (y >= NY - 2) break;
				int Y = y, Z = max(int(q), 0); if (Z >= NZ - 1) break; float fy = y - Y, fz = min(max(q - Z, 0.f), 1.f);
				size_t a = id(x, Y, Z), b = a + W, c = a + size_t(NY) * W, d = c + W;
				float wa = (1 - fy) * (1 - fz), wb = fy * (1 - fz), wc = (1 - fy) * fz, wd = fy * fz;
				float n = (den[a] * wa + den[b] * wb + den[c] * wc + den[d] * wd) / 255.f;
				if (n < .002f) continue;
				float al = 1 - expf(-n * SIG * dz * len);
				float t[3]; for (int L = 0; L < 3; L++) t[L] = tau[L][a] * wa + tau[L][b] * wb + tau[L][c] * wc + tau[L][d] * wd;
				// Each further order of scattering reaches deeper, dimmer.
				auto ms = [](float t, float f1) { return f1 * expf(-t) + .44f * expf(-t * .30f) + .30f * expf(-t * .085f) + .14f * expf(-t * .02f); };
				float edge = 1 - expf(-(n * 9 + t[0] * 1.2f)); // powder: thin outer shreds scatter less toward us
				float s0 = ms(t[0], .75f) * (.62f + .38f * edge), s1 = ms(t[1], 1.0f);
				float hh = min(y * vox / 2.4f, 1.f);
				float am = .33f + .43f * expf(-t[2] * .16f) + .18f * hh;
				acc[0] += tr * al * s0; acc[1] += tr * al * s1; acc[2] += tr * al * am;
				tr *= 1 - al; if (tr < .004f) break;
			}
			float* o = &out[(size_t(r) * W + x) * 4]; float cv = 1 - tr;
			for (int c = 0; c < 3; c++) o[c] = cv > 1e-4f ? acc[c] / cv : 0;
			o[3] = cv;
		}
	}
	FILE* f = fopen(argv[3], "wb"); if (!f) return 1; int hd[2] = {W, H}; fwrite(hd, 4, 2, f); fwrite(&e0, 4, 1, f); fwrite(&e1, 4, 1, f); fwrite(out.data(), 4, out.size(), f); fclose(f);
}
