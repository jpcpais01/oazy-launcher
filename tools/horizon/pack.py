"""Packs the Horizon bakes into the textures the wallpaper reads.

  python3 pack.py clouds <out dir> <raw>...   path traced clouds (cloud.cpp)
  python3 pack.py range <out dir> <raw>       mountains and hills (range.cpp)
  python3 pack.py noise <out dir>             the shared tiling noise
"""
import sys
import numpy as np
from PIL import Image


def save(path, a):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path)


def shift(a, dy, dx):
    return np.roll(a, (dy, dx), (0, 1))


def blur(a, passes=1):
    for _ in range(passes):
        for ax in (0, 1):
            a = 0.25 * np.roll(a, 1, ax) + 0.5 * a + 0.25 * np.roll(a, -1, ax)
    return a


def denoise(a):
    """Edge-aware wavelet filter: takes the path tracer's grain, keeps every puff."""
    al = a[..., 3:4]
    c = a[..., :3].astype(np.float32)
    k = [1 / 16, 1 / 4, 3 / 8, 1 / 4, 1 / 16]
    for level, sigma in enumerate((0.55, 0.26, 0.13)):
        step = 1 << level
        w0 = blur(al, 2) + 1e-4
        guide = blur(c * al, 2) / w0
        acc = np.zeros_like(c)
        tot = np.zeros_like(al)
        for i in range(5):
            for j in range(5):
                dy, dx = (i - 2) * step, (j - 2) * step
                g = shift(guide, dy, dx)
                d = ((g - guide) ** 2).sum(-1, keepdims=True)
                w = k[i] * k[j] * np.exp(-d / (sigma * sigma * 0.12)) * shift(al, dy, dx)
                acc += shift(c, dy, dx) * w
                tot += w
        c = np.where(tot > 1e-5, acc / np.maximum(tot, 1e-5), c)
    return np.concatenate([c, al], -1)


def spread(a):
    """Carry the edge colours outward, so filtering never picks up black."""
    al = a[..., 3:4]
    num, den = a[..., :3] * al, al.copy()
    out = np.where(al > 0.02, a[..., :3], 0)
    done = al > 0.02
    for n in (1, 2, 4, 8, 16):
        num, den = blur(num, n), blur(den, n)
        fill = (den > 1e-4) & ~done
        out = np.where(fill, num / np.maximum(den, 1e-4), out)
        done = done | fill
    mean = (a[..., :3] * al).sum((0, 1)) / al.sum()
    return np.concatenate([np.where(done, out, mean), al], -1)


def clouds(out, raws):
    for path in raws:
        a = np.fromfile(path, np.float32)
        h = int(round((len(a) / 8) ** 0.5))
        a = a.reshape(h, h * 2, 4)
        a[..., 3:4] = np.clip(blur(a[..., 3:4]), 0, 1)
        a = spread(denoise(a))
        a[..., :3] = np.sqrt(a[..., :3] / 2)
        n = path.rsplit("/", 1)[-1].split(".")[0].lstrip("c")
        # Empty sky above and below is cut off: only keep the band used.
        rows = np.where(a[..., 3].max(1) > 0.004)[0]
        top, bot = max(rows[0] - h // 40, 0), min(rows[-1] + h // 40, h)
        bot = top + (bot - top) // 4 * 4
        save(f"{out}/cloud_{n}.png", a[top:bot])


def mountains(out, raw):
    a = np.fromfile(raw, np.float32).reshape(320, 3456, 8)
    al = a[..., 3:4]
    colour = spread(a[..., :4])
    light = spread(np.concatenate([a[..., 4:7], al], -1))
    dist = spread(np.concatenate([np.repeat(a[..., 7:8], 3, -1), al], -1))[..., :1]
    colour[..., :3] = np.sqrt(np.clip(colour[..., :3], 0, 1))
    save(f"{out}/range_colour.png", colour)
    save(f"{out}/range_light.png", np.concatenate([light[..., :3], dist], -1))


def fbm(n, fx, fy, octaves, gain, rng):
    """Tiling gradient noise."""
    y, x = np.mgrid[0:n, 0:n] / n
    s, amp = np.zeros((n, n)), 1.0
    for _ in range(octaves):
        g = rng.uniform(0, 2 * np.pi, (fy, fx))
        px, py = x * fx, y * fy
        ix, iy = px.astype(int), py.astype(int)
        u, v = px - ix, py - iy

        def dot(a, b):
            t = g[(iy + b) % fy, (ix + a) % fx]
            return np.cos(t) * (u - a) + np.sin(t) * (v - b)
        su, sv = (t * t * t * (t * (t * 6 - 15) + 10) for t in (u, v))
        s += amp * ((dot(0, 0) * (1 - su) + dot(1, 0) * su) * (1 - sv) + (dot(0, 1) * (1 - su) + dot(1, 1) * su) * sv)
        fx, fy, amp = fx * 2, fy * 2, amp * gain
    s -= s.mean()
    return np.clip(0.5 + s / (s.std() * 5), 0, 1)


def noise(out):
    rng = np.random.default_rng(4)
    n = 512
    save(f"{out}/noise.png", np.stack([
        fbm(n, 3, 3, 4, 0.45, rng), fbm(n, 5, 5, 5, 0.5, rng),
        fbm(n, 3, 14, 5, 0.6, rng), fbm(n, 6, 6, 5, 0.6, rng)], -1))


if __name__ == "__main__":
    kind, out = sys.argv[1], sys.argv[2]
    if kind == "clouds":
        clouds(out, sys.argv[3:])
    elif kind == "range":
        mountains(out, sys.argv[3])
    else:
        noise(out)
