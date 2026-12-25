#!/usr/bin/env python3
"""Generate the 1024x1024 App Store icon for YingJiGuangBo (应急广播) without external assets."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "YingJiGuangBo" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
SIZE = 1024


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGB", (SIZE, SIZE), "#1e5eff")
    px = img.load()
    top = (0x2B, 0x6B, 0xFF)
    bottom = (0x0B, 0x3B, 0xB5)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        c = lerp(top, bottom, t)
        for x in range(SIZE):
            # 轻微左上高光
            g = 1.0 - 0.08 * ((x / SIZE) * 0.5 + (y / SIZE) * 0.5)
            px[x, y] = tuple(max(0, min(255, int(v * g))) for v in c)

    draw = ImageDraw.Draw(img, "RGBA")

    # 圆形底衬
    draw.ellipse((212, 212, 812, 812), fill=(255, 255, 255, 26))

    # 喇叭（megaphone）主体：白色
    white = (255, 255, 255, 255)
    # 喇叭口（梯形/多边形）
    draw.polygon([(300, 470), (560, 330), (560, 694), (300, 554)], fill=white)
    # 手柄
    draw.rounded_rectangle((360, 554, 430, 700), radius=24, fill=white)
    # 喇叭口前缘
    draw.rounded_rectangle((540, 316, 600, 708), radius=22, fill=white)

    # 声波弧线（3 道）
    for i, r in enumerate((110, 170, 230)):
        bbox = (600 - r, 512 - r, 600 + r, 512 + r)
        draw.arc(bbox, start=-52, end=52, fill=(255, 255, 255, 255), width=34)

    # 底部文字「应急广播」
    font = None
    for cand in (
        r"C:\Windows\Fonts\msyhbd.ttc",
        r"C:\Windows\Fonts\msyh.ttc",
        "/System/Library/Fonts/PingFang.ttc",
        "/System/Library/Fonts/STHeiti Medium.ttc",
    ):
        if Path(cand).exists():
            try:
                font = ImageFont.truetype(cand, 118)
                break
            except Exception:
                pass
    if font is not None:
        text = "应急广播"
        bbox = draw.textbbox((0, 0), text, font=font)
        tw = bbox[2] - bbox[0]
        tx = (SIZE - tw) // 2 - bbox[0]
        ty = 760
        draw.text((tx + 3, ty + 4), text, font=font, fill=(0, 0, 0, 60))
        draw.text((tx, ty), text, font=font, fill=(255, 255, 255, 255))

    # 轻量柔光
    glow = img.filter(ImageFilter.GaussianBlur(0.6))
    img = Image.blend(img, glow, 0.35)
    img = img.convert("RGB")
    img.save(OUT, "PNG")
    print("icon:", OUT, img.size)


if __name__ == "__main__":
    main()
