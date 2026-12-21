#!/usr/bin/env python3
"""Check listing-copy.md: SEO title <= 140 chars, exactly 13 tags, each <= 20 chars.

Expects a '## SEO Title' heading followed by the title line, and a '## ... Tags'
heading followed by a numbered list. Exit code 1 on any failure.
"""

import re
import sys

TITLE_MAX, TAG_MAX, TAG_COUNT = 140, 20, 13


def sections(text):
    out, cur = {}, None
    for line in text.splitlines():
        if line.startswith("## "):
            cur = line[3:].strip().lower()
            out[cur] = []
        elif cur is not None:
            out[cur].append(line)
    return out


def check(text):
    errors = []
    secs = sections(text)
    title_sec = next((v for k, v in secs.items() if k.startswith("seo title")), None)
    tag_sec = next((v for k, v in secs.items() if "tags" in k), None)

    title = next((l.strip() for l in title_sec or [] if l.strip() and not l.strip().startswith("**")), "")
    if not title:
        errors.append("no SEO title found under '## SEO Title'")
    else:
        print(f"title: {len(title)} chars")
        if len(title) > TITLE_MAX:
            errors.append(f"title is {len(title)} chars, max {TITLE_MAX}")

    tags = []
    for l in tag_sec or []:
        m = re.match(r"\s*\d+\.\s+(.*?)\s*(\(\d+\))?\s*$", l)
        if m:
            tags.append(m.group(1))
    if len(tags) != TAG_COUNT:
        errors.append(f"found {len(tags)} tags, need exactly {TAG_COUNT}")
    for t in tags:
        flag = "" if len(t) <= TAG_MAX else "  <-- too long"
        print(f"tag: {t!r} {len(t)}{flag}")
        if len(t) > TAG_MAX:
            errors.append(f"tag {t!r} is {len(t)} chars, max {TAG_MAX}")
    if len({t.lower() for t in tags}) != len(tags):
        errors.append("duplicate tags")
    return errors


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    errs = check(open(sys.argv[1], encoding="utf-8").read())
    for e in errs:
        print(f"FAIL: {e}")
    print("PASS" if not errs else f"{len(errs)} problem(s)")
    sys.exit(1 if errs else 0)
