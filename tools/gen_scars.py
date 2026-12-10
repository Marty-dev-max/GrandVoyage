"""Face scar images (0.1.350-remake, owner: scars as a picture painted on the face, not voxel plates).

One full-face PNG per Looks.Scars entry (2..15) -> assets/faces/scar<i>.png. VoxelChar puts it on a FaceLayer
plate over the whole face, BEHIND the eye / mouth layers (the eyes stay readable where a cut crosses them).
The texture is light (near white core, grey rim): the game tints it with a skin-based scar colour (Decal.Color3
multiplies), so one image works on every skin tone.

Coordinates are the old 32-grid of FineVox (P 0..31 = screen left -> right, Q 0..31 = bottom -> top), so the
cuts sit where the voxel ones did. "(L)" = screen-left, "(R)" = its mirror.

    python tools/gen_scars.py            (then upload assets/faces/scar*.png and add the ids to Config/FaceImages)
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'faces')
SIZE = 256
SS = 4  # supersampling
W = SIZE * SS

CORE = (255, 232, 232, 240)
RIM = (150, 96, 104, 215)
STITCH = (74, 42, 50, 245)


def pt(p, q):
    """32-grid cell -> supersampled pixel."""
    return ((p + 0.5) / 32 * W, (1 - (q + 0.5) / 32) * W)


def taper_poly(a, b, width, ends=0.18):
    """A cut from a to b: widest in the middle, sharp at both ends."""
    (x0, y0), (x1, y1) = a, b
    length = math.hypot(x1 - x0, y1 - y0)
    nx, ny = -(y1 - y0) / length, (x1 - x0) / length
    n = 24
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        k = math.sin(math.pi * t) ** 0.55
        k = max(k, ends if 0 < i < n else 0)
        hw = width * k / 2
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        left.append((x + nx * hw, y + ny * hw))
        right.append((x - nx * hw, y - ny * hw))
    return left + right[::-1]


def cut(d, a, b, width=1.6):
    """One raised scar line: dark rim, light core, a thin highlight down its middle."""
    a, b = pt(*a), pt(*b)
    u = W / 32
    d.polygon(taper_poly(a, b, width * u * 1.55), fill=RIM)
    d.polygon(taper_poly(a, b, width * u), fill=CORE)
    d.polygon(taper_poly(a, b, width * u * 0.28), fill=(255, 250, 250, 255))


def stitches(d, a, b, every):
    (p0, q0), (p1, q1) = a, b
    n = math.hypot(p1 - p0, q1 - q0)
    nx, ny = -(q1 - q0) / n, (p1 - p0) / n
    k = every
    while k < n - every / 2:
        t = k / n
        p, q = p0 + (p1 - p0) * t, q0 + (q1 - q0) * t
        s, e = pt(p - nx * 1.7, q - ny * 1.7), pt(p + nx * 1.7, q + ny * 1.7)
        d.line([s, e], fill=STITCH, width=int(W / 32 * 0.55))
        for c in (s, e):
            r = W / 32 * 0.32
            d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=STITCH)
        k += every


SCAR_L = {
    2: lambda d: cut(d, (7, 28), (11, 5)),  # Eye Slash: straight down through the eye
    4: lambda d: cut(d, (2.5, 11.5), (10.5, 8)),  # Cheek Cut
    6: lambda d: (cut(d, (3, 10.5), (9.5, 4)), cut(d, (3, 4), (9.5, 10.5))),  # Cross Scar on the cheek
    8: lambda d: (cut(d, (4, 29), (13, 6), 1.5), stitches(d, (4, 29), (13, 6), 3.6)),  # Stitched
    10: lambda d: (cut(d, (1, 17), (4, 5), 1.1), cut(d, (4.2, 18), (7.2, 5), 1.1), cut(d, (7.4, 17), (10.4, 6), 1.1)),  # Claws
}
SCAR_FIXED = {
    12: lambda d: cut(d, (11, 14.5), (20.5, 17.5)),  # Nose Bridge
    13: lambda d: cut(d, (17, 5), (15, 0.3), 1.4),  # Chin Nick
    14: lambda d: cut(d, (19.5, 12.5), (18.3, 4.5), 1.1),  # Lip Scar
    15: lambda d: (cut(d, (8, 26), (15.5, 24), 1.5), cut(d, (15, 24.2), (23, 26.5), 1.5)),  # Forehead Scar (jagged)
}


def render(fn):
    img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    fn(ImageDraw.Draw(img))
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.35))
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, fn in SCAR_L.items():
        img = render(fn)
        img.save(os.path.join(OUT, f'scar{i}.png'))
        img.transpose(Image.FLIP_LEFT_RIGHT).save(os.path.join(OUT, f'scar{i + 1}.png'))  # the (R) entry
    for i, fn in SCAR_FIXED.items():
        render(fn).save(os.path.join(OUT, f'scar{i}.png'))
    print('scars written to', os.path.abspath(OUT))


if __name__ == '__main__':
    main()
