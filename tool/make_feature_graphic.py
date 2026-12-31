#!/usr/bin/env python3
"""Draws the Google Play feature graphic (1024x500, 24-bit PNG).

    python tool/make_feature_graphic.py

Uses the store icon and Segoe UI, shipped with Windows.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

DOCS = Path(__file__).resolve().parent.parent / "docs"
W, H, S = 1024, 500, 2  # drawn at twice the size, then downsampled
TOP, BOTTOM = (30, 156, 118), (7, 70, 66)
GOLD = (255, 214, 92)


def font(name, size):
    return ImageFont.truetype(rf"C:\Windows\Fonts\{name}", size * S)


def main():
    ramp = Image.linear_gradient("L").rotate(35, expand=True)
    side = ramp.width
    ramp = ramp.crop((side // 4, side // 4, side * 3 // 4, side * 3 // 4))
    image = Image.composite(
        Image.new("RGB", (W * S, H * S), BOTTOM),
        Image.new("RGB", (W * S, H * S), TOP),
        ramp.resize((W * S, H * S)),
    )

    size = 260 * S
    icon = Image.open(DOCS / "playstore_icon_512.png").convert("RGB")
    icon = icon.resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size, size), 56 * S, fill=255)
    x, y = 84 * S, (H * S - size) // 2
    edge = 4 * S
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(
        (x - edge, y - edge, x + size + edge, y + size + edge),
        60 * S,
        fill=(86, 176, 146),
    )
    image.paste(icon, (x, y), mask)

    left = 396 * S
    draw.text((left, 132 * S), "MyBudget", font=font("segoeuib.ttf", 96), fill="white")
    draw.text(
        (left, 262 * S),
        "Know where your money goes",
        font=font("seguisb.ttf", 36),
        fill=GOLD,
    )
    draw.text(
        (left, 322 * S),
        "Offline  \u00b7  No sign-up  \u00b7  No ads",
        font=font("segoeui.ttf", 30),
        fill=(222, 241, 234),
    )

    image.resize((W, H), Image.LANCZOS).save(
        DOCS / "playstore_feature_graphic.png", optimize=True
    )


if __name__ == "__main__":
    main()
