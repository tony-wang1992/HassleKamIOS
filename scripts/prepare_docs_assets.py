#!/usr/bin/env python3
"""
Prepare documentation & GitHub Pages visual assets for HassleKamIOS:
1. Computes SHA-256 of dist/HassleKamIOS-8.0-Noel-CN.ipa -> SHA256SUMS.txt
2. Copies all 11 rounded icon previews -> docs/assets/icons/
3. Downloads 3 reference sample photos -> docs/assets/samples/ (with Pillow fallback)
4. Generates 3 crisp showcase banners for README.md:
   - docs/assets/readme-hero.png
   - docs/assets/readme-icons-grid.png
   - docs/assets/readme-widgets-preview.png
"""

from __future__ import annotations

import hashlib
import shutil
import urllib.request
from pathlib import Path
from typing import Optional

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
IPA_PATH = ROOT / "dist" / "HassleKamIOS-8.0-Noel-CN.ipa"
ASSETS_SRC = ROOT / "Resources" / "Assets.xcassets"
DOCS_ASSETS = ROOT / "docs" / "assets"
ICONS_OUT = DOCS_ASSETS / "icons"
SAMPLES_OUT = DOCS_ASSETS / "samples"

ICON_MAP = [
    ("AppIcon", "default.png", "默认"),
    ("NoelHat", "noel-hat.png", "圣诞帽"),
    ("NoelSnow", "noel-snow.png", "落雪"),
    ("NoelPine", "noel-pine.png", "松枝"),
    ("NoelLights", "noel-lights.png", "暖灯"),
    ("NoelNordicRed", "noel-red.png", "北欧红"),
    ("NoelSnowflake", "noel-snowflake.png", "雪花"),
    ("NoelScarf", "noel-scarf.png", "围巾"),
    ("NoelReindeer", "noel-reindeer.png", "驯鹿"),
    ("NoelFrost", "noel-frost.png", "冰霜"),
    ("NoelLaurel", "noel-laurel.png", "月桂"),
]

SAMPLE_URLS = [
    ("xpan-65-24.jpg", "https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/xpan-65-24.jpg"),
    ("x2d-4-3.jpg", "https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/x2d-4-3.jpg"),
    ("starburst.jpg", "https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/assets/photos/starburst.jpg"),
]


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        r"C:\Windows\Fonts\msyhbd.ttc" if bold else r"C:\Windows\Fonts\msyh.ttc",
        r"C:\Windows\Fonts\simhei.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for path in candidates:
        p = Path(path)
        if p.exists():
            try:
                return ImageFont.truetype(str(p), size=size)
            except Exception:
                continue
    return ImageFont.load_default()


