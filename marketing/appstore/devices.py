"""The phone and the Mac as the site and the onboarding draw them (wiki/DESIGN.md section 7,
relay/site/styles.css), so store art shows the same two machines as everywhere else."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SS = 4  # shapes are drawn this many times larger and scaled down, for clean curves


def rounded_mask(size, radii):
    """radii: (top-left, top-right, bottom-right, bottom-left)."""
    w, h = size
    big = Image.new("L", (w * SS, h * SS), 0)
    d = ImageDraw.Draw(big)
    d.rectangle((0, 0, w * SS, h * SS), fill=255)
    for (cx, cy), r in zip(((0, 0), (1, 0), (1, 1), (0, 1)), radii):
        r = int(r * SS)
        if r <= 0:
            continue
        x0 = 0 if cx == 0 else w * SS - r
        y0 = 0 if cy == 0 else h * SS - r
        d.rectangle((x0, y0, x0 + r, y0 + r), fill=0)
        ox = x0 + (r if cx == 0 else 0)
        oy = y0 + (r if cy == 0 else 0)
        d.ellipse((ox - r, oy - r, ox + r, oy + r), fill=255)
    return big.resize((w, h), Image.LANCZOS)


def rim(size, radii, width):
    """The machined edge, inside the outline: brighter than the site's 30% to 8%, since store art is seen small."""
    outer = np.array(rounded_mask(size, radii), dtype=float)
    inner_size = (size[0] - 2 * width, size[1] - 2 * width)
    inner = np.zeros_like(outer)
    inner[width:width + inner_size[1], width:width + inner_size[0]] = np.array(
        rounded_mask(inner_size, [max(r - width, 0) for r in radii]), dtype=float)
    ring = np.clip(outer - inner, 0, 255) / 255
    alpha = np.linspace(0.55, 0.20, size[1])[:, None] * ring * 255
    out = Image.new("RGBA", size, (255, 255, 255, 0))
    out.putalpha(Image.fromarray(alpha.astype("uint8")))
    return out


