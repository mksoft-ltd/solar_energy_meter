#!/usr/bin/env python3
"""Finish Solar Energy Meter's OpenArt artwork into every icon and store asset, in code.

Run (Pillow lives in Homebrew's 3.14, not the default python3):
    /opt/homebrew/bin/python3.14 store_assets/icon/build_icon.py
Then:
    dart run flutter_launcher_icons
    git checkout -- ios/Runner.xcodeproj/project.pbxproj   # package bug, see BRAND.md

Inputs (raw model output, never edited by hand):
  store_assets/icon/openart/FpjlTHlg8H7iLxunhDXz.png              1024 sq, gauge arc + sun disc on Meter Ink
  store_assets/feature_graphic/openart/o16Qr5F6OC90CGbkmQLb.png   1792x1344, sun over fields and rooftops

Outputs:
  store_assets/icon/
    app_icon_1024.png          iOS + flutter_launcher_icons master: RGB, no alpha, exact Meter Ink #17140F
    play_icon_512.png          Google Play hi-res icon (512 sq)
    adaptive_foreground.png    Android adaptive foreground: mark on transparency, inside the 66 dp safe circle
    monochrome.png             Android 13+ themed-icon layer (white silhouette, track at reduced alpha)
    mark.png                   rounded copy of the icon, used beside the feature-graphic title
    proofs/                    180 / 120 / 48 px, round launcher mask, contact sheet
  store_assets/feature_graphic/feature_graphic_1024x500.png

The model's ink is a few RGB units off brand with +-3 noise, so the mark is keyed off it
and re-laid on the exact brand hex. All text is rendered here in Inter; the model never
draws text.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ICON_DIR = Path(__file__).resolve().parent
ASSETS = ICON_DIR.parent
CHOSEN_ICON = ICON_DIR / "openart" / "FpjlTHlg8H7iLxunhDXz.png"
CHOSEN_FG = ASSETS / "feature_graphic" / "openart" / "o16Qr5F6OC90CGbkmQLb.png"
FONT = ASSETS / "fonts" / "Inter.ttf"

INK = (0x17, 0x14, 0x0F)        # BRAND.md Meter Ink (icon ground, dark surface)
DAYLIGHT = (0xFF, 0xF4, 0xE0)   # BRAND.md Daylight (text on ink)
SUN_PALE = (0xFF, 0xD4, 0x6B)   # BRAND.md Sun Disc

# Largest side of the mark as a fraction of the iOS master. The model drew it edge to
# edge (6% margins), too tight for the iOS squircle; 0.68 leaves calm margins.
MASTER_MARK_SIZE = 0.68
# flutter_launcher_icons insets the adaptive foreground 16% per side, so the source
# canvas spans 68% of the 108 dp layer. The mask-safe circle is 66 dp (radius 0.3056
# of the layer) -> radius 0.449 of the source canvas. Keep the farthest drawn pixel
# inside 0.40 for a visible margin in every OEM mask.
ADAPTIVE_MAX_RADIUS = 0.40
ADAPTIVE_SIZE = 1024
# Track pixels (the dim quarter of the arc) are darker than this luminance.
TRACK_LUMA = 110


def key_mark(src: Image.Image) -> Image.Image:
    """Return the mark as RGBA on transparency, with ink-coloured fringes removed."""
    rgb = src.convert("RGB")
    w, h = rgb.size
    border = [rgb.getpixel((x, y)) for x in range(0, w, 8) for y in (2, h - 3)]
    border += [rgb.getpixel((x, y)) for y in range(0, h, 8) for x in (2, w - 3)]
    bg = tuple(sorted(c[i] for c in border)[len(border) // 2] for i in range(3))

    px = rgb.load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    # Ink noise is +-3; the dim track sits ~67 RGB from the ink, so ramp 8 -> 40.
    lo, hi = 8.0, 40.0
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            d = ((r - bg[0]) ** 2 + (g - bg[1]) ** 2 + (b - bg[2]) ** 2) ** 0.5
            a = 0.0 if d <= lo else 1.0 if d >= hi else (d - lo) / (hi - lo)
            if a <= 0:
                continue
            c = tuple(
                max(0, min(255, round((v - (1 - a) * bv) / a)))
                for v, bv in zip((r, g, b), bg)
            )
            op[x, y] = (*c, round(a * 255))
    solid = out.getchannel("A").point(lambda v: 255 if v > 200 else 0).filter(ImageFilter.MaxFilter(9))
    out.putalpha(ImageChops.multiply(out.getchannel("A"), solid))
    return out.crop(out.getchannel("A").getbbox())


def max_radius(mark: Image.Image) -> float:
    """Distance from the mark's bbox centre to its farthest drawn pixel."""
    a = mark.getchannel("A").load()
    w, h = mark.size
    cx, cy = w / 2, h / 2
    r = 0.0
    for y in range(h):
        for x in range(w):
            if a[x, y] > 16:
                r = max(r, ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) ** 0.5)
    return r


