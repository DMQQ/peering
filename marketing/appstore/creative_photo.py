"""The search result (3:2) and product page header (21:9) from the hand held photo, into out/v4/creative/ and, per locale, upload/creative/.

    python3 creative_photo.py [folder with the originals, default ~/Downloads]

The photo fills the whole canvas. Shrinking it until the phone sits inside Apple's art safe area leaves the
phone small and lost in black, so the phone reaches past that area on purpose.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

import frame_v4 as photo

OUT = f"{photo.HERE}/out/v4/creative"
NAME = "20261223_123204"
STAGED = f"{photo.HERE}/upload/creative"
NEW_YORK = "/System/Library/Fonts/NewYork.ttf"
# The App Store Connect locale folder -> the search headline. CJK needs a face of its own: New York has no such glyphs.
HEADLINES = {
    "en-US": "Your computer. On your phone.",
    "de-DE": "Dein Computer. Auf deinem Handy.",
    "es-ES": "Tu ordenador. En tu móvil.",
    "fr-FR": "Votre ordinateur. Sur votre téléphone.",
    "it": "Il tuo computer. Sul tuo telefono.",
    "pt-BR": "Seu computador. No seu celular.",
    "ru": "Ваш компьютер. В вашем телефоне.",
    "ja": "あなたのパソコンを、スマホで。",
    "ko": "내 컴퓨터를 휴대폰에서.",
    "zh-Hans": "你的电脑，就在手机上。",
}
CJK_FONTS = {
    "ja": ("/System/Library/Fonts/ヒラギノ明朝 ProN.ttc", 2),
    "ko": ("/System/Library/Fonts/Supplemental/AppleMyungjo.ttf", 0),
    "zh-Hans": ("/System/Library/Fonts/Supplemental/Songti.ttc", 1),
}


def headline(canvas, locale, x, y, size=160, widest=3300):
    path, index = CJK_FONTS.get(locale, (NEW_YORK, 0))
    text = HEADLINES[locale]
    while True:
        font = ImageFont.truetype(path, size, index=index)
        if path == NEW_YORK:
            font.set_variation_by_axes([60, 720, 0])
        if font.getlength(text) <= widest:
            break
        size -= 4
    ImageDraw.Draw(canvas).text((x, y), text, font=font, fill=(246, 244, 241), anchor="ms")


def bleed(size, centre_y, outside, dark_top):
    name, _, box, _, _, _, codes = next(row for row in photo.SLIDES if row[0] == NAME)
    shot = ImageOps.exif_transpose(Image.open(f"{photo.SOURCE}/{name}.jpg")).convert("RGB")
    # A width of one pixel asks for the smallest scale, which is the one that just fills the canvas.
    pixels, phone = photo.placed(photo.covered(shot, codes, name), box, 1, centre_y, size=size)
    return photo.graded(pixels, phone, outside, dark_top=dark_top)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(f"{STAGED}/search", exist_ok=True)
    os.makedirs(f"{STAGED}/header", exist_ok=True)
    plain = bleed((3840, 2560), 1640, 0.85, (450, 1200))
    header = bleed((3840, 1646), 840, 0.8, None)
    header.save(f"{OUT}/header.png")
    for locale in HEADLINES:
        search = plain.copy()
        headline(search, locale, 1920, 930)
        search.save(f"{STAGED}/search/{locale}.png")
        header.save(f"{STAGED}/header/{locale}.png")
        if locale == "en-US":
            search.save(f"{OUT}/search.png")


if __name__ == "__main__":
    main()
