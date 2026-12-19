"""A benefit-led set of App Store canvases on the white ground: one headline, then the phone as large as the
canvas allows, running off the bottom edge so the part of each screen that matters is what shows.

    python3 frame_showcase.py   # English, into out/showcase/en/
"""
import os
from PIL import Image, ImageDraw

import devices
import frame
import frame_header as fh
import frame_minimal as fm

W, H = fm.W, fm.H
HERE = os.path.dirname(os.path.abspath(__file__))

SLIDES = [
    ("hero", "Remote control\nfor your Mac."),
    ("_lift-03-keyboard", "Type and click\nlike you are there."),
    ("04-shortcuts", "Every shortcut,\none tap."),
    ("01-connect", "Pair once.\nReach it anywhere."),
    ("chat", "Run AI agents\non your Mac."),
    ("07-lock", "Never miss\nan approval."),
]
PHONE_W = 1110
TOP = 130
GAP = 75


# The in-session captures share their top 400 rows (status bar and the Mac's name pill) pixel for pixel.
# scrub_names.py clipped the status dot in one and left a sliver of the "s" in another, so the pill is
# cleaned once here by measurement: the owner's name spans x 348 to 504 and "MacBook Pro" 519 to 746,
# on a flat fill, on rows 226 to 272.
CHROME_ROWS = 400
NAME_ROWS = (226, 272)
NAME_SHIFT = 519 - 348


def clean_chrome():
    strip = Image.open(f"{HERE}/raw/en/04-shortcuts.png").convert("RGB").crop((0, 0, W, CHROME_ROWS))
    y0, y1 = NAME_ROWS
    fill = strip.crop((790, y0, 791, y1)).resize((760 - 336, y1 - y0))
    words = strip.crop((512, y0, 752, y1))
    strip.paste(fill, (336, y0))
    strip.paste(words, (512 - NAME_SHIFT, y0))
    return strip


def in_session(name):
    """A session capture under the clean pill, cached under out/showcase/_clean/."""
    raw = f"{HERE}/raw/en/{name}.png"
    shot = Image.open(raw if name == "_lift-03-keyboard" else fm.capture("en", name)).convert("RGB")
    shot.paste(clean_chrome(), (0, 0))
    out = f"{HERE}/out/showcase/_clean/{name}.png"
    os.makedirs(os.path.dirname(out), exist_ok=True)
    shot.save(out)
    return out


SESSION = {"_lift-02-session", "_lift-03-keyboard", "04-shortcuts"}


def phone_slide(c, name, top):
    path = in_session(name) if name in SESSION else fm.capture("en", name)
    dev = devices.phone(path, PHONE_W)
    devices.drop(c, dev, ((W - dev.width) / 2, top), 70, 34, 0.45)


def hero(c, top):
    """The Mac runs off the left edge, so the phone in front of it can be drawn large."""
    mac = devices.mac(fh.mac_picture("en"), 1300)
    devices.drop(c, mac, (-440, top + 20), 50, 28, 0.4)
    dev = devices.phone(in_session("_lift-02-session"), 930)
    devices.drop(c, dev, (W - dev.width - 50, top + 330), 70, 34, 0.45)


def build():
    frame.LANG = "en"
    fm.THEME = fm.THEMES["light"]
    out = f"{HERE}/out/showcase/en"
    os.makedirs(out, exist_ok=True)
    size = fm.headline_size([title for _, title in SLIDES])
    for i, (name, title) in enumerate(SLIDES, 1):
        c = fm.ground()
        y = fm.centred(ImageDraw.Draw(c), title, fm.serif(size), TOP, fm.THEME["ink"], int(size * 1.16))
        hero(c, y + GAP) if name == "hero" else phone_slide(c, name, y + GAP)
        c.convert("RGB").save(f"{out}/0{i}.png")


if __name__ == "__main__":
    build()
