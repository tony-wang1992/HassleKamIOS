#!/usr/bin/env python3
"""
Prepare official Hassle Kam 8.0 Noel CN assets for HassleKamIOS:
1. Downloads all 11 official app icons from Bai-2008/Hassle-Kam-CN.
2. Composites each onto a solid opaque RGB square (no alpha channel) at 1024x1024
   for iOS AppIcon / alternate app icon sets.
3. Creates 256x256 RGBA rounded preview imagesets for SwiftUI Onboarding & Settings.
4. Synthesizes 5 mechanical camera WAV sound effects (44.1 kHz, 16-bit mono PCM).
5. Writes AppIcon/AccentColor/Assets.xcassets Contents.json and entitlements.
"""

from __future__ import annotations

import json
import math
import os
import random
import struct
import urllib.request
import wave
from pathlib import Path
from typing import Tuple

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = ROOT / "Resources" / "Assets.xcassets"
SOUNDS_DIR = ROOT / "Resources" / "Sounds"
RESOURCES_DIR = ROOT / "Resources"

BASE_URL = "https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/assets/icons/"
HI_RES_DEFAULT_URL = "https://raw.githubusercontent.com/Bai-2008/Hassle-Kam-CN/main/docs/assets/icon.png"

ICONS = [
    ("default.png", "AppIcon", "默认"),
    ("noel-1.png", "NoelHat", "圣诞帽"),
    ("noel-2.png", "NoelSnow", "落雪"),
    ("noel-3.png", "NoelPine", "松枝"),
    ("noel-4.png", "NoelLights", "暖灯"),
    ("noel-5.png", "NoelNordicRed", "北欧红"),
    ("noel-6.png", "NoelSnowflake", "雪花"),
    ("noel-7.png", "NoelScarf", "围巾"),
    ("noel-8.png", "NoelReindeer", "驯鹿"),
    ("noel-9.png", "NoelFrost", "冰霜"),
    ("noel-10.png", "NoelLaurel", "月桂"),
]


def download_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "HassleKamIOS-AssetBuilder/1.0"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.read()


def detect_background_rgb(img: Image.Image) -> Tuple[int, int, int]:
    """Sample opaque pixels near the edges (away from rounded corners) to detect icon bg color."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    pixels = rgba.load()
    samples = []

    # Sample strips along top/bottom/left/right middle 40% (avoiding rounded corners & center camera)
    x_start, x_end = int(w * 0.25), int(w * 0.75)
    y_start, y_end = int(h * 0.20), int(h * 0.30)

    # Top band
    for y in range(max(0, int(h * 0.03)), max(1, int(h * 0.12))):
        for x in range(x_start, x_end, max(1, (x_end - x_start) // 24)):
            r, g, b, a = pixels[x, y]
            if a > 200:
                samples.append((r, g, b))

    # Side upper bands (avoiding camera body lower down)
    for y in range(y_start, y_end):
        for x in list(range(int(w * 0.04), int(w * 0.14), 2)) + list(range(int(w * 0.86), int(w * 0.96), 2)):
            r, g, b, a = pixels[x, y]
            if a > 200:
                samples.append((r, g, b))

    # Bottom band
    for y in range(int(h * 0.88), int(h * 0.97)):
        for x in range(x_start, x_end, max(1, (x_end - x_start) // 24)):
            r, g, b, a = pixels[x, y]
            if a > 200:
                samples.append((r, g, b))

    if not samples:
        return (248, 248, 248)

    rs = sorted(c[0] for c in samples)
    gs = sorted(c[1] for c in samples)
    bs = sorted(c[2] for c in samples)
    mid = len(samples) // 2
    return (rs[mid], gs[mid], bs[mid])


def make_opaque_1024(img: Image.Image, bg_rgb: Tuple[int, int, int]) -> Image.Image:
    """Composite onto opaque square RGB canvas and resize to 1024x1024."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    side = max(w, h)
    # Trim slight transparent padding if present so icon fills full bleed nicely
    bbox = rgba.getbbox()
    if bbox:
        bw = bbox[2] - bbox[0]
        bh = bbox[3] - bbox[1]
        if bw > w * 0.65 and bh > h * 0.65:
            rgba = rgba.crop(bbox)
            w, h = rgba.size
            side = max(w, h)

    # Upscale source onto an opaque canvas matching detected edge color
    # Slight scale-up inside canvas fills rounded-corner transparency cleanly
    canvas = Image.new("RGB", (side, side), bg_rgb)
    ox = (side - w) // 2
    oy = (side - h) // 2
    canvas.paste(rgba, (ox, oy), mask=rgba.split()[3])

    # Check corners: if a corner is identical bg and we want zero harsh seam, keep it smooth
    out = canvas.resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGB")
    return out


