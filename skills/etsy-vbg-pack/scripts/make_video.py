#!/usr/bin/env python3
"""Render 04-listing-video.mp4, the silent 9-second Etsy preview.

Timeline (0.75 s crossfades):
  0-3 s  clean background, slow zoom-in, title bar
  3-6 s  No Blur demo
  6-9 s  focus-pull crossfade to Soft Blur demo + platform callout bar
Output: 1920x1080, H.264, yuv420p, 30 fps, +faststart, no audio, < 15 MB.
"""

import argparse
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

from common import H, W, find_font, to_canvas

FPS, DURATION, XFADE = 30, 9.0, 0.75
MAX_BYTES = 15 * 1024 * 1024


def slow_zoom(img, t, max_zoom=1.05):
    z = 1.0 + t * (max_zoom - 1.0)
    nw, nh = int(W * z), int(H * z)
    zoomed = img.resize((nw, nh), Image.LANCZOS)
    left, top = (nw - W) // 2, (nh - H) // 2
    return zoomed.crop((left, top, left + W, top + H))


def bottom_bar(frame, main, sub=None, bar_h=80, alpha=140, main_font=None, sub_font=None):
    rgba = frame.convert("RGBA")
    rgba.alpha_composite(Image.new("RGBA", (W, bar_h), (0, 0, 0, alpha)), (0, H - bar_h))
    out = rgba.convert("RGB")
    d = ImageDraw.Draw(out)
    if sub:
        d.text((W // 2, H - bar_h + 25), main, fill=(255, 255, 255), font=main_font, anchor="mm")
        d.text((W // 2, H - 20), sub, fill=(200, 200, 200), font=sub_font, anchor="mm")
    else:
        d.text((W // 2, H - bar_h // 2), main, fill=(255, 255, 255), font=main_font, anchor="mm")
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--pack", required=True, help="pack folder holding output/")
    p.add_argument("--title", required=True, help="title bar text for 0-3 s")
    p.add_argument("--subtitle", default=None, help="second line of the title bar")
    p.add_argument("--callout", default="Zoom  ·  Teams  ·  Google Meet  ·  Instant Download")
    a = p.parse_args()

    out_dir = os.path.join(a.pack, "output")
    load = lambda n: to_canvas(Image.open(os.path.join(out_dir, n)).convert("RGB"))
    clean = load("00-download-clean.png")
    no_blur = load("02-demo-no-blur.png")
    soft_blur = load("03-demo-soft-blur.png")
    f_title, f_sub, f_pill = find_font(36), find_font(24, bold=False), find_font(22)
    out_path = os.path.join(out_dir, "04-listing-video.mp4")

    def intro(t):
        return bottom_bar(slow_zoom(clean, t / 3.0), a.title, a.subtitle, main_font=f_title, sub_font=f_sub)

    def outro(img):
        return bottom_bar(img, a.callout, bar_h=56, alpha=130, main_font=f_pill)

    proc = subprocess.Popen([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
        "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart", "-an", out_path,
    ], stdin=subprocess.PIPE)

    for i in range(int(DURATION * FPS)):
        t = i / FPS
        if t < 3.0 - XFADE:
            frame = intro(t)
        elif t < 3.0:
            frame = Image.blend(intro(t), no_blur, (t - (3.0 - XFADE)) / XFADE)
        elif t < 6.0 - XFADE:
            frame = no_blur
        elif t < 6.0:
            # Focus pull: the sharp frame softens while the blurred frame fades in.
            k = (t - (6.0 - XFADE)) / XFADE
            softened = no_blur.filter(ImageFilter.GaussianBlur(4 * k))
            frame = Image.blend(softened, soft_blur, k)
        else:
            frame = outro(soft_blur)
        proc.stdin.write(frame.tobytes())
    proc.stdin.close()
    if proc.wait() != 0:
        sys.exit("ffmpeg failed")

    probe = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries",
        "format=duration,size:stream=codec_type,codec_name,width,height,pix_fmt,r_frame_rate",
        "-of", "json", out_path]))
    fmt, streams = probe["format"], probe["streams"]
    print(json.dumps({"file": out_path, "format": fmt, "streams": streams}, indent=2))
    size = int(fmt["size"])
    if size >= MAX_BYTES:
        sys.exit(f"video is {size} bytes, Etsy limit check is < {MAX_BYTES}")
    if any(s["codec_type"] == "audio" for s in streams):
        sys.exit("video has an audio stream; it must be silent")


if __name__ == "__main__":
    main()
