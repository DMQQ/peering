"""Three directions for slides 1 and 2 of the listing, into out/v3/{a,b,c}/ with a comparison sheet.

    python3 frame_v3.py

a: real photographs from the app's own onboarding art. b: a phone built from Xcode's device chrome in a
studio. c: the screenshot is the canvas. Simulator captures (raw/v2/en, from capture_v2.py) are shown
whole and unaltered in b and c. Needs poppler (pdftocairo), numpy, scipy and Pillow.
"""
import os, subprocess, tempfile
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

W, H = 1320, 2868
HERE = os.path.dirname(os.path.abspath(__file__))
PHOTOS = os.path.join(HERE, "..", "..", "apple", "Peering", "Assets.xcassets")
RAW = f"{HERE}/raw/v2/en"
OUT = f"{HERE}/out/v3"
CHROME = "/Library/Developer/DeviceKit/Chrome/phone12.devicechrome/Contents/Resources"
DEVICE = "/Library/Developer/CoreSimulator/Profiles/DeviceTypes/iPhone 17 Pro Max.simdevicetype/Contents/Resources"
COPY = ["Your computer.\nOn your phone.", "Your thumb is\nthe mouse."]


def face(path, size, weight):
    font = ImageFont.truetype(path, size)
    font.set_variation_by_name(weight)
    return font


def type_block(canvas, lines, font, top, colour, leading, x=None):
    """`x` sets the lines flush left there; without it they are centred."""
    draw = ImageDraw.Draw(canvas)
    for i, line in enumerate(lines.split("\n")):
        assert draw.textlength(line, font=font) <= W - 2 * 60, line
        baseline = top + i * leading
        draw.text((x if x is not None else W / 2, baseline), line, font=font, fill=colour, anchor="ls" if x is not None else "ms")


# a: photographs

def photograph(name, crop_width, gamma):
    """The photo across the foot of the canvas at its own perspective and light; its dark top carries on upward."""
    shot = Image.open(f"{PHOTOS}/{name}.imageset/{name}.jpg").convert("RGB")
    shot = shot.crop((0, 0, crop_width, shot.height))
    shot = shot.resize((W, round(shot.height * W / crop_width)), Image.LANCZOS)
    pixels = (np.asarray(shot, "float32") / 255) ** gamma * 255
    top = H - shot.height
    # the colour the photo ends in at its top, column by column, then settling into one tone
    edge = ndimage.gaussian_filter1d(pixels[:40].mean(axis=0), 90, axis=0)
    flat = edge.mean(axis=0)
    mix = np.linspace(0, 1, top)[:, None, None] ** 2
    above = flat * (1 - mix) + edge[None] * mix
    feather = 260
    ramp = np.linspace(0, 1, feather)[:, None, None]
    ramp = ramp * ramp * (3 - 2 * ramp)
    pixels[:feather] = edge[None] * (1 - ramp) + pixels[:feather] * ramp
    canvas = np.vstack([above, pixels])
    canvas += np.random.default_rng(5).normal(0, 1.4, (H, W, 1))
    return Image.fromarray(np.clip(canvas, 0, 255).astype("uint8"))


def direction_a():
    serif = ImageFont.truetype("/System/Library/Fonts/NewYork.ttf", 150)
    # optical size, weight, grade: the display cut's hairlines vanish at thumbnail size
    serif.set_variation_by_axes([72, 700, 0])
    for i, (name, crop, gamma) in enumerate((("OnboardingDesk", 1000, 0.82), ("OnboardingClipDesk", 1080, 0.88))):
        canvas = photograph(name, crop, gamma)
        type_block(canvas, COPY[i], serif, 340, (245, 243, 240), 186, x=92)
        yield canvas


# b: studio

def rendered(pdf, name, tmp):
    subprocess.run(["pdftocairo", "-png", "-transp", "-r", "216", "-singlefile", pdf, f"{tmp}/{name}"], check=True)
    return Image.open(f"{tmp}/{name}.png").convert()