def compute_sha256() -> tuple[str, int]:
    h = hashlib.sha256()
    total = 0
    with open(IPA_PATH, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
            total += len(chunk)
    digest = h.hexdigest()
    (ROOT / "SHA256SUMS.txt").write_text(f"{digest}  HassleKamIOS-8.0-Noel-CN.ipa\n", encoding="utf-8")
    print(f"[sha256] {digest}  ({total:,} bytes / {total / (1024*1024):.2f} MiB)")
    return digest, total


def copy_icons() -> None:
    ICONS_OUT.mkdir(parents=True, exist_ok=True)
    for asset_key, out_name, label in ICON_MAP:
        src = ASSETS_SRC / f"IconPreview_{asset_key}.imageset" / f"IconPreview_{asset_key}.png"
        if not src.exists():
            raise FileNotFoundError(f"Missing icon preview: {src}")
        shutil.copy2(src, ICONS_OUT / out_name)
    print(f"[icons] Copied {len(ICON_MAP)} icons to docs/assets/icons/")


def download_samples() -> None:
    SAMPLES_OUT.mkdir(parents=True, exist_ok=True)
    for filename, url in SAMPLE_URLS:
        out = SAMPLES_OUT / filename
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "HassleKamIOS-DocsBuilder/1.0"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                out.write_bytes(resp.read())
            print(f"[sample] Downloaded {filename} ({out.stat().st_size:,} bytes)")
        except Exception as exc:
            print(f"[sample] Fallback for {filename}: {exc}")
            # Create atmospheric gradient fallback
            w, h = (1300, 480) if "xpan" in filename else (1000, 750)
            img = Image.new("RGB", (w, h), (16, 22, 20))
            d = ImageDraw.Draw(img)
            for y in range(h):
                t = y / max(1, h - 1)
                r = int(18 + 65 * t)
                g = int(28 + 38 * t)
                b = int(38 + 20 * (1 - t))
                d.line([(0, y), (w, y)], fill=(r, g, b))
            d.ellipse([(w * 0.68, h * 0.16), (w * 0.78, h * 0.16 + w * 0.10)], fill=(255, 214, 140))
            img = img.filter(ImageFilter.GaussianBlur(14))
            img.save(out, format="JPEG", quality=90)


def fit_cover(img: Image.Image, tw: int, th: int) -> Image.Image:
    sw, sh = img.size
    sr = sw / max(sh, 1)
    tr = tw / max(th, 1)
    if sr > tr:
        nw = int(sh * tr)
        left = (sw - nw) // 2
        crop = img.crop((left, 0, left + nw, sh))
    else:
        nh = int(sw / tr)
        top = (sh - nh) // 2
        crop = img.crop((0, top, sw, top + nh))
    return crop.resize((tw, th), Image.Resampling.LANCZOS)


def generate_readme_hero() -> None:
    W, H = 1280, 560
    canvas = Image.new("RGBA", (W, H), (10, 14, 12, 255))
    draw = ImageDraw.Draw(canvas)

    # Subtle obsidian-to-moss gradient
    for y in range(H):
        t = y / H
        r = int(10 + 12 * (1 - t))
        g = int(13 + 22 * (1 - t))
        b = int(12 + 16 * (1 - t))
        draw.line([(0, y), (W, y)], fill=(r, g, b, 255))

    # Ambient golden glow behind right sample
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([(680, 40), (1240, 520)], fill=(255, 106, 0, 32))
    gd.ellipse([(80, 100), (460, 480)], fill=(244, 207, 141, 24))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    canvas = Image.alpha_composite(canvas, glow)
    draw = ImageDraw.Draw(canvas)

    # Sample XPAN photo framed cleanly on bottom-right
    xpan_path = SAMPLES_OUT / "xpan-65-24.jpg"
    if xpan_path.exists():
        xp = fit_cover(Image.open(xpan_path).convert("RGB"), 620, 229)
        frame = Image.new("RGBA", (648, 286), (14, 14, 16, 255))
        fd = ImageDraw.Draw(frame)
        # sprocket holes
        for i in range(14):
            sx = 18 + i * 44
            fd.rounded_rectangle([(sx, 9), (sx + 20, 19)], radius=3, fill=(46, 46, 50, 255))
            fd.rounded_rectangle([(sx, 267), (sx + 20, 277)], radius=3, fill=(46, 46, 50, 255))
        frame.paste(xp, (14, 28))
        fd.rectangle([(14, 28), (634, 257)], outline=(244, 207, 141, 100), width=1)
        canvas.paste(frame, (576, 178), frame)

    # Icon
    icon_img = Image.open(ICONS_OUT / "default.png").convert("RGBA").resize((120, 120), Image.Resampling.LANCZOS)
    canvas.paste(icon_img, (68, 86), icon_img)

    # Subtle top-right pill
    pill_font = load_font(16, bold=True)
    draw.rounded_rectangle([(576, 124), (828, 160)], radius=18, fill=(28, 36, 31, 230), outline=(244, 207, 141, 180), width=1)
    draw.text((598, 132), "XPAN 65:24 · 原生宽幅", fill=(244, 207, 141, 255), font=pill_font)

    # Typography
    f_eyebrow = load_font(16, bold=True)
    f_title = load_font(56, bold=True)
    f_sub = load_font(22, bold=False)
    f_meta = load_font(17, bold=False)
    f_badge = load_font(16, bold=True)

    draw.text((68, 228), "NOEL EDITION · v8.0 BUILD 76 · iOS 16+", fill=(244, 207, 141, 255), font=f_eyebrow)
    draw.text((68, 258), "Hassle Kam CN", fill=(255, 255, 255, 255), font=f_title)
    draw.text((68, 336), "把一台哈苏风格的专业相机，装进 iPhone", fill=(224, 228, 224, 255), font=f_sub)
    draw.text((68, 378), "SwiftUI · AVFoundation · Metal · Vision · WidgetKit", fill=(160, 168, 162, 255), font=f_meta)

    # Feature chips row
    chips = ["11 款官方图标", "9 大拍摄模式", "19 款胶片色彩", "6 款桌面小部件"]
    cx = 68
    for chip in chips:
        bbox = draw.textbbox((0, 0), chip, font=f_badge)
        cw = bbox[2] - bbox[0] + 28
        draw.rounded_rectangle([(cx, 434), (cx + cw, 472)], radius=19, fill=(255, 106, 0, 38), outline=(255, 106, 0, 180), width=1)
        draw.text((cx + 14, 443), chip, fill=(255, 232, 212, 255), font=f_badge)
        cx += cw + 12

    # Thin orange accent bar bottom
    draw.rectangle([(68, 506), (140, 511)], fill=(255, 106, 0, 255))
    draw.text((156, 498), "github.com/tony-wang1992/HassleKamIOS  ·  原作者 Yume. System / minhdat5122010-dev", fill=(142, 148, 144, 255), font=load_font(15))

    out = DOCS_ASSETS / "readme-hero.png"
    canvas.convert("RGB").save(out, format="PNG", optimize=True)
    print(f"[banner] Created {out.name} ({W}x{H})")


def generate_readme_icons_grid() -> None:
    W, H = 1200, 440
    canvas = Image.new("RGB", (W, H), (14, 16, 15))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(22, bold=True)
    f_sub = load_font(15)
    f_label = load_font(16, bold=True)

    draw.text((48, 28), "11 款官方应用图标（Noel 8.0 限定）", fill=(244, 207, 141), font=f_title)
    draw.text((48, 60), "支持在启动引导页与相机设置内一键切换 iPhone 主屏幕图标", fill=(168, 172, 170), font=f_sub)

    # Row 1: 6 icons, Row 2: 5 icons centered
    cell_w, gap = 156, 28
    for idx, (_, fname, label) in enumerate(ICON_MAP):
        if idx < 6:
            row, col, count = 0, idx, 6
        else:
            row, col, count = 1, idx - 6, 5
        total_row_w = count * cell_w + (count - 1) * gap
        start_x = (W - total_row_w) // 2
        x = start_x + col * (cell_w + gap)
        y = 104 + row * 164

        icon = Image.open(ICONS_OUT / fname).convert("RGBA").resize((112, 112), Image.Resampling.LANCZOS)
        # Subtle card
        draw.rounded_rectangle([(x, y), (x + cell_w, y + 146)], radius=18, fill=(24, 27, 25), outline=(56, 62, 58), width=1)
        canvas.paste(icon, (x + (cell_w - 112) // 2, y + 10), icon)
        tb = draw.textbbox((0, 0), label, font=f_label)
        tw = tb[2] - tb[0]
        draw.text((x + (cell_w - tw) // 2, y + 123), label, fill=(235, 236, 234), font=f_label)

    out = DOCS_ASSETS / "readme-icons-grid.png"
    canvas.save(out, format="PNG", optimize=True)
    print(f"[banner] Created {out.name} ({W}x{H})")


def generate_readme_widgets_preview() -> None:
    W, H = 1200, 420
    canvas = Image.new("RGB", (W, H), (14, 16, 15))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(22, bold=True)
    f_sub = load_font(15)
    f_h = load_font(15, bold=True)
    f_s = load_font(12)
    f_xs = load_font(11)

    draw.text((48, 28), "6 款 iOS 桌面小部件（WidgetKit · 深色 / 浅色各一套）", fill=(244, 207, 141), font=f_title)
    draw.text((48, 60), "通过 hasslekam:// Deep Link 一键直达指定机身、拍摄模式与胶片色彩", fill=(168, 172, 170), font=f_sub)

    xpan_img: Optional[Image.Image] = None
    xp_path = SAMPLES_OUT / "xpan-65-24.jpg"
    if xp_path.exists():
        xpan_img = fit_cover(Image.open(xp_path).convert("RGB"), 312, 86)

    def draw_widget_card(x: int, y: int, w: int, h: int, dark: bool, kind: str) -> None:
        bg = (22, 23, 25) if dark else (244, 241, 235)
        fg = (245, 245, 247) if dark else (26, 26, 28)
        sub = (150, 152, 156) if dark else (112, 110, 106)
        tile = (42, 44, 48) if dark else (228, 224, 216)
        outline = (58, 60, 64) if dark else (218, 212, 202)
        draw.rounded_rectangle([(x, y), (x + w, y + h)], radius=20, fill=bg, outline=outline, width=1)

        if kind == "film":
            # sprocket holes
            for i in range(10):
                sx = x + 16 + i * 32
                hc = (58, 60, 64) if dark else (212, 208, 200)
                draw.rounded_rectangle([(sx, y + 10), (sx + 16, y + 16)], radius=2, fill=hc)
                draw.rounded_rectangle([(sx, y + h - 16), (sx + 16, y + h - 10)], radius=2, fill=hc)
            if xpan_img:
                canvas.paste(xpan_img.resize((w - 28, 68), Image.Resampling.LANCZOS), (x + 14, y + 24))
            draw.text((x + 14, y + 98), "XPAN 65:24", fill=(255, 106, 0), font=f_xs)
            draw.text((x + 92, y + 98), "24mm f/1.8 1/125s ISO 100", fill=sub, font=f_xs)
        elif kind == "quick":
            draw.text((x + 16, y + 12), "H  HASSLE KAM · 快捷栏", fill=fg, font=f_s)
            labels = [("XPAN", "65:24"), ("X2D II", "4:3"), ("PANO", "全景"), ("NIGHT", "夜景")]
            tw = (w - 32 - 24) // 4
            for i, (t1, t2) in enumerate(labels):
                tx = x + 16 + i * (tw + 8)
                draw.rounded_rectangle([(tx, y + 38), (tx + tw, y + h - 16)], radius=12, fill=tile)
                col = (255, 106, 0) if i == 0 else fg
                b1 = draw.textbbox((0, 0), t1, font=f_s)
                b2 = draw.textbbox((0, 0), t2, font=f_xs)
                draw.text((tx + (tw - (b1[2] - b1[0])) // 2, y + 58), t1, fill=col, font=f_s)
                draw.text((tx + (tw - (b2[2] - b2[0])) // 2, y + 78), t2, fill=sub, font=f_xs)
        else:
            cx, cy, r = x + 76, y + h // 2, 46
            ring_fill = (34, 36, 39) if dark else (255, 255, 255)
            draw.ellipse([(cx - r, cy - r), (cx + r, cy + r)], fill=ring_fill, outline=(255, 106, 0), width=2)
            draw.rectangle([(cx - 2, cy - r + 4), (cx + 2, cy - r + 14)], fill=(255, 106, 0))
            b = draw.textbbox((0, 0), "CINE", font=f_h)
            draw.text((cx - (b[2] - b[0]) // 2, cy - 12), "CINE", fill=(255, 106, 0), font=f_h)
            b2 = draw.textbbox((0, 0), "哈苏电影", font=f_xs)
            draw.text((cx - (b2[2] - b2[0]) // 2, cy + 8), "哈苏电影", fill=fg, font=f_xs)
            draw.text((x + 140, y + 18), "快门拨盘 · 色彩直达", fill=fg, font=f_s)
            pills = ["哈苏电影", "vivo 蔡司", "Portra 400", "黑白"]
            for i, p in enumerate(pills):
                px = x + 140 + (i % 2) * 94
                py = y + 48 + (i // 2) * 34
                p_bg = (255, 106, 0) if i == 0 else tile
                p_fg = (0, 0, 0) if i == 0 else fg
                draw.rounded_rectangle([(px, py), (px + 86, py + 26)], radius=8, fill=p_bg)
                pb = draw.textbbox((0, 0), p, font=f_xs)
                draw.text((px + (86 - (pb[2] - pb[0])) // 2, py + 6), p, fill=p_fg, font=f_xs)

    cols = [(48, "film", "XPAN 胶片条"), (424, "quick", "模式快捷栏"), (800, "dial", "快门拨盘")]
    for cx, kind, title in cols:
        draw_widget_card(cx, 102, 352, 134, dark=True, kind=kind)
        draw_widget_card(cx, 250, 352, 134, dark=False, kind=kind)
        tb = draw.textbbox((0, 0), title, font=f_s)
        draw.text((cx + (352 - (tb[2] - tb[0])) // 2, 392), f"{title}（深色 / 浅色）", fill=(176, 180, 178), font=f_s)

    out = DOCS_ASSETS / "readme-widgets-preview.png"
    canvas.save(out, format="PNG", optimize=True)
    print(f"[banner] Created {out.name} ({W}x{H})")


if __name__ == "__main__":
    compute_sha256()
    copy_icons()
    download_samples()
    generate_readme_hero()
    generate_readme_icons_grid()
    generate_readme_widgets_preview()
    print("[done] All docs assets ready.")