def place(mark: Image.Image, size: int, scale: float, bg) -> Image.Image:
    m = mark.resize((round(mark.width * scale), round(mark.height * scale)), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), bg)
    # Centre the bounding box: the open bottom of the dial balances the disc sitting
    # slightly low in it, so the bbox centre is also the optical centre.
    canvas.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
    return canvas


def monochrome_from(fg: Image.Image) -> Image.Image:
    """White silhouette. The dim track keeps 45% alpha so the themed icon still reads
    as a dial with a filled portion rather than a closed ring."""
    lum = fg.convert("RGB").convert("L")
    alpha = fg.getchannel("A")
    track = lum.point(lambda v: 255 if v < TRACK_LUMA else 0)
    reduced = alpha.point(lambda v: round(v * 0.45))
    mono_a = Image.composite(reduced, alpha, track)
    mono = Image.new("RGBA", fg.size, (255, 255, 255, 0))
    mono.putalpha(mono_a)
    return mono


def build_icon() -> None:
    proofs = ICON_DIR / "proofs"
    proofs.mkdir(exist_ok=True)

    mark = key_mark(Image.open(CHOSEN_ICON))
    side = max(mark.size)

    # iOS / store master: exact ink, no alpha.
    master = place(mark, 1024, 1024 * MASTER_MARK_SIZE / side, (*INK, 255)).convert("RGB")
    master.save(ICON_DIR / "app_icon_1024.png")
    master.resize((512, 512), Image.LANCZOS).save(ICON_DIR / "play_icon_512.png")

    rounded = master.convert("RGBA")
    rm = Image.new("L", (1024, 1024), 0)
    ImageDraw.Draw(rm).rounded_rectangle((0, 0, 1023, 1023), radius=230, fill=255)
    rounded.putalpha(rm)
    rounded.save(ICON_DIR / "mark.png")

    # Android adaptive foreground: scale so the farthest drawn pixel lands on
    # ADAPTIVE_MAX_RADIUS of the canvas.
    r = max_radius(mark)
    scale = ADAPTIVE_SIZE * ADAPTIVE_MAX_RADIUS / r
    fg = place(mark, ADAPTIVE_SIZE, scale, (0, 0, 0, 0))
    fg.save(ICON_DIR / "adaptive_foreground.png")
    monochrome_from(fg).save(ICON_DIR / "monochrome.png")

    for s in (180, 120, 48):
        master.resize((s, s), Image.LANCZOS).save(proofs / f"icon_{s}.png")

    # Round launcher mask proof: 108 dp layer = 432 px; foreground drawn at 68% of it
    # (the package's 16% inset); visible 72 dp circle = 288 px; safe 66 dp = 264 px.
    layer = Image.new("RGBA", (432, 432), (*INK, 255))
    fg_small = fg.resize((294, 294), Image.LANCZOS)
    layer.alpha_composite(fg_small, ((432 - 294) // 2, (432 - 294) // 2))
    visible = layer.crop((72, 72, 360, 360))
    circle = Image.new("L", (288 * 4, 288 * 4), 0)
    ImageDraw.Draw(circle).ellipse((0, 0, 288 * 4, 288 * 4), fill=255)
    circle = circle.resize((288, 288), Image.LANCZOS)
    round_proof = Image.new("RGB", (288, 288), (255, 255, 255))
    round_proof.paste(visible.convert("RGB"), (0, 0), circle)
    guide = round_proof.copy()
    ImageDraw.Draw(guide).ellipse((12, 12, 276, 276), outline=(255, 0, 255), width=1)
    round_proof.save(proofs / "round_mask_288.png")
    guide.save(proofs / "round_mask_288_safe_zone.png")
    round_proof.resize((48, 48), Image.LANCZOS).save(proofs / "round_mask_48.png")

    mono_proof = Image.new("RGBA", (288, 288), (60, 64, 58, 255))
    mono_small = monochrome_from(fg).resize((196, 196), Image.LANCZOS)
    mono_proof.alpha_composite(mono_small, (46, 46))
    mono_proof.convert("RGB").save(proofs / "monochrome_288.png")

    sheet = Image.new("RGB", (900, 420), (244, 238, 226))
    ImageDraw.Draw(sheet).rectangle((0, 210, 900, 420), fill=(20, 22, 26))
    small_mask = rm.resize((180, 180), Image.LANCZOS)
    cm = circle.resize((180, 180), Image.LANCZOS)
    for y in (15, 225):
        x = 15
        for s in (180, 120, 48):
            tile = master.resize((s, s), Image.LANCZOS)
            sheet.paste(tile, (x, y), small_mask.resize((s, s), Image.LANCZOS))
            x += s + 20
        sheet.paste(round_proof.resize((180, 180), Image.LANCZOS), (x, y), cm)
        x += 200
        sheet.paste(mono_proof.convert("RGB").resize((180, 180), Image.LANCZOS), (x, y), cm)
    sheet.save(proofs / "contact_sheet.png")
    print(f"icon: mark {mark.size}, adaptive max radius {r * scale / ADAPTIVE_SIZE:.3f} of canvas")


def inter(size: int, weight: str) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(FONT), size)
    f.set_variation_by_name(weight)
    return f


def build_feature_graphic() -> None:
    src = Image.open(CHOSEN_FG).convert("RGB")
    w, h = src.size
    # Width-fit to 1024 (-> 768 tall), then take a 500 px band that keeps the whole
    # sun disc and the rooftops. Fractions of the scaled height so a regenerated
    # background with the same layout still fits.
    scaled = src.resize((1024, round(h * 1024 / w)), Image.LANCZOS)
    top = min(round(scaled.height * 0.255), scaled.height - 500)
    fg = scaled.crop((0, top, 1024, top + 500)).convert("RGBA")

    # Ink scrim behind the copy: flat to x=360, smoothstep fade (no visible seam) to
    # nothing by x=800 so the sun is untouched. Measured worst case on the bare
    # background (2026-12-18): title Daylight 7.4:1, tagline Sun Disc 10.5:1
    # (without it: 2.6 / 2.2, fails AA).
    shade = Image.new("RGBA", fg.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(shade)
    peak, hold, end = 225, 360, 800
    for x in range(0, end):
        t = 0.0 if x < hold else (x - hold) / (end - hold)
        t = t * t * (3 - 2 * t)
        d.line((x, 0, x, 500), fill=(*INK, round(peak * (1 - t))))
    fg.alpha_composite(shade)

    mark = Image.open(ICON_DIR / "mark.png")
    mark = mark.resize((88, 88), Image.LANCZOS)

    d = ImageDraw.Draw(fg)
    title_font = inter(58, "Bold")
    tag_font = inter(27, "Medium")
    x0, y0 = 64, 150
    fg.alpha_composite(mark, (x0, y0))
    title_lines = ["Solar Energy", "Meter"]
    # Title sits to the right of the mark on two lines; tagline under the block.
    tx = x0 + mark.width + 24
    ty = y0 - 14
    for i, line in enumerate(title_lines):
        d.text((tx, ty + i * 66), line, font=title_font, fill=(*DAYLIGHT, 255))
    tagline = ["Estimate the solar output", "at any spot and angle"]
    gy = ty + 2 * 66 + 34
    for i, line in enumerate(tagline):
        d.text((x0, gy + i * 38), line, font=tag_font, fill=(*SUN_PALE, 255))

    out = ASSETS / "feature_graphic" / "feature_graphic_1024x500.png"
    fg.convert("RGB").save(out)
    print(f"feature graphic -> {out} (crop top {top}px of {scaled.height})")


if __name__ == "__main__":
    build_icon()
    build_feature_graphic()
