"""Ink eyes (0.1.471-remake): manga-ink eyes for players, NPCs and monsters, drawn here as clean vector shapes.
   python tools/gen_eyes.py        -> assets/eyes/*.png (+ assets/eyes/sheet.png contact sheet)
   upload assets/eyes (not the sheet), ids go in src/shared/Config/Eyes.lua (Eyes.Images)
Look (owner's reference sheet, art style only, no copied character art): a heavy tapered upper lashline with a wing
past the outer corner and a few curled lashes on it, a thin crease line above, a thin lower lashline that leaves the
inner corner open, a BIG solid dark iris tucked under the upper lid with one round white highlight, thin long brows,
flat colours (no gradients), transparent background. All designs are this game's own.
Both eyes sit in one 512x256 image laid out like tools/gen_faces.py eyes (centres at 25% / 75% across, 58% down), so
VoxelChar puts them on the face where the old eye images were. Per style + expression there are 3 layers:
   ink<Style>_<e>_base   sclera + every ink line (untinted; Beast tints it, the ink stays dark)
   ink<Style>_<e>_pupil  the iris in WHITE (tinted in game) with the highlight cut out, clipped to the sclera
   ink<Style>_<e>_brow   the brows in WHITE: the game tints them (hair colour, darkened)
<e> = n neutral, a angry, s surprised, c closed (closed has no iris; its brow = the neutral brow).
Styles: Hero (round almond, hot-blooded), Fierce (narrow winged almond, iris half under the lid, low angled brows),
Bright (big round eyes, more curled lashes, lower lashes, a second small gleam), Beast (narrow, slit iris, for
animals; the sclera is tinted in game)."""
import math, os
from PIL import Image, ImageDraw, ImageChops

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'eyes')
SS = 4
EW, EH = 512, 256
CENTERS = ((EW * 0.25, EH * 0.58), (EW * 0.75, EH * 0.58))
INK = (38, 22, 40, 255)  # dark plum ink
WHITE = (255, 255, 255, 255)
HOLE = (0, 0, 0, 0)  # the iris highlight is a hole: the white sclera under it shows through

STYLES = {
    # rx: half width; inner / outer: corner heights (+ = down); top / bottom: lid curve controls; tw: lashline
    # thickness; wing: how far the lashline runs past the outer corner; lashes: curled lashes on the lashline;
    # ir: iris radius, iy: iris drop; crease: crease line gap (None = none); brow: centre line inner -> outer (x, y) +
    # control y, widths inner / outer
    'Hero': dict(rx=60, inner=8, outer=0, top=-62, bottom=48, tw=15, wing=16, lashes=2, ir=30, iy=2, crease=16,
                 brow=((-58, -74), (72, -80), -98), bwid=(10, 4)),
    'Fierce': dict(rx=66, inner=10, outer=-14, top=-36, bottom=30, tw=17, wing=26, lashes=1, ir=26, iy=-6, crease=13,
                   brow=((-70, -44), (76, -62), -66), bwid=(12, 4)),
    'Bright': dict(rx=56, inner=6, outer=-4, top=-74, bottom=58, tw=15, wing=12, lashes=4, ir=36, iy=4, crease=None,
                   brow=((-52, -92), (66, -98), -116), bwid=(7, 3), lower_lashes=True, gleam=True),
    'Beast': dict(rx=60, inner=12, outer=-14, top=-36, bottom=32, tw=17, wing=22, lashes=0, ir=0, iy=0, crease=12,
                  brow=((-68, -46), (74, -66), -68), bwid=(16, 6), slit=True),
}
EXPRS = ('n', 'a', 's', 'c')


def S(v):
    return v * SS


def canvas():
    return Image.new('RGBA', (EW * SS, EH * SS), (0, 0, 0, 0))


def qbez(a, c, b, n=28):
    return [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * c[0] + t * t * b[0],
             (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * c[1] + t * t * b[1]) for t in (i / n for i in range(n + 1))]


def outline(st, e):
    """(top, bottom) point lists inner -> outer in eye space (outer corner toward +x, y down)"""
    rx, inner, outer, top, bottom = st['rx'], st['inner'], st['outer'], st['top'], st['bottom']
    if e == 's':
        top, bottom, inner, outer = top * 1.25 - 6, bottom * 1.25, inner - 2, outer - 4
    I, O = (-rx, inner), (rx, outer)
    t = qbez(I, (-rx * 0.1, top), O)
    b = qbez(I, (rx * 0.05, bottom), O)
    if e == 'a':
        # angry: a straight lid slanting down toward the nose cuts the top of the eye off
        y0, y1 = top * 0.12 + 6, outer + (top - outer) * 0.18

        def cut(p):
            f = (p[0] + rx) / (2 * rx)
            return (p[0], max(p[1], y0 + (y1 - y0) * f))
        t = [cut(p) for p in t]
    return t, b


