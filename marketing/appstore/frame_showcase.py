"""A benefit-led set of App Store canvases: a headline and one line saying why, then a large phone that bleeds off the bottom edge.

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
    ("hero", "Remote control\nfor your Mac.", "Your Mac's screen on your iPhone, from anywhere."),
    ("03-keyboard", "Type and click\nlike you are there.", "Keyboard, pointer, scroll wheel and right-click."),
    ("04-shortcuts", "Every shortcut,\none tap.", "Keys that change with the app you are in."),
    ("01-connect", "Pair once.\nReach it anywhere.", "Your Wi-Fi or the relay. End-to-end encrypted. No account."),
    ("chat", "Run AI agents\non your Mac.", "Claude Code and Codex, approved from your phone."),
    ("07-lock", "Never miss\nan approval.", "A Lock Screen alert when an agent needs you."),
]


def phone_slide(c, name, top):
    fm.frame.LANG = "en"
    dev = devices.phone(fm.capture("en", name), 1040)
    devices.drop(c, dev, ((W - dev.width) / 2, top), 70, 34, 0.6)


CLAIMS = [("lock.fill", "End-to-end\nencrypted"), ("wifi", "Free on\nyour Wi-Fi"), ("person.slash.fill", "No account\nneeded")]


def hero(c, top):
    mac = devices.mac(fh.mac_picture("en"), 1200)
    devices.drop(c, mac, ((W - mac.width) / 2, top + 20), 50, 28, 0.5)
    dev = devices.phone(fm.capture("en", "_lift-02-session"), 800)
    devices.drop(c, dev, (W - dev.width - 30, top + 500), 60, 30, 0.65)
    d = ImageDraw.Draw(c)
    f = frame.sans(40, "Semibold")
    y = top + 1250
    for icon, label in CLAIMS:
        sym = Image.open(f"{HERE}/assets/sym/{icon}.png").convert("RGBA")
        sym = fm.tinted(sym.resize((int(sym.width * 68 / sym.height), 68), Image.LANCZOS), fm.THEME["ink"])
        c.alpha_composite(sym, (80, y))
        ty = y - 2
        for line in label.split("\n"):
            d.text((80 + 96, ty), line, font=f, fill=fm.THEME["soft"])
            ty += 50
        y += 190


def build():
    frame.LANG = "en"
    out = f"{HERE}/out/showcase/en"
    os.makedirs(out, exist_ok=True)
    size = fm.headline_size([s[1] for s in SLIDES])
    for i, (name, title, sub) in enumerate(SLIDES, 1):
        c = fm.ground()
        d = ImageDraw.Draw(c)
        y = fm.centred(d, title, fm.serif(size), 170, fm.THEME["ink"], int(size * 1.16))
        sf = frame.sans(46, "Medium")
        d.text(((W - sf.getlength(sub)) / 2, y + 26), sub, font=sf, fill=fm.THEME["soft"])
        top = y + 150
        hero(c, top) if name == "hero" else phone_slide(c, name, top)
        c.convert("RGB").save(f"{out}/0{i}.png")


if __name__ == "__main__":
    build()
