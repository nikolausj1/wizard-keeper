#!/usr/bin/env python3
"""Builds the captioned App Store screenshot sets from the raw masters.

Run:    python3 tools/build_store_screenshots.py   (needs Pillow)
Reads:  <repo>/showcase/stills/<lang>-<device>-<screen>.png
Writes: <repo>/_review/app-store/<en-US|de-DE>/<iphone-6.9|ipad-13>/NN-slug.png
        (opaque RGB, exactly the raw screenshot's pixel size: 1320 x 2868
        for iPhone, 2064 x 2752 for iPad). 20 images in total.
Every image uses the flat cream background with dark ink caption, because the
screenshots themselves are green (Card Table) or dark.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STILLS = f"{REPO}/showcase/stills"
OUT = f"{REPO}/_review/app-store"
FONT = "/System/Library/Fonts/SFNS.ttf"

# Palette (Theme.swift).
BRASS = (0xA0, 0x72, 0x1E)      # brassGold light (0.627, 0.447, 0.118)
PAPER = (0xEF, 0xE6, 0xD3)      # flat cream background (0.937, 0.902, 0.827)
INK = (0x2B, 0x21, 0x18)        # espressoInk (0.169, 0.129, 0.094)

CAPTIONS = {
    "en-US": {1: "Live scoreboard, live banter", 2: "Place your bids", 3: "Enter the tricks taken",
              4: "Change the format mid-game", 5: "Hear the Final Word at game end", 6: "Full score sheet on iPad",
              7: "A Dark look for late nights"},
    "de-DE": {1: "Live-Stand mit Kommentar", 2: "Ansagen eintragen", 3: "Stiche eintragen",
              4: "Format mitten im Spiel ändern", 5: "Das Schlusswort am Spielende", 6: "Der ganze Block auf dem iPad",
              7: "Dunkel für lange Spieleabende"},
}
# (output slug, raw screen name, caption number)
SETS = {
    "iphone-6.9": ("iphone", 0.86, 0.06, [
        ("01-scoreboard", "scoreboard", 1), ("02-bidding", "bidding", 2),
        ("03-tricks", "tricks", 3), ("04-format", "format", 4),
        ("05-final", "final", 5), ("06-dark", "scoreboard-dark", 7)]),
    "ipad-13": ("ipad", 0.80, 0.025, [
        ("01-scoreboard", "scoreboard", 6), ("02-bidding", "bidding", 2),
        ("03-final", "final", 5), ("04-format", "format", 4)]),
}
LANG_CODE = {"en-US": "en", "de-DE": "de"}


def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_axes([100, 96, 400, weight])
    return f


def wrap(draw, text, f, maxw):
    words, lines, cur = text.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=f) <= maxw or not cur:
            cur = t
        else:
            lines.append(cur); cur = w
    lines.append(cur)
    return lines


def block_bottom(W, H, size, nlines):
    """Y of the lowest descender of the caption block."""
    first = H * 0.055 + W * 0.045 + size * 0.85
    return first + (nlines - 1) * size * 1.12 + size * 0.25


def pick_size(draw, texts, W, H, start):
    """Largest size where every caption fits in at most two lines within 84% of
    the width AND the block stays clear of the screenshot's top edge (20% of H)."""
    size = start
    while size > 20:
        f = font(size, 800)
        lines = [len(wrap(draw, t, f, W * 0.84)) for t in texts]
        if max(lines) <= 2 and block_bottom(W, H, size, max(lines)) <= H * 0.20 - H * 0.015:
            return size
        size -= 2
    return size


def spaced(draw, text, f, cx, baseline, fill, tracking):
    widths = [draw.textlength(c, font=f) for c in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x = cx - total / 2
    for c, wd in zip(text, widths):
        draw.text((x, baseline), c, font=f, fill=fill, anchor="ls")
        x += wd + tracking


def compose(raw_path, caption, size_px, scale, radius_frac, caption_font, cap_size):
    W, H = size_px
    bg = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(bg)
    # eyebrow
    ef = font(round(W * 0.026), 700)
    spaced(d, "WIZARD KEEPER", ef, W / 2, H * 0.055, BRASS, W * 0.006)
    # caption
    lines = wrap(d, caption, caption_font, W * 0.84)
    lh = cap_size * 1.12
    y = H * 0.055 + W * 0.045 + cap_size * 0.85
    for i, ln in enumerate(lines):
        d.text((W / 2, y + i * lh), ln, font=caption_font, fill=INK, anchor="ms")
    # screenshot
    shot = Image.open(raw_path).convert("RGB")
    sw = round(W * scale)
    sh = round(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    r = round(sw * radius_frac)
    mask = Image.new("L", (sw * 4, sh * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw * 4 - 1, sh * 4 - 1], radius=r * 4, fill=255)
    mask = mask.resize((sw, sh), Image.LANCZOS)
    x, top = (W - sw) // 2, round(H * 0.20)
    # soft drop shadow
    pad = round(W * 0.06)
    sh_layer = Image.new("L", (W + 2 * pad, H + 2 * pad), 0)
    sh_layer.paste(mask.point(lambda v: int(v * 0.45)), (x + pad, top + pad + round(W * 0.012)))
    sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(W * 0.018)).crop((pad, pad, pad + W, pad + H))
    bg.paste(Image.new("RGB", (W, H), (0, 0, 0)), (0, 0), sh_layer)
    bg.paste(shot, (x, top), mask)
    return bg


def main():
    for dirname, (dev, scale, radius, items) in SETS.items():
        for loc, caps in CAPTIONS.items():
            lang = LANG_CODE[loc]
            first = Image.open(f"{STILLS}/{lang}-{dev}-scoreboard.png")
            size_px = first.size
            tmp = ImageDraw.Draw(Image.new("RGB", (10, 10)))
            used = [c[n] for c in CAPTIONS.values() for _, _, n in items]  # both languages: one size per device
            cap_size = pick_size(tmp, used, size_px[0], size_px[1], round(size_px[0] * 0.085))
            cf = font(cap_size, 800)
            outdir = f"{OUT}/{loc}/{dirname}"
            os.makedirs(outdir, exist_ok=True)
            for slug, screen, n in items:
                img = compose(f"{STILLS}/{lang}-{dev}-{screen}.png", caps[n], size_px, scale, radius, cf, cap_size)
                assert img.mode == "RGB" and img.size == size_px
                img.save(f"{outdir}/{slug}.png", format="PNG")
                print(loc, dirname, slug, img.size, "caption size", cap_size)


if __name__ == "__main__":
    main()
