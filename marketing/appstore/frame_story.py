"""The App Store set: one pale landscape runs behind all eight slides, with a straight phone and the app's own screen on each.

    python3 demo/story/desktops.py                    # what the invented Mac shows
    CAPTURE_SIM=<udid> python3 capture_story.py       # the screens, into raw/story/<language>
    python3 frame_story.py en de ja                   # into out/story/<language>, with _sheet.png
"""
import itertools, json, math, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFilter, ImageFont

Image.MAX_IMAGE_PIXELS = None
W, H = 1320, 2868
HERE = os.path.dirname(os.path.abspath(__file__))
DESKTOPS = f"{HERE}/demo/story/desktops"
INK = "#18181a"
MARGIN, BASELINE = 84, 318
OPENING_SIZE = 236


class Studio:
    """The rendered devices and the Mac's screens, each made once."""

    def __init__(self, language, kind="phone", shots=("hero", "trackpad", "keyboard", "shortcuts", "landscape", "files", "chat", "lock")):
        self.raw, self.tmp = f"{HERE}/raw/story/{'' if kind == 'phone' else kind + '-'}{language}", tempfile.mkdtemp()
        self.tool = f"{self.tmp}/render_device"
        subprocess.run(["swiftc", "-O", f"{HERE}/render_device.swift", "-o", self.tool], check=True)
        with ThreadPoolExecutor(3) as pool:
            self.phones = dict(zip(shots, pool.map(getattr(self, kind), shots)))
        self.mac = self.device("mac", Image.open(f"{DESKTOPS}/{language}/studio.png").convert("RGB").resize((3600, 2250), Image.LANCZOS), 3600, 2700)

    def shot(self, name):
        return Image.open(f"{self.raw}/{name}.png").convert("RGB")

    def phone(self, name):
        return self.device("phone", self.shot(name), 2400, 3900)

    def pad(self, name):
        return self.device("pad", undated(self.shot(name)), 3900, 3000)

    def device(self, kind, screen, width, height):
        source = tempfile.mktemp(suffix=".png", dir=self.tmp)
        screen.save(source)
        subprocess.run([self.tool, kind, source, source + ".out.png", str(width), str(height)], check=True)
        image = Image.open(source + ".out.png").convert("RGBA")
        return image.crop(image.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox())


def undated(screen):
    """An iPad's status bar shows the day the picture was taken, which nothing can set; the app's name moves up to take its place."""
    band = screen.crop((0, 8, 900, 56))
    ground = band.getpixel((4, 4))
    lit = [x for x in range(band.width) if any(max(band.getpixel((x, y))) > 110 for y in range(band.height))]
    words = [[lit[0], lit[0]]]
    for x in lit:
        if x - words[-1][1] > 22:
            words.append([x, x])
        words[-1][1] = x
    name = band.crop((words[-1][0], 0, words[-1][1] + 4, band.height))
    screen.paste(ground, (words[0][1] + 6, 8, words[-1][1] + 6, 56))
    screen.paste(name, (words[0][1] + 24, 8))
    return screen


def serif(size):
    """New York, bold, in the sturdy cut the app's own titles use: at this size the font would pick its hairline one."""
    face = ImageFont.truetype("/System/Library/Fonts/NewYork.ttf", size)
    face.set_variation_by_axes([34, 700, 0])
    return face


def sized(image, width):
    return image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)


def rounded(image, radius):
    mask = Image.new("L", (image.width * 2, image.height * 2))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), radius * 2, fill=255)
    image = image.convert("RGBA")
    image.putalpha(mask.resize(image.size, Image.LANCZOS))
    return image


