"""Covers the streamed Mac picture in a capture with a bright Mac desktop, so a thumbnail of the store art
reads as a Mac on a phone. The app's own controls around the picture stay as captured.

Desktop pictures are read from this Mac rather than kept in the repo.
"""
import os
import subprocess
import tempfile
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PICTURES = "/System/Library/Desktop Pictures"
DEFAULT = "/System/Library/Wallpapers/.default/DefaultAerial.jpg"

# the stream's rectangle in each capture, in capture pixels
STREAM = {
    "_lift-02-session": [(0, 400, 1320, 1660)],
    "04-shortcuts": [(0, 1021, 1320, 1578)],
}
# the iPad mosaic's four tiles, each another Mac display or window
MOSAIC_TILES = [(346, 362, 1376, 1032), (1378, 362, 2406, 1032), (346, 1034, 1376, 1702), (1378, 1034, 2406, 1702)]
MOSAIC_PICTURES = [DEFAULT, "Sonoma.heic", "Mac Pink.heic", "Radial Sky Blue.heic"]


def picture(name):
    path = name if name.startswith("/") else f"{PICTURES}/{name}"
    if path.endswith(".heic"):
        png = f"{tempfile.gettempdir()}/peering-promo-{os.path.basename(path)}.png"
        if not os.path.exists(png):
            subprocess.run(["sips", "-s", "format", "png", path, "--out", png], check=True, capture_output=True)
        path = png
    return Image.open(path).convert("RGB")


def desktop(name, size):
    """A desktop picture cropped to fill size, under a translucent menu bar."""
    w, h = size
    img = cover_crop(picture(name), size)
    bar = max(8, round(w * 24 / 1512))
    shade = Image.new("RGBA", (w, bar), (255, 255, 255, 70))
    img = img.convert("RGBA")
    img.alpha_composite(shade)
    d = ImageDraw.Draw(img)
    dot = bar * 0.28
    for i in range(4):
        x = bar * (0.9 + i * 1.6)
        d.rounded_rectangle((x, bar / 2 - dot / 2, x + bar * (1.1 if i else 0.5), bar / 2 + dot / 2),
                            radius=dot / 2, fill=(255, 255, 255, 220))
    return img.convert("RGB")


def cover_crop(img, size):
    w, h = size
    scale = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    x, y = (img.width - w) // 2, (img.height - h) // 2
    return img.crop((x, y, x + w, y + h))


def covered(path, rects, names):
    img = Image.open(path).convert("RGB")
    for (x0, y0, x1, y1), name in zip(rects, names):
        img.paste(desktop(name, (x1 - x0, y1 - y0)), (x0, y0))
    return img


def capture(path, lang, shot):
    """The capture at path with its stream covered, cached under out/promo/; other shots pass through."""
    if shot not in STREAM:
        return path
    out = f"{HERE}/out/promo/{lang}/{shot}.png"
    os.makedirs(os.path.dirname(out), exist_ok=True)
    covered(path, STREAM[shot], [DEFAULT] * len(STREAM[shot])).save(out)
    return out


def mosaic():
    out = f"{HERE}/out/promo/ipad/mosaic.png"
    os.makedirs(os.path.dirname(out), exist_ok=True)
    covered(f"{HERE}/raw/ipad/mosaic.png", MOSAIC_TILES, MOSAIC_PICTURES).save(out)
    return out
