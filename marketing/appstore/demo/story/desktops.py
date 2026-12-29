"""Builds the invented Mac the story set streams: a whole screen and phone-shaped app windows into desktops/, its wallpaper and icons into mac/.

    python3 desktops.py [en de ja ...]            # each language into desktops/<language>/, its words from words.json

Everything on them is made up, so no real screen can reach a listing. They are drawn the way Mac apps are: white and
grey, dense, with colour only where it means something.
"""
import base64, html, json, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

import film, footage
from artwork import COVERS, dunes

HERE = os.path.dirname(os.path.abspath(__file__))
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

STYLE = """
@font-face{font-family:Mac;src:url(file:///System/Library/Fonts/SFNS.ttf);font-weight:100 1000}
*{box-sizing:border-box;margin:0;padding:0}html,body{width:1440px;height:900px;overflow:hidden}
body{background:url(data:image/svg+xml;base64,WALLPAPER);font:12.5px/1.35 Mac,sans-serif;color:#1d1d1f;position:relative;-webkit-font-smoothing:antialiased}
svg.i{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.5;stroke-linecap:round;stroke-linejoin:round;flex:none}
.menu{position:absolute;inset:0 0 auto 0;height:26px;display:flex;align-items:center;gap:20px;padding:0 18px;font-size:13px;background:rgba(255,255,255,.42)}
.menu b{font-weight:700}.sp{flex:1}.dim{color:#86868b}
.win{position:absolute;border-radius:12px;overflow:hidden;background:#fff;box-shadow:0 0 0 .5px rgba(0,0,0,.35),0 24px 60px rgba(15,25,45,.38);display:flex}
.side{background:#eef0f3;border-right:1px solid #dcdee3;padding:0 10px;flex:none}
.lights{display:flex;gap:8px;height:50px;align-items:center;padding-left:8px}.lights u{width:12px;height:12px;border-radius:50%;background:#ff5f57}.lights u+u{background:#febc2e}.lights u+u+u{background:#28c840}
.head{font-size:11px;font-weight:600;color:#86868b;padding:12px 8px 4px}
.item{display:flex;align-items:center;gap:8px;height:28px;padding:0 8px;border-radius:6px;font-size:13px}.item svg{color:#3478d6}.item.on{background:#d5d9e0}
.tool{height:50px;display:flex;align-items:center;gap:16px;padding:0 18px;border-bottom:1px solid #e6e6ea;color:#55565b;flex:none}
.tool h1{font-size:15px;font-weight:700;color:#1d1d1f}
.field{height:26px;border-radius:7px;background:#eeeef1;color:#86868b;display:flex;align-items:center;gap:6px;padding:0 9px;font-size:12.5px}
.seg{display:flex;background:#ececef;border-radius:7px;padding:2px;font-size:12.5px;color:#1d1d1f}.seg span{padding:3px 12px;border-radius:5px}.seg .on{background:#fff;box-shadow:0 1px 2px rgba(0,0,0,.18)}
.dock{position:absolute;bottom:8px;left:50%;transform:translateX(-50%);display:flex;gap:8px;padding:7px;background:rgba(255,255,255,.34);border-radius:20px;box-shadow:0 0 0 .5px rgba(255,255,255,.5),0 10px 26px rgba(15,25,45,.3)}
.dock i{width:46px;height:46px;border-radius:12px;display:grid;place-items:center;box-shadow:0 1px 3px rgba(0,0,0,.25)}.dock svg{width:26px;height:26px}
""".replace("WALLPAPER", base64.b64encode(dunes().encode()).decode())