def put(slide, layer, x, y, blur=50, drop=44, strength=0.36):
    """Composites with a shadow in a darker tone of the slide's own colour, never grey."""
    pad = 400
    width, height = slide.size
    mask = Image.new("L", (width + 2 * pad, height + 2 * pad))
    mask.paste(layer.getchannel("A"), (x + pad, y + drop + pad))
    mask = mask.filter(ImageFilter.GaussianBlur(blur)).crop((pad, pad, pad + width, pad + height)).point(lambda v: int(v * strength))
    tone = tuple(v // 6 for v in slide.getpixel((4, 4))[:3])
    slide.paste(Image.new("RGBA", slide.size, tone + (255,)), (0, 0), mask)
    sheet = Image.new("RGBA", slide.size)
    sheet.paste(layer, (x, y))
    slide.alpha_composite(sheet)


def phone(slide, studio, name, width, top, x=None):
    layer = sized(studio.phones[name], width)
    put(slide, layer, (W - width) // 2 if x is None else x, top, 75, 60, 0.4)


# How high each ridge stands, how far it swings, and its colour at the crest: far and pale to near and dark.
RIDGES = [(800, 170, (203, 208, 215)), (1170, 170, (180, 187, 197)), (1560, 170, (153, 162, 174)), (1980, 150, (122, 132, 147)), (2400, 130, (90, 101, 118))]


def mixed(low, high, k):
    return tuple(round(a + (b - a) * k) for a, b in zip(low, high))


def shaded(top, bottom, size):
    width, height = size
    column = Image.new("RGB", (1, height))
    column.putdata([mixed(top, bottom, y / height) for y in range(height)])
    return column.resize(size)


def scenery(index, size=(W, H)):
    """One slide's stretch of the landscape on the Mac's wallpaper. Every ridge is a function of its place in the whole set, so it crosses from slide to slide unbroken."""
    width, height = size
    slide = shaded((226, 229, 234), (240, 236, 230), size)
    for n, (level, swing, tone) in enumerate(RIDGES):
        line = []
        for x in range(-4, width + 5, 4):
            at = index * width + x
            line.append((x * 2, 2 * height / H * (level + swing * math.sin(at / (1130 + n * 170) + n * 2.1) + swing * 0.38 * math.sin(at / (390 + n * 35) + n * 1.3))))
        mask = Image.new("L", (width * 2, height * 2))
        ImageDraw.Draw(mask).polygon([(-8, height * 2), *line, (width * 2 + 8, height * 2)], fill=255)
        # Mist gathers at the foot of each ridge, which is what sets the next one off.
        slide.paste(shaded(tone, mixed(tone, (236, 233, 228), 0.42), size), (0, 0), mask.resize(size, Image.LANCZOS))
    return slide.convert("RGBA")


MAC_PLACE = (150, 1000, 1600)


def opening(slide, studio):
    """The Mac is too big for the slide and runs on into the next one."""
    x, y, width = MAC_PLACE
    put(slide, sized(studio.mac, width), x, y, 70, 60, 0.34)
    phone(slide, studio, "hero", 850, 1240, x=64)


PHONE_WIDTH, PHONE_TOP = 1070, 640


def painted(screen, wanted, area):
    """The box a colour fills inside an area of the screen: where a control landed depends on how the text above it wraps."""
    x0, y0, x1, y1 = area
    part = screen.crop(area)
    hits = Image.new("L", part.size)
    hits.putdata([255 if max(abs(a - b) for a, b in zip(pixel, wanted)) < 7 else 0 for pixel in part.getdata()])
    box = hits.filter(ImageFilter.MedianFilter(5)).getbbox()
    return (x0 + box[0], y0 + box[1], x0 + box[2], y0 + box[3])


def waiting_row(screen):
    """The chat's row that asks for an answer, by the app's own colour for it."""
    return painted(screen, (8, 40, 65), (30, 700, screen.width - 30, screen.height * 5 // 6))


def upright(name, zoom=None):
    def draw(slide, studio):
        if name == "trackpad":
            x, y, width = MAC_PLACE
            put(slide, sized(studio.mac, width), x - W, y, 70, 60, 0.34)
        phone(slide, studio, name, PHONE_WIDTH, PHONE_TOP)
        if zoom:
            box, scale, radius = zoom
            magnify(slide, studio, name, box(studio.shot(name)) if callable(box) else box, scale, radius)
    return draw


def magnify(slide, studio, name, box, scale, radius):
    """A detail of the screen enlarged over the very place it comes from."""
    detail = rounded(studio.shot(name).crop(box), radius)
    ratio = PHONE_WIDTH * SCREEN_SHARE / W
    layer = sized(detail, round(detail.width * ratio * scale))
    x = W / 2 + ((box[0] + box[2]) / 2 - W / 2) * ratio - layer.width / 2
    y = PHONE_TOP + SCREEN_TOP + (box[1] + box[3]) / 2 * ratio - layer.height / 2
    put(slide, layer, round(min(max(x, 40), W - 40 - layer.width)), round(y), 46, 30, 0.6)


# Measured on a finished slide: how much of the device's width is screen, and where the screen starts below its top.
SCREEN_SHARE, SCREEN_TOP = 0.95, 6


def landscape(slide, studio):
    """The same film upright behind, so turning the phone is what changes."""
    phone(slide, studio, "hero", PHONE_WIDTH, PHONE_TOP)
    put(slide, sized(studio.phones["landscape"].rotate(90, expand=True), 1270), 25, 1620, 75, 60, 0.5)


SLIDES = [
    opening, upright("trackpad", ((66, 1270, 1254, 1521), 1.21, 18)), upright("keyboard", ((60, 1172, 700, 1272), 1.75, 26)),
    upright("shortcuts", ((44, 1466, 664, 1622), 1.4, 40)), landscape, upright("files"), upright("chat", (waiting_row, 1.18, 50)), upright("lock"),
]


# New York has no Asian letters: file, face in it, and how much to thicken it, since Myungjo comes in one weight only.
ASIAN = {"ja": ("/System/Library/Fonts/ヒラギノ明朝 ProN.ttc", 2, 0), "zh-Hans": ("/System/Library/Fonts/Supplemental/Songti.ttc", 1, 0),
         "ko": ("/System/Library/Fonts/Supplemental/AppleMyungjo.ttf", 0, 0.014)}
TIGHTNESS = 0.022


def letters(line, size, language):
    """Every letter of a line with its place, face and thickening, and the line's width. Tight, as the app sets its own titles."""
    latin, placed, x = serif(size), [], 0
    asian, thicken = None, 0
    if language in ASIAN:
        path, index, thicken = ASIAN[language]
        asian = ImageFont.truetype(path, round(size * 0.94), index=index)
    for wide, run in itertools.groupby(line, lambda letter: asian is not None and ord(letter) > 0x2E80):
        run, face = "".join(run), asian if wide else latin
        # Asian letters fill a square each and touch when pulled together.
        tight = 0 if wide else size * TIGHTNESS
        for n, letter in enumerate(run):
            placed.append((x + face.getlength(run[:n]) - n * tight, letter, face, round(size * thicken) if wide else 0))
        x += face.getlength(run) - len(run) * tight
    # A closing mark's square is half empty.
    return placed, x - (size * 0.5 if line[-1] in "、。，" else 0)


def headline(slide, lines, size, language, at=(MARGIN, BASELINE)):
    layer = ImageDraw.Draw(slide)
    for i, line in enumerate(lines):
        for x, letter, face, stroke in letters(line, size, language)[0]:
            layer.text((round(at[0] + x), at[1] + round(i * size * LEADING.get(language, 0.98))), letter, font=face, fill=INK, anchor="ls", stroke_width=stroke, stroke_fill=INK)


LEADING = {"ja": 1.16, "ko": 1.14, "zh-Hans": 1.16}


def largest(titles, language, size, room=W - 2 * MARGIN):
    """One size for all the given titles: the largest at which every line fits."""
    while any(letters(line, size, language)[1] > room for title in titles for line in title):
        size -= 2
    return size


def sheet(slides, out):
    """All eight in a row, and the first three at about the size a search result shows them."""
    cw, ch, gap = 330, 717, 12
    board = Image.new("RGB", (len(slides) * (cw + gap) + gap, ch + 3 * gap + 391), "#26262a")
    for i, slide in enumerate(slides):
        board.paste(slide.resize((cw, ch), Image.LANCZOS), (gap + i * (cw + gap), gap))
    for i, slide in enumerate(slides[:3]):
        board.paste(slide.resize((180, 391), Image.LANCZOS), (gap + i * (180 + gap), ch + 2 * gap))
    board.save(out)


def build(lang):
    titles = json.load(open(f"{HERE}/copy_story.json"))[lang]
    out = f"{HERE}/out/story/{lang}"
    os.makedirs(out, exist_ok=True)
    studio, slides = Studio(lang), []
    size = largest(titles[1:], lang, 164)
    for i, (draw, title) in enumerate(zip(SLIDES, titles)):
        slide = scenery(i)
        draw(slide, studio)
        headline(slide, title, largest(titles[:1], lang, OPENING_SIZE) if i == 0 else size, lang)
        slides.append(slide.convert("RGB"))
        slides[-1].save(f"{out}/0{i + 1}.png")
    sheet(slides, f"{out}/_sheet.png")
    print(lang, "headline size", size)


if __name__ == "__main__":
    for language in sys.argv[1:] or ["en"]:
        build(language)
