"""Caption the raw storyboard renders (tools/blender/storyboard.py) and write docs/storyboards/:
letterbox bars, a shot label (number + frames at 24 FPS), the subtitle line with the speaker's name, the Origin title
card on the last shot, a fade where the plan says the screen goes dark, then one contact sheet per Origin.

  python tools/storyboard_post.py <raw png dir> [docs/storyboards]     (needs Pillow)
"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance

RAW = sys.argv[1]
OUT = sys.argv[2] if len(sys.argv) > 2 else "docs/storyboards"
DATA = json.load(open(os.path.join(OUT, "shots.json"), encoding="utf-8"))
W, H = 960, 540
BAR = 54  # letterbox bar height (the cutscene keeps bars top + bottom)
FONTS = "C:/Windows/Fonts"


def font(names, size):
    for n in names:
        for p in (os.path.join(FONTS, n), os.path.join("tools", n), n):
            if os.path.exists(p):
                try:
                    return ImageFont.truetype(p, size)
                except OSError:
                    pass
    return ImageFont.load_default()


F_SUB = font(["fredoka-one.woff2", "seguisb.ttf", "segoeuib.ttf", "arialbd.ttf"], 22)
F_WHO = font(["fredoka-one.woff2", "segoeuib.ttf", "arialbd.ttf"], 20)
F_LABEL = font(["consolab.ttf", "segoeuib.ttf", "arialbd.ttf"], 13)
F_TITLE = font(["impact.ttf", "seguibl.ttf", "arialbd.ttf"], 74)
F_TAG = font(["georgiai.ttf", "segoeuii.ttf", "arial.ttf"], 22)
F_SHEET = font(["segoeuib.ttf", "arialbd.ttf"], 15)
F_SHEET_S = font(["segoeui.ttf", "arial.ttf"], 13)
F_SHEET_H = font(["seguibl.ttf", "arialbd.ttf"], 30)

WHO_COLOR = {"Rowan": (255, 214, 90), "Halyard": (130, 170, 255), "Old Gaff": (255, 170, 80), "Rattle Jack": (255, 110, 100),
             "Professor Quill": (200, 150, 255), "Marine Jailer": (140, 180, 255), "Hero": (255, 255, 255)}


def shadow_text(d, xy, text, f, fill, anchor="mm", sh=2):
    x, y = xy
    for dx, dy in ((sh, sh), (-1, sh), (sh, -1)):
        d.text((x + dx, y + dy), text, font=f, fill=(0, 0, 0), anchor=anchor)
    d.text((x, y), text, font=f, fill=fill, anchor=anchor)


def caption(story, shot):
    src = os.path.join(RAW, f"{story['origin']}_shot{shot['n']:02d}.png")
    if not os.path.exists(src):
        print("missing", src)
        return None
    im = Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS)
    post = shot.get("post", {})
    if post.get("fade"):
        # the plan's "screen slowly goes dark": vignette + darken
        dark = Image.new("RGB", (W, H), (0, 0, 0))
        mask = Image.new("L", (W, H), 0)
        md = ImageDraw.Draw(mask)
        for k in range(40):
            a = int(255 * post["fade"] * (k / 40) ** 1.6)
            md.ellipse((-k * 14, -k * 9, W + k * 14, H + k * 9), outline=a, width=14)
        mask = mask.filter(ImageFilter.GaussianBlur(30))
        im = Image.composite(dark, im, mask)
        im = ImageEnhance.Brightness(im).enhance(1 - post["fade"] * 0.45)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W, BAR), fill=(0, 0, 0))
    d.rectangle((0, H - BAR, W, H), fill=(0, 0, 0))
    f0, f1 = shot["from"], shot["to"]
    label = f"{story['origin']}  #{shot['n']}   frames {f0}-{f1}  ({f0 / 24:.0f}-{f1 / 24:.0f}s, {f1 - f0} f @ 24 FPS)"
    d.text((12, BAR / 2), label, font=F_LABEL, fill=(170, 170, 170), anchor="lm")
    d.text((W - 12, BAR / 2), "SKIP (hold)", font=F_LABEL, fill=(110, 110, 110), anchor="rm")
    if shot.get("line"):
        who = shot.get("who", "")
        y = H - BAR - 26
        tw = d.textlength(shot["line"], font=F_SUB)
        ww = d.textlength(who + ":  ", font=F_WHO) if who else 0
        x0 = (W - tw - ww) / 2
        if who:
            shadow_text(d, (x0, y), who + ":", F_WHO, WHO_COLOR.get(who, (255, 230, 150)), anchor="lm")
        shadow_text(d, (x0 + ww, y), shot["line"], F_SUB, (255, 255, 255), anchor="lm")
    if shot.get("card"):
        card = story["card"]
        ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        od.rectangle((0, H / 2 - 78, W, H / 2 + 64), fill=(0, 0, 0, 120))
        im = Image.alpha_composite(im.convert("RGBA"), ov).convert("RGB")
        d = ImageDraw.Draw(im)
        shadow_text(d, (W / 2, H / 2 - 22), card["title"], F_TITLE, (255, 236, 190), sh=4)
        d.line((W / 2 - 170, H / 2 + 22, W / 2 + 170, H / 2 + 22), fill=(255, 236, 190), width=2)
        shadow_text(d, (W / 2, H / 2 + 44), card["line"], F_TAG, (240, 240, 240))
    return im


def sheet(story, ims):
    cols = 2 if len(ims) <= 4 else 3 if len(ims) <= 9 else 4
    tw, th = 440, 248
    pad, head, cap = 14, 64, 62
    rows = (len(ims) + cols - 1) // cols
    S = Image.new("RGB", (pad + cols * (tw + pad), head + rows * (th + cap + pad)), (24, 24, 28))
    d = ImageDraw.Draw(S)
    d.text((pad, 14), f"{story['origin']}  —  {sum(1 for _ in ims)} shots, {story['frames']} frames ({story['frames'] / 24:.0f} s @ 24 FPS)", font=F_SHEET_H, fill=(255, 236, 190))
    for i, (shot, im) in enumerate(ims):
        r, c = divmod(i, cols)
        x, y = pad + c * (tw + pad), head + r * (th + cap + pad)
        S.paste(im.resize((tw, th), Image.LANCZOS), (x, y))
        d.text((x, y + th + 6), f"#{shot['n']}  {shot['from']}-{shot['to']}  ({shot['from'] / 24:.0f}-{shot['to'] / 24:.0f}s)", font=F_SHEET, fill=(255, 255, 255))
        t = (shot.get("who", "") + ": " + shot["line"]) if shot.get("line") else ("[title card] " + story["card"]["title"] if shot.get("card") else "")
        if len(t) > 64:
            t = t[:62] + "..."
        d.text((x, y + th + 26), t, font=F_SHEET_S, fill=(200, 200, 200))
    return S


for story in DATA["stories"]:
    od = os.path.join(OUT, story["origin"])
    os.makedirs(od, exist_ok=True)
    done = []
    for shot in story["shots"]:
        im = caption(story, shot)
        if im is None:
            continue
        im.save(os.path.join(od, f"shot{shot['n']:02d}.jpg"), quality=86, optimize=True)
        done.append((shot, im))
    if done:
        sheet(story, done).save(os.path.join(OUT, f"{story['origin']}_sheet.jpg"), quality=84, optimize=True)
        print(story["origin"], len(done), "shots")