DOCK = [
    ("#5d8fd0,#2f5f9f", "#fff", '<path d="M3 7h6l2 2h10v10H3z"/>'), ("#fdfdfd,#e3e5e9", "#4a4b50", '<circle cx="12" cy="12" r="8"/><path d="M15 9l-2 4-4 2 2-4z"/>'),
    ("#8a6bb0,#57407a", "#fff", '<path d="M4 6h16v12H4zM4 9.500h16M8 6v3.500M12 6v3.500M16 6v3.500M10.500 12l3.500 2-3.500 2z"/>'), ("#fdfdfd,#e3e5e9", "#b58a2c", '<path d="M6 4h12v16H6zM9 9h6M9 13h6"/>'),
    ("#4b4d55,#26272c", "#fff", '<path d="M9 18V6l10-2v12"/><circle cx="6.500" cy="18" r="2.500"/><circle cx="16.500" cy="16" r="2.500"/>'),
    ("#6fae84,#3d7d56", "#fff", '<path d="M5 19V9M10 19V5M15 19v-8M20 19V7"/>'), ("#fdfdfd,#e3e5e9", "#3478d6", '<path d="M4 6h16v12H4zM4 7l8 6 8-6"/>'),
    ("#9aa0ab,#646a76", "#fff", '<path d="M4 7h16M4 12h16M4 17h16"/><circle cx="9" cy="7" r="2"/><circle cx="15" cy="12" r="2"/><circle cx="8" cy="17" r="2"/>'),
]
ICONS = {
    "folder": '<path d="M2 4h4l1.500 1.500H14V13H2z"/>', "note": '<path d="M4 2h8v12H4zM6 6h4M6 9h4"/>', "search": '<circle cx="7" cy="7" r="4.500"/><path d="M10.500 10.500L14 14"/>',
    "plus": '<path d="M8 3v10M3 8h10"/>', "share": '<path d="M8 10V2M5 4.500L8 2l3 2.500M4 7H3v7h10V7h-1"/>', "music": '<path d="M6 12V4l7-1.500V11"/><circle cx="4.500" cy="12" r="1.500"/><circle cx="11.500" cy="11" r="1.500"/>',
    "person": '<circle cx="8" cy="5.500" r="2.500"/><path d="M3 14c0-3 2-4.500 5-4.500s5 1.500 5 4.500"/>', "disc": '<circle cx="8" cy="8" r="6"/><circle cx="8" cy="8" r="1.500"/>', "clock": '<circle cx="8" cy="8" r="6"/><path d="M8 4.500V8l2.500 1.500"/>',
    "list": '<path d="M2 4h12M2 8h12M2 12h8"/>', "left": '<path d="M10 3L5 8l5 5"/>', "right": '<path d="M6 3l5 5-5 5"/>', "chart": '<path d="M3 14V8M7 14V3M11 14V6"/>', "trash": '<path d="M3 4.500h10M6 4V2.500h4V4M4.500 4.500l.5 9h6l.5-9"/>',
    "check": '<circle cx="4" cy="4.500" r="1.500"/><circle cx="4" cy="11" r="1.500"/><path d="M8 4.500h6M8 11h6"/>', "table": '<path d="M2 3h12v10H2zM2 6.500h12M6.500 3v10"/>', "text": '<path d="M2 13L6 3l4 10M3.500 10h5M11 13l2-5 2 5"/>', "play": '<path d="M4 2.500l9 5.500-9 5.500z" fill="currentColor"/>',
}


def icon(name):
    return f'<svg class="i" viewBox="0 0 16 16">{ICONS[name]}</svg>'


def frame(app, window):
    dock = "".join(f'<i style="background:linear-gradient({fill})"><svg viewBox="0 0 24 24" fill="none" stroke="{ink}" stroke-width="1.700" stroke-linecap="round" stroke-linejoin="round">{glyph}</svg></i>' for fill, ink, glyph in DOCK)
    return f"""<!doctype html><meta charset="utf-8"><style>{STYLE}</style><body><div class="menu"><b>{app}</b><span>File</span><span>Edit</span><span>View</span><span>Window</span><span>Help</span><span class="sp"></span><span>Wed 15 Jul</span><span>9:41</span></div>
{window}<div class="dock">{dock}</div></body>"""


LIGHTS = '<div class="lights"><u></u><u></u><u></u></div>'


def items(entries, chosen):
    return "".join(f'<div class="head">{e}</div>' if isinstance(e, str) else f'<div class="item{" on" if e[1] == chosen else ""}">{icon(e[0])}{e[1]}<span class="sp"></span><span class="dim">{e[2] if len(e) > 2 else ""}</span></div>' for e in entries)