def stroke(d, pts, wfn, fill):
    """a filled stroke along pts (screen coords) whose width at fraction f is wfn(f) (eye-space units)"""
    n = len(pts)
    left, right = [], []
    for i, p in enumerate(pts):
        q0, q1 = pts[max(0, i - 1)], pts[min(n - 1, i + 1)]
        dx, dy = q1[0] - q0[0], q1[1] - q0[1]
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L, dx / L
        w = S(wfn(i / (n - 1))) / 2
        left.append((p[0] + nx * w, p[1] + ny * w))
        right.append((p[0] - nx * w, p[1] - ny * w))
    d.polygon(left + right[::-1], fill=fill)


def ext(pts, dx, dy):
    """pts with a wing: continue past the last point by (dx, dy), curving up"""
    o = pts[-1]
    return pts + qbez(o, (o[0] + dx * 0.6, o[1] + dy * 0.2), (o[0] + dx, o[1] + dy), 8)[1:]


def lash(d, M, base, ang, ln, curl, w):
    """one curled lash from a lashline point: a tapered hook"""
    a = math.radians(ang)
    tip = (base[0] + math.cos(a) * ln, base[1] - math.sin(a) * ln)
    ctl = (base[0] + math.cos(a) * ln * 0.55 - curl, base[1] - math.sin(a) * ln * 0.55 - curl * 0.3)
    stroke(d, M(qbez(base, ctl, tip, 10)), lambda f: w * (1 - f) + 0.6, INK)


def draw(style, e):
    st = STYLES[style]
    base, pupil, brow = canvas(), canvas(), canvas()
    db, dw = ImageDraw.Draw(base), ImageDraw.Draw(brow)
    for side, (cx, cy) in zip((-1, 1), CENTERS):
        def M(pts):
            return [(S(cx + (x if side > 0 else -x)), S(cy + y)) for x, y in pts]
        t, b = outline(st, e)
        rx, tw = st['rx'], st['tw']
        if e == 'c':
            # closed: the lashline sags into a soft U, lashes point down, the crease stays
            line = qbez((-rx, st['inner'] + 4), (0, 26), (rx, st['outer'] + 6))
            stroke(db, M(ext(line, st['wing'] * 0.6, -4)), lambda f: tw * 0.8 * (0.15 + 0.85 * math.sin(math.pi * (0.04 + f * 0.7))) + 1.2, INK)
            for k in range(st['lashes']):
                p = line[len(line) - 4 - k * 4]
                lash(db, M, p, -60 - k * 10, 12 + k * 2, -4, 4)
        else:
            poly = M(t + b[::-1])
            mask = Image.new('L', base.size, 0)
            ImageDraw.Draw(mask).polygon(poly, fill=255)
            db.polygon(poly, fill=WHITE)
            # the iris: big, tucked under the upper lid, one round highlight (same light side on both eyes). Drawn WHITE
            # with the highlight cut out, so the game tints it (Eyes Color 1 pulled toward ink: a dark coloured iris)
            pl = canvas()
            dp = ImageDraw.Draw(pl)
            sx = cx + (2 if side > 0 else -2)
            sy = cy + st['iy'] + (8 if e == 'a' else 0)
            if st.get('slit'):
                rr = (9, 30) if e != 's' else (6, 18)
                dp.ellipse([S(sx - rr[0]), S(sy - rr[1]), S(sx + rr[0]), S(sy + rr[1])], fill=WHITE)
                hr, hx, hy = 3.5, sx - 2, sy - rr[1] * 0.45
            else:
                r = st['ir'] if e != 's' else st['ir'] * 0.62
                dp.ellipse([S(sx - r), S(sy - r), S(sx + r), S(sy + r)], fill=WHITE)
                hr, hx, hy = max(4, r * 0.3), sx - r * 0.36, sy - r * 0.38
                if st.get('gleam'):
                    g = max(2.5, r * 0.12)
                    gx, gy = sx + r * 0.45, sy + r * 0.38
                    dp.ellipse([S(gx - g), S(gy - g), S(gx + g), S(gy + g)], fill=HOLE)
            dp.ellipse([S(hx - hr), S(hy - hr), S(hx + hr), S(hy + hr)], fill=HOLE)
            pl.putalpha(ImageChops.multiply(pl.getchannel('A'), mask))
            pupil.alpha_composite(pl)
            # lower lashline: thin, a hair below the eye, open toward the inner corner
            nb = len(b)
            low = [(x, y + 3) for x, y in b[int(nb * 0.32):]]
            stroke(db, M(low), lambda f: 1.5 + 2.5 * math.sin(math.pi * f), INK)
            if st.get('lower_lashes'):
                for k in range(2):
                    p = low[int(len(low) * (0.45 + k * 0.25))]
                    lash(db, M, p, -80 + k * 15, 8, 0, 3)
            # upper lashline: heavy in the middle, thin at the inner corner, a wing past the outer corner
            wing = ext(t, st['wing'], -st['wing'] * 0.45)
            n0 = len(t)

            def heavy(g):  # thin at the inner corner, heaviest toward the outer third
                return tw * (0.12 + 0.88 * math.sin(math.pi * (0.04 + g * 0.62))) + 1.2

            def lw(f, n=len(wing)):
                i = f * (n - 1)
                if i <= n0 - 1:
                    return heavy(i / (n0 - 1))
                g = (i - (n0 - 1)) / (n - n0)
                return heavy(1) * (1 - g) + 1.0
            stroke(db, M(wing), lw, INK)
            # curled lashes on the outer half of the lashline
            for k in range(st['lashes']):
                p = t[len(t) - 6 - k * 4]
                lash(db, M, (p[0], p[1] - tw * 0.3), 70 - k * 12, 14 + k * 2, 6, 4)
            # crease: a thin line above the lid, outer side
            if st['crease'] is not None and e != 'a':
                cr = [(x, y - st['crease'] - (6 if e == 's' else 0)) for x, y in t[int(len(t) * 0.3):int(len(t) * 0.9)]]
                stroke(db, M(cr), lambda f: 1.2 + 2.0 * math.sin(math.pi * f), INK)
        # brow (white, tinted in game): a thin long line; angry = lower + inner end down, surprised = raised
        (bx0, by0), (bx1, by1), byc = st['brow']
        if e == 'a':
            by0, by1, byc = by0 + 28, by1 + 6, byc + 18
        elif e == 's':
            by0, by1, byc = by0 - 22, by1 - 20, byc - 28
        w0, w1 = st['bwid']
        stroke(dw, M(qbez((bx0, by0), ((bx0 + bx1) / 2, byc), (bx1, by1))), lambda f: w0 + (w1 - w0) * f + 2 * math.sin(math.pi * f), WHITE)
    return [l.resize((EW, EH), Image.LANCZOS) for l in (base, pupil, brow)]


