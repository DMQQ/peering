"""The second set of App Store canvases: dark ground, soft coloured light, one huge headline, real
screens zoomed and tilted, one lifted detail per slide. Colour lives in the backdrop only.

    python3 frame_v2.py en    # raw/v2/en (from capture_v2.py) into out/v2/en, with _sheet.png

Another language needs its own entry in copy_v2.json and its captures in raw/v2/<lang>.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

import devices

W, H = 1320, 2868
HERE = os.path.dirname(os.path.abspath(__file__))
TOP, MARGIN, START_SIZE = 150, 70, 172
BASE = (9, 9, 11)
# Plus Jakarta Sans has no CJK glyphs.
CJK = {"ja": ("/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc", 0), "zh-Hans": ("/System/Library/Fonts/Hiragino Sans GB.ttc", 2),
       "ko": ("/System/Library/Fonts/AppleSDGothicNeo.ttc", 6)}
BLUE, VIOLET, TEAL = (10, 110, 255), (120, 70, 230), (0, 150, 170)
# (colour, centre x, centre y, radius x, radius y, strength), in canvas fractions
LIGHTS = [
    [(BLUE, 0.95, 0.36, 0.75, 0.24, 0.62), (VIOLET, 0.0, 0.78, 0.8, 0.26, 0.45)],
    [(VIOLET, 0.05, 0.34, 0.75, 0.24, 0.58), (BLUE, 1.0, 0.76, 0.8, 0.28, 0.52)],
    [(TEAL, 0.9, 0.30, 0.8, 0.22, 0.55), (BLUE, 0.1, 0.80, 0.9, 0.26, 0.55)],
    [(BLUE, 0.05, 0.32, 0.75, 0.24, 0.55), (TEAL, 1.0, 0.74, 0.8, 0.28, 0.45)],
    [(VIOLET, 0.95, 0.34, 0.8, 0.24, 0.60), (BLUE, 0.05, 0.82, 0.85, 0.24, 0.45)],
    [(BLUE, 0.5, 0.42, 0.95, 0.26, 0.50), (VIOLET, 0.95, 0.90, 0.75, 0.2, 0.42)],
]


def ground(lights):
    y, x = np.mgrid[0:H, 0:W].astype("float32")
    image = np.empty((H, W, 3), "float32")
    image[:] = BASE
    for colour, cx, cy, rx, ry, strength in lights:
        fall = np.exp(-(((x - cx * W) / (rx * W * 0.62)) ** 2 + ((y - cy * H) / (ry * H * 0.62)) ** 2))
        image += (fall * strength)[..., None] * (np.array(colour, "float32") - image)
    # grain, or the slow falloff bands in the store's recompression
    image += np.random.default_rng(3).normal(0, 1.6, (H, W, 1))
    return Image.fromarray(np.clip(image, 0, 255).astype("uint8")).convert("RGBA")


def font(lang, size):
    if lang in CJK:
        path, index = CJK[lang]
        return ImageFont.truetype(path, size, index=index)
    face = ImageFont.truetype(f"{HERE}/assets/fonts/PlusJakartaSans.ttf", size)
    face.set_variation_by_name("ExtraBold")
    return face


def headline_size(lang, titles):
    """One size for the whole set: the largest at which every line fits."""
    size = START_SIZE
    while any(font(lang, size).getlength(line) > W - 2 * MARGIN for t in titles for line in t.split("\n")):
        size -= 2
    return size


def headline(canvas, lang, text, size):
    draw, face = ImageDraw.Draw(canvas), font(lang, size)
    for i, line in enumerate(text.split("\n")):
        draw.text((W / 2, TOP + size + i * size * 1.14), line, font=face, fill=(255, 255, 255, 255), anchor="ms")


def shadowed(canvas, layer, centre, angle=0, blur=60, offset=45, alpha=0.6):
    """Places `layer` by its centre, tilted, over a black drop shadow."""
    if angle:
        layer = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
    x, y = round(centre[0] - layer.width / 2), round(centre[1] - layer.height / 2)
    pad = blur * 3
    patch = Image.new("RGBA", (layer.width + 2 * pad, layer.height + 2 * pad))
    shade = Image.new("RGBA", layer.size, (0, 0, 0, 255))
    shade.putalpha(layer.getchannel("A").point(lambda v: int(v * alpha)))
    patch.alpha_composite(shade, (pad, pad + offset))
    over(canvas, patch.filter(ImageFilter.GaussianBlur(blur)), (x - pad, y - pad))
    over(canvas, layer, (x, y))


def over(canvas, layer, xy):
    """`alpha_composite` that accepts a layer hanging off the canvas on any side."""
    sheet = Image.new("RGBA", canvas.size)
    sheet.paste(layer, xy)
    canvas.alpha_composite(sheet)


def lifted(source, box, width, radius):
    """A detail cut from a capture and enlarged into a card of its own."""
    cut = source.convert("RGB").crop(box)
    cut = cut.resize((width, round(cut.height * width / cut.width)), Image.LANCZOS).convert("RGBA")
    corner = round(radius * width / (box[2] - box[0]))
    cut.putalpha(devices.rounded_mask(cut.size, [corner] * 4))
    cut.alpha_composite(devices.rim(cut.size, [corner] * 4, 3))
    return cut


def upright(path):
    """A landscape capture arrives stored sideways."""
    shot = Image.open(path).convert("RGB")
    return shot.rotate(90, expand=True) if shot.height > shot.width else shot


def sideways(path, width):
    """devices.phone draws upright phones only; this one keeps the island on its short side."""
    wide = upright(path)
    screen_h = round(width * wide.height / wide.width)
    wide = wide.resize((width, screen_h), Image.LANCZOS)
    bezel = round(screen_h * 0.034)
    size = (width + 2 * bezel, screen_h + 2 * bezel)
    radius = size[1] * 0.148
    body = Image.new("RGBA", size)
    body.paste((0, 0, 0, 255), (0, 0), devices.rounded_mask(size, [radius] * 4))
    body.paste(wide, (bezel, bezel), devices.rounded_mask(wide.size, [radius - bezel] * 4))
    island = (round(screen_h * 0.082), round(screen_h * 0.29))
    body.paste((0, 0, 0, 255), (bezel + round(screen_h * 0.028), (size[1] - island[1]) // 2),
               devices.rounded_mask(island, [island[0] / 2] * 4))
    body.alpha_composite(devices.rim(size, [radius] * 4, 5))
    return body


def hero(c, raw):
    mac = devices.mac(Image.open(f"{HERE}/demo/editor-wide.png").convert("RGB"), 1160)
    shadowed(c, mac, (600, 1100), blur=50)
    shadowed(c, devices.phone(f"{raw}/zoom.png", 800), (850, 2220), angle=-7, blur=75, offset=55, alpha=0.7)


def detail(raw, name, box, width, radius):
    return lifted(Image.open(f"{raw}/{name}.png"), box, width, radius)


def trackpad(c, raw):
    shadowed(c, devices.phone(f"{raw}/trackpad.png", 920), (660, 1730))
    card = detail(raw, "trackpad", (27, 1710, 1293, 2590), 1220, 75)
    shadowed(c, card, (660, 2290), angle=4, blur=70, offset=60, alpha=0.75)


def landscape(c, raw):
    shadowed(c, sideways(f"{raw}/landscape.png", 1440), (660, 1150), angle=8, blur=70, offset=55)
    card = lifted(upright(f"{raw}/landscape.png"), (780, 105, 1860, 1000), 1210, 40)
    shadowed(c, card, (660, 2140), angle=-4, blur=75, offset=65, alpha=0.75)


def shortcuts(c, raw):
    shadowed(c, devices.phone(f"{raw}/session.png", 880), (520, 1720), angle=5)
    card = detail(raw, "shortcuts", (27, 1273, 1293, 2562), 1100, 75)
    shadowed(c, card, (690, 2130), angle=-5, blur=75, offset=65, alpha=0.75)


def agents(c, raw):
    shadowed(c, devices.phone(f"{raw}/chat.png", 920), (660, 1730))
    card = detail(raw, "chat", (27, 2105, 1294, 2712), 1230, 100)
    shadowed(c, card, (660, 2230), angle=-4, blur=75, offset=65, alpha=0.8)


def lock(c, raw):
    shadowed(c, devices.phone(f"{raw}/lock.png", 920), (660, 1730))
    card = detail(raw, "lock", (54, 2118, 1277, 2458), 1260, 72)
    shadowed(c, card, (660, 2030), angle=-4, blur=75, offset=70, alpha=0.8)


SLIDES = [hero, trackpad, landscape, shortcuts, agents, lock]


def sheet(paths, out):
    """All six in a row, and the first three again at about the size a search result shows them."""
    shots = [Image.open(p).convert("RGB") for p in paths]
    cw, ch, gap = 440, 956, 24
    board = Image.new("RGB", (6 * cw + 7 * gap, ch + 3 * gap + 391), (38, 38, 42))
    for i, shot in enumerate(shots):
        board.paste(shot.resize((cw, ch), Image.LANCZOS), (gap + i * (cw + gap), gap))
    for i, shot in enumerate(shots[:3]):
        board.paste(shot.resize((180, 391), Image.LANCZOS), (gap + i * (180 + gap), ch + 2 * gap))
    board.save(out)


def build(lang):
    titles = json.load(open(f"{HERE}/copy_v2.json"))[lang]
    raw, out = f"{HERE}/raw/v2/{lang}", f"{HERE}/out/v2/{lang}"
    os.makedirs(out, exist_ok=True)
    size = headline_size(lang, titles)
    paths = []
    for i, (slide, title) in enumerate(zip(SLIDES, titles)):
        c = ground(LIGHTS[i])
        slide(c, raw)
        headline(c, lang, title, size)
        paths.append(f"{out}/0{i + 1}.png")
        c.convert("RGB").save(paths[-1])
    sheet(paths, f"{out}/_sheet.png")
    print(lang, "headline size", size)


if __name__ == "__main__":
    for language in sys.argv[1:] or ["en"]:
        build(language)
