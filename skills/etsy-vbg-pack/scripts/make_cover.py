#!/usr/bin/env python3
"""Build 01-cover-etsy.png from 00-download-clean.png.

Draws a dark strip with title, subtitle and an INSTANT DIGITAL DOWNLOAD pill,
and fails if any text leaves Etsy's centre 4:3 thumbnail safe zone.
"""

import argparse
import os
import sys

from PIL import Image, ImageDraw

from common import H, W, find_font, to_canvas

SAFE_LEFT = (W - H * 4 // 3) // 2  # 240
SAFE_RIGHT = W - SAFE_LEFT  # 1680
MARGIN = 40  # keep text this far inside the safe zone


def centred(draw, y, text, font, fill):
    b = draw.textbbox((0, 0), text, font=font)
    w = b[2] - b[0]
    x = (W - w) // 2
    if x < SAFE_LEFT + MARGIN or x + w > SAFE_RIGHT - MARGIN:
        sys.exit(f"text outside 4:3 safe zone ({w}px wide): {text!r}")
    draw.text((x - b[0], y - b[1]), text, font=font, fill=fill)
    return x, w, b[3] - b[1]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--pack", required=True, help="pack folder holding output/")
    p.add_argument("--title", required=True)
    p.add_argument("--subtitle", default="ZOOM  ·  TEAMS  ·  VIRTUAL BACKGROUND")
    p.add_argument("--pill", default="INSTANT DIGITAL DOWNLOAD")
    p.add_argument("--title-size", type=int, default=72)
    a = p.parse_args()

    out = os.path.join(a.pack, "output")
    bg = to_canvas(Image.open(os.path.join(out, "00-download-clean.png")).convert("RGBA"))
    overlay = Image.new("RGBA", bg.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    strip_top = 680
    draw.rectangle([(0, strip_top), (W, strip_top + 300)], fill=(20, 20, 20, 140))
    y = strip_top + 40
    _, _, th = centred(draw, y, a.title, find_font(a.title_size), (255, 255, 255, 240))
    y += th + 30
    _, _, sh = centred(draw, y, a.subtitle, find_font(36, bold=False), (220, 220, 220, 220))
    y += sh + 34

    pf = find_font(24)
    b = draw.textbbox((0, 0), a.pill, font=pf)
    pw, ph = b[2] - b[0] + 48, b[3] - b[1] + 24
    px = (W - pw) // 2
    # Overlay pixels are replaced, not blended: this alpha is final, darker than the strip.
    draw.rounded_rectangle([(px, y), (px + pw, y + ph)], radius=ph // 2,
                           fill=(10, 10, 10, 200), outline=(255, 255, 255, 140), width=1)
    draw.text((px + 24 - b[0], y + 12 - b[1]), a.pill, font=pf, fill=(255, 255, 255, 220))

    path = os.path.join(out, "01-cover-etsy.png")
    Image.alpha_composite(bg, overlay).convert("RGB").save(path, "PNG")
    print(f"cover saved: {path}")


if __name__ == "__main__":
    main()
