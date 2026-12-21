"""Shared helpers for the etsy-vbg-pack scripts."""

import os

from PIL import ImageFont

W, H = 1920, 1080

BOLD_FONTS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
    "C:/Windows/Fonts/arialbd.ttf",
]
REGULAR_FONTS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
    "C:/Windows/Fonts/arial.ttf",
]


def find_font(size, bold=True):
    for path in BOLD_FONTS if bold else REGULAR_FONTS:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    # shortcut: bitmap fallback ignores size; install DejaVu for real output.
    return ImageFont.load_default()


def to_canvas(img):
    """Scale and centre-crop an image to exactly 1920x1080."""
    if img.size == (W, H):
        return img
    scale = max(W / img.width, H / img.height)
    img = img.resize((round(img.width * scale), round(img.height * scale)))
    left, top = (img.width - W) // 2, (img.height - H) // 2
    return img.crop((left, top, left + W, top + H))
