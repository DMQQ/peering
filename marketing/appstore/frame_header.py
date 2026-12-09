"""The App Store's iOS 27 creative assets: the product page header (21:9) and the search result (3:2).
Both show the Mac and the phones in front of it, so "your Mac, on your phone" reads before any word does.
Key art stays inside each template's art safe area.

    python3 frame_header.py [lang ...]   # into out/creative/<lang>/
"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw

import devices
import frame
import frame_minimal as fm
import promo

HERE = os.path.dirname(os.path.abspath(__file__))
# (size, safe box x, y, w, h) from Apple's creative asset templates
HEADER = ((3840, 1646), (1097, 493, 1646, 661))
SEARCH = ((3840, 2560), (836, 765, 2168, 1030))


LOOKS = {
    "dark": {"top": (40, 40, 44), "bottom": (16, 16, 18), "ink": (255, 255, 255), "soft": (255, 255, 255, 200)},
    "light": {"top": (246, 246, 248), "bottom": (226, 226, 231), "ink": (16, 16, 18), "soft": (16, 16, 18, 190)},
}
LOOK = LOOKS[os.environ.get("THEME", "dark")]


def ground(size):
    w, h = size
    y = np.linspace(0, 1, h)[:, None, None]
    img = np.repeat(np.array(LOOK["top"]) * (1 - y) + np.array(LOOK["bottom"]) * y, w, axis=1)
    if LOOK is LOOKS["light"]:
        # white behind the devices, falling away to silver at the edges
        yy, xx = np.mgrid[0:h, 0:w].astype(float)
        r = np.sqrt(((xx - w / 2) / (w * 0.42)) ** 2 + ((yy - h * 0.6) / (h * 0.62)) ** 2)
        t = np.clip(r, 0, 1)[..., None] ** 0.9
        img = np.array((255, 255, 255)) * (1 - t) + np.array((216, 218, 223)) * t
    img += np.random.default_rng(3).normal(0, 1.2, (h, w, 1))
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8")).convert("RGBA")


WALLPAPER = "/System/Library/Wallpapers/.default/DefaultAerial.jpg"


def mac_picture(lang):
    """macOS 27's default desktop, read from this Mac rather than kept in the repo."""
    return Image.open(WALLPAPER).convert("RGB")


def phone(c, lang, name, screen_w, centre_x, top, bezel_ratio=7 / 290):
    dev = devices.phone(fm.capture(lang, name), screen_w, bezel_ratio)
    devices.drop(c, dev, (centre_x - dev.width / 2, top), int(screen_w * 0.12), int(screen_w * 0.06), 0.62)
    return dev


def pair(c, lang, display_w, left, bottom):
    """The site's hero: the phone in front of the Mac's right edge, the Mac lifted a little."""
    mac = devices.mac(mac_picture(lang), display_w)
    lift = display_w * 0.035
    devices.drop(c, mac, (left, bottom - lift - mac.height), int(display_w * 0.03), int(display_w * 0.02), 0.5)
    screen_w = round(display_w * 0.46)
    dev = devices.phone(fm.capture(lang, "_lift-02-session"), screen_w)
    x = left + (mac.width + round(display_w * 0.017) * 2) / 2 + display_w / 2 - display_w * 0.14
    devices.drop(c, dev, (x, bottom - dev.height), int(screen_w * 0.12), int(screen_w * 0.06), 0.62)
    return x + dev.width


def lines(d, text, f, x, y, colour, gap, centred_in=None):
    for line in text.split("\n"):
        lx = x if centred_in is None else x + (centred_in - f.getlength(line)) / 2
        d.text((lx, y), line, font=f, fill=colour)
        y += gap
    return y


def fit(text, width, start):
    size = start
    while max(fm.serif(size).getlength(line) for line in text.split("\n")) > width:
        size -= 4
    return size


def claims_line(d, c, claims, x, y, size, centred_in=None):
    """The three claims on one line, each after its symbol."""
    f = frame.sans(size, "Semibold")
    ih, gap = int(size * 0.95), int(size * 1.6)
    labels = [label.replace("\n", " ") for label in claims]
    total = sum(ih + size * 0.45 + f.getlength(label) for label in labels) + gap * (len(labels) - 1)
    cx = x if centred_in is None else x + (centred_in - total) / 2
    for icon, label in zip(fm.ICONS, labels):
        sym = Image.open(f"{HERE}/assets/sym/{icon}.png").convert("RGBA")
        sym = fm.tinted(sym.resize((int(sym.width * ih / sym.height), ih), Image.LANCZOS), LOOK["ink"])
        c.alpha_composite(sym, (int(cx), int(y + size * 0.12)))
        cx += sym.width + size * 0.45
        d.text((cx, y), label, font=f, fill=LOOK["soft"])
        cx += f.getlength(label) + gap


def scene(c, lang, copy, box, title_size, claim_size, display_w, phone_w):
    """Headline, claims, and the Mac between two phones: one composition for both placements."""
    x, y, bw, _ = box
    d = ImageDraw.Draw(c)
    title = copy["h"][0].replace("\n", " ")
    size = fit(title, bw * 0.92, title_size)
    ty = lines(d, title, fm.serif(size), x, y, LOOK["ink"], int(size * 1.2), centred_in=bw)
    claims_line(d, c, copy["claims"], x, ty + claim_size * 0.9, claim_size, centred_in=bw)
    mac = devices.mac(mac_picture(lang), display_w)
    cx = x + bw / 2
    mx, my = cx - mac.width / 2, ty + claim_size * 3.2
    devices.drop(c, mac, (mx, my), 40, 28, 0.5)
    # each phone stands over a lower corner of the Mac
    spread = mac.width / 2 - phone_w * 0.2
    phone(c, lang, "_lift-02-session", phone_w, cx - spread, my + phone_w * 0.26)
    pad = devices.tablet(promo.mosaic(), round(display_w * 0.66))
    phone_bottom = my + phone_w * 0.26 + phone_w * 2.17 + phone_w * 0.07
    devices.drop(c, pad, (mx + mac.width - pad.width * 0.55, phone_bottom - pad.height), 40, 28, 0.55)


def header(lang, copy):
    (w, h), box = HEADER
    c = ground((w, h))
    x, y, bw, bh = box
    # past the safe area so the devices read in the small preview: the headline stays inside it, the
    # devices run off the bottom edge
    scene(c, lang, copy, (x - 500, y - 230, bw + 1000, bh), 190, 62, 1900, 560)
    return c.convert("RGB")


def search(lang, copy):
    (w, h), box = SEARCH
    c = ground((w, h))
    x, y, bw, bh = box
    # larger than the safe area alone allows: the headline and the devices' upper halves stay inside it
    scene(c, lang, copy, (x - 300, y - 260, bw + 600, bh), 200, 66, 2100, 610)
    return c.convert("RGB")


def build(lang):
    frame.LANG = lang
    copy = fm.COPY[lang]
    out = f"{HERE}/out/creative/{os.environ.get('THEME', 'dark')}/{lang}"
    os.makedirs(out, exist_ok=True)
    header(lang, copy).save(f"{out}/header.png")
    search(lang, copy).save(f"{out}/search.png")


if __name__ == "__main__":
    for lang in sys.argv[1:] or fm.COPY:
        build(lang)