def studio():
    """The whole Mac: the film editor filling the screen under the menu bar."""
    return frame("Cutter", f'<style>{film.footage_style()}</style><div class="win" style="left:0;right:0;top:26px;height:810px;border-radius:0;box-shadow:none;background:#1b1c1f">{film.wide(LIGHTS, icon)}</div>')


# Heights that leave each window clear of the app's top bar and of whichever panel is open under it.
HEIGHTS = {"cutting": 818, "album": 510, "recipe": 340, "spending": 330}


def window(name, head, body):
    """One app's window by itself, as Peering streams it, in a shape that fills an upright phone."""
    w, h = 600, HEIGHTS[name]
    return (f'<!doctype html><meta charset="utf-8"><style>{STYLE}html,body{{width:{w}px;height:{h}px;background:#000}}.lights{{padding:0}}</style><body>'
            f'<div style="width:{w}px;height:{h}px;border-radius:14px;overflow:hidden;background:#fff;display:flex;flex-direction:column">{f"""<div class="tool">{LIGHTS}{head}</div>""" if head else ""}{body}</div></body>')


def cutting():
    return window("cutting", "", f'<style>{film.footage_style()}</style>{film.tall(LIGHTS, icon)}')


def album():
    tracks = [("Harbour Lights", "4:12"), ("Low Water", "3:38"), ("Slow Tide", "5:06"), ("Salt on the Glass", "2:54"), ("Ferry, 6 am", "3:47")]
    rows = "".join(f'<div style="display:flex;align-items:center;height:38px;border-radius:8px;padding:0 14px;font-size:15px;{"background:#3b6ea8;color:#fff" if i == 2 else "background:#f6f6f8" if i % 2 else ""}"><span style="width:34px;opacity:.6">{i + 1}</span><b style="font-weight:550">{n}</b><span class="sp"></span><span style="opacity:.65">{t}</span></div>' for i, (n, t) in enumerate(tracks))
    head = f'{icon("left")}<h1 style="font-size:17px">Albums</h1><span class="sp"></span><div class="field" style="width:190px">{icon("search")}Search</div>{icon("list")}'
    return window("album", head, f'''<div style="padding:24px 30px"><div style="display:flex;gap:26px;margin-bottom:18px"><div style="width:206px;height:206px;border-radius:10px;overflow:hidden;box-shadow:0 8px 22px rgba(0,0,0,.25);flex:none">{COVERS[0][2]}</div><div style="padding-top:14px"><div style="font-size:34px;font-weight:750;letter-spacing:-.02em">Slow Tide</div><div style="font-size:20px;color:#3b6ea8;margin:2px 0 8px">Paper Harbour</div><div class="dim" style="font-size:14px">Folk, 2024, 33 minutes</div><div style="display:flex;gap:10px;margin-top:30px;font-size:15px"><div style="background:#3b6ea8;color:#fff;border-radius:9px;padding:9px 24px;font-weight:600;display:flex;gap:8px;align-items:center">{icon("play")}Play</div><div style="background:#ececef;border-radius:9px;padding:9px 20px;font-weight:600">Shuffle</div></div></div></div>
{rows}</div>''')


TICK = '<svg width="13" height="13" viewBox="0 0 18 18" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9.500l4 4 8-9"/></svg>'


