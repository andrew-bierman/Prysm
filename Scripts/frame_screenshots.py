#!/usr/bin/env python3
"""Frame raw simulator captures into Prysm's App Store screenshots.

The backdrop is the app icon's blue-to-violet gradient and prism linework, laid
out as one strip across all slides so neighbouring screenshots join up in the
store. Needs Pillow and the SF Pro system font (run on macOS).
"""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/System/Library/Fonts/SFNS.ttf"


def rgb(value):
    return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))


def backdrop(width, height, stops, index, count):
    """This slide's piece of a gradient and prism strip that is `count` slides wide."""
    small_w, small_h = 96, 192
    colors = [rgb(s) for s in stops]
    pixels = []
    for y in range(small_h):
        for x in range(small_w):
            t = 0.82 * (index + x / small_w) / count + 0.18 * y / small_h
            t *= len(colors) - 1
            i = min(int(t), len(colors) - 2)
            pixels.append(tuple(round(a + (b - a) * (t - i)) for a, b in zip(colors[i], colors[i + 1])))
    canvas = Image.new("RGB", (small_w, small_h))
    canvas.putdata(pixels)
    canvas = canvas.resize((width, height), Image.Resampling.BICUBIC).convert("RGBA")

    # The icon's prism, large and faint, centred on every other seam.
    scale = 2
    lines = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(lines)
    for seam in range(1, count, 2):
        cx = (seam - index) * width
        top, left, right, bottom = (
            (cx, height * 0.04), (cx - width * 0.82, height * 0.60),
            (cx + width * 0.82, height * 0.60), (cx, height * 0.84),
        )
        for a, b in ((top, left), (top, right), (left, bottom), (right, bottom), (top, bottom)):
            draw.line(
                [(a[0] * scale, a[1] * scale), (b[0] * scale, b[1] * scale)],
                fill=(255, 255, 255, 34), width=int(width * 0.012) * scale,
            )
    canvas.alpha_composite(lines.resize((width, height), Image.Resampling.LANCZOS))
    return canvas


def font(size, weight):
    face = ImageFont.truetype(FONT, size)
    face.set_variation_by_name(weight)
    return face


def rounded_mask(size, radius):
    big = Image.new("L", (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, big.width - 1, big.height - 1), radius * 2, fill=255)
    return big.resize(size, Image.Resampling.LANCZOS)


def centred(draw, width, y, text, face, fill):
    length = draw.textlength(text, font=face)
    if length > width * 0.92:
        raise SystemExit(f"Caption too wide, shorten it: {text!r}")
    draw.text(((width - length) / 2, y), text, font=face, fill=fill)


def render(raw_path, out_path, slide, target, stops, index, count):
    width, height = target["width"], target["height"]
    canvas = backdrop(width, height, stops, index, count)

    with Image.open(raw_path) as raw:
        screen_w = target["screen_width"]
        screen_h = round(raw.height * screen_w / raw.width)
        screen = raw.convert("RGBA").resize((screen_w, screen_h), Image.Resampling.LANCZOS)
    bezel, radius = target["bezel_width"], target["corner_radius"]
    size = (screen_w + 2 * bezel, screen_h + 2 * bezel)
    x, y = (width - size[0]) // 2, target["screen_top"]
    if y + size[1] > height:
        raise SystemExit(f"{raw_path}: device does not fit a {width}x{height} canvas")

    shadow = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (x, y + 30, x + size[0], y + 30 + size[1]), radius + bezel, fill=(12, 4, 48, 150)
    )
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(44)))

    device = Image.new("RGBA", size, (0, 0, 0, 0))
    device.paste((14, 14, 22, 255), (0, 0), rounded_mask(size, radius + bezel))
    device.paste(screen, (bezel, bezel), rounded_mask(screen.size, radius))
    if target.get("dynamic_island"):
        # simctl captures usually leave the cutout out.
        scale = screen_w / 1320
        island_w, island_h, top = (round(v * scale) for v in (376, 110, 42))
        left = (size[0] - island_w) // 2
        ImageDraw.Draw(device).rounded_rectangle(
            (left, bezel + top, left + island_w, bezel + top + island_h), island_h // 2, fill=(0, 0, 0, 255)
        )
    ImageDraw.Draw(device).rounded_rectangle(
        (0, 0, size[0] - 1, size[1] - 1), radius + bezel, outline=(255, 255, 255, 110), width=3
    )
    canvas.alpha_composite(device, (x, y))

    draw = ImageDraw.Draw(canvas)
    title_size = target["title_size"]
    title_y = round(y * 0.24)
    centred(draw, width, title_y, slide["title"], font(title_size, "Bold"), (255, 255, 255))
    centred(
        draw, width, title_y + round(title_size * 1.45), slide["subtitle"],
        font(target["subtitle_size"], "Medium"), (226, 222, 255),
    )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    # App Store Connect rejects PNGs carrying an alpha channel.
    canvas.convert("RGB").save(out_path, optimize=True)
    print(f"  Framed {out_path.parent.name}/{out_path.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spec", type=Path)
    parser.add_argument("--input-dir", type=Path, required=True)
    parser.add_argument("--targets", help="comma-separated; default: all")
    args = parser.parse_args()

    spec = json.loads(args.spec.read_text())
    out_dir = args.spec.parent / spec["output_dir"]
    slides = spec["slides"]
    for key in args.targets.split(",") if args.targets else spec["targets"]:
        for old in (out_dir / key).glob("*.png"):
            old.unlink()
        for index, slide in enumerate(slides):
            render(
                args.input_dir / key / slide["filename"], out_dir / key / slide["filename"],
                slide, spec["targets"][key], spec["background"]["gradient"], index, len(slides),
            )


if __name__ == "__main__":
    main()
