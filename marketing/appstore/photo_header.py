"""The product page header from the hand held photo, into upload/creative/header/<locale>.png.

    python3 photo_header.py [folder with the originals, default ~/Downloads]

The photo shows a pairing code and the names of a real Mac and iPhone. All three are painted out, and
only pixels are saved, so no EXIF leaves.
"""
import os

import cv2
import numpy as np
from PIL import Image, ImageOps

import frame_v4 as photo
from store.stage_creative import LOCALES, TARGET

NAME = "20261223_123204"
SIZE = (3840, 1646)
PHONE = (590, 665, 1675, 1205)
# All boxes below are in pixels of the original photo: left, top, right, bottom.
SIDEBAR = (1473, 1836, 1577, 2084)
CLEAN_ROWS = (1690, 1780)
RING = (1526.5, 1900.5)
RING_RADIUS, DOT_RADIUS = 105.3, 43.5
WORDS = [(1517, 1417, 1618, 1429), (1545, 1443, 1567, 1458), (1577, 2050, 1682, 2070), (1677, 2080, 1880, 2090)]


def between(pixels, rows, columns):
    return np.median(pixels[rows[0]:rows[1], columns[0]:columns[1]].reshape(-1, 3), axis=0)


def without_code(pixels):
    """The pairing card becomes empty sidebar, with the app's touch ring drawn whole again on top of it."""
    left, top, right, bottom = SIDEBAR
    sidebar = np.median(pixels[CLEAN_ROWS[0]:CLEAN_ROWS[1], left:right], axis=0)
    inside = between(pixels, (1812, 1832), (1505, 1548))
    dot = between(pixels, (1862, 1872), (1518, 1534))
    line = between(pixels, (1795, 1797), (1522, 1530))
    fill = np.repeat(sidebar[None], bottom - top, axis=0)
    ys, xs = np.mgrid[top:bottom, left:right].astype("float32")
    away = np.hypot(xs - RING[0], ys - RING[1])
    for colour, amount in ((inside, RING_RADIUS - away), (line, 1.6 - np.abs(away - RING_RADIUS)), (dot, DOT_RADIUS - away)):
        fill += np.clip(amount + 0.5, 0, 1)[..., None] * (colour - fill)
    fill += np.random.default_rng(7).normal(0, 1.5, fill.shape[:2] + (1,))
    pixels[top:bottom, left:right] = fill
    return pixels


def without_words(pixels):
    mask = np.zeros(pixels.shape[:2], "uint8")
    for left, top, right, bottom in WORDS:
        mask[top:bottom, left:right] = 255
    return cv2.inpaint(np.clip(pixels, 0, 255).astype("uint8"), mask, 4, cv2.INPAINT_TELEA)


def main():
    shot = ImageOps.exif_transpose(Image.open(f"{photo.SOURCE}/{NAME}.jpg")).convert("RGB")
    clean = Image.fromarray(without_words(without_code(np.asarray(shot, "float32").copy())))
    # A width of one pixel asks for the smallest scale, which is the one that just fills the canvas.
    pixels, phone = photo.placed(clean, PHONE, 1, 840, size=SIZE)
    header = photo.graded(pixels, phone, 0.8, dark_top=None)
    for locale in [*LOCALES.values(), "es-MX"]:
        header.save(os.path.join(TARGET, "header", f"{locale}.png"))


if __name__ == "__main__":
    main()
