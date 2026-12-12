#!/usr/bin/env python3
"""Builds the suggestion-bar mascot images from the Proyash cat artwork.

Outputs (same canvas size, so they line up exactly when stacked):
  Resources/mascot-peek.png  - the whole peeking cat (drawn BEHIND the bar)
  Resources/mascot-paws.png  - only the two front paws (drawn ON TOP of the bar's frame)

Usage: python3 scripts/make-mascot-assets.py [path/to/cat-peek.png]
Default source: ../proyash/public/landing/cat-peek.png  (needs Pillow)
"""
import os
import sys

from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "..", "proyash", "public", "landing", "cat-peek.png")
OUT_HEIGHT = 198  # 3x for a 66pt-tall cat

PAW_LIGHT = (0x88, 0xC0, 0x55)  # paw fill colour in the artwork


def close(a, b, tol=40):
    return sum(abs(x - y) for x, y in zip(a, b)) <= tol


def main():
    im = Image.open(SRC).convert("RGBA")
    w, h = im.size

    # Paws live in a box at the bottom centre-left of the artwork. Keep the light paw fill,
    # then grow the mask a little so the dark outlines around the toes come along too.
    box = (int(w * 0.22), int(h * 0.915), int(w * 0.39), h)  # starts at the line under the chin
    mask = Image.new("L", im.size, 0)
    mp = mask.load()
    px = im.load()
    def is_paw(x, y):
        r, g, b, a = px[x, y]
        return a > 200 and close((r, g, b), PAW_LIGHT)

    # Flood-fill from the bottom row: the paws touch the bottom edge, the chin doesn't.
    stack = [(x, h - 1) for x in range(box[0], box[2]) if is_paw(x, h - 1)]
    while stack:
        x, y = stack.pop()
        if not (box[0] <= x < box[2] and box[1] <= y < box[3]) or mp[x, y] or not is_paw(x, y):
            continue
        mp[x, y] = 255
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    mask = mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(0.6))
    paws = Image.new("RGBA", im.size, (0, 0, 0, 0))
    paws.paste(im, (0, 0), Image.composite(im.getchannel("A"), Image.new("L", im.size, 0), mask))

    scale = OUT_HEIGHT / h
    size = (round(w * scale), OUT_HEIGHT)
    os.makedirs(os.path.join(ROOT, "Resources"), exist_ok=True)
    im.resize(size, Image.LANCZOS).save(os.path.join(ROOT, "Resources", "mascot-peek.png"), optimize=True)
    paws.resize(size, Image.LANCZOS).save(os.path.join(ROOT, "Resources", "mascot-paws.png"), optimize=True)
    print(f"Wrote Resources/mascot-peek.png and mascot-paws.png at {size[0]}x{size[1]}")


if __name__ == "__main__":
    main()
