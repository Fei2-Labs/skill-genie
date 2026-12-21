---
name: etsy-vbg-pack
description: "Produce a complete, high-end Etsy virtual meeting background listing end to end: clean 16:9 download, Etsy cover, same-person/same-room No Blur and Soft Blur webcam demos, 9-second Etsy preview video, SEO listing copy, and mandatory visual QA, then stop at an owner approval gate before any Etsy upload. Use when asked to make, build or refresh an Etsy virtual background pack / Zoom or Teams background listing / 虚拟背景 Etsy 上架包."
license: "MIT"
metadata: {"version":"1.0.0","category":"ecommerce-content","license":"MIT","tags":["etsy","virtual-background","zoom","teams","listing","digital-download","ffmpeg","pillow"],"hermes":{"tags":["etsy","virtual-background","zoom","teams","listing","digital-download","ffmpeg","pillow"]}}
allowed-tools: Read, Write, Edit, Bash, Glob, Grep
---

# Etsy Virtual Background Pack

End-to-end workflow for producing a complete, high-end Etsy virtual meeting
background listing (clean 16:9 download, cover, same-person/same-room No Blur &
Soft Blur webcam demos, 9-second Etsy preview video, SEO copy, and visual QA)
ready for owner approval and Etsy upload.

## When to use

- The user asks for a new Etsy virtual background (VBG) pack or listing.
- The user asks to refresh the cover, demos, video or copy of an existing VBG listing.
- Triggers: "Etsy virtual background", "Zoom background listing", "Teams background pack", "VBG pack", "虚拟背景上架".

Not for: physical-product listings, or Etsy listings that are not virtual backgrounds.

## Deliverables

All final files go in `<pack>/output/`; intermediates go in `<pack>/work/`.

| File | What it is |
|---|---|
| `00-download-clean.png` | The downloadable product: 1920x1080, no text, no people |
| `01-cover-etsy.png` | Etsy cover with typography inside the 4:3 safe zone |
| `02-demo-no-blur.png` | New person on the clean room, room sharp, badge `No Blur · Crisp Background` |
| `03-demo-soft-blur.png` | Same person, same room, background soft-blurred, badge `Soft Blur · Natural Depth` |
| `04-listing-video.mp4` | Silent 9.0 s 1920x1080 H.264 preview, under 15 MB |
| `listing-copy.md` | SEO title, 13 tags, description, pricing guidance (kept in `<pack>/`) |

## Requirements

- An image generation / image-to-image edit tool for steps 2-4.
- Python 3 with Pillow, and FFmpeg (`ffmpeg -version`).
- A browser tool (for example `ego-browser`) for step 9 only.

Helper scripts live in `scripts/` next to this file. Run them from this skill's
directory (`cd` into it first); each takes `--help`. Set `PACK` to the pack folder.

## Workflow

### 1. Confirm Theme & Workspace
- Confirm the scene style/theme (e.g., Scandinavian Executive / Home Office, minimalist studio, warm architectural loft)
- Create a dedicated output folder under the Etsy project workspace (plus a work/ subfolder for intermediate frames)
- If existing reference assets exist in Nextcloud, check them first for style consistency; never copy or reuse a person from an existing sample image

```bash
mkdir -p "$PACK/output" "$PACK/work"
```

### 2. Generate Clean Downloadable Background (00-download-clean.png)
- Photorealistic 16:9 (1920x1080) PNG
- Eye-level laptop/desktop webcam perspective with natural directional lighting, realistic depth, and elevated editorial styling
- No text, no people, no oversaturated AI look

Save the raw generation to `work/00-download-clean-raw.png`. If the tool does not
return exactly 1920x1080, resize/crop to 1920x1080 into `output/00-download-clean.png`.

### 3. Generate No Blur Person Demo (02-demo-no-blur.png)
- Use 00-download-clean.png as reference to place a brand-new, realistic person in natural chest-up video-call framing
- Strict realism: room stays 100% identical and sharp/unblurred; natural webcam proportions; hair and shoulder edges natural (no cutout halo); lighting matches room
- Overlay frosted pill badge top-right: No Blur · Crisp Background

Keep the unlabelled image as `work/02-demo-no-blur-raw.png` (step 4 needs it), then:

```bash
python3 scripts/add_badge.py "$PACK/work/02-demo-no-blur-raw.png" \
  "No Blur  ·  Crisp Background" "$PACK/output/02-demo-no-blur.png"
```

### 4. Generate Soft Blur Person Demo (03-demo-soft-blur.png)
- Image-to-image edit from unlabelled No Blur person image
- Same person (identical face, hair, clothing, pose, position, sharp focus), same room, only background changes to soft optical depth-of-field blur
- Matching frosted pill badge same corner: Soft Blur · Natural Depth

```bash
python3 scripts/add_badge.py "$PACK/work/03-demo-soft-blur-raw.png" \
  "Soft Blur  ·  Natural Depth" "$PACK/output/03-demo-soft-blur.png"
```

