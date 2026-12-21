"""Erzeugt das Prova-Symbol: Quadrat mit runden Ecken (aussen durchsichtig)
im Markenverlauf Pink → Violett mit weichem Glanz, darauf ein kleines,
weisses „p.“ in Sora Bold (vom Besitzer gewählt).

Aufruf (im Projektordner):  python3 tool/make_icon.py
Schreibt: assets/brand/prova_mark.png, assets/brand/prova_icon.png (512),
assets/brand/prova_icon_1024.png, bilder/prova_icon.png, das Windows-Icon
und die Android-Symbole. Braucht Pillow und numpy.
"""
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(BASE, "assets", "fonts", "Sora-Bold.ttf")
# Rundung der Ecken (Anteil der Kantenlänge).
RADIUS = 0.22
ICO_SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]


def mark(size=1024):
    """Weisses „p.“ auf durchsichtigem Grund."""
    S = 1024
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    f = ImageFont.truetype(FONT, 700)
    b = d.textbbox((0, 0), "p", font=f)
    w, h = b[2] - b[0], b[3] - b[1]
    # Etwas nach links, damit „p“ und Punkt zusammen in der Mitte stehen.
    x, y = (S - w) / 2 - b[0] - 55, (S - h) / 2 - b[1]
    d.text((x, y), "p", font=f, fill=255)
    g = d.textbbox((x, y), "p", font=f)
    # Punkt auf der Grundlinie, rechts neben dem Bauch des „p“.
    d.ellipse([g[2] + 12, g[1] + 300, g[2] + 112, g[1] + 400], fill=255)
    if size != S:
        m = m.resize((size, size), Image.LANCZOS)
    white = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    white.putalpha(m)
    return white


def _rounded_mask(size):
    big = size * 4
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, big - 1, big - 1), radius=round(big * RADIUS), fill=255)
    return m.resize((size, size), Image.LANCZOS)


def icon(size, the_mark):
    """Markenverlauf (Pink oben links → Violett unten rechts) mit weichem Glanz."""
    yy, xx = np.mgrid[0:size, 0:size] / max(size - 1, 1)
    t = ((xx + yy) / 2)[..., None]
    pink, violet = np.array((240, 71, 156), np.float32), np.array((122, 60, 240), np.float32)
    bg = pink * (1 - t) + violet * t
    glow = np.exp(-(((xx - 0.18) ** 2 + (yy - 0.12) ** 2) / 0.12))[..., None]
    bg = np.clip(bg + glow * 38, 0, 255).round().astype(np.uint8)
    canvas = Image.fromarray(np.dstack([bg, np.full((size, size), 255, np.uint8)]), "RGBA")
    m = the_mark.resize((size, size), Image.LANCZOS)
    canvas.alpha_composite(m, (0, round(size * 0.01)))
    canvas.putalpha(ImageChops.multiply(canvas.getchannel("A"), _rounded_mask(size)))
    return canvas


def main():
    m = mark(1024)
    os.makedirs(f"{BASE}/assets/brand", exist_ok=True)
    os.makedirs(f"{BASE}/bilder", exist_ok=True)
    m.save(f"{BASE}/assets/brand/prova_mark.png")
    icon(1024, m).save(f"{BASE}/assets/brand/prova_icon_1024.png")
    icon(512, m).save(f"{BASE}/assets/brand/prova_icon.png")
    icon(512, m).save(f"{BASE}/bilder/prova_icon.png")
    images = [icon(s, m) for s in ICO_SIZES]
    images[-1].save(
        f"{BASE}/windows/runner/resources/app_icon.ico",
        sizes=[(s, s) for s in ICO_SIZES],
        append_images=images[:-1],
    )
    for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        icon(px, m).save(f"{BASE}/android/app/src/main/res/mipmap-{name}/ic_launcher.png")


if __name__ == "__main__":
    main()
