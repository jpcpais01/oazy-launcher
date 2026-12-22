// Grows and lights one band of Horizon's sky: a whole field of fair-weather
// cumulus, not single clouds, so shapes, gaps and torn wisps fall the way
// they do in a real sky.
//
// Each cloud is a heap of swells on swells (the way cumulus grows) in a slab
// of air (kilometres), roughened by layered billows and torn into wisps. The
// slab is seen from the ground through a strip camera, so the band repeats
// sideways and can drift for ever. Light is gathered without randomness:
// optical depth to each sun and to the open sky is swept through the slab,
// then several orders of scattering are summed along each ray. No grain, so
// nothing to blur away.
//
// The three bands Horizon uses (a minute or two each, 9 GB of memory):
//   ./field 63 29 66 300 1100 far.raw
//   ./field 53 13 29 70 1100 middle.raw
//   ./field 43 6.5 13 20 1100 near.raw
// Lengths are in units of about half a kilometre, so the puffs stay small.
//
//   g++ -O3 -march=native -fopenmp field.cpp -o field
//   ./field <seed> <near km> <far km> <clouds> <px per screen height> <out.raw>
// Out: width, height (int32), then noon, low sun, sky light, coverage floats.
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
	SEED = atoi(argv[1]);
	const float z0 = atof(argv[2]), z1 = atof(argv[3]); const int count = atoi(argv[4]), PX = atoi(argv[5]);
	const float K = .85f, SPAN = 3.2f;           // screen height at distance 1; band width in screens
	const float zr = sqrtf(z0 * z1);              // the distance its scale is true at
	const float base = 1.9f, thick = 1.55f;
	const float vox = zr * K / PX;                // one pixel, in km
	const int W = int(SPAN * PX) / 8 * 8, NY = int(thick / vox) + 1;
	const float period = W * vox;
	const float vz = max(vox * 2, (z1 - z0) / 420); const int NZ = int((z1 - z0) / vz) + 1;
	fprintf(stderr, "%d x %d x %d, period %.1f km\n", W, NY, NZ, period);
	// Noise frequencies snapped so each repeats across the band.
	auto P = [&](float f) { return max(int(period * f + .5f), 1); };
	const int p2 = P(1.5f), p3 = P(4.2f), p4 = P(9.5f), p5 = P(21), p6 = P(46);
	const float f2 = p2 / period, f3 = p3 / period, f4 = p4 / period, f5 = p5 / period, f6 = p6 / period;
	const bool fine = f6 * vox < .4f, mid = f5 * vox < .4f;
	// The clouds: scattered evenly but not regularly, big ones and small.
	struct S { float x, y, z, r, soft, base; };
	vector<S> all;
	mt19937 rng(SEED * 7919 + 13);
	auto U = [&](float a, float b) { return a + (b - a) * float(rng() >> 8) / 16777216.f; };
	for (int n = 0; n < count; n++) {
		bool shred = n % 5 >= 3;                  // torn scraps between the big ones
		float size = shred ? U(.25f, .6f) : n % 5 == 0 ? U(1.7f, 2.1f) : U(.8f, 1.35f);
		float cx = (n * .618034f - floorf(n * .618034f) + U(-.03f, .03f)) * period;
		float cz = z0 + (z1 - z0) * U(.16f, .84f), lean = U(-.25f, .25f), soft = shred ? U(.35f, .8f) : U(0, .3f), lift = U(0, .2f);
		vector<S> level;
		int n0 = shred ? 7 : 22; float hx[4], hw[4], hh[4];
		for (int k = 0; k < 4; k++) { hx[k] = U(-.75f, .75f); hw[k] = U(.10f, .24f); hh[k] = k == 0 ? 1.f : U(.35f, .85f); }
		hx[0] *= .5f;
		for (int i = 0; i < n0; i++) {
			float u = (i + U(.1f, .9f)) / n0 * 2 - 1, env = .22f * (1 - u * u);
			for (int k = 0; k < 4; k++) env = max(env, hh[k] * expf(-(u - hx[k]) * (u - hx[k]) / (2 * hw[k] * hw[k])));
			env *= 1 - .5f * u * u * u * u;
			float r = size * (.07f + .16f * env) * U(.75f, 1.2f);
			S c = {cx + u * size * 1.0f, lift + r * U(.3f, .8f), cz + (u * lean + U(-.24f, .24f)) * size, r, soft, lift};
			level.push_back(c);
			int st = shred ? 0 : int(env * 3.1f + U(-.5f, .5f));
			for (int k = 0; k < st; k++) {
				float r2 = r * U(.68f, 1.f);
				c = {c.x + size * U(-.06f, .09f), c.y + r * U(.55f, .85f), c.z + size * U(-.09f, .09f), r2, soft, lift}; r = r2; level.push_back(c);
			}
		}
		all.insert(all.end(), level.begin(), level.end());
		for (int lv = 0; lv < 2; lv++) {
			vector<S> next;
			for (auto& q : level) for (int k = 0; k < (lv ? 9 : 15); k++) {
				float cy = U(-.2f, 1), a = U(0, 6.2832f), sy = sqrtf(1 - cy * cy), r = q.r * U(.24f, .52f);
				if (r < .012f) continue;
				next.push_back({q.x + cosf(a) * sy * q.r * .9f, q.y + cy * q.r * .9f, q.z + sinf(a) * sy * q.r * .9f, r, soft, q.base});
			}
			all.insert(all.end(), next.begin(), next.end()); level = next;
		}
	}
	for (size_t i = 0, n = all.size(); i < n; i++) { S q = all[i]; q.x -= floorf(q.x / period) * period; all[i] = q; for (float o : {-period, period}) if (q.x + o > -.8f && q.x + o < period + .8f) { S c = q; c.x += o; all.push_back(c); } }
	vector<uint8_t> den(size_t(W) * NY * NZ, 0);
	auto id = [&](int x, int y, int z) { return (size_t(z) * NY + y) * W + x; };
	// Block by block, so each voxel only asks the swells near it.
	const int B = max(int(.09f / vox), 4), BZ = max(int(.09f / vz), 2);
	#pragma omp parallel for collapse(2) schedule(dynamic, 2)
	for (int bz = 0; bz < NZ; bz += BZ) for (int bx = 0; bx < W; bx += B) {
		vector<S> col;
		float mx = (bx + B * .5f) * vox, mz = z0 + (bz + BZ * .5f) * vz, hd = hypotf(B * vox, BZ * vz) * .5f;
		for (auto& q : all) { float dx = q.x - mx, dz = q.z - mz, l = q.r + .16f + hd; if (dx * dx + dz * dz < l * l) col.push_back(q); }
		if (col.empty()) continue;
		for (int by = 0; by < NY; by += B) {
			float my = (by + B * .5f) * vox, rad = hypotf(hd, B * vox * .5f), top = -9;
			for (auto& q : col) top = max(top, q.r - sqrtf((q.x - mx) * (q.x - mx) + (q.y - my) * (q.y - my) + (q.z - mz) * (q.z - mz)));
			if (top + rad < -.15f) continue;
			vector<S> row;
			for (auto& q : col) if (q.r - sqrtf((q.x - mx) * (q.x - mx) + (q.y - my) * (q.y - my) + (q.z - mz) * (q.z - mz)) > max(top - 2 * rad - .13f, -.15f - rad)) row.push_back(q);
			for (int k = bz; k < min(bz + BZ, NZ); k++) for (int j = by; j < min(by + B, NY); j++) for (int i = bx; i < min(bx + B, W); i++) {
				float x = (i + .5f) * vox, y = (j + .5f) * vox, z = z0 + (k + .5f) * vz;
				float n1 = grad(x * f2, y * f2, z * f2, p2), n2 = grad(x * f2, y * f2 + 9, z * f2 + 4, p2);
				float wx = x + .07f * n1, wy = y + .05f * n2, wz = z + .07f * n2;
				float f = -.14f, soft = .3f, under = 0;
				for (auto& q : row) { float dx = wx - q.x, dy = wy - q.y, dz = wz - q.z, dd = dx * dx + dy * dy + dz * dz, l = q.r - f; if (l > 0 && dd < l * l) { f = q.r - sqrtf(dd); soft = q.soft; under = q.base; } }
				float up = ss(.02f, .42f, y - under) * (1 - soft);
				float n3 = grad(x * f3, y * f3 * 1.7f, z * f3, p3), n4 = grad(x * f4, y * f4 * 1.5f, z * f4, p4);
				if (f < .14f) {
					float e = (cell(wx * f3, wy * f3, wz * f3, p3) - .6f) * .075f + (cell(wx * f4, wy * f4, wz * f4, p4) - .6f) * .045f;
					float w = n3 * .10f + n4 * .075f;
					if (mid) { e += (cell(wx * f5, wy * f5, wz * f5, p5) - .6f) * .024f; w += grad(x * f5, y * f5 * 1.3f, z * f5, p5) * .05f; }
					if (fine) { e += (cell(wx * f6, wy * f6, wz * f6, p6) - .6f) * .012f; w += grad(x * f6, y * f6 * 1.2f, z * f6, p6) * .028f; }
					// Crisp billowing crowns above, torn and misty below.
					f += e * (.35f + .65f * up) + w * (1.15f - .85f * up);
				}
				// Flat underneath, though never ruled with a line.
				f = min(f, (y - under - .035f + n1 * .09f + n3 * .05f + n4 * .02f) * .7f);
				if (f <= 0) continue;
				float t = f / (.05f + .16f * (1 - up));
				float a = .07f * ss(0, .25f, t) + .93f * ss(.05f, 1.f, t) * (1 - .55f * soft);
				den[id(i, j, k)] = uint8_t(min(a, 1.f) * 255 + .5f);
			}
		}
	}
	fprintf(stderr, "grown\n");
	// Optical depth toward each sun and straight up, slice below slice.
	const float SIG = 34;                        // per km at full density
	const float sun[2][3] = {{.40f, .80f, -.45f}, {.93f, .22f, .30f}};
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
				if (y < 0) continue; if (y >= NY - 2) break;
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
				float hh = min(y * vox / .9f, 1.f);
				float am = .40f + .42f * expf(-t[2] * .16f) + .22f * hh;
				acc[0] += tr * al * s0; acc[1] += tr * al * s1; acc[2] += tr * al * am;
				tr *= 1 - al; if (tr < .004f) break;
			}
			float* o = &out[(size_t(r) * W + x) * 4]; float cv = 1 - tr;
			for (int c = 0; c < 3; c++) o[c] = cv > 1e-4f ? acc[c] / cv : 0;
			o[3] = cv;
		}
	}
	FILE* f = fopen(argv[6], "wb"); int hd[2] = {W, H}; fwrite(hd, 4, 2, f); fwrite(&e0, 4, 1, f); fwrite(&e1, 4, 1, f); fwrite(out.data(), 4, out.size(), f); fclose(f);
}
