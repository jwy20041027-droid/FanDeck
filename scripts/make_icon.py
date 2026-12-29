#!/usr/bin/env python3
"""Build the FanDeck app icon (.icns) from a vector-style composite.

Requires Pillow and numpy (both bundled with the DSH Python runtime).
Renders the fan glyph with AppKit first so it matches the SF Symbol used in the UI.
"""
from __future__ import annotations

import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / ".build" / "icon"
BUILD.mkdir(parents=True, exist_ok=True)
SYMBOL_PATH = BUILD / "fan_symbol.png"


def render_symbol() -> None:
    subprocess.run(
        ["swift", str(ROOT / "scripts" / "render_symbol.swift"), str(SYMBOL_PATH)],
        check=True,
    )


def rounded_mask(side: int, box: tuple[int, int, int, int], radius: int) -> Image.Image:
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
    return mask


def build_master() -> Image.Image:
    render_symbol()

    # Work at 2x and downsample at the end for clean antialiasing.
    size = 2048
    margin = int(size * 0.088)
    box = (margin, margin, size - margin, size - margin)
    corner = int(size * 0.205)
    mask = rounded_mask(size, box, corner)

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u = xx / (size - 1)
    v = yy / (size - 1)

    # Four-corner gradient: deep navy on the upper-left, teal on the lower-right.
    c00 = np.array([7, 13, 26], dtype=np.float32)
    c10 = np.array([12, 34, 45], dtype=np.float32)
    c01 = np.array([10, 25, 37], dtype=np.float32)
    c11 = np.array([16, 52, 56], dtype=np.float32)
    rgb = (
        (1 - u)[..., None] * (1 - v)[..., None] * c00
        + u[..., None] * (1 - v)[..., None] * c10
        + (1 - u)[..., None] * v[..., None] * c01
        + u[..., None] * v[..., None] * c11
    )

    # Soft upper-left sheen.
    sheen = np.exp(-(((u - 0.26) / 0.36) ** 2 + ((v - 0.18) / 0.28) ** 2))
    rgb += sheen[..., None] * np.array([20, 48, 62], dtype=np.float32)

    # Teal glow behind the fan.
    cx, cy = 0.5, 0.505
    dist2 = (u - cx) ** 2 + (v - cy) ** 2
    glow = np.exp(-dist2 / (0.23**2))
    rgb += glow[..., None] * np.array([10, 56, 48], dtype=np.float32)

    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    background = Image.fromarray(np.dstack([rgb, np.full((size, size), 255, dtype=np.uint8)]), "RGBA")
    background.putalpha(mask)

    # Fine inner border highlight.
    border = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bdraw = ImageDraw.Draw(border)
    bdraw.rounded_rectangle(
        (box[0] + 3, box[1] + 3, box[2] - 3, box[3] - 3),
        radius=corner - 3,
        outline=(190, 255, 242, 44),
        width=4,
    )
    background = Image.alpha_composite(background, Image.composite(border, Image.new("RGBA", (size, size), (0, 0, 0, 0)), mask))

    # Dial ticks around the fan.
    dial = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ddraw = ImageDraw.Draw(dial)
    center = (size / 2, size * cy)
    ring_radius = size * 0.318
    for i in range(48):
        angle = 2 * math.pi * i / 48
        major = i % 4 == 0
        inner = size * (0.352 if major else 0.356)
        outer = size * (0.374 if major else 0.368)
        x0 = center[0] + math.cos(angle) * inner
        y0 = center[1] + math.sin(angle) * inner
        x1 = center[0] + math.cos(angle) * outer
        y1 = center[1] + math.sin(angle) * outer
        color = (164, 246, 232, 160) if major else (142, 218, 210, 72)
        ddraw.line((x0, y0, x1, y1), fill=color, width=7 if major else 5)

    # Thin orbit ring under the ticks.
    ddraw.ellipse(
        (center[0] - ring_radius - 11, center[1] - ring_radius - 11, center[0] + ring_radius + 11, center[1] + ring_radius + 11),
        outline=(98, 208, 196, 46),
        width=5,
    )

    # Bright arc on the upper-right of the orbit, suggesting a speed dial.
    arc_radius = ring_radius + 11
    arc_box = (center[0] - arc_radius, center[1] - arc_radius, center[0] + arc_radius, center[1] + arc_radius)
    start_deg, end_deg = -76, 22
    ddraw.arc(arc_box, start=start_deg, end=end_deg, fill=(86, 243, 213, 235), width=16)
    for deg in (start_deg, end_deg):
        rad = math.radians(deg)
        px = center[0] + math.cos(rad) * arc_radius
        py = center[1] + math.sin(rad) * arc_radius
        ddraw.ellipse((px - 9, py - 9, px + 9, py + 9), fill=(168, 255, 238, 255))

    background = Image.alpha_composite(background, dial)

    # Fan glyph from SF Symbols alpha, painted in a pale mint-white.
    symbol = Image.open(SYMBOL_PATH).convert("RGBA")
    alpha = symbol.getchannel("A")
    glyph_side = int(size * 0.595)
    alpha = alpha.resize((glyph_side, glyph_side), Image.Resampling.LANCZOS)
    bbox = alpha.getbbox()
    if bbox:
        alpha = alpha.crop(bbox)
    glyph_w, glyph_h = alpha.size
    # Recenter optical bounds inside the orbit.
    gx = int(center[0] - glyph_w / 2)
    gy = int(center[1] - glyph_h / 2)

    # Soft glow + drop shadow beneath the glyph.
    shadow_mask = Image.new("L", (size, size), 0)
    shadow_mask.paste(alpha, (gx, gy + 16))
    shadow = Image.new("RGBA", (size, size), (0, 12, 20, 0))
    shadow.putalpha(shadow_mask.point(lambda p: int(p * 0.55)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(22))
    background = Image.alpha_composite(background, shadow)

    glyph_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glyph_mask = Image.new("L", (size, size), 0)
    glyph_mask.paste(alpha, (gx, gy))

    # Slight vertical gradient on the blades: white at the top to mint at the bottom.
    grad_top = (255, 255, 255)
    grad_bottom = (196, 252, 239)
    gyy = np.linspace(0, 1, size, dtype=np.float32)[:, None, None]
    colour = (np.array(grad_top, dtype=np.float32) * (1 - gyy) + np.array(grad_bottom, dtype=np.float32) * gyy)
    colour = np.repeat(colour, size, axis=1).astype(np.uint8)
    glyph_pixels = np.dstack([colour, np.array(glyph_mask, dtype=np.uint8)])
    glyph_layer = Image.fromarray(glyph_pixels, "RGBA")
    background = Image.alpha_composite(background, glyph_layer)

    master = background.resize((1024, 1024), Image.Resampling.LANCZOS)
    return master


def main() -> None:
    master = build_master()
    preview_path = ROOT / "Resources" / "AppIcon-1024.png"
    preview_path.parent.mkdir(exist_ok=True)
    master.save(preview_path)

    iconset = BUILD / "AppIcon.iconset"
    if iconset.exists():
        for child in iconset.iterdir():
            child.unlink()
    iconset.mkdir(parents=True, exist_ok=True)
    specs = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]
    for name, px in specs:
        master.resize((px, px), Image.Resampling.LANCZOS).save(iconset / name)
    out = ROOT / "Resources" / "AppIcon.icns"
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(out)], check=True)
    print(f"Wrote {preview_path} and {out}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as exc:
        print(f"Icon generation failed: {exc}", file=sys.stderr)
        raise