def tinted(img, rgb):
    r, g, b = rgb
    px = img.split()
    return Image.merge('RGBA', (px[0].point(lambda v: v * r // 255), px[1].point(lambda v: v * g // 255),
                                px[2].point(lambda v: v * b // 255), px[3]))


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for style in STYLES:
        for e in EXPRS:
            base, pupil, brow = draw(style, e)
            base.save(os.path.join(OUT, f'ink{style}_{e}_base.png'))
            if e != 'c':  # closed: no iris, and it keeps the neutral brow
                pupil.save(os.path.join(OUT, f'ink{style}_{e}_pupil.png'))
                brow.save(os.path.join(OUT, f'ink{style}_{e}_brow.png'))
            made[(style, e)] = (base, pupil if e != 'c' else None, brow)
    # contact sheet: each style a row, n a s c, on a checker and on skin
    cw, ch = 300, 150
    sheet = Image.new('RGBA', (cw * 8 + 20, ch * len(STYLES) + 20), (40, 40, 48, 255))
    for row, style in enumerate(STYLES):
        for col, e in enumerate(EXPRS):
            base, pupil, brow = made[(style, e)]
            for half in (0, 1):
                tile = Image.new('RGBA', (EW, EH), (246, 208, 170, 255))
                if half == 0:
                    dck = ImageDraw.Draw(tile)
                    for yy in range(0, EH, 16):
                        for xx in range(0, EW, 16):
                            dck.rectangle([xx, yy, xx + 15, yy + 15], fill=(160, 160, 160, 255) if (xx // 16 + yy // 16) % 2 else (200, 200, 200, 255))
                tile.alpha_composite(tinted(base, (250, 214, 90)) if style == 'Beast' else base)
                if pupil:
                    tile.alpha_composite(tinted(pupil, (52, 36, 66)))
                tile.alpha_composite(tinted(brow, (40, 30, 30)))
                sheet.alpha_composite(tile.resize((cw - 6, ch - 6), Image.LANCZOS), (10 + (half * 4 + col) * cw, 10 + row * ch))
    sheet.save(os.path.join(OUT, 'sheet.png'))
    print('wrote', len(os.listdir(OUT)) - 1, 'images to', OUT)


if __name__ == '__main__':
    main()
