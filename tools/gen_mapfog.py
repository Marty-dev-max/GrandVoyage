"""Held map textures (0.1.68): writes assets/ui/mapfog.png and assets/ui/mapparch.png.
   python3 tools/gen_mapfog.py   then   ROBLOX_API_KEY=... python3 tools/upload_images.py assets/ui src/shared/Config/UIImages.lua
mapfog   = 2x2 atlas of 256 px cloud blobs (sepia, mottled like a satellite view of cloud cover, soft scalloped edge);
           the held map lays them over the parts of the sea you have not found yet.
mapparch = 512 px tileable parchment grain (fibres + blotches, light), tinted by the map frame."""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'ui')
rng = np.random.default_rng(7)


def value_noise(n, cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells + 1, cells + 1))
    g[-1, :], g[:, -1] = g[0, :], g[:, 0]  # tileable
    t = np.linspace(0, cells, n, endpoint=False)
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a = g[i][:, i]
    b = g[i][:, i + 1]
    c = g[i + 1][:, i]
    d = g[i + 1][:, i + 1]
    fx, fy = f[None, :], f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(n, base, octaves, seed):
    out, amp, tot = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        out += value_noise(n, base * 2 ** o, seed + o) * amp
        tot += amp
        amp *= 0.55
    return out / tot


def blob(n, seed):
    yy, xx = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    r = np.sqrt(xx ** 2 + yy ** 2)
    shape = fbm(n, 4, 5, seed)
    detail = fbm(n, 10, 4, seed + 50)
    # scalloped edge: the radius the cloud reaches wobbles with the noise
    edge = 0.74 + (shape - 0.5) * 0.5
    alpha = np.clip((edge - r) / 0.12, 0, 1)
    # mottled two-tone body: dark olive-brown with lighter sand-coloured breaks (reference: satellite clouds)
    dark = np.array([112, 92, 52]) / 255
    mid = np.array([150, 124, 72]) / 255
    light = np.array([214, 178, 112]) / 255
    m = np.clip((detail - 0.5) * 2.6 + 0.5, 0, 1)[..., None]
    col = dark * (1 - m) + mid * m
    breaks = np.clip((shape * 0.6 + detail * 0.4 - 0.62) / 0.06, 0, 1)[..., None]
    col = col * (1 - breaks * 0.8) + light * breaks * 0.8
    # contour lines where the shade steps, like the reference's ink outlines
    lines = np.abs(((detail * 9) % 1) - 0.5) < 0.04
    col[lines] *= 0.82
    rgba = np.dstack([col, alpha])
    return (rgba * 255).astype(np.uint8)


def parchment(n):
    g = fbm(n, 3, 5, 99)
    fib = value_noise(n, 64, 123)
    v = 0.86 + (g - 0.5) * 0.22 + (fib - 0.5) * 0.05
    spots = fbm(n, 6, 3, 300)
    v -= np.clip((spots - 0.7) * 1.2, 0, 0.07)
    v = np.clip(v, 0, 1)
    rgb = np.dstack([v, v * 0.97, v * 0.92])
    return (rgb * 255).astype(np.uint8)


def main():
    os.makedirs(OUT, exist_ok=True)
    atlas = np.zeros((512, 512, 4), np.uint8)
    for k in range(4):
        atlas[(k // 2) * 256:(k // 2 + 1) * 256, (k % 2) * 256:(k % 2 + 1) * 256] = blob(256, 11 + k * 17)
    Image.fromarray(atlas, 'RGBA').save(os.path.join(OUT, 'mapfog.png'))
    Image.fromarray(parchment(512), 'RGB').save(os.path.join(OUT, 'mapparch.png'))
    print('wrote mapfog.png, mapparch.png')


if __name__ == '__main__':
    main()
