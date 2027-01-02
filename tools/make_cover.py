#!/usr/bin/env python3
"""Draws assets/cover.png (630 by 500, itch.io's cover size): the game's own picture of a part-lit board
(tools/make_shots.sh passes it in, 1920 by 1200) under the title in the game's font. Needs PIL."""
import os
import sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG = (5, 10, 7)
scene = Image.open(sys.argv[1]).convert("RGB")
font = Image.open(os.path.join(ROOT, "assets", "font", "m5x7.png")).convert("RGBA").getchannel("A")


def title(text, scale, color):
    """The text in m5x7: 8 by 9 cells, 16 to a row, from the space on."""
    glyphs, width = [], 0
    for ch in text:
        i = ord(ch) - 32
        cell = font.crop((i % 16 * 8, i // 16 * 9, i % 16 * 8 + 8, i // 16 * 9 + 9))
        box = cell.getbbox()
        glyphs.append((cell, width))
        width += (box[2] + 1) if box else 3
    mask = Image.new("L", (width - 1, 9))
    for cell, x in glyphs:
        mask.paste(255, (x, 0), cell)
    mask = mask.crop(mask.getbbox()).resize([n * scale for n in mask.crop(mask.getbbox()).size], Image.NEAREST)
    return Image.new("RGB", mask.size, color), mask


if "--banner" in sys.argv:  # OpenGame's 1920 by 1080, from a 2880 by 1350 picture (tools/make_art.sh)
    banner = Image.new("RGB", (1920, 1080), BG)
    banner.paste(scene.crop((373, 149, 2507, 1123)).resize((1920, 876), Image.LANCZOS), (0, 204))
    picture, mask = title("POIPS!", 20, (242, 193, 78))
    banner.paste(picture, ((1920 - mask.width) // 2, (204 - mask.height) // 2), mask)
    out = os.path.join(ROOT, "assets", "opengame", "banner.png")
    banner.save(out, optimize=True)
    print("wrote", out)
    sys.exit()

cover = Image.new("RGB", (630, 500), BG)
cover.paste(scene.crop((205, 66, 1715, 1044)).resize((630, 408), Image.LANCZOS), (0, 92))
picture, mask = title("POIPS!", 9, (242, 193, 78))
cover.paste(picture, ((630 - mask.width) // 2, (92 - mask.height) // 2), mask)
out = os.path.join(ROOT, "assets", "cover.png")
cover.save(out, optimize=True)
print("wrote", out, "title width", mask.width)
