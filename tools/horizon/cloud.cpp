// Sculpts and lights one cumulus cloud for the Horizon wallpaper.
//
// The cloud is a heap of spheres on spheres (the way cumulus towers grow),
// roughened with cellular noise and cut flat at its base, turned into a grid
// of densities. Light is then path traced through it: many bounces, so it
// glows from inside the way real cloud does. Four things are kept per pixel:
//   noon sun, low sun (from the right and behind), sky light, coverage
// The wallpaper tints and adds them live for any hour (see sky_back.gdshader).
//
//   g++ -O3 -march=native -fopenmp cloud.cpp -o cloud
//   ./cloud <seed> <kind 0-3> <width> <paths per pixel> <out.raw>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>
#include <vector>
using namespace std;

struct V { float x, y, z; };
static V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V operator*(V a, float k) { return {a.x * k, a.y * k, a.z * k}; }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V norm(V a) { return a * (1.f / sqrtf(dot(a, a))); }
static float sstep(float a, float b, float x) { x = min(max((x - a) / (b - a), 0.f), 1.f); return x * x * (3 - 2 * x); }

static uint32_t SEED;
static inline uint32_t h3(int x, int y, int z) {
	uint32_t h = uint32_t(x) * 374761393u + uint32_t(y) * 668265263u + uint32_t(z) * 2147483647u + SEED * 1274126177u;
	h = (h ^ (h >> 13)) * 1274126177u;
	h ^= h >> 16; h *= 2246822519u; h ^= h >> 13;
	return h;
}
static float vnoise(V p) {
	int X = floorf(p.x), Y = floorf(p.y), Z = floorf(p.z);
	float fx = p.x - X, fy = p.y - Y, fz = p.z - Z;
	auto q = [](float t) { return t * t * t * (t * (t * 6 - 15) + 10); };
	float u = q(fx), v = q(fy), w = q(fz), s = 0;
	for (int i = 0; i < 8; i++) {
		int a = i & 1, b = (i >> 1) & 1, c = i >> 2;
		uint32_t h = h3(X + a, Y + b, Z + c);
		V g = {float(h & 1023) / 511.5f - 1, float((h >> 10) & 1023) / 511.5f - 1, float((h >> 20) & 1023) / 511.5f - 1};
		s += (a ? u : 1 - u) * (b ? v : 1 - v) * (c ? w : 1 - w) * (g.x * (fx - a) + g.y * (fy - b) + g.z * (fz - c));
	}
	return s; // about -0.7..0.7
}
// Round bumps with creases between them, 0..1.
static float puffs(V p) {
	int X = floorf(p.x), Y = floorf(p.y), Z = floorf(p.z);
	float best = 9;
	for (int c = -1; c <= 1; c++) for (int b = -1; b <= 1; b++) for (int a = -1; a <= 1; a++) {
		uint32_t h = h3(X + a, Y + b, Z + c);
		float dx = X + a + float(h & 1023) / 1023.f - p.x, dy = Y + b + float((h >> 10) & 1023) / 1023.f - p.y, dz = Z + c + float((h >> 20) & 1023) / 1023.f - p.z;
		best = min(best, dx * dx + dy * dy + dz * dz);
	}
	return max(0.f, 1.f - best * 1.1f);
}

int W, H, D;
static float VOX;
vector<uint8_t> dens;      // full grid, density
int w2, h2, d2;
vector<float> gap;         // half grid, safe distance to the nearest cloud
vector<float> lit[2];      // half grid, how much of each sun arrives
const float SIGMA = 150.f;

static inline float dens_at(V p) {
	int x = p.x / VOX, y = p.y / VOX, z = p.z / VOX;
	if (p.x < 0 || p.y < 0 || p.z < 0 || x >= W || y >= H || z >= D) return 0;
	return dens[(size_t(z) * H + y) * W + x] * (1 / 255.f);
}
static inline float tri(const vector<float>& g, V p) {
	float x = min(max(p.x / (2 * VOX) - .5f, 0.f), w2 - 1.001f), y = min(max(p.y / (2 * VOX) - .5f, 0.f), h2 - 1.001f), z = min(max(p.z / (2 * VOX) - .5f, 0.f), d2 - 1.001f);
	int X = x, Y = y, Z = z; x -= X; y -= Y; z -= Z;
	const float* a = &g[(size_t(Z) * h2 + Y) * w2 + X]; const float* b = a + size_t(h2) * w2;
	auto l = [](float p, float q, float t) { return p + (q - p) * t; };
	return l(l(l(a[0], a[1], x), l(a[w2], a[w2 + 1], x), y), l(l(b[0], b[1], x), l(b[w2], b[w2 + 1], x), y), z);
}
static float hg(float mu, float g) { float d = 1 + g * g - 2 * g * mu; return (1 - g * g) / (12.5664f * d * sqrtf(d)); }

