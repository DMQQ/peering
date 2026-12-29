"""Frames of the invented trip film, computed rather than photographed, so nobody's pictures reach a listing: haze over ridges, a lake, the sea, a night sky."""
import numpy as np
from PIL import Image, ImageFilter

W, H = 1920, 1080


def noise(rng, width, height, across, down):
    """Smooth noise with about `across` by `down` lumps, between -1 and 1."""
    grid = rng.uniform(-1, 1, (max(2, int(down)) + 1, max(2, int(across)) + 1)).astype(np.float32)
    return np.asarray(Image.fromarray(grid, "F").resize((width, height), Image.BICUBIC))


def layered(rng, width, height, across, down, octaves=6):
    return sum(noise(rng, width, height, min(across * 2 ** o, width), min(down * 2 ** o, height)) * 0.5 ** o for o in range(octaves))


def sky(top, low, height=H):
    k = np.linspace(0, 1, height)[:, None, None] ** 1.3
    return np.broadcast_to(np.array(top) * (1 - k) + np.array(low) * k, (height, W, 3)).astype(np.float32).copy()


def ridge(picture, rng, crest, swing, near, far_tone, near_tone, trees):
    """One hillside: a crest broken up by tree tops, lighter towards its foot where the haze lies."""
    height = picture.shape[0]
    line = crest + swing * layered(rng, W, 2, 2.2, 1, 7)[0]
    foot = line.copy()
    line -= trees * np.abs(noise(rng, W, 2, W / 5, 1)[0]) * (0.6 + 0.4 * noise(rng, W, 2, 40, 1)[0])
    rows = np.arange(height)[:, None]
    inside = np.clip(rows - line[None, :], 0, 1)[..., None]
    depth = np.clip((rows - foot[None, :]) / (height * 0.3), 0, 1)[..., None]
    grain = layered(rng, W, height, 60, 90, 5)[..., None] * 9 * near
    tone = np.array(near_tone) * (1 - depth * 0.75) + np.array(far_tone) * depth * 0.75 + grain
    return picture * (1 - inside) + tone * inside


def ridges(rng, top, low, dark, first=0.42, count=6, height=H):
    picture = sky(top, low, height)
    for i in range(count):
        near = (i + 1) / count
        tone = np.array(low) * (1 - near) ** 1.25 + np.array(dark) * (1 - (1 - near) ** 1.25)
        picture = ridge(picture, rng, height * (first + (0.98 - first) * (i / count) ** 0.9), height * (0.07 + 0.05 * near), near, low, tone, 5 + 26 * near ** 2)
    return picture


def hills():
    return ridges(np.random.default_rng(11), (126, 148, 170), (232, 204, 176), (20, 30, 36))


def lake():
    rng = np.random.default_rng(23)
    shore = int(H * 0.56)
    land = ridges(rng, (150, 165, 180), (226, 212, 198), (30, 42, 46), 0.45, 4, shore)
    rows = np.arange(H - shore)
    ripple = noise(rng, W, H - shore, 90, 260) * (2 + rows[:, None] * 0.05)
    source = np.clip(shore - 1 - rows[:, None] * 1.1 + ripple * 3, 0, shore - 1).astype(int)
    shift = np.clip(np.arange(W)[None, :] + ripple * 2, 0, W - 1).astype(int)
    water = land[source, shift] * 0.8 + np.array((16, 24, 30))
    return np.concatenate([land, water + noise(rng, W, H - shore, 50, 300)[..., None] * 5])


def sea():
    rng = np.random.default_rng(8)
    horizon = int(H * 0.46)
    air = sky((120, 142, 164), (236, 212, 184), horizon) + np.clip(layered(rng, W, horizon, 5, 14)[..., None], 0, 1) * 22
    down = np.linspace(0, 1, H - horizon)
    swell = np.stack([noise(np.random.default_rng(100 + i), W, 2, 240 / (1 + 14 * d), 1)[0] for i, d in enumerate(down)])
    swell = (swell + np.roll(swell, 1, 0) + np.roll(swell, 2, 0)) / 3
    path = np.exp(-((np.arange(W)[None, :] - W * 0.6) / (130 + 420 * down[:, None])) ** 2)
    water = np.array((150, 156, 160)) * (1 - down[:, None, None]) + np.array((36, 56, 70)) * down[:, None, None]
    water = water + swell[..., None] * 26 + (np.clip(swell + 0.1, 0, 1) * path)[..., None] * np.array((230, 196, 150)) * 1.5
    return np.concatenate([air, water])


def night():
    rng = np.random.default_rng(31)
    picture = sky((14, 20, 34), (74, 88, 110))
    band = np.clip(1 - np.abs(np.arange(H)[:, None] - (H * 0.75 - np.arange(W)[None, :] * 0.42)) / 260, 0, 1) * (0.5 + 0.5 * layered(rng, W, H, 9, 7))
    picture += np.clip(band, 0, 1)[..., None] * np.array((60, 62, 72))
    for _ in range(2600):
        x, y = rng.integers(0, W - 2), rng.integers(0, H - 2)
        picture[y:y + 2, x:x + 2] += rng.uniform(20, 210) * rng.uniform(0.2, 1)
    return ridge(picture, rng, H * 0.8, H * 0.09, 1, (16, 22, 32), (7, 10, 14), 34)


def finished(picture):
    """What a lens and a sensor add: soft edges, darker corners, grain."""
    rows, columns = np.linspace(-1, 1, H)[:, None], np.linspace(-1, 1, W)[None, :]
    picture = picture * (1 - 0.2 * (rows ** 2 + columns ** 2) / 2)[..., None]
    image = Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1))
    return Image.fromarray(np.clip(np.asarray(image, np.float32) + np.random.default_rng(1).normal(0, 3.2, (H, W, 1)), 0, 255).astype(np.uint8))


CLIPS = {f.__name__: f for f in (hills, lake, sea, night)}


def shoot(folder):
    for name, clip in CLIPS.items():
        image = finished(clip())
        image.save(f"{folder}/{name}.jpg", quality=92)
        image.resize((384, 216), Image.LANCZOS).save(f"{folder}/{name}-small.jpg", quality=90)