def recipe():
    things = [("Four lemons, unwaxed", True), ("Butter, 250 g, soft", True), ("Six eggs", False), ("Candles, an eight and a four", False)]
    ticks = "".join(f'<div style="display:flex;align-items:center;gap:13px;height:39px;{"color:#a0a0a6;text-decoration:line-through" if done else ""}"><div style="width:23px;height:23px;border-radius:50%;flex:none;display:grid;place-items:center;{"background:#d9a441" if done else "box-shadow:inset 0 0 0 1.5px #b9b9c0"}">{TICK if done else ""}</div>{n}</div>' for n, done in things)
    cells = [("Layer", "Oven", "Minutes"), ("First", "170\u00b0", "28"), ("Second", "170\u00b0", "28"), ("Top", "165\u00b0", "32")]
    table = "".join(f'<div style="display:flex;border-top:1px solid #dcdce1;font-weight:{600 if r == 0 else 400}">' + "".join(f'<div style="flex:1;padding:9px 13px;border-left:1px solid #dcdce1">{c}</div>' for c in row) + "</div>" for r, row in enumerate(cells))
    head = f'{icon("left")}<h1 style="font-size:17px">Kitchen</h1><span class="sp"></span>{icon("text")}{icon("check")}{icon("table")}{icon("share")}'
    return window("recipe", head, f'''<div style="padding:13px 42px;font-size:20px;line-height:1.45"><div style="font-size:35px;font-weight:750;letter-spacing:-.02em;margin-bottom:12px">Lemon cake for Saturday</div>{ticks}
<p style="margin:16px 0">Three layers. Leo brings the<span style="display:inline-block;width:2.500px;height:25px;background:#3478d6;vertical-align:-5px;margin-left:2px"></span></p><p style="margin-bottom:18px">For Grandma\u2019s 84th. Bake on Wednesday, ice on Friday night, and keep it well away from Biscuit.</p><div style="border:1px solid #dcdce1;border-top:0;border-left:0;font-size:17px;margin-bottom:18px">{table}</div><p>Icing: 200 g sugar and the juice of one lemon.</p></div>''')


def spending():
    months, tones = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul"], ["#2f5f9f", "#6d96c8", "#b3c8e2"]
    lines = [("Rent", 820, 0), ("Food", 340, 31), ("Energy", 118, 24), ("Trains", 95, 22), ("Bike", 60, 17), ("Films", 45, 9), ("Garden", 38, 14), ("Phone", 24, 0), ("Gifts", 52, 26), ("Vet", 40, 19), ("Coast trip", 180, 60)]
    table = [(n, [b + (s * (i * 7 + len(n) * 3) % (2 * s + 1) - s if s else 0) for i in range(7)]) for n, b, s in lines]
    totals = [sum(v[i] for _, v in table) for i in range(7)]
    scale = 0.078
    stacks = "".join(f'<div style="flex:1;display:flex;flex-direction:column;justify-content:flex-end;align-items:center"><div style="font-size:13px;font-weight:600;margin-bottom:5px">{totals[i]:,}</div>' + "".join(f'<div style="width:46px;height:{h * scale:.0f}px;background:{tones[k]};{"border-radius:5px 5px 0 0" if k == 2 else ""}"></div>' for k, h in ((2, totals[i] - table[0][1][i] - table[1][1][i]), (1, table[1][1][i]), (0, 820))) + f'<div class="dim" style="margin-top:7px;font-size:13.5px">{m}</div></div>' for i, m in enumerate(months))
    key = "".join(f'<span style="display:flex;align-items:center;gap:7px"><span style="width:11px;height:11px;border-radius:3px;background:{c}"></span>{n}</span>' for n, c in zip(["Rent", "Food", "All the rest"], tones))
    head = f'<h1 style="font-size:17px">Home budget</h1><span class="sp"></span>{icon("table")}{icon("chart")}{icon("text")}{icon("share")}{icon("plus")}'
    return window("spending", head, f'''<div style="padding:18px 22px"><div style="display:flex;align-items:center;gap:16px;margin-bottom:14px;color:#55565b;font-size:14px"><span style="font-size:21px;font-weight:700;color:#1d1d1f">Spent each month</span><span class="sp"></span>{key}</div><div style="display:flex;height:198px">{stacks}</div></div>''')


def desk(app, windows):
    """A whole screen of overlapping windows, back to front, for an iPad, where a single window blown up looks crude."""
    panes = "".join(f'<div style="position:absolute;left:{x}px;top:{y}px;zoom:{zoom};border-radius:14px;box-shadow:0 0 0 .5px rgba(0,0,0,.35),0 24px 60px rgba(15,25,45,.38)">{scene().partition("<body>")[2].rpartition("</body>")[0]}</div>' for scene, x, y, zoom in windows)
    return frame(app, f"<style>.lights{{padding:0}}</style>{panes}")


