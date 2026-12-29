"""Album covers for the invented music library: fine line and dot work in few, muted inks."""
import math


def svg(paper, body):
    return f'<svg viewBox="0 0 200 200" style="display:block;width:100%;height:100%"><rect width="200" height="200" fill="{paper}"/>{body}</svg>'


def contours():
    """A sea chart: one coast and one shoal, each a set of wobbling rings."""
    rings = ""
    for cx, cy, count, seed in ((74, 122, 17, 0.4), (150, 58, 9, 2.1)):
        for ring in range(1, count):
            points = []
            for step in range(73):
                a = step / 72 * math.tau
                r = ring * 6.4 * (1 + 0.16 * math.sin(2 * a + seed) + 0.09 * math.sin(3 * a + seed * 3) + 0.05 * math.sin(5 * a - ring * 0.12))
                points.append(f"{cx + r * math.cos(a):.1f} {cy + r * 0.86 * math.sin(a):.1f}")
            rings += f'<path d="M{" L".join(points)}z" fill="none" stroke="#e6dcc4" stroke-width="{1.5 if ring % 4 == 0 else 0.7}"/>'
    label = '<rect x="18" y="16" width="78" height="30" fill="#e6dcc4"/><text x="24" y="29" font-family="Mac" font-weight="700" font-size="10" fill="#243b39">Slow Tide</text><text x="24" y="40" font-family="Mac" font-size="8" fill="#243b39">Paper Harbour</text>'
    return svg("#243b39", rings + label)


def halftone():
    dots = "".join(f'<circle cx="{x}" cy="{y}" r="{max(0.3, 3.5 * (1 - math.hypot(x - 122, y - 84) / 118)):.2f}"/>' for x in range(8, 200, 8) for y in range(8, 200, 8))
    return svg("#d9d3c7", f'<g fill="#2b2b2e">{dots}</g>')


def rings():
    pair = "".join(f'<circle cx="{cx}" cy="100" r="{r}"/>' for cx in (78, 122) for r in range(6, 150, 6))
    return svg("#e8e4dc", f'<g fill="none" stroke="#33507a" stroke-width="1.300">{pair}</g>')


def weave():
    strands = "".join(f'<path d="M0 {y}C50 {y - 26} 80 {y + 30} 200 {y - 8}"/>' for y in range(-20, 240, 5))
    return svg("#7a3f35", f'<g fill="none" stroke="#ecd9c4" stroke-width="1.200" opacity=".85">{strands}</g>')


def quarters():
    tiles = ""
    for i in range(8):
        for j in range(8):
            x, y, turn = i * 25, j * 25, (i * 3 + j * 5 + i * j) % 4
            tiles += f'<path transform="rotate({turn * 90} {x + 12.5} {y + 12.5})" d="M{x} {y}h25a25 25 0 01-25 25z" fill="{("#46584f", "#c9c3b2", "#8b9a86")[(i + 2 * j) % 3]}"/>'
    return svg("#ebe7db", tiles)


def staircase():
    bars = "".join(f'<rect x="{20 + i * 8}" y="{30 + abs(math.sin(i * 0.42)) * 70:.1f}" width="3.500" height="{140 - abs(math.sin(i * 0.42)) * 70:.1f}"/>' for i in range(20))
    return svg("#22252b", f'<g fill="#c7b58c">{bars}</g>')


def dunes():
    """The Mac's wallpaper: ridges fading into a pale sky."""
    ridges = ""
    for i, tone in enumerate(("#a9b2bd", "#8f9aa9", "#75818f", "#5b6675", "#414b59", "#2b333f")):
        line = " ".join(f"L{x} {430 + i * 88 + 46 * math.sin(x / (260 + i * 41) + i * 1.9) + 17 * math.sin(x / 97 + i * 2.7):.0f}" for x in range(0, 1441, 12))
        ridges += f'<path d="M0 900 {line} L1440 900Z" fill="{tone}"/>'
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 900" width="1440" height="900"><defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="#8d9bae"/><stop offset=".5" stop-color="#dcd6cd"/></linearGradient></defs><rect width="1440" height="900" fill="url(#s)"/>{ridges}</svg>')


COVERS = [("Slow Tide", "Paper Harbour", contours()), ("Night Bus", "Oda Lind", staircase()), ("Interference", "Ellis & Ro", rings()),
          ("Grain", "Tomo", halftone()), ("Long Field", "Mira Fold", weave()), ("Small Rooms", "Hal Verne", quarters())]
