"""Takes the owner's name out of the captures: a hit list from Vision OCR (path, line box, name box, text)
becomes clean copies under out/minimal/_clean/, the rest of each line slid left so it keeps the app's own type."""
import os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PAD = 6


def ground(a, y0, y1, xa, xb):
    """Each column blended from the row above the text to the row below, so a translucent card's shading carries on."""
    top, bottom = a[y0 - 1, xa:xb].astype(float), a[y1, xa:xb].astype(float)
    t = np.linspace(0, 1, y1 - y0)[:, None, None]
    return top * (1 - t) + bottom * t


def scrub(img, line, name, text):
    a = np.array(img)
    x0, y0, x1, y1 = line
    sx0, _, sx1, _ = name
    y0, y1, right = y0 - PAD, y1 + PAD, min(x1 + 10, a.shape[1] - 3)
    # OCR boxes start a few pixels inside the first glyph, unless a status dot sits right before the name
    xa = sx0 - 12 if x0 >= sx0 - 2 else sx0 - 1
    bg = ground(a, y0, y1, xa, right)
    strokes = a[y0:y1, sx1:right].astype(float) - bg[:, sx1 - xa:]
    out = bg.copy()
    if "Mac" in text[text.find("Dam"):] or "MB" in text:
        # only the strokes move, so the tail lands on the shading that belongs where it lands
        out[:, sx0 - xa:sx0 - xa + strokes.shape[1]] += strokes
    a[y0:y1, xa:right] = np.clip(out, 0, 255).astype(a.dtype)
    return Image.fromarray(a)


def main(hits):
    by_path = {}
    for row in open(hits):
        path, line, name, text = row.rstrip("\n").split("\t")
        by_path.setdefault(path, []).append((list(map(int, line.split())), list(map(int, name.split())), text))
    for path, rows in by_path.items():
        img = Image.open(f"{HERE}/{path}").convert("RGB")
        for line, name, text in rows:
            img = scrub(img, line, name, text)
        dst = f"{HERE}/out/minimal/_clean/{path[4:]}"
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        img.save(dst)


if __name__ == "__main__":
    main(sys.argv[1])
