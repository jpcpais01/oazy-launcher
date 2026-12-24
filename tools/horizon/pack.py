"""Packs the Horizon bakes into the textures the wallpaper reads.

  python3 pack.py clouds <out dir> <raw>...   bands of cloud, farthest first (field.cpp)
  python3 pack.py cirrus <out dir>            wind-swept ice clouds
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
    """The bands, farthest first. Prints the view slopes sky_clouds.gd needs."""
    for i, path in enumerate(raws):
        b = open(path, "rb").read()
        w, h = np.frombuffer(b[:8], np.int32)
        low, high = np.frombuffer(b[8:16], np.float32)
        a = np.frombuffer(b[16:], np.float32).reshape(h, w, 4)
        # Only keep the rows that hold any cloud.
        rows = np.where(a[..., 3].max(1) > 0.01)[0]
        top, bot = max(rows[0] - 4, 0), min(rows[-1] + 5, h)
        step = (high - low) / h
        a = spread(a[top:bot])
        a[..., :3] = np.sqrt(a[..., :3] / 2)
        save(f"{out}/clouds_{i}.png", a)
        print(i, f"{high - bot * step:.4f}, {high - top * step:.4f}", a.shape)


def gradient_field(x, y, fx, fy, octaves, gain, rng):
    """Tiling gradient noise."""
    s, amp = np.zeros(x.shape), 1.0
    for _ in range(octaves):
        g = rng.uniform(0, 2 * np.pi, (fy, fx))
        px, py = x * fx, y * fy
        ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
        u, v = px - ix, py - iy

        def dot(a, b):
            t = g[(iy + b) % fy, (ix + a) % fx]
            return np.cos(t) * (u - a) + np.sin(t) * (v - b)
        su, sv = (t * t * t * (t * (t * 6 - 15) + 10) for t in (u, v))
        s += amp * ((dot(0, 0) * (1 - su) + dot(1, 0) * su) * (1 - sv) + (dot(0, 1) * (1 - su) + dot(1, 1) * su) * sv)
        fx, fy, amp = fx * 2, fy * 2, amp * gain
    return (s - s.mean()) / s.std()


def cirrus(out):
    """High ice clouds. Broad wind bends the fall streaks, with finer
    turbulence breaking up the ends. Keep all fields periodic across x.
    """
    rng = np.random.default_rng(763)
    y, x = np.mgrid[0:672, 0:3072]
    x, y = (x + .5) / 3072, (y + .5) / 672

    def field(v, fx, fy, octaves=4, gain=.5):
        return gradient_field(x, v, fx, fy, octaves, gain, rng)

    wind = field(y, 3, 1, 4, .31)
    v = y + .036 * wind + .19 * np.sin(2 * np.pi * x - 1.8)
    v += .008 * field(v, 13, 4) + .003 * field(y, 62, 16, 3)
    # Patches of moisture with streaks that fray into the drier air.
    moisture = .78 * field(v, 8, 4) + .31 * field(y, 17, 7, 5, .61)
    fibers = .34 * field(v, 15, 27, 5, .65) + .16 * field(v, 31, 82, 3, .68)
    fringe = .32 * field(y, 39, 10, 5, .66)
    cover = np.clip(.25 + .35 * moisture + .27 * fringe, 0, 1)
    ice = cover * np.clip(.33 + .15 * moisture + .51 * fibers + .34 * fringe, 0, 1)
    Image.fromarray((ice * 255 + .5).astype(np.uint8)).save(f"{out}/cirrus.png")


def fbm(n, fx, fy, octaves, gain, rng):
    y, x = np.mgrid[0:n, 0:n] / n
    s = gradient_field(x, y, fx, fy, octaves, gain, rng)
    return np.clip(0.5 + s / 5, 0, 1)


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
    elif kind == "cirrus":
        cirrus(out)
    elif kind == "noise":
        noise(out)
    else:
        raise SystemExit(f"Unknown bake: {kind}")
