// Horizon and Ocean share a continuous sky. Grow three depth ranges
// offline so an animated desktop only has to composite the light maps.
// The camera scans a periodic volume horizontally. Its vertical rays
// converge on the observer, with lower clouds receding to the horizon.
//
// From tools/horizon (about 9 GB peak, run the bakes sequentially):
//   g++ -O3 -march=native -fopenmp field.cpp -o field
//   for i in 0 1 2; do ./field $i 1280 /tmp/sky$i.raw; done
//   python3 pack.py clouds ../../assets/horizon /tmp/sky{0,1,2}.raw
// Output: width, height, bottom and top slopes, then noon, low sun,
// skylight and coverage. pack.py prints the cropped slopes for SkyClouds.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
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
		{208, 27, 105, .40f, 4.2f, .22f},
		{379, 15, 35, .80f, 4.2f, .067f},
		{731, 10.8f, 19.1f, 1.23f, 5.25f, .048f}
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
	// Marine boundary layer. Moist patches drift at different depths.
	// Each patch sets only the available moisture and convection strength.
	// A continuous turbulent field shapes the actual cloud surfaces.
	struct Bank {
		float centre, width;     // fraction of the repeating panorama, half width
		float depth, reach;      // km
		float base, lift, humidity;
	};
	const vector<Bank> weather[] = {
		{
			{-.42f, .20f, 51, 15, 1.15f, 1.5f, .78f},
			{-.17f, .13f, 39, 9, 1.6f, 1.7f, .72f},
			{-.06f, .25f, 78, 20, 1.0f, 1.3f, .85f},
			{ .12f, .14f, 48, 13, 1.4f, 2.1f, 1.0f},
			{ .32f, .22f, 67, 25, 1.2f, 1.7f, .79f},
			{ .42f, .10f, 38, 9, 1.5f, 1.5f, .88f}
		}, {
			{-.36f, .17f, 25, 6, 1.7f, 1.2f, .90f},
			{-.15f, .12f, 21, 5, 1.8f, 1.6f, .78f},
			{ .00f, .09f, 28, 4, 1.6f, .8f, .65f},
			{ .132f, .141f, 22, 6, 1.4f, 2.1f, 1.02f},
			{ .34f, .10f, 27, 6, 1.5f, .9f, .76f},
			{ .47f, .09f, 20, 4, 1.9f, 1.8f, .88f}
		}, {
			{-.254f, .162f, 14.3f, 3.2f, 2.1f, 2.1f, 1.12f},
			{-.094f, .068f, 15.8f, 2.6f, 1.9f, .9f, .78f},
			{ .206f, .092f, 14.2f, 2.7f, 2.3f, 1.4f, .74f},
			{ .349f, .131f, 14.0f, 3.0f, 2.1f, 2.1f, 1.03f},
			{ .487f, .086f, 15.4f, 2.9f, 2.45f, 1.3f, .88f}
		}
	};
	vector<uint8_t> den(size_t(W) * NY * NZ, 0);
	auto id = [&](int x, int y, int z) { return (size_t(z) * NY + y) * W + x; };
	const int broad = P(.23f), roll = P(.65f), tuft = P(1.7f);
	const int fine = P(4.5f), detail = P(11), shred = P(26);
	#pragma omp parallel for schedule(dynamic)
	for (int k = 0; k < NZ; ++k) {
		float z = z0 + (k + .5f) * vz;
		for (int i = 0; i < W; ++i) {
			float u = (i + .5f) / W;
			float moisture = 0, bottom = 0, lift = 0;
			for (auto b : weather[band]) {
				float dx = remainderf(u - .5f - b.centre, 1.f) / b.width;
				float dz = (z - b.depth) / b.reach;
				float w = b.humidity * ss(1.f, .025f, dx * dx + dz * dz);
				moisture += w;
				bottom += w * b.base;
				lift += w * b.lift;
			}
			if (moisture < .06f) continue;
			bottom /= moisture;
			lift /= moisture;
			// A shared condensation level, buckled by the prevailing wind.
			float swell = grad(u * broad, 5.2f, z * .28f, broad);
			bottom += .45f * swell + .11f * grad(u * roll, 3.4f, z, roll);
			float supply = .56f * moisture + .8f * grad(u * broad, 7.6f, z * .34f, broad);
			int start = max(0, int((bottom - base - .32f) / vox));
			int end = min(NY, int((bottom - base + lift + .28f) / vox));
			for (int j = start; j < end; ++j) {
				float y = base + (j + .5f) * vox;
				float h = (y - bottom) / lift;
				float x = u - .27f * (y - bottom) / period;
				float a = grad(x * roll, y * .61f, z * .73f, roll);
				float b = grad(x * tuft, y * 1.94f, z * 1.8f, tuft);
				float v = y + .33f * a + .09f * b;
				float p = x + (.44f * b + .58f * a) / period;
				float q = z + .37f * a;
				float cap = cell(p * tuft, v * 1.7f, q * 1.7f, tuft) - .65f;
				float f = supply - (band == 0 ? .66f : .52f) + .93f * a + .42f * b + .48f * cap;
				f -= .52f * h + .33f * h * h;
				if (f < -.33f) continue;
				// Shear opens translucent gaps below turbulent sunlit crowns.
				float c = grad(p * fine, v * 6.7f, q * 4.5f, fine);
				float d = grad(x * detail, y * 16.f, z * 11.f, detail);
				float erosion = .29f * c + .165f * d;
				if (vox * 26.f < .5f) erosion += .09f * grad(x * shred, v * 34.f, z * 26.f, shred);
				f += erosion + .16f * (cell(p * fine, v * 4.5f, q * 4.5f, fine) - .65f);
				float floor_dist = y - bottom + .19f * a + .10f * b + .32f * erosion;
				float density = ss(0, .34f, f) * ss(-.095f, .17f, floor_dist);
				density *= ss(1.06f, .73f, h) * ss(.06f, .56f, moisture);
				den[id(i, j, k)] = uint8_t(255 * density + .5f);
			}
		}
	}
	fprintf(stderr, "grown\n");
	// Optical depth toward each sun and straight up, slice below slice.
	const float SIG = 15;                        // per km at full density
	const float sun[2][3] = {{.64f, .75f, -.06f}, {.93f, .22f, .30f}};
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
