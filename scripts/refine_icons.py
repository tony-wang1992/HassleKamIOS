#!/usr/bin/env python3
"""Quickly refine AppIcon and NoelFrost framing so all 11 icons are full-bleed seamless."""
from pathlib import Path
import urllib.request
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Resources" / "Assets.xcassets"

def download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "HassleKamIOS/1.0"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read()

def save_pair(name: str, img_rgb: Image.Image) -> None:
    out1024 = img_rgb.resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGB")
    out1024.save(ASSETS / f"{name}.appiconset" / f"{name}.png", format="PNG", optimize=True)
    sq = out1024.resize((256, 256), Image.Resampling.LANCZOS).convert("RGBA")
    mask = Image.new("L", (256, 256), 0)
    ImageDraw.Draw(mask).rounded_rectangle([(0, 0), (255, 255)], radius=56, fill=255)
    prev = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    prev.paste(sq, (0, 0), mask=mask)
    prev.save(ASSETS / f"IconPreview_{name}.imageset" / f"IconPreview_{name}.png", format="PNG", optimize=True)

# 1. AppIcon from default.png (same scale & crisp framing as Noel icons) or cropped icon.png
import io
raw_hi = Image.open(io.BytesIO(download("https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/assets/icon.png"))).convert("RGBA")
w, h = raw_hi.size
# Crop inset 13% so the rounded outer shadow disappears and camera scale matches all Noel icons
m_x, m_y = int(w * 0.13), int(h * 0.13)
cropped_hi = raw_hi.crop((m_x, m_y, w - m_x, h - m_y))
bg = Image.new("RGB", cropped_hi.size, (250, 250, 250))
bg.paste(cropped_hi, (0, 0), mask=cropped_hi.split()[3])
save_pair("AppIcon", bg)
print("[refine] AppIcon refined from icon.png with 13% zoom-crop")

# 2. NoelFrost zoom-crop 10% so frost pattern reaches all 4 square corners cleanly
raw_f = Image.open(io.BytesIO(download("https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/assets/icons/noel-9.png"))).convert("RGBA")
fw, fh = raw_f.size
fx, fy = int(fw * 0.08), int(fh * 0.08)
cf = raw_f.crop((fx, fy, fw - fx, fh - fy))
bg_f = Image.new("RGB", cf.size, (217, 232, 238))
bg_f.paste(cf, (0, 0), mask=cf.split()[3])
save_pair("NoelFrost", bg_f)
print("[refine] NoelFrost refined with 8% zoom-crop")