def rail(body):
    """Lights the chrome's flat side band as brushed titanium: bright outer chamfer, shaded face, inner lip."""
    alpha = np.asarray(body.getchannel("A"))
    depth = ndimage.distance_transform_edt(alpha > 100)
    h, w = alpha.shape
    # the band is 3 to 24 px in from the outline at this scale
    profile = np.interp(depth, [0, 3, 5, 9, 16, 21, 23, 25, 27], [60, 235, 190, 118, 98, 150, 205, 40, 0])
    # a studio softbox to the left and a weaker one to the right
    x = np.linspace(0, 1, w)
    sweep = np.interp(x, [0, 0.04, 0.3, 0.7, 0.96, 1], [1.05, 1.12, 0.82, 0.78, 0.98, 0.9])
    y = np.linspace(1.08, 0.86, h)
    metal = np.clip(profile * sweep[None, :] * y[:, None], 0, 255)
    rgb = np.stack([metal * 1.02, metal, metal * 0.965], -1)
    out = np.asarray(body).astype("float32").copy()
    band = ((depth > 0) & (depth < 27))[..., None]
    out[..., :3] = np.where(band, np.clip(rgb, 0, 255), out[..., :3])
    out[..., 3] = np.where(alpha > 100, 255, alpha)
    return Image.fromarray(out.astype("uint8"))


def button(image):
    """The chrome's side key, in the same metal as the rail."""
    w, h = image.size
    across = np.interp(np.linspace(0, 1, w), [0, 0.15, 0.5, 1], [210, 180, 105, 70])
    down = np.interp(np.linspace(0, 1, h), [0, 0.06, 0.5, 0.94, 1], [1.15, 1.0, 0.92, 0.9, 0.7])
    metal = np.clip(across[None, :] * down[:, None], 0, 255)
    out = Image.fromarray(np.stack([metal, metal, metal * 0.96], -1).astype("uint8")).convert("RGBA")
    out.putalpha(image.getchannel("A").point(lambda v: 255 if v > 60 else 0))
    return out