int main(int argc, char** argv) {
	SEED = atoi(argv[1]); int kind = atoi(argv[2]); W = atoi(argv[3]); H = W / 2; D = W / 2; int spp = atoi(argv[4]);
	VOX = 1.f / H;
	mt19937 rng(SEED * 7919 + 13);
	auto U = [&](float a, float b) { return a + (b - a) * float(rng() >> 8) / 16777216.f; };
	struct S { V c; float r; };
	vector<S> all, level;
	const float base = 0.16f;
	// The big swells along the base: a few heads of different heights, the
	// tallest off-centre, trailing away into low puffs.
	float span = kind == 0 ? .78f : kind == 1 ? .74f : kind == 2 ? .82f : .5f;
	float tall = kind == 0 ? .185f : kind == 1 ? .15f : kind == 2 ? .085f : .115f;
	int n0 = kind == 0 ? 22 : kind == 1 ? 19 : kind == 2 ? 21 : 9;
	int heads = kind == 3 ? 1 : 3;
	float hx[3], hw[3], hh[3];
	float side = U(0, 1) < .5f ? -1 : 1;
	for (int i = 0; i < 3; i++) {
		hx[i] = side * (i == 0 ? U(-.25f, .1f) : i == 1 ? U(.3f, .55f) : U(-.75f, -.45f));
		hw[i] = U(.15f, .26f);
		hh[i] = i == 0 ? 1.f : i == 1 ? U(.55f, .8f) : U(.35f, .6f);
	}
	for (int i = 0; i < n0; i++) {
		float u = (i + U(.2f, .8f)) / n0 * 2 - 1;
		float env = .3f * (1 - u * u);
		for (int k = 0; k < heads; k++) env = max(env, hh[k] * expf(-(u - hx[k]) * (u - hx[k]) / (2 * hw[k] * hw[k])));
		float r = max(tall * (.3f + .7f * env) * U(.75f, 1.15f), .03f) * (1 - .55f * u * u * u * u);
		V c = {1 + u * span, base + r * U(.2f, .6f), .5f + U(-.13f, .13f)};
		level.push_back({c, r});
		// Towers climb where it is tallest, leaning a little downwind.
		int storeys = kind == 2 ? 0 : int(env * (kind == 0 ? 3.4f : 2.5f) + U(-.4f, .4f));
		for (int k = 0; k < storeys; k++) {
			float r2 = r * U(.68f, .95f);
			c = {c.x + U(-.05f, .065f), c.y + r * U(.6f, .85f), .5f + U(-.09f, .09f)};
			r = r2;
			level.push_back({c, r});
		}
	}
	all = level;
	for (int lv = 0; lv < 2; lv++) {
		vector<S> next;
		int kids = lv == 0 ? 22 : 13;
		for (auto& s : level) for (int k = 0; k < kids; k++) {
			float cy = U(-.25f, 1), a = U(0, 6.2832f), sy = sqrtf(1 - cy * cy);
			V d = {cosf(a) * sy, cy, sinf(a) * sy};
			float r = s.r * U(.26f, .5f);
			next.push_back({s.c + d * (s.r * .92f), r});
		}
		all.insert(all.end(), next.begin(), next.end());
		level = next;
	}
	size_t N = size_t(W) * H * D;
	dens.assign(N, 0);
	w2 = W / 2; h2 = H / 2; d2 = D / 2;
	gap.assign(size_t(w2) * h2 * d2, 0);
	// Block by block, so each voxel only looks at the spheres near it.
	const int B = 8;
	const float br = B * VOX * 1.7321f; // a block's half diagonal
	#pragma omp parallel for collapse(2) schedule(dynamic, 4)
	for (int bz = 0; bz < d2; bz += B) for (int by = 0; by < h2; by += B) for (int bx = 0; bx < w2; bx += B) {
		V m = {(bx + B * .5f) * 2 * VOX, (by + B * .5f) * 2 * VOX, (bz + B * .5f) * 2 * VOX};
		float top = -9;
		for (auto& s : all) { V q = m - s.c; float lim = s.r - top; if (lim > 0 && dot(q, q) < lim * lim) top = s.r - sqrtf(dot(q, q)); }
		float reach = top + .115f + br;     // could warp and noise reach in here?
		reach = min(reach, m.y + B * VOX - (base - .04f));
		vector<S> row;
		if (reach > 0) {
			float cut = max(top - 2 * br - .125f, -.115f - br);
			for (auto& s : all) { V q = m - s.c; float lim = s.r - cut; if (lim > 0 && dot(q, q) < lim * lim) row.push_back(s); }
			sort(row.begin(), row.end(), [](const S& a, const S& b) { return a.r > b.r; });
		}
		for (int zz = bz; zz < min(bz + B, d2); zz++) for (int yy = by; yy < min(by + B, h2); yy++) for (int xx = bx; xx < min(bx + B, w2); xx++) {
			gap[(size_t(zz) * h2 + yy) * w2 + xx] = reach < 0 ? -reach : 0;
			if (reach < 0) continue;
			for (int k = 0; k < 8; k++) {
				int x = xx * 2 + (k & 1), y = yy * 2 + ((k >> 1) & 1), z = zz * 2 + (k >> 2);
				V p = {(x + .5f) * VOX, (y + .5f) * VOX, (z + .5f) * VOX};
				// A slow warp so no two swells look alike.
				V wq = p * 5.f;
				V pw = p + V{vnoise(wq), vnoise(wq + V{9, 2, 4}) * .6f, vnoise(wq + V{3, 8, 1})} * .05f;
				float f = -.1f;
				for (auto& s : row) { V q = pw - s.c; float dd = dot(q, q), lim = s.r - f; if (lim > 0 && dd < lim * lim) { f = s.r - sqrtf(dd); if (f > .08f) break; } }
				if (f < -.05f) continue;
				if (f < .06f) {
					float b = puffs(p * 17.f) * .5f + puffs(p * 36.f + V{3, 1, 7}) * .28f + puffs(p * 78.f + V{5, 9, 2}) * .15f + puffs(p * 160.f) * .07f;
					f += (b - .52f) * .07f;
				}
				// Crisp crowns; softer, fraying skirts lower down.
				float up = sstep(base, base + .22f, p.y), fray = 0;
				if (f < .08f || p.y < base + .06f) fray = vnoise(p * 22.f) * .6f + vnoise(p * 47.f) * .35f + vnoise(p * 98.f) * .2f;
				f += fray * .03f * (1 - up);
				float edge = .008f + .03f * (1 - up);
				float dn = sstep(0, edge, f);
				float fl = p.y - base + (p.y < base + .09f ? vnoise(p * 7.f) * .035f + fray * .02f : 0);
				dn *= sstep(-.012f, .03f, fl);
				dens[(size_t(z) * H + y) * W + x] = uint8_t(dn * 255 + .5f);
			}
		}
	}
	// Half-size copy, and each sun swept through it slice by slice.
	vector<float> dh(size_t(w2) * h2 * d2);
	#pragma omp parallel for
	for (int z = 0; z < d2; z++) for (int y = 0; y < h2; y++) for (int x = 0; x < w2; x++) {
		int s = 0;
		for (int k = 0; k < 8; k++) s += dens[(size_t(z * 2 + (k >> 2)) * H + y * 2 + ((k >> 1) & 1)) * W + x * 2 + (k & 1)];
		dh[(size_t(z) * h2 + y) * w2 + x] = s / 2040.f;
	}
	V sun[2] = {norm({.42f, .78f, -.46f}), norm({.86f, .17f, .30f})};
	for (int L = 0; L < 2; L++) {
		auto& T = lit[L]; T.assign(dh.size(), 1);
		V s = sun[L]; int ax = L == 0 ? 1 : 0; // sweep along its main axis
		int n = ax == 1 ? h2 : w2;
		float m = ax == 1 ? s.y : s.x; float ds = 2 * VOX / m;
		float ox = s.x / m, oy = s.y / m, oz = s.z / m;
		int nb = ax == 1 ? w2 : h2;
		for (int i = n - 2; i >= 0; i--) {
			#pragma omp parallel for
			for (int z = 0; z < d2; z++) for (int b = 0; b < nb; b++) {
				float fb = b + (ax == 1 ? ox : oy), fz = z + oz;
				int B = floorf(fb), Z = floorf(fz); fb -= B; fz -= Z;
				auto g = [&](int bb, int zz) -> float {
					if (bb < 0 || zz < 0 || bb >= nb || zz >= d2) return 1;
					size_t id = ax == 1 ? (size_t(zz) * h2 + i + 1) * w2 + bb : (size_t(zz) * h2 + bb) * w2 + i + 1;
					return T[id] * expf(-SIGMA * dh[id] * ds);
				};
				float t = (g(B, Z) * (1 - fb) + g(B + 1, Z) * fb) * (1 - fz) + (g(B, Z + 1) * (1 - fb) + g(B + 1, Z + 1) * fb) * fz;
				T[ax == 1 ? (size_t(z) * h2 + i) * w2 + b : (size_t(z) * h2 + b) * w2 + i] = t;
			}
		}
	}
	fprintf(stderr, "lit\n");
	vector<float> out(size_t(W) * H * 4);
	#pragma omp parallel for schedule(dynamic, 4)
	for (int py = 0; py < H; py++) {
		mt19937 r2(py * 9781 + SEED);
		auto R = [&]() { return (float(r2() >> 8) + .5f) / 16777216.f; };
		for (int px = 0; px < W; px++) {
			float sum[4] = {0, 0, 0, 0};
			for (int s = 0; s < spp; s++) {
				V p = {(px + R()) * VOX, 1 - (py + R()) * VOX, 0}, d = {0, 0, 1};
				bool hit = false;
				for (int bounce = 0; bounce < 90; bounce++) {
					bool in = false;
					while (p.x >= 0 && p.x < 2 && p.y >= 0 && p.y < 1 && p.z >= 0 && p.z < 1) {
						float g = gap[(size_t(p.z / (2 * VOX)) * h2 + size_t(p.y / (2 * VOX))) * w2 + size_t(p.x / (2 * VOX))];
						if (g > .006f) { p = p + d * (g - .003f); continue; }
						p = p + d * (-logf(R()) / SIGMA);
						if (R() < dens_at(p)) { in = true; break; }
					}
					if (!in) {
						// Out into the open: brightest straight up, dim below.
						if (hit) sum[2] += d.y > 0 ? .72f + .38f * d.y : .72f + .47f * d.y;
						break;
					}
					if (!hit) { hit = true; sum[3] += 1; }
					for (int L = 0; L < 2; L++) {
						float mu = dot(d, sun[L]);
						// Later bounces have forgotten where they came from.
						float ph = bounce < 3 ? .7f * hg(mu, .65f) + .3f * hg(mu, -.15f) : hg(mu, .3f);
						sum[L] += ph * tri(lit[L], p) * 3.14159f;
					}
					float g = bounce < 3 ? .6f : .3f, xi = R(), q = (1 - g * g) / (1 - g + 2 * g * xi);
					float ct = (1 + g * g - q * q) / (2 * g), st = sqrtf(max(0.f, 1 - ct * ct)), a = 6.28318f * R();
					V t1 = fabsf(d.x) > .7f ? norm({d.z, 0, -d.x}) : norm({0, d.z, -d.y});
					V t2 = {d.y * t1.z - d.z * t1.y, d.z * t1.x - d.x * t1.z, d.x * t1.y - d.y * t1.x};
					d = norm(d * ct + t1 * (st * cosf(a)) + t2 * (st * sinf(a)));
				}
			}
			float* o = &out[(size_t(py) * W + px) * 4];
			float a = sum[3];
			for (int c = 0; c < 3; c++) o[c] = a > 0 ? sum[c] / a : 0;
			o[3] = a / spp;
		}
	}
	FILE* f = fopen(argv[5], "wb"); fwrite(out.data(), 4, out.size(), f); fclose(f);
}
