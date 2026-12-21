#!/usr/bin/env python3
"""Add a frosted pill badge to the top-right corner of a demo image.

Usage: add_badge.py INPUT LABEL OUTPUT
"""

import argparse

from PIL import Image, ImageDraw, ImageFilter

from common import find_font, to_canvas


def add_frosted_badge(img_path, label, out_path, size=28, margin=40):
    img = to_canvas(Image.open(img_path).convert("RGBA"))
    font = find_font(size)
    bbox = ImageDraw.Draw(img).textbbox((0, 0), label, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    pad_x, pad_y = 28, 14
    bw, bh = tw + pad_x * 2, th + pad_y * 2
    bx, by = img.width - bw - margin, margin

    mask = Image.new("L", (bw, bh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([(0, 0), (bw - 1, bh - 1)], radius=bh // 2, fill=255)
    frosted = img.crop((bx, by, bx + bw, by + bh)).filter(ImageFilter.GaussianBlur(12))

    badge = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    draw = ImageDraw.Draw(badge)
    draw.rounded_rectangle([(0, 0), (bw - 1, bh - 1)], radius=bh // 2,
                           fill=(255, 255, 255, 140), outline=(255, 255, 255, 80), width=1)
    draw.text((pad_x - bbox[0], pad_y - bbox[1]), label, font=font, fill=(30, 30, 30, 240))

    img.paste(frosted, (bx, by), mask)
    img.paste(badge, (bx, by), badge)
    img.convert("RGB").save(out_path, "PNG")
    print(f"badge added: {out_path}")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("input")
    p.add_argument("label", help='e.g. "No Blur  ·  Crisp Background"')
    p.add_argument("output")
    p.add_argument("--size", type=int, default=28, help="font size in px")
    a = p.parse_args()
    add_frosted_badge(a.input, a.label, a.output, a.size)
