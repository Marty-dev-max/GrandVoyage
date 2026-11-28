"""Soft mist blob (0.1.32, owner: the Crimson Wall should be wrapped in drifting fog, not cloud blocks).
White RGB with a soft, lumpy alpha: Controllers/Backflow draws it on BillboardGuis along the wall (Config/Textures
mist_blob). python tools/gen_mist.py -> assets/vfx/mist_blob.png (numpy + PIL), then upload it."""
import os
import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(1128)
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1  # -1..1


def noise(scale):
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt(fx ** 2 + fy ** 2)
    amp = np.exp(-((r - scale) / (scale * 0.6)) ** 2)
    out = np.real(np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((N, N)))))
    return out / (np.abs(out).max() + 1e-9)


# a wide soft ellipse, its rim broken up by two octaves of noise (lumpy, cloud-like)
d = np.sqrt((x / 0.95) ** 2 + (y / 0.62) ** 2)
d += 0.22 * noise(4) + 0.1 * noise(10)
a = np.clip(1 - d, 0, 1)
a = a ** 1.4 * (0.85 + 0.15 * noise(7))
a = np.clip(a / a.max(), 0, 1)
rgba = np.zeros((N, N, 4), np.uint8)
rgba[..., :3] = 255
rgba[..., 3] = (a * 255).astype(np.uint8)
os.makedirs("assets/vfx", exist_ok=True)
Image.fromarray(rgba, "RGBA").save("assets/vfx/mist_blob.png")
print("wrote assets/vfx/mist_blob.png")