def device(screen):
    """A whole iPhone 17 Pro Max at 3x, the screenshot pixel for pixel inside Xcode's own outline."""
    tmp = tempfile.mkdtemp()
    body = rail(rendered(f"{CHROME}/PhoneComposite.pdf", "body", tmp))
    mask = rendered(f"{DEVICE}/EB31C0E2-52E0-430E-B4DA-4242D2881AFF.pdf", "mask", tmp).getchannel("A").resize((W, H), Image.LANCZOS)
    out = Image.new("RGBA", (body.width + 36, body.height))
    for key, side, y in (("Mute BTN", 0, 180), ("Vol BTN", 0, 268), ("Vol BTN", 0, 354), ("X_Power BTN", 1, 293)):
        cap = button(rendered(f"{CHROME}/{key}.pdf", "key", tmp))
        x = 18 + 6 - 15 if side == 0 else 18 + body.width - 6 + 15 - cap.width
        out.alpha_composite(cap, (x, y * 3))
    out.alpha_composite(body, (18, 0))
    inset = (body.width - W) // 2
    out.paste(screen.convert("RGB"), (18 + inset, inset), mask)
    # the Dynamic Island, which a screenshot never includes: 126 x 37 pt, 14 pt down
    island = Image.new("L", (378 * 4, 111 * 4))
    ImageDraw.Draw(island).rounded_rectangle((0, 0, 378 * 4 - 1, 111 * 4 - 1), radius=222, fill=255)
    island = island.resize((378, 111), Image.LANCZOS)
    at = (18 + inset + (W - 378) // 2, inset + 42)
    out.paste((0, 0, 0, 255), at, island)
    lens = Image.new("L", (192, 192))
    ImageDraw.Draw(lens).ellipse((0, 0, 191, 191), fill=255)
    out.paste((10, 13, 24, 255), (at[0] + 378 - 92, at[1] + 31), lens.resize((48, 48), Image.LANCZOS))
    return out


def seamless():
    """A studio sweep: a lit wall that turns into the table the phone stands on."""
    y = np.arange(H, dtype="float32")
    tone = np.interp(y, [0, 900, 2480, 2640, 2700, H], [238, 234, 222, 214, 219, 228])
    x = np.linspace(-1, 1, W)
    canvas = tone[:, None] - (x[None, :] + 0.25) ** 2 * 7
    canvas += np.random.default_rng(9).normal(0, 1.2, (H, W))
    rgb = np.stack([canvas, canvas, canvas + 1.5], -1)
    return Image.fromarray(np.clip(rgb, 0, 255).astype("uint8")).convert("RGBA")


def shade(canvas, mask, at, blur, strength):
    layer = Image.new("L", canvas.size)
    layer.paste(mask.point(lambda v: int(v * strength)), at)
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    black = Image.new("RGBA", canvas.size, (18, 18, 24, 255))
    black.putalpha(layer)
    canvas.alpha_composite(black)


def direction_b():
    sans = face("/System/Library/Fonts/SFNS.ttf", 148, "Bold")
    for i, name in enumerate(("session", "trackpad")):
        canvas = seamless()
        phone = device(Image.open(f"{RAW}/{name}.png"))
        width = 1010
        phone = phone.resize((width, round(phone.height * width / phone.width)), Image.LANCZOS)
        left, top = (W - width) // 2, 2690 - phone.height
        silhouette = phone.getchannel("A")
        # cast back and to the right by a key light from the upper left, then where the foot meets the table
        shade(canvas, silhouette, (left + 70, top + 60), 80, 0.30)
        shade(canvas, silhouette, (left + 18, top + 22), 24, 0.22)
        foot = Image.new("L", (width - 60, 46))
        ImageDraw.Draw(foot).ellipse((0, 0, width - 61, 45), fill=255)
        shade(canvas, foot, (left + 36, 2668), 14, 0.75)
        canvas.alpha_composite(phone, (left, top))
        type_block(canvas, COPY[i], sans, 250, (18, 18, 22), 164)
        yield canvas.convert("RGB")


# c: the screen is the canvas

def direction_c():
    heavy = face(f"{HERE}/assets/fonts/PlusJakartaSans.ttf", 148, "ExtraBold")
    white = (255, 255, 255)
    first = Image.open(f"{RAW}/session.png").convert("RGB")
    above, below = COPY[0].split("\n")
    # in the two black bands the app leaves over and under an upright picture
    type_block(first, above, heavy, 730, white, 0)
    type_block(first, below, heavy, 2330, white, 0)
    yield first
    second = Image.open(f"{RAW}/trackpad.png").convert("RGB")
    type_block(second, COPY[1], heavy, 600, white, 166)
    yield second


def sheet(groups):
    """Each direction's pair, large, then all three again at about the size a search result shows them."""
    cw, ch, gap, tw, th = 440, 956, 24, 130, 282
    width = 3 * (2 * cw + gap) + 4 * 3 * gap
    board = Image.new("RGB", (width, ch + th + 4 * gap + 60), (128, 128, 132))
    draw, label = ImageDraw.Draw(board), face("/System/Library/Fonts/SFNS.ttf", 40, "Bold")
    for g, (name, slides) in enumerate(groups):
        x = 3 * gap + g * (2 * cw + gap + 3 * gap)
        draw.text((x, 16), name, font=label, fill=(255, 255, 255))
        for i, slide in enumerate(slides):
            board.paste(slide.resize((cw, ch), Image.LANCZOS), (x + i * (cw + gap), 70))
            board.paste(slide.resize((tw, th), Image.LANCZOS), (x + i * (tw + 8), 70 + ch + gap))
    board.save(f"{OUT}/_sheet.png")


def main():
    groups = []
    for key, name, make in (("a", "A  photograph", direction_a), ("b", "B  studio", direction_b), ("c", "C  screen as canvas", direction_c)):
        os.makedirs(f"{OUT}/{key}", exist_ok=True)
        slides = list(make())
        for i, slide in enumerate(slides):
            assert slide.size == (W, H)
            slide.save(f"{OUT}/{key}/0{i + 1}.png")
        groups.append((name, slides))
    sheet(groups)


if __name__ == "__main__":
    main()
