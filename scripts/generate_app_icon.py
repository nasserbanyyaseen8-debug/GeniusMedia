#!/usr/bin/env python3
"""Generates the Genius Media app icon + asset catalog metadata.

Usage:
    python scripts/generate_app_icon.py

Requires Pillow (`pip install pillow`). Output:
    GeniusMedia/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024x1024)
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "GeniusMedia" / "Resources" / "Assets.xcassets"
ICON_DIR = ASSETS / "AppIcon.appiconset"

SIZE = 1024
SS = 2  # supersampling factor for smooth edges
W = SIZE * SS

PURPLE = (139, 92, 246)
PURPLE_DEEP = (109, 40, 217)
BLUE = (56, 189, 248)
BLUE_DEEP = (37, 99, 235)
BG_TOP = (20, 16, 46)     # #14102E
BG_BOTTOM = (9, 8, 20)    # #090814


def vertical_gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    gradient = Image.new("RGB", (1, size[1]))
    pixels = gradient.load()
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        pixels[0, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return gradient.resize(size, Image.Resampling.BICUBIC)


def diagonal_gradient(size: tuple[int, int], start: tuple[int, int, int], end: tuple[int, int, int]) -> Image.Image:
    small = 256
    base = Image.new("RGB", (small, small))
    pixels = base.load()
    for y in range(small):
        for x in range(small):
            t = (x + y) / (2 * (small - 1))
            pixels[x, y] = tuple(int(start[i] + (end[i] - start[i]) * t) for i in range(3))
    return base.resize(size, Image.Resampling.BICUBIC)


def radial_glow(size: int, color: tuple[int, int, int], strength: float) -> Image.Image:
    # Smooth circular falloff that reaches zero before the square boundary,
    # so the glow layer never shows hard edges where it ends.
    sample = 256
    mask = Image.new("L", (sample, sample), 0)
    pixels = mask.load()
    half = (sample - 1) / 2.0
    for y in range(sample):
        for x in range(sample):
            dx = (x - half) / half
            dy = (y - half) / half
            distance = (dx * dx + dy * dy) ** 0.5
            falloff = max(0.0, 1.0 - min(distance, 1.0)) ** 2.2
            pixels[x, y] = int(falloff * strength * 255)
    mask = mask.resize((size, size), Image.Resampling.BICUBIC)
    layer = Image.new("RGBA", (size, size), color + (0,))
    layer.putalpha(mask)
    return layer


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def star_points(cx: float, cy: float, outer: float, inner: float) -> list[tuple[float, float]]:
    points = []
    import math

    for index in range(8):
        angle = -math.pi / 2 + index * math.pi / 4
        r = outer if index % 2 == 0 else inner
        points.append((cx + r * math.cos(angle), cy + r * math.sin(angle)))
    return points


def build_icon() -> Image.Image:
    canvas = vertical_gradient((W, W), BG_TOP, BG_BOTTOM).convert("RGBA")

    # Soft purple / blue ambient glows.
    glow_purple = radial_glow(int(W * 0.95), PURPLE, 0.55)
    canvas.alpha_composite(glow_purple, (int(W * 0.42), int(-W * 0.30)))
    glow_blue = radial_glow(int(W * 0.85), BLUE, 0.34)
    canvas.alpha_composite(glow_blue, (int(-W * 0.28), int(W * 0.46)))

    # Central gradient tile.
    tile = int(W * 0.54)
    tile_x = (W - tile) // 2
    tile_y = (W - tile) // 2
    radius = int(tile * 0.27)
    mask = rounded_mask((tile, tile), radius)

    # Drop shadow under the tile.
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow)
    shadow_draw.rounded_rectangle(
        (tile_x, tile_y + int(tile * 0.05), tile_x + tile, tile_y + tile + int(tile * 0.05)),
        radius=radius,
        fill=(0, 0, 0, 150),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(W * 0.035)))
    canvas.alpha_composite(shadow)

    tile_gradient = diagonal_gradient((tile, tile), PURPLE, BLUE).convert("RGBA")
    # Subtle highlight at the top-left of the tile.
    highlight = Image.new("RGBA", (tile, tile), (255, 255, 255, 0))
    hd = ImageDraw.Draw(highlight)
    hd.ellipse((-tile * 0.35, -tile * 0.55, tile * 0.75, tile * 0.35), fill=(255, 255, 255, 42))
    highlight = highlight.filter(ImageFilter.GaussianBlur(int(tile * 0.09)))
    tile_gradient.alpha_composite(highlight)
    tile_layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    tile_layer.paste(tile_gradient, (tile_x, tile_y), mask)
    canvas.alpha_composite(tile_layer)

    # Inner light border.
    border = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    border_draw = ImageDraw.Draw(border)
    border_draw.rounded_rectangle(
        (tile_x + 5 * SS, tile_y + 5 * SS, tile_x + tile - 5 * SS, tile_y + tile - 5 * SS),
        radius=radius - 4 * SS,
        outline=(255, 255, 255, 70),
        width=3 * SS,
    )
    canvas.alpha_composite(border)

    # Play triangle with softly rounded corners.
    tri_h = tile * 0.46
    tri_w = tri_h * 0.88
    cx = tile_x + tile / 2 + tile * 0.035
    cy = tile_y + tile / 2
    triangle = [
        (cx - tri_w / 2, cy - tri_h / 2),
        (cx - tri_w / 2, cy + tri_h / 2),
        (cx + tri_w / 2, cy),
    ]
    tri_mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(tri_mask).polygon(triangle, fill=255)
    # Blur + threshold produces rounded corners while keeping straight edges sharp.
    tri_mask = tri_mask.filter(ImageFilter.GaussianBlur(9 * SS))
    tri_mask = tri_mask.point(lambda v: 0 if v < 118 else (255 if v > 162 else int((v - 118) * 255 / 44)))

    tri_layer = Image.new("RGBA", (W, W), (255, 255, 255, 0))
    tri_layer.putalpha(tri_mask)
    tri_shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    tri_shadow.putalpha(tri_mask.point(lambda v: int(v * 0.30)))
    tri_shadow = tri_shadow.filter(ImageFilter.GaussianBlur(10 * SS))
    canvas.alpha_composite(tri_shadow, (0, int(6 * SS)))
    canvas.alpha_composite(tri_layer)

    # Sparkle star near the top-right corner of the tile.
    star_layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    star_draw = ImageDraw.Draw(star_layer)
    star_cx = tile_x + tile * 0.83
    star_cy = tile_y + tile * 0.155
    star_draw.polygon(star_points(star_cx, star_cy, tile * 0.105, tile * 0.032), fill=(255, 255, 255, 235))
    star_draw.ellipse(
        (star_cx + tile * 0.09 - tile * 0.018, star_cy - tile * 0.075 - tile * 0.018,
         star_cx + tile * 0.09 + tile * 0.018, star_cy - tile * 0.075 + tile * 0.018),
        fill=(255, 255, 255, 200),
    )
    canvas.alpha_composite(star_layer)

    final = canvas.convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    return final


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> None:
    ICON_DIR.mkdir(parents=True, exist_ok=True)

    info = {"author": "xcode", "version": 1}
    write_json(ASSETS / "Contents.json", {"info": info})

    write_json(ICON_DIR / "Contents.json", {
        "images": [
            {
                "filename": "AppIcon.png",
                "idiom": "universal",
                "platform": "ios",
                "size": "1024x1024",
            }
        ],
        "info": info,
    })

    write_json(ASSETS / "AccentColor.colorset" / "Contents.json", {
        "colors": [
            {
                "idiom": "universal",
                "color": {
                    "color-space": "srgb",
                    "components": {"alpha": "1.000", "red": "0x6D", "green": "0x28", "blue": "0xD9"},
                },
            },
            {
                "idiom": "universal",
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "color": {
                    "color-space": "srgb",
                    "components": {"alpha": "1.000", "red": "0x8B", "green": "0x5C", "blue": "0xF6"},
                },
            },
        ],
        "info": info,
    })

    write_json(ASSETS / "LaunchBackground.colorset" / "Contents.json", {
        "colors": [
            {
                "idiom": "universal",
                "color": {
                    "color-space": "srgb",
                    "components": {"alpha": "1.000", "red": "0xF7", "green": "0xF6", "blue": "0xFF"},
                },
            },
            {
                "idiom": "universal",
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "color": {
                    "color-space": "srgb",
                    "components": {"alpha": "1.000", "red": "0x09", "green": "0x08", "blue": "0x14"},
                },
            },
        ],
        "info": info,
    })

    icon = build_icon()
    icon.save(ICON_DIR / "AppIcon.png", format="PNG", optimize=True)
    print(f"Wrote {ICON_DIR / 'AppIcon.png'} ({icon.size[0]}x{icon.size[1]}, mode={icon.mode})")


if __name__ == "__main__":
    main()
