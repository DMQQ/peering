"""The story set for the 13 inch iPad, on its side: the same landscape and type as frame_story.py, with the whole Mac on each screen.

    python3 frame_story_pad.py en de ja      # raw/story/pad-<language> into out/story/pad-<language>, with _sheet.png
"""
import json, os, sys

from PIL import Image

from frame_story import HERE, Studio, headline, largest, put, rounded, scenery, sized, waiting_row

SIZE = W, H = 2752, 2064
PAD_WIDTH, PAD_TOP = 2080, 412
LEFT = (W - PAD_WIDTH) // 2
MAC_PLACE = (1090, 250, 1900)
# Each slide's screen, and which of the iPhone set's headlines it carries. The iPad has no trackpad panel, is on its side already, and shows files beside the chat.
SLIDES = [("hero", None), ("keyboard", 2), ("shortcuts", 3), ("files", 6)]


def magnify(slide, screen, box, scale, radius):
    """A detail of the screen enlarged over the very place it comes from. The screen sits in the middle of the device."""
    ratio = PAD_WIDTH * 26.44 / 28.16 / screen.width
    detail = rounded(screen.crop(box), radius)
    layer = sized(detail, round(detail.width * ratio * scale))
    middle = (W / 2, PAD_TOP + PAD_WIDTH * 21.55 / 28.16 / 2)
    x = middle[0] + ((box[0] + box[2]) / 2 - screen.width / 2) * ratio - layer.width / 2
    y = middle[1] + ((box[1] + box[3]) / 2 - screen.height / 2) * ratio - layer.height / 2
    put(slide, layer, round(min(x, W - 60 - layer.width)), round(y), 46, 30, 0.6)


def build(language):
    titles, openings = (json.load(open(f"{HERE}/{name}.json"))[language] for name in ("copy_story", "copy_story_pad"))
    # One line each: a space joins two sentences, but not in a script that has none.
    joint = "" if language in ("ja", "zh-Hans") else " "
    lines = [None if title is None else joint.join(titles[title]) for _, title in SLIDES]
    size = largest([[line] for line in lines[1:]], language, 170, PAD_WIDTH)
    studio = Studio(language, "pad", [name for name, _ in SLIDES])
    out, slides = f"{HERE}/out/story/pad-{language}", []
    os.makedirs(out, exist_ok=True)
    mac = sized(studio.mac, MAC_PLACE[2])
    for index, (name, _) in enumerate(SLIDES):
        slide = scenery(index, SIZE)
        if index < 2:
            put(slide, mac, MAC_PLACE[0] - index * W, MAC_PLACE[1], 70, 60, 0.34)
        if index == 0:
            put(slide, sized(studio.phones[name], 1500), 150, 850, 75, 60, 0.42)
            headline(slide, openings, largest([openings], language, 200, 960), language, (150, 330))
        else:
            put(slide, sized(studio.phones[name], PAD_WIDTH), LEFT, PAD_TOP, 75, 60, 0.4)
            if name == "files":
                screen = studio.shot(name)
                magnify(slide, screen, waiting_row(screen), 1.1, 46)
            headline(slide, [lines[index]], size, language, (LEFT, 290))
        slides.append(slide.convert("RGB"))
        slides[-1].save(f"{out}/0{index + 1}.png")
    board = Image.new("RGB", (len(slides) * 700 + 12, 540), "#26262a")
    for index, slide in enumerate(slides):
        board.paste(slide.resize((688, 516), Image.LANCZOS), (12 + index * 700, 12))
    board.save(f"{out}/_sheet.png")
    print(language, "headline size", size)


if __name__ == "__main__":
    for language in sys.argv[1:] or ["en"]:
        build(language)
