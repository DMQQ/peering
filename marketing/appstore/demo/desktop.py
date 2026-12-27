"""Builds demo/desktop.png, the invented computer desktop the store captures stream (2880x1800).

    python3 desktop.py

Everything on it is made up here, the wallpaper included, so no real screen can reach a listing.
"""
import os, subprocess, tempfile
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H = 2880, 1800


def wallpaper(path):
    """Hazy mountain ridges at dusk."""
    rng = np.random.default_rng(11)
    sky = np.linspace(0, 1, H)[:, None]
    stops = [(0.0, (34, 52, 92)), (0.38, (112, 122, 160)), (0.56, (232, 176, 150)), (1.0, (232, 176, 150))]
    rgb = np.stack([np.interp(sky, [s for s, _ in stops], [c[i] for _, c in stops]) for i in range(3)], -1)
    image = Image.fromarray(np.repeat(rgb, W, 1).astype("uint8"))
    ridges = [(0.47, (150, 128, 152), 150), (0.56, (108, 100, 134), 170), (0.66, (72, 76, 110), 190),
              (0.77, (44, 54, 82), 170), (0.89, (22, 30, 50), 130)]
    x = np.arange(W)
    for level, colour, height in ridges:
        line = np.full(W, level * H)
        for octave in range(7):
            cells = 4 * 2 ** octave
            line += np.interp(x, np.linspace(0, W, cells), rng.uniform(-1, 1, cells)) * height / 1.8 ** octave
        ImageDraw.Draw(image).polygon([(0, H), *zip(x.tolist(), line.tolist()), (W, H)], fill=colour)
    grain = np.array(image, "float32") + rng.normal(0, 2.0, (H, W, 1))
    Image.fromarray(np.clip(grain, 0, 255).astype("uint8")).save(path)


def main():
    tmp = tempfile.mkdtemp()
    wallpaper(f"{HERE}/wallpaper.png")
    subprocess.run([CHROME, "--headless=new", f"--user-data-dir={tmp}", "--hide-scrollbars", "--force-device-scale-factor=2",
                    "--window-size=1440,900", f"--screenshot={HERE}/desktop.png", f"file://{HERE}/desktop.html"],
                   check=True, capture_output=True, timeout=120)
    os.remove(f"{HERE}/wallpaper.png")


if __name__ == "__main__":
    main()