def make_rounded_preview_256(opaque_1024: Image.Image) -> Image.Image:
    """Create a 256x256 RGBA rounded-square preview matching iOS icon mask."""
    sq = opaque_1024.resize((256, 256), Image.Resampling.LANCZOS).convert("RGBA")
    mask = Image.new("L", (256, 256), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle([(0, 0), (255, 255)], radius=56, fill=255)
    out = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    out.paste(sq, (0, 0), mask=mask)
    return out


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def prepare_icons() -> None:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    cache_dir = ROOT / "scripts" / "_icon_cache"
    cache_dir.mkdir(parents=True, exist_ok=True)

    # Root Assets.xcassets Contents.json
    write_json(ASSETS_DIR / "Contents.json", {"info": {"author": "xcode", "version": 1}})

    # AccentColor (Hasselblad Orange #FF6A00)
    write_json(
        ASSETS_DIR / "AccentColor.colorset" / "Contents.json",
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {"alpha": "1.000", "blue": "0.000", "green": "0.416", "red": "1.000"},
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )

    for src_name, set_name, label in ICONS:
        cache_path = cache_dir / src_name
        url = BASE_URL + src_name
        if src_name == "default.png":
            # Prefer higher-res icon.png if downloadable and square
            try:
                hi_bytes = download_bytes(HI_RES_DEFAULT_URL)
                hi_path = cache_dir / "icon_hires.png"
                hi_path.write_bytes(hi_bytes)
                hi_img = Image.open(hi_path)
                if hi_img.size[0] >= 512 and abs(hi_img.size[0] - hi_img.size[1]) <= 8:
                    raw_img = hi_img
                    print(f"[icon] {label} ({set_name}): using hi-res docs/assets/icon.png {hi_img.size}")
                else:
                    raise ValueError("hi-res not square enough")
            except Exception as e:
                print(f"[icon] hi-res fallback for {set_name}: {e}")
                cache_path.write_bytes(download_bytes(url))
                raw_img = Image.open(cache_path)
        else:
            cache_path.write_bytes(download_bytes(url))
            raw_img = Image.open(cache_path)

        bg = detect_background_rgb(raw_img)
        # Override dark/light edge refinements for known exact Noel aesthetics if edge was noisy
        if set_name == "AppIcon":
            # Keep neutral clean white if near-white
            if sum(bg) > 660:
                bg = (248, 248, 248)
        elif set_name in ("NoelHat", "NoelPine", "NoelScarf", "NoelReindeer"):
            if sum(bg) > 630:
                bg = (250, 250, 250)

        opaque_1024 = make_opaque_1024(raw_img, bg)
        assert opaque_1024.mode == "RGB" and opaque_1024.size == (1024, 1024)

        iconset_dir = ASSETS_DIR / f"{set_name}.appiconset"
        iconset_dir.mkdir(parents=True, exist_ok=True)
        png_name = f"{set_name}.png"
        opaque_1024.save(iconset_dir / png_name, format="PNG", optimize=True)
        write_json(
            iconset_dir / "Contents.json",
            {
                "images": [
                    {
                        "filename": png_name,
                        "idiom": "universal",
                        "platform": "ios",
                        "size": "1024x1024",
                    }
                ],
                "info": {"author": "xcode", "version": 1},
            },
        )

        # 256x256 rounded preview imageset
        preview_256 = make_rounded_preview_256(opaque_1024)
        preview_dir = ASSETS_DIR / f"IconPreview_{set_name}.imageset"
        preview_dir.mkdir(parents=True, exist_ok=True)
        preview_file = f"IconPreview_{set_name}.png"
        preview_256.save(preview_dir / preview_file, format="PNG", optimize=True)
        write_json(
            preview_dir / "Contents.json",
            {
                "images": [
                    {"filename": preview_file, "idiom": "universal", "scale": "1x"},
                    {"idiom": "universal", "scale": "2x"},
                    {"idiom": "universal", "scale": "3x"},
                ],
                "info": {"author": "xcode", "version": 1},
            },
        )
        print(f"[icon] OK {label} -> {set_name}.appiconset (bg={bg}, src={raw_img.size})")


def write_wav(path: Path, samples: list[float], sample_rate: int = 44100) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / max(peak, 1e-6)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        frames = bytearray()
        for s in samples:
            val = int(max(-1.0, min(1.0, s * scale)) * 32767)
            frames += struct.pack("<h", val)
        wf.writeframes(bytes(frames))


def synth_sounds() -> None:
    sr = 44100
    rng = random.Random(2026)

    # 1. shutter_x2d.wav: crisp metallic leaf-shutter double click (~140ms)
    n = int(sr * 0.145)
    s = [0.0] * n
    for i in range(n):
        t = i / sr
        val = 0.0
        # First curtain blade snap (t=0..0.025)
        if t < 0.028:
            env = math.exp(-t * 210.0)
            noise = rng.uniform(-1.0, 1.0) * 0.72
            body = math.sin(2 * math.pi * 1680 * t) * 0.25 + math.sin(2 * math.pi * 420 * t) * 0.45
            val += (noise + body) * env
        # Metallic leaf resonance tail
        val += math.sin(2 * math.pi * 2450 * t) * math.exp(-t * 95.0) * 0.08
        # Second blade settle click (t=0.052..)
        if t >= 0.052:
            t2 = t - 0.052
            env2 = math.exp(-t2 * 165.0)
            noise2 = rng.uniform(-1.0, 1.0) * 0.65
            body2 = math.sin(2 * math.pi * 1240 * t2) * 0.30 + math.sin(2 * math.pi * 310 * t2) * 0.50
            val += (noise2 + body2) * env2 * 0.85
        s[i] = val
    write_wav(SOUNDS_DIR / "shutter_x2d.wav", s, sr)

    # 2. shutter_xpan.wav: focal-plane click + brief mechanical film-advance whir (~320ms)
    n = int(sr * 0.320)
    s = [0.0] * n
    for i in range(n):
        t = i / sr
        val = 0.0
        if t < 0.035:
            env = math.exp(-t * 170.0)
            val += (rng.uniform(-1.0, 1.0) * 0.75 + math.sin(2 * math.pi * 920 * t) * 0.35 + math.sin(2 * math.pi * 260 * t) * 0.55) * env
        if 0.048 <= t < 0.085:
            t2 = t - 0.048
            env2 = math.exp(-t2 * 150.0)
            val += (rng.uniform(-1.0, 1.0) * 0.58 + math.sin(2 * math.pi * 680 * t2) * 0.35) * env2 * 0.78
        # Subtle motorized/gear film advance whir (t=0.095..0.305)
        if 0.095 <= t <= 0.305:
            tw = t - 0.095
            dur = 0.210
            env_w = math.sin(math.pi * tw / dur) ** 0.7
            freq = 175.0 + 48.0 * (tw / dur)
            buzz = math.sin(2 * math.pi * freq * tw) * 0.14 + math.sin(2 * math.pi * freq * 2.01 * tw) * 0.07
            gears = rng.uniform(-1.0, 1.0) * 0.06 * (0.6 + 0.4 * math.sin(2 * math.pi * 28.0 * tw))
            val += (buzz + gears) * env_w
        s[i] = val
    write_wav(SOUNDS_DIR / "shutter_xpan.wav", s, sr)

    # 3. focus_lock.wav: clean subtle AF confirmation double tone (~80ms)
    n = int(sr * 0.085)
    s = [0.0] * n
    for i in range(n):
        t = i / sr
        val = 0.0
        if t < 0.032:
            env = math.sin(math.pi * t / 0.032)
            val += (math.sin(2 * math.pi * 1760 * t) * 0.7 + math.sin(2 * math.pi * 3520 * t) * 0.18) * env
        elif 0.042 <= t < 0.078:
            t2 = t - 0.042
            env2 = math.sin(math.pi * t2 / 0.036)
            val += (math.sin(2 * math.pi * 2217.46 * t2) * 0.75 + math.sin(2 * math.pi * 4434.92 * t2) * 0.15) * env2
        s[i] = val
    write_wav(SOUNDS_DIR / "focus_lock.wav", s, sr)

    # 4. timer_tick.wav: crisp mechanical timer tick (~50ms)
    n = int(sr * 0.050)
    s = [0.0] * n
    for i in range(n):
        t = i / sr
        env = math.exp(-t * 240.0)
        s[i] = (math.sin(2 * math.pi * 2900 * t) * 0.55 + rng.uniform(-1.0, 1.0) * 0.35) * env
    write_wav(SOUNDS_DIR / "timer_tick.wav", s, sr)

    # 5. boot_x2d.wav: refined low-harmonic metallic shimmer (~500ms)
    n = int(sr * 0.520)
    s = [0.0] * n
    for i in range(n):
        t = i / sr
        env = (1.0 - math.exp(-t * 32.0)) * math.exp(-t * 5.2)
        f1 = math.sin(2 * math.pi * 146.83 * t) * 0.42  # D3
        f2 = math.sin(2 * math.pi * 220.00 * t) * 0.32  # A3
        f3 = math.sin(2 * math.pi * 440.00 * t) * 0.18  # A4
        f4 = math.sin(2 * math.pi * 880.00 * t) * 0.09 * math.exp(-t * 9.0)  # shimmer
        s[i] = (f1 + f2 + f3 + f4) * env
    write_wav(SOUNDS_DIR / "boot_x2d.wav", s, sr)

    print("[sound] Generated 5 WAV files in Resources/Sounds/")


def write_entitlements() -> None:
    xml = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>com.apple.security.application-groups</key>
\t<array>
\t\t<string>group.com.hasslekam.ios.shared</string>
\t</array>
</dict>
</plist>
"""
    RESOURCES_DIR.mkdir(parents=True, exist_ok=True)
    (RESOURCES_DIR / "HassleKamIOS.entitlements").write_text(xml, encoding="utf-8")
    (RESOURCES_DIR / "HassleKamWidgets.entitlements").write_text(xml, encoding="utf-8")
    print("[entitlements] Wrote HassleKamIOS.entitlements & HassleKamWidgets.entitlements")


if __name__ == "__main__":
    prepare_icons()
    synth_sounds()
    write_entitlements()
    print("[done] All assets prepared successfully.")