def phone(path, screen_w, bezel_ratio=10 / 290):
    shot = Image.open(path).convert("RGB")
    screen_h = int(shot.height * screen_w / shot.width)
    shot = shot.resize((screen_w, screen_h), Image.LANCZOS)
    bezel = round(screen_w * bezel_ratio)
    body_w, body_h = screen_w + 2 * bezel, screen_h + 2 * bezel
    body_r = body_w * 0.148
    screen_r = body_r - bezel
    out = Image.new("RGBA", (body_w, body_h), (0, 0, 0, 0))
    out.paste((0, 0, 0, 255), (0, 0), rounded_mask((body_w, body_h), [body_r] * 4))
    out.paste(shot, (bezel, bezel), rounded_mask((screen_w, screen_h), [screen_r] * 4))
    iw, ih = round(screen_w * 0.30), round(screen_h * 0.038)
    island = Image.new("RGBA", (iw, ih), (0, 0, 0, 255))
    out.paste(island, ((body_w - iw) // 2, bezel + round(screen_h * 0.019)), rounded_mask((iw, ih), [ih / 2] * 4))
    out.alpha_composite(rim((body_w, body_h), [body_r] * 4, max(2, round(screen_w / 170))))
    return out


def mac(picture, display_w):
    display_h = round(display_w * 982 / 1512)
    pic = fill_display(picture, display_w, display_h)
    bezel = round(display_w * 0.017)
    lid_w, lid_h = display_w + 2 * bezel, display_h + 2 * bezel
    lid_r, foot_r = lid_w * 0.030, lid_w * 0.009
    screen_r = lid_r - bezel
    base_w, base_h = round(lid_w * 1.055), round(lid_w * 0.030)
    out = Image.new("RGBA", (base_w, lid_h + base_h), (0, 0, 0, 0))
    lx = (base_w - lid_w) // 2
    lid_radii = [lid_r, lid_r, foot_r, foot_r]
    # a silver aluminium edge around the black glass, as the lid of a silver MacBook Pro shows face on
    edge = max(3, round(display_w * 0.005))
    out.paste((168, 168, 170, 255), (lx, 0), rounded_mask((lid_w, lid_h), lid_radii))
    out.paste((0, 0, 0, 255), (lx + edge, edge),
              rounded_mask((lid_w - 2 * edge, lid_h - 2 * edge), [max(r - edge, 0) for r in lid_radii]))
    out.paste(pic, (lx + bezel, bezel), rounded_mask((display_w, display_h), [screen_r, screen_r, 0, 0]))
    nw, nh = round(display_w * 0.092), round(display_h * 0.026)
    notch = Image.new("RGBA", (nw, nh), (0, 0, 0, 255))
    ImageDraw.Draw(notch).line((0, nh - 1, nw, nh - 1), fill=(255, 255, 255, 41), width=max(1, display_w // 900))
    nr = display_h * 0.013
    out.paste(notch, (lx + bezel + (display_w - nw) // 2, bezel), rounded_mask((nw, nh), [0, 0, nr, nr]))
    out.alpha_composite(rim((lid_w, lid_h), lid_radii, max(2, round(display_w / 450))), (lx, 0))
    base = np.linspace((192, 192, 194), (132, 132, 135), base_h)[:, None, :].repeat(base_w, axis=1)
    base_img = Image.fromarray(base.astype("uint8")).convert("RGBA")
    hinge = np.exp(-((np.linspace(-1, 1, base_w)) / 0.55) ** 2) * 0.20 * 255
    base_img.alpha_composite(Image.fromarray(np.dstack([np.full((max(2, base_h // 14), base_w), 255)] * 3 +
                                                       [np.tile(hinge, (max(2, base_h // 14), 1))]).astype("uint8"), "RGBA"))
    sw, sh = round(lid_w * 0.15), round(base_h * 0.55)
    scoop = Image.new("RGBA", (sw, sh), (108, 108, 111, 255))
    base_img.paste(scoop, ((base_w - sw) // 2, 0), rounded_mask((sw, sh), [0, 0, sh, sh]))
    br = base_h * 0.36
    out.paste(base_img, (0, lid_h), rounded_mask((base_w, base_h), [0, 0, br, br]))
    return out


def fill_display(picture, w, h):
    """Fits the Mac's capture to its 1512:982 display, trimming the sides of a wider capture evenly."""
    pw, ph = picture.size
    if pw / ph > w / h:
        keep = round(ph * w / h)
        picture = picture.crop(((pw - keep) // 2, 0, (pw - keep) // 2 + keep, ph))
    return picture.resize((w, h), Image.LANCZOS)


def drop(canvas, device, xy, spread, offset, alpha):
    """Composites a device with the soft shadow DESIGN.md gives it."""
    x, y = int(xy[0]), int(xy[1])
    m = spread * 3
    patch = Image.new("RGBA", (device.width + 2 * m, device.height + 2 * m), (0, 0, 0, 0))
    shade = Image.new("RGBA", device.size, (0, 0, 0, 255))
    shade.putalpha(device.split()[3].point(lambda v: int(v * alpha)))
    patch.alpha_composite(shade, (m, m + offset))
    canvas.alpha_composite(patch.filter(ImageFilter.GaussianBlur(spread)), (x - m, y - m))
    canvas.alpha_composite(device, (x, y))


def tablet(path, screen_w):
    """An iPad Pro in landscape: an even black bezel, generous corners, the camera on the long top edge."""
    shot = Image.open(path).convert("RGB")
    screen_h = round(shot.height * screen_w / shot.width)
    shot = shot.resize((screen_w, screen_h), Image.LANCZOS)
    bezel = round(screen_w * 0.026)
    body_w, body_h = screen_w + 2 * bezel, screen_h + 2 * bezel
    body_r = body_h * 0.075
    out = Image.new("RGBA", (body_w, body_h), (0, 0, 0, 0))
    out.paste((0, 0, 0, 255), (0, 0), rounded_mask((body_w, body_h), [body_r] * 4))
    out.paste(shot, (bezel, bezel), rounded_mask((screen_w, screen_h), [body_r - bezel] * 4))
    dot = max(4, bezel // 4)
    ImageDraw.Draw(out).ellipse((body_w // 2 - dot, bezel // 2 - dot, body_w // 2 + dot, bezel // 2 + dot), fill=(22, 24, 30, 255))
    out.alpha_composite(rim((body_w, body_h), [body_r] * 4, max(2, round(screen_w / 300))))
    return out