`add_badge.py` resizes its input to 1920x1080 first, so a 1024- or 1536-wide edit output is fine.

### 5. Build Etsy Cover Image (01-cover-etsy.png)
- Start from 00-download-clean.png
- Add understated, high-end editorial typography (scene title, subtitle like ZOOM & TEAMS VIRTUAL BACKGROUND, and INSTANT DIGITAL DOWNLOAD pill) using Python/Pillow
- Keep all text and badges inside Etsy's center 4:3 thumbnail safe zone

```bash
python3 scripts/make_cover.py --pack "$PACK" \
  --title "SCANDINAVIAN HOME OFFICE" \
  --subtitle "ZOOM  ·  TEAMS  ·  VIRTUAL BACKGROUND"
```

The script fails if the title, subtitle or pill would leave the 4:3 safe zone
(x 240-1680 on a 1920 canvas). Shorten the text or pass a smaller `--title-size`.

### 6. Render 9-Second Etsy Preview Video (04-listing-video.mp4)
- Silent 9.0-second 1920x1080 MP4 (H.264, yuv420p, 30 fps, +faststart, under 15 MB)
- Timeline:
  - 0-3s: Clean background with gentle slow zoom-in + subtle title bar
  - 3-6s: Smooth crossfade to No Blur webcam demo (No Blur · Crisp Background)
  - 6-9s: Smooth optical focus-pull crossfade to Soft Blur webcam demo + platform callout (Zoom · Teams · Google Meet · Instant Download)

```bash
python3 scripts/make_video.py --pack "$PACK" \
  --title "Scandinavian Executive · Home Office" \
  --subtitle "Virtual Meeting Background"
```

The script prints duration, size and codec from `ffprobe` and fails if the file is 15 MB or larger.

### 7. Draft Etsy SEO Listing Copy (listing-copy.md)
- SEO Title: ≤ 140 characters (verify exact character count)
- 13 Etsy Tags: Every tag ≤ 20 characters (verify exact character counts programmatically)
- Description: Clear, conversion-focused copy covering what's included, resolution (1920x1080 16:9 HD), compatible apps, and how instant digital download works
- Pricing Guidance: Single-scene price range + bundle pricing suggestion

Use this layout so the checker can read it:

```markdown
## SEO Title (140 chars max)

<title on one line>

## 13 Etsy Tags (each ≤ 20 chars)

1. <tag>
...
13. <tag>
```

Then verify the counts programmatically:

```bash
python3 scripts/check_listing.py "$PACK/listing-copy.md"
```

Describe only what the pack actually contains. If the scene count or file set
in the copy does not match `output/`, fix the copy.

### 8. Mandatory Visual QA
- Extract at least 3 video frames (1.5s, 4.5s, 7.5s) via ffmpeg
- Inspect 00, 01, 02, 03, and 3 video frames:
  - Identical room across all 3 showcase images?
  - Identical new person across No Blur and Soft Blur?
  - Natural hair/shoulder edges, realistic webcam framing, cohesive lighting?
  - Crisp, properly spelled, readable typography inside safe zone?
- Fix or regenerate any flawed asset before presenting to owner

```bash
for t in 1.5 4.5 7.5; do
  ffmpeg -y -loglevel error -ss "$t" -i "$PACK/output/04-listing-video.mp4" \
    -frames:v 1 "$PACK/work/qa-frame-${t}s.png"
done
```

Open every image yourself and answer each question with yes/no. Any "no"
sends you back to the step that made the asset; re-run every later step that
uses it (a new 02 means a new 03, cover check and video).

### 9. Owner Approval Gate & Etsy Upload
- Deliver 04-listing-video.mp4 first, then listing-copy.md and all 4 images for review
- Never publish or list on Etsy without explicit owner approval
- Once approved, open Etsy Shop Manager via ego-browser and create draft or publish per owner instruction

## Acceptance

The pack is ready for the owner only when all of these hold:

- [ ] `output/` holds `00`-`04` with the exact names above.
- [ ] All four PNGs are 1920x1080.
- [ ] `00-download-clean.png` has no text and no people.
- [ ] Video: 9.0 s, 1920x1080, H.264, yuv420p, 30 fps, no audio stream, under 15 MB (`make_video.py` output).
- [ ] `check_listing.py` passes: title ≤ 140 chars, exactly 13 tags, each ≤ 20 chars.
- [ ] Step 8 QA done on all 7 images, every answer "yes", QA frames kept in `work/`.
- [ ] Owner received the video first, then copy and images.

## Constraints

- Never publish, list or change an Etsy listing without explicit owner approval.
- Never copy or reuse a person from an existing sample image; every demo uses a brand-new person.
- The room must stay identical across 00, 02 and 03; only the blur changes between 02 and 03.
- No text, people or watermark on the downloadable `00-download-clean.png`.
- Do not claim a scene count, resolution or app compatibility the files do not have.
