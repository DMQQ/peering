"""Minimal App Store canvases: one headline, one upright phone, plain dark ground.

    python3 frame_minimal.py [lang ...]   # every language in copy_minimal.json, into out/minimal/<lang>/
"""
import json
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

import devices
import frame
import promo

W, H = 1320, 2868
HERE = os.path.dirname(os.path.abspath(__file__))

SHOTS = ["_lift-02-session", "chat", "07-lock", "04-shortcuts", "01-connect"]
COPY = json.load(open(f"{HERE}/copy_minimal.json"))


def capture(lang, name):
    if name == "chat":
        return f"{HERE}/raw/chat.png"
    clean = f"{HERE}/out/minimal/_clean/{lang}/{name}.png"
    return promo.capture(clean if os.path.exists(clean) else f"{HERE}/raw/{lang}/{name}.png", lang, name)


ICONS = ["lock.fill", "wifi", "person.slash.fill"]
THEMES = {
    "light": {"top": (246, 246, 248), "bottom": (232, 232, 236), "ink": (18, 18, 20), "soft": (18, 18, 20, 190)},
    "dark": {"top": (22, 22, 24), "bottom": (6, 6, 7), "ink": (255, 255, 255), "soft": (255, 255, 255, 200)},
}
THEME = THEMES[os.environ.get("THEME", "dark")]


def ground():
    y = np.linspace(0, 1, H)[:, None, None]
    img = np.array(THEME["top"]) * (1 - y) + np.array(THEME["bottom"]) * y
    img = np.repeat(img, W, axis=1)
    if THEME is THEMES["light"]:
        # white behind the phone, falling away to silver at the edges, as on the header and search art
        yy, xx = np.mgrid[0:H, 0:W].astype(float)
        r = np.sqrt(((xx - W / 2) / (W * 0.75)) ** 2 + ((yy - H * 0.55) / (H * 0.62)) ** 2)
        t = np.clip(r, 0, 1)[..., None] ** 0.9
        img = np.array((255, 255, 255)) * (1 - t) + np.array((222, 224, 228)) * t
    img += np.random.default_rng(3).normal(0, 1.2, (H, W, 1))
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8")).convert("RGBA")


def tinted(sym, colour):
    solid = Image.new("RGBA", sym.size, colour[:3] + (255,))
    solid.putalpha(sym.split()[3])
    return solid


def claims_row(c, labels, y):
    """Three claims side by side, each a symbol over a short two-line label."""
    d = ImageDraw.Draw(c)
    f = frame.sans(40, "Semibold")
    column = W / 3.4
    for i, label in enumerate(labels):
        cx = W / 2 + (i - 1) * column
        sym = Image.open(f"{HERE}/assets/sym/{ICONS[i]}.png").convert("RGBA")
        sym = sym.resize((int(sym.width * 72 / sym.height), 72), Image.LANCZOS)
        c.alpha_composite(tinted(sym, THEME["ink"]), (int(cx - sym.width / 2), y))
        ly = y + 104
        for line in label.split("\n"):
            d.text((cx - f.getlength(line) / 2, ly), line, font=f, fill=THEME["soft"])
            ly += 52
    return y + 104 + 52 * 2


def serif(size):
    if frame.LANG in frame.SERIF:
        return frame.font(size)
    f = ImageFont.truetype("/System/Library/Fonts/NewYork.ttf", size)
    f.set_variation_by_axes([36, 700, 0])
    return f


def centred(d, text, f, y, fill, gap):
    for line in text.split("\n"):
        d.text(((W - f.getlength(line)) / 2, y), line, font=f, fill=fill)
        y += gap
    return y


def headline_size(titles):
    size = 168
    while max(serif(size).getlength(line) for t in titles for line in t.split("\n")) > 1200:
        size -= 4
    return size


def canvas(title, shot, claims, size):
    c = ground()
    d = ImageDraw.Draw(c)
    y = centred(d, title, serif(size), 200, THEME["ink"], int(size * 1.18))
    phone_w, top = 1000, y + 100
    if claims:
        y = claims_row(c, claims, y + 60)
        phone_w, top = 920, y + 80
    dev = devices.phone(shot, phone_w)
    devices.drop(c, dev, ((W - dev.width) / 2, top), 60, 30, 0.55)
    return c.convert("RGB")


def build(lang):
    frame.LANG = lang
    copy = COPY[lang]
    size = headline_size(copy["h"])
    out = f"{HERE}/out/minimal/{os.environ.get('THEME', 'dark')}/{lang}"
    os.makedirs(out, exist_ok=True)
    for i, (title, name) in enumerate(zip(copy["h"], SHOTS), 1):
        canvas(title, capture(lang, name), copy["claims"] if i == 1 else None, size).save(f"{out}/0{i}.png")


if __name__ == "__main__":
    for lang in sys.argv[1:] or COPY:
        build(lang)
