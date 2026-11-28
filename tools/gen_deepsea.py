"""Deep-sea ripple texture (0.1.32, owner reference: a dark open ocean with fine wind ripples, light catching the
crests in thin broken streaks). Writes a tileable color map (neutral, Part.Color tints it: VoxelSea's navy ramp) and
a matching normal map for the GV_DeepSea MaterialVariant that Controllers/VoxelSea puts on the sea blocks.

    python tools/gen_deepsea.py            (numpy + PIL; Blender's python + PYTHONPATH gv-pylib works)
    -> assets/water/deepsea_color.png, assets/water/deepsea_normal.png
Upload the color map, then set its id in Config/WaterTextures (deepsea_color) and in default.project.json
MaterialService.GV_DeepSea.ColorMap (the normal map is not used: on 4-stud blocks it read as fish scales).
"""
import os
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(20261128)
y, x = np.mgrid[0:N, 0:N] / N  # 0..1, tileable when every frequency is an integer


def periodic_noise(scale, aniso=(1.0, 1.0)):
    """band-limited noise that tiles: random spectrum, kept around `scale` cycles per tile"""
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt((fx * aniso[0]) ** 2 + (fy * aniso[1]) ** 2)
    amp = np.exp(-((r - scale) / (scale * 0.45)) ** 2)
    spec = amp * np.exp(2j * np.pi * rng.random((N, N)))
    out = np.real(np.fft.ifft2(spec))
    return (out - out.mean()) / (out.std() + 1e-9)


# long swell + wind ripples stretched across the wind (x), a few directions so it never reads as stripes
h = 0.55 * periodic_noise(4, (1.6, 1.0))
h += 0.45 * periodic_noise(11, (2.0, 0.7))
h += 0.25 * periodic_noise(26, (2.4, 0.6))
h += 0.10 * periodic_noise(70, (1, 1))
h = (h - h.min()) / (h.max() - h.min())

# crests: thin ridges of the ripple layer where the swell is high -> broken light streaks
rip = periodic_noise(13, (2.6, 0.5))
ridge = 1 - np.abs(np.tanh(rip * 1.6))
ridge = np.clip((ridge - 0.6) / 0.4, 0, 1) ** 1.5
glint = ridge * np.clip((h - 0.45) / 0.4, 0, 1)

# color: neutral grey-blue around 0.7 (tinted by Part.Color), dark troughs, bright glints
v = 0.42 + 0.46 * h + 0.45 * glint
v = np.clip(v, 0, 1)
rgb = np.stack([v * 0.96, v * 0.99, v], axis=-1)
os.makedirs("assets/water", exist_ok=True)
Image.fromarray((rgb * 255).astype(np.uint8)).save("assets/water/deepsea_color.png")

# normal map from the height (wrapping gradients so it tiles)
hh = h + 0.35 * ridge
dx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 6.0
dy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 6.0
nz = np.ones_like(hh)
n = np.stack([-dx, dy, nz], axis=-1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save("assets/water/deepsea_normal.png")
print("wrote assets/water/deepsea_color.png + deepsea_normal.png", float(v.min()), float(v.max()))
