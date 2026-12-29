"""The photo slides, into out/v4/en/ with a sheet.

    python3 frame_v4.py [folder with the originals, default ~/Downloads]

The photo is the image: scaled down (never up) so the phone sits where the headline leaves room, then lit like
a low key shot: the phone keeps its light and everything around it falls away. Nothing is blurred. QR codes
are painted over, because a readable one must never ship. Only pixels are saved, so no EXIF leaves.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

W, H = 1320, 2868
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = f"{HERE}/out/v4/en"
SOURCE = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/Downloads")
# All boxes are read off the photo shown this wide (portrait) or this tall (landscape).
VIEW = 1659

# photo, headline, phone box, phone width on the canvas, phone centre y, light left outside the phone, QR boxes
SLIDES = [
    ("20261223_120802", "Your computer.\nOn your phone.", (570, 1185, 1350, 1632), 960, 1800, 0.95, []),
    ("20261223_123109", "Your thumb is\nthe mouse.", (278, 795, 785, 1815), 760, 1800, 0.42,
     [(322, 1245, 370, 1318)]),
    ("20261223_123204", "Turn it.\nSee it wide.", (590, 665, 1675, 1205), 1160, 1720, 0.45,
     [(806, 1017, 874, 1128)]),
    ("20261223_121005", "Your code,\nin your hand.", (85, 1055, 1110, 1580), 1150, 1820, 0.62, []),
    ("20261223_121118", "Your AI agents,\nin your hand.", (165, 1105, 1430, 1760), 1220, 1800, 0.55, []),
    ("20261223_121224", "Unlock it\nwith Face ID.", (475, 930, 1165, 2180), 820, 1850, 1.0, []),
    ("20261223_121141", "Download files\nfrom anywhere.", (160, 420, 995, 2110), 800, 1800, 0.55, []),
    ("20261223_123013", "Pair it once.\nSix digits.", (735, 760, 1365, 1870), 780, 1820, 0.45,
     [(975, 678, 1116, 772), (248, 948, 348, 1046), (74, 1047, 218, 1194)]),
]


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def placed(shot, box, width, centre, size=(W, H), across=None):
    """The photo on a black canvas, its edges feathered where it stops short. Returns pixels and the phone box."""
    cw, ch = size
    unit = min(shot.size) / VIEW if shot.width > shot.height else shot.width / VIEW
    left, top, right, bottom = (v * unit for v in box)
    floor = cw / shot.width if across is None else 0
    scale = max(floor, min(1, width / (right - left)))
    scaled = (round(shot.width * scale), round(shot.height * scale))
    photo = shot.resize(scaled, Image.LANCZOS).filter(ImageFilter.UnsharpMask(radius=1.3, percent=60, threshold=2))
    x = round((cw / 2 if across is None else across) - (left + right) / 2 * scale)
    if across is None:
        x = min(0, max(cw - scaled[0], x))
    y = round(centre - (top + bottom) / 2 * scale)
    canvas = Image.new("RGB", size)
    canvas.paste(photo, (x, y))
    pixels = np.asarray(canvas, "float32") / 255
    for axis, (start, length, full) in enumerate(((y, scaled[1], ch), (x, scaled[0], cw))):
        line = np.arange(full, dtype="float32")
        feather = np.ones(full, "float32")
        if start > 0:
            feather *= smooth((line - start) / 260)
        if start + length < full:
            feather *= smooth((start + length - line) / 260)
        pixels = pixels * feather.reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
    phone = (left * scale + x, top * scale + y, right * scale + x, bottom * scale + y)
    return pixels, phone


def graded(pixels, phone, outside, dark_top=(430, 900)):
    """Deep blacks everywhere, full light on the phone, less the further from it, and a dark top for the type."""
    h, w = pixels.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype("float32")
    left, top, right, bottom = phone
    away = np.hypot(np.maximum(0, np.maximum(left - xs, xs - right)), np.maximum(0, np.maximum(top - ys, ys - bottom)))
    light = 1 - (1 - outside) * smooth((away - 20) / 420)
    if dark_top:
        light *= 0.12 + 0.88 * smooth((ys - dark_top[0]) / (dark_top[1] - dark_top[0]))
    x = np.clip(pixels, 0, 1) ** 1.12 * light[..., None]
    x = x * 255 + np.random.default_rng(5).normal(0, 0.8, (h, w, 1))
    return Image.fromarray(np.clip(x, 0, 255).astype("uint8"))


def headline(canvas, text):
    font = ImageFont.truetype("/System/Library/Fonts/NewYork.ttf", 146)
    # optical size, weight, grade: the display cut's hairlines vanish at thumbnail size
    font.set_variation_by_axes([60, 720, 0])
    draw = ImageDraw.Draw(canvas)
    for i, line in enumerate(text.split("\n")):
        assert draw.textlength(line, font=font) <= W - 2 * 60, line
        draw.text((84, 292 + i * 180), line, font=font, fill=(246, 244, 241), anchor="ls")


# The app's touch ring that lies across a covered code, so it is drawn whole again. In view units: centre,
# radius, centre dot radius, then where to sample the dot, the ring's inside and the ring's line.
RINGS = {"20261223_123204": ((838.8, 1043.5), 57.8, 22.5, (838, 1024), (880, 1035), (838.8, 986.2))}


def sampled(pixels, point, unit):
    x, y = (round(v * unit) for v in point)
    return np.median(pixels[y - 3:y + 4, x - 3:x + 4].reshape(-1, 3), axis=0)


def covered(shot, codes, name=None):
    """A QR code is replaced by flat panel colour, never blurred: a blurred one can still be read."""
    unit = min(shot.size) / VIEW if shot.width > shot.height else shot.width / VIEW
    pixels = np.asarray(shot, "float32").copy()
    for box in codes:
        left, top, right, bottom = (round(v * unit) for v in box)
        around = pixels[top - 6:bottom + 6, left - 6:right + 6]
        border = np.concatenate([around[:6].reshape(-1, 3), around[:, -6:].reshape(-1, 3)])
        fill = np.empty((bottom - top, right - left, 3), "float32")
        fill[:] = np.percentile(border, 25, axis=0)
        if name in RINGS:
            centre, radius, dot, *points = RINGS[name]
            dot_colour, inside, line = (sampled(pixels, point, unit) for point in points)
            ys, xs = np.mgrid[top:bottom, left:right].astype("float32")
            away = np.hypot(xs - centre[0] * unit, ys - centre[1] * unit)
            for colour, amount in ((inside, radius * unit - away), (line, 2.2 - np.abs(away - radius * unit)),
                                   (dot_colour, dot * unit - away)):
                fill += np.clip(amount + 0.5, 0, 1)[..., None] * (colour - fill)
        fill += np.random.default_rng(7).normal(0, 2.0, fill.shape[:2] + (1,))
        pixels[top:bottom, left:right] = fill
    return Image.fromarray(np.clip(pixels, 0, 255).astype("uint8"))


def sheet(slides):
    cw, ch, gap = 440, 956, 24
    board = Image.new("RGB", (4 * cw + 5 * gap, 2 * ch + 3 * gap), (128, 128, 132))
    for i, slide in enumerate(slides):
        board.paste(slide.resize((cw, ch), Image.LANCZOS), (gap + i % 4 * (cw + gap), gap + i // 4 * (ch + gap)))
    board.save(f"{OUT}/_sheet.png")


def main():
    os.makedirs(OUT, exist_ok=True)
    slides = []
    for i, (name, text, box, width, centre, outside, codes) in enumerate(SLIDES):
        shot = ImageOps.exif_transpose(Image.open(f"{SOURCE}/{name}.jpg")).convert("RGB")
        pixels, phone = placed(covered(shot, codes, name), box, width, centre)
        canvas = graded(pixels, phone, outside)
        headline(canvas, text)
        canvas.save(f"{OUT}/0{i + 1}.png")
        slides.append(canvas)
    sheet(slides)


if __name__ == "__main__":
    main()
