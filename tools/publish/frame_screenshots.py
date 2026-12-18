#!/usr/bin/env python3
"""Frame Solar Energy Meter's raw store captures per store_assets/screenshot_specs.md.

    /opt/homebrew/bin/python3.14 tools/publish/frame_screenshots.py [raw-root]

<raw-root> (default build/screenshots/publish) holds iphone/ and android/
folders of raw captures named as integration_test/screenshots_test.dart names
them (01_meter.png, ...). iPhone raws come from integration_test/capture_ios.sh
(host-side simctl capture), Android raws from `flutter drive` with
SCREENSHOT_OUT. Writes:
    ios/fastlane/screenshots/en-GB/<n>_iphone69.png   1320 x 2868  (and en-US copies)
    android/fastlane/metadata/android/en-GB/images/phoneScreenshots/<n>.png  1080 x 1920

Everything here is the spec's "Frame" table; nothing is generated art. iOS sets
come only from iOS captures and the Play set only from Android captures (an
iPhone capture says "Camera live", an Android one "Light sensor live").
"""
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO = Path(__file__).resolve().parents[2]
FONT = REPO / "store_assets/fonts/Inter.ttf"
INK = (0x17, 0x14, 0x0F)
SUN_GOLD = (0xFF, 0xB2, 0x1E)
DAYLIGHT = (0xFF, 0xF4, 0xE0)
SUN_DISC = (0xFF, 0xD4, 0x6B)
HAIRLINE = (0x4A, 0x3F, 0x30)

# n -> (raw capture name, headline, subheadline)  — spec "The set" table
SHOTS = [
    (1, "01_meter", "Your panel's output, estimated live", "From the sun's position, your angle and the sky"),
    (2, "02_angle", "Find the best angle", "Tilt and turn hints line it up with the sun"),
    (3, "03_forecast", "Plan the whole sunny day", "Clear-sky curve and the best fixed angle"),
    (4, "04_session", "Keep a record of each spot", "Estimated energy, peak and the power curve"),
    (5, "05_panels", "Roof, shed or camper van", "Save each array, switch in one tap"),
    (6, "06_how_it_works", "Honest about every number", "Shows how each estimate is made, and its limits"),
]

DEVICES = {
    "iphone": dict(size=(1320, 2868), head=92, sub=46, gap=28, top=150, shot_w=1080, shot_top=560, radius=56,
                   out=lambda n: REPO / f"ios/fastlane/screenshots/en-GB/{n}_iphone69.png"),
    "android": dict(size=(1080, 1920), head=68, sub=34, gap=20, top=96, shot_w=800, shot_top=400, radius=40,
                    out=lambda n: REPO / f"android/fastlane/metadata/android/en-GB/images/phoneScreenshots/{n}.png"),
}


def font(px: int, weight: int) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(FONT), px)
    f.set_variation_by_axes([32, weight])  # optical size (display), weight
    return f


def wrap(draw, text, f, max_w, what):
    """One line if it fits; otherwise the balanced two-line split. Max 2 lines."""
    if draw.textlength(text, font=f) <= max_w:
        return [text]
    words = text.split()
    splits = [(" ".join(words[:i]), " ".join(words[i:])) for i in range(1, len(words))]
    fits = [s for s in splits if max(draw.textlength(x, font=f) for x in s) <= max_w]
    if not fits:
        raise SystemExit(f"{what} needs more than 2 lines: {text!r}")
    return list(min(fits, key=lambda s: max(draw.textlength(x, font=f) for x in s)))


def background(W, H):
    """Flat Meter Ink plus a soft Sun Gold radial glow, 12% opacity, centred
    top-right, radius 60% of the width."""
    canvas = Image.new("RGB", (W, H), INK)
    r = round(W * 0.60)
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((W - r, -r, W + r, r), fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(r * 0.35))
    glow = glow.point(lambda v: round(v * 0.12))
    gold = Image.new("RGB", (W, H), SUN_GOLD)
    return Image.composite(gold, canvas, glow)


def frame(raw: Path, device: str, headline: str, sub: str) -> Image.Image:
    d = DEVICES[device]
    W, H = d["size"]
    canvas = background(W, H)
    draw = ImageDraw.Draw(canvas)
    hf, sf = font(d["head"], 700), font(d["sub"], 500)
    max_w = int(W * 0.88)

    y = d["top"]
    line_h = round(d["head"] * 1.15)
    for line in wrap(draw, headline, hf, max_w, "headline"):
        draw.text((W / 2, y), line, font=hf, fill=DAYLIGHT, anchor="ma")
        y += line_h
    y += d["gap"] - (line_h - d["head"])
    sub_h = round(d["sub"] * 1.2)
    for line in wrap(draw, sub, sf, max_w, "subheadline"):
        draw.text((W / 2, y), line, font=sf, fill=SUN_DISC, anchor="ma")
        y += sub_h
    if y > d["shot_top"] - 16:
        raise SystemExit(f"text block runs into the capture on {device}: {headline!r}")

    shot = Image.open(raw).convert("RGB")
    sw = d["shot_w"]
    sh = round(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    radius = d["radius"]
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=radius, fill=255)
    x, top = (W - sw) // 2, d["shot_top"]
    canvas.paste(shot, (x, top), mask)  # bottom bleeds off the canvas
    ImageDraw.Draw(canvas).rounded_rectangle((x - 1, top - 1, x + sw, top + sh), radius=radius + 1,
                                             outline=HAIRLINE, width=2)
    assert canvas.size == (W, H)
    return canvas


def main():
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else REPO / "build/screenshots/publish"
    for device in DEVICES:
        for n, name, head, sub in SHOTS:
            raw = root / device / f"{name}.png"
            if not raw.exists():
                raise SystemExit(f"missing raw capture {raw}")
            out = DEVICES[device]["out"](n)
            out.parent.mkdir(parents=True, exist_ok=True)
            frame(raw, device, head, sub).save(out, "PNG", optimize=True)
            print(f"{out.relative_to(REPO)}  <- {raw.relative_to(root)}")
    # en-US ships the identical set (same copy on every storefront, per spec).
    us = REPO / "ios/fastlane/screenshots/en-US"
    us.mkdir(parents=True, exist_ok=True)
    for f in sorted((REPO / "ios/fastlane/screenshots/en-GB").glob("*_iphone69.png")):
        shutil.copyfile(f, us / f.name)
    print(f"copied en-GB set to {us.relative_to(REPO)}")


if __name__ == "__main__":
    main()