def writing():
    return desk("Notes", [(album, 700, 200, 1.1), (recipe, 90, 60, 1.25)])


def planning():
    return desk("Sheets", [(album, 740, 210, 1.05), (spending, 80, 60, 1.35)])


SCENES = {f.__name__: f for f in (studio, cutting, album, recipe, spending, writing, planning)}
ICON_NAMES = {"Cutter": 2, "Notes": 3, "Music": 4, "Sheets": 5}


def shoot(page, target, size, scale):
    source = f"{HERE}/.{os.path.relpath(target, HERE).replace(os.sep, '-')}.html"
    with open(source, "w") as file:
        file.write(page)
    subprocess.run([CHROME, "--headless=new", f"--user-data-dir={tempfile.mkdtemp()}", "--hide-scrollbars", f"--force-device-scale-factor={scale}", "--default-background-color=00000000",
                    f"--window-size={size[0]},{size[1]}", f"--screenshot={target}", f"file://{source}"], check=True, capture_output=True, timeout=120)
    os.remove(source)


def mac():
    """What a real Mac sends beside its picture: the wallpaper and the apps' icons."""
    os.makedirs(f"{HERE}/mac", exist_ok=True)
    shoot(f'<style>body{{margin:0}}</style>{dunes()}', f"{HERE}/mac/wallpaper.png", (1440, 900), 1)
    Image.open(f"{HERE}/mac/wallpaper.png").convert("RGB").save(f"{HERE}/mac/wallpaper.jpg", quality=90)
    os.remove(f"{HERE}/mac/wallpaper.png")
    tiles = "".join(f'<div style="position:absolute;left:{i * 600 + 48}px;top:48px;width:504px;height:504px;border-radius:118px;background:linear-gradient({DOCK[n][0]});display:grid;place-items:center"><svg width="320" height="320" viewBox="0 0 24 24" fill="none" stroke="{DOCK[n][1]}" stroke-width="1.700" stroke-linecap="round" stroke-linejoin="round">{DOCK[n][2]}</svg></div>' for i, n in enumerate(ICON_NAMES.values()))
    shoot(f'<style>body{{margin:0}}</style>{tiles}', f"{HERE}/mac/icons.png", (2400, 600), 1)
    sheet = Image.open(f"{HERE}/mac/icons.png")
    for i, name in enumerate(ICON_NAMES):
        sheet.crop((i * 600, 0, i * 600 + 600, 600)).resize((160, 160), Image.LANCZOS).save(f"{HERE}/mac/icon-{name}.png")
    os.remove(f"{HERE}/mac/icons.png")


THOUSANDS = {"de": ".", "es": ".", "it": ".", "pt-BR": ".", "fr": "\u202f", "ru": "\u202f"}


def told(page, language):
    """The page in another language: every run of text that has a translation is replaced whole."""
    words = WORDS.get(language, {})
    page = re.sub(r">(\d),(\d{3})<", lambda found: f">{found[1]}{THOUSANDS.get(language, ',')}{found[2]}<", page)
    return re.sub(r">([^<>]+)<", lambda found: f">{words.get(html.unescape(found[1]).strip(), found[1])}<", page)


def render(job):
    language, name = job
    shoot(told(SCENES[name](), language), f"{HERE}/desktops/{language}/{name}.png", (600, HEIGHTS[name]) if name in HEIGHTS else (1440, 900), 4)


if __name__ == "__main__":
    WORDS = json.load(open(f"{HERE}/words.json"))
    languages = sys.argv[1:] or ["en", *WORDS]
    for language in languages:
        os.makedirs(f"{HERE}/desktops/{language}", exist_ok=True)
    os.makedirs(f"{HERE}/footage", exist_ok=True)
    footage.shoot(f"{HERE}/footage")
    mac()
    with ThreadPoolExecutor(3) as pool:
        list(pool.map(render, [(language, name) for language in languages for name in SCENES]))
