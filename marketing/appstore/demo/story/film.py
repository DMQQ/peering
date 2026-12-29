"""The video editor the opening slide shows, cutting the trip film: once across a whole Mac screen, once as a window that fills an upright phone."""
import base64, math, os, random

HERE = os.path.dirname(os.path.abspath(__file__))
LENGTH = 46  # seconds of film the wide timeline shows
PLAYHEAD = 17.4

SHOTS = [("sea", 0, 7.5, "Harbour, early"), ("hills", 7.5, 5.5, "First ridge"), ("sea", 13, 9.5, "The crossing"), ("lake", 22.5, 7, "Lake, no wind"), ("hills", 29.5, 6.5, "Above the fog"), ("night", 36, 10, "Last night")]
TITLES = [(1, 5, "The coast"), (23.5, 4.5, "Day two"), (37.5, 6, "Home on Sunday")]
VOICES = [(3.2, 7, "Ada, on the pier"), (15, 6.2, "Leo, ferry deck"), (30.5, 5, "Ada, out of breath")]
SOUNDS = [(0, 12.6, "Gulls and rope"), (13, 9.5, "Ferry engine"), (23, 12.4, "Lake shore"), (36, 10, "Crickets")]
MUSIC = [(0, LENGTH, "Slow Tide, Paper Harbour")]

STYLE = """
.cut{color:#d6d7da;background:#1b1c1f;font-size:12px}
.cut .bar{display:flex;align-items:center;gap:14px;background:#26272b;border-bottom:1px solid #101113;flex:none;color:#a9abb1}
.cut .bar h1{font-size:14px;font-weight:650;color:#ececee;white-space:nowrap}
.cut .go{background:#3b6ea8;color:#fff;border-radius:7px;padding:5px 13px;font-weight:600}
.cut .code{font-variant-numeric:tabular-nums;color:#ececee;font-weight:600}
.cut .quiet{color:#85878e}
.cut .track{position:relative;border-bottom:1px solid #131416;flex:none}
.cut .clip{position:absolute;top:3px;bottom:3px;border-radius:5px;overflow:hidden;white-space:nowrap}
.cut .name{position:absolute;left:7px;top:4px;font-weight:600;color:rgba(255,255,255,.92);z-index:1}
.cut .panel{background:#212226;border-radius:0}
"""


def picture(name, small=False):
    with open(f"{HERE}/footage/{name}{'-small' if small else ''}.jpg", "rb") as file:
        return f"data:image/jpeg;base64,{base64.b64encode(file.read()).decode()}"


def footage_style():
    """Each picture once: the timeline repeats them dozens of times."""
    names = {shot[0] for shot in SHOTS}
    return STYLE + "".join(f".s-{n}{{background-image:url({picture(n, True)})}}.b-{n}{{background-image:url({picture(n)});background-size:cover;background-position:center}}" for n in names)


def wave(width, height, seed, busy, colour):
    """Speech comes in bursts, music breathes, engines hum: `busy` is how much of the time there is sound."""
    dice, bars, loud = random.Random(seed), "", 0.4
    for x in range(0, int(width), 2):
        swell = 0.55 + 0.45 * math.sin(x / 23 + seed) * math.sin(x / 61 + seed * 2)
        target = swell if math.sin(x / 17 + seed * 3) + math.sin(x / 41 + seed) > 1.6 - 3.4 * busy else 0.05
        loud += (target - loud) * 0.45
        tall = max(1, loud * dice.uniform(0.45, 1) * height)
        bars += f"M{x} {(height - tall) / 2:.1f}v{tall:.1f}"
    return f'<svg width="{width:.0f}" height="{height:.0f}" style="display:block"><path d="{bars}" stroke="{colour}" stroke-width="1.200"/></svg>'


def timeline(width, video, voice, sound, music, titles, seconds=LENGTH, ruler=24):
    """The tracks to scale, with the playhead over them."""
    scale = width / seconds

    def track(height, clips):
        return f'<div class="track" style="height:{height}px">{clips}</div>'

    def clip(start, seconds, look, inside):
        return f'<div class="clip" style="left:{start * scale:.1f}px;width:{seconds * scale - 2:.1f}px;{look}">{inside}</div>'

    def heard(clips, height, seed, busy, ground, line):
        return track(height, "".join(clip(at, long, f"background:{ground}", f'<div class="name" style="font-size:11px">{name}</div><div style="position:absolute;left:0;right:0;bottom:2px">{wave(long * scale, height - 24, seed + i, busy, line)}</div>') for i, (at, long, name) in enumerate(clips)))

    marks = "".join(f'<div style="position:absolute;left:{s * scale:.1f}px;bottom:0;height:{9 if s % 5 == 0 else 5}px;border-left:1px solid #5b5d64"></div>' + (f'<div class="quiet" style="position:absolute;left:{s * scale + 5:.1f}px;top:2px;font-size:10.5px">0:{s:02d}</div>' if s % 10 == 0 else "") for s in range(LENGTH))
    seen = "".join(clip(at, long, f"background-size:auto 100%;background-repeat:repeat-x;{'box-shadow:inset 0 0 0 2.500px #e3b34a' if name == 'The crossing' else ''}", f'<div class="name" style="text-shadow:0 1px 3px rgba(0,0,0,.8);font-size:11.5px">{name}</div>').replace('class="clip"', f'class="clip s-{shot}"') for shot, at, long, name in SHOTS)
    words = "".join(clip(at, long, "background:#5b5478", f'<div class="name" style="font-size:11px;top:50%;transform:translateY(-50%)">{name}</div>') for at, long, name in TITLES)
    head = f'<div style="position:absolute;left:{PLAYHEAD * scale:.1f}px;top:4px;bottom:0;border-left:2px solid #e9e9ec;z-index:3"><div style="position:absolute;left:-8px;top:0;width:14px;height:14px;border-radius:3px 3px 7px 7px;background:#e9e9ec"></div></div>'
    return (f'<div style="position:relative;width:{width}px;overflow:hidden;background:#1b1c1f"><div style="position:relative;height:{ruler}px;border-bottom:1px solid #131416">{marks}</div>{track(titles, words)}{track(video, seen)}'
            f'{heard(VOICES, voice, 3, 0.62, "#2c4a68", "#8db4dc")}{heard(SOUNDS, sound, 9, 0.9, "#2f5348", "#8cc3ac")}{heard(MUSIC, music, 14, 1, "#574a2c", "#d5b878")}{head}</div>')


def transport(icons, size):
    keys = {"back": '<path d="M12 3L5 8l7 5zM4 3v10"/>', "pause": '<path d="M5.500 3v10M10.500 3v10" stroke-width="2.600"/>', "next": '<path d="M4 3l7 5-7 5zM12 3v10"/>'}
    return "".join(f'<svg viewBox="0 0 16 16" width="{size}" height="{size}" fill="none" stroke="#ececee" stroke-width="1.500" stroke-linejoin="round" stroke-linecap="round">{keys[i]}</svg>' for i in icons)


TITLE_CARD = '<div style="position:absolute;left:0;right:0;bottom:7%;text-align:center;color:#fff;text-shadow:0 1px 6px rgba(0,0,0,.7);font-size:{size}px;font-weight:550">{words}</div>'


def tall(lights, icon):
    """600 wide: the picture on top, the cut under it."""
    said = TITLE_CARD.format(size=17, words="You said an hour. It has been three.")
    return f"""<div class="cut" style="display:flex;flex-direction:column;flex:1"><div class="bar" style="height:46px;padding:0 16px">{lights}<h1>Trip film</h1><span class="quiet">Edited 9:38</span><span style="flex:1"></span>{icon("text")}{icon("music")}<div class="go">Export</div></div>
<div class="b-sea" style="height:338px;position:relative;flex:none">{said}</div>
<div class="bar" style="height:46px;padding:0 18px;gap:20px;border-top:1px solid #101113"><span class="code" style="font-size:16px">0:17.12</span><span style="flex:1"></span>{transport(("back", "pause", "next"), 20)}<span style="flex:1"></span><span class="quiet" style="font-size:14px">2:46</span></div>
{timeline(600, 110, 78, 68, 62, 42, seconds=31)}</div>"""


def slider(name, value, share):
    return f'<div style="display:flex;align-items:center;gap:10px;height:26px"><span style="width:74px" class="quiet">{name}</span><div style="flex:1;height:3px;border-radius:2px;background:#3a3b41;position:relative"><div style="position:absolute;left:{share}%;top:-4.500px;width:12px;height:12px;border-radius:50%;background:#d6d7da"></div></div><span style="width:34px;text-align:right" class="code">{value}</span></div>'


def curve():
    dice = random.Random(4)
    humps = " ".join(f"L{x} {96 - 70 * (math.exp(-((x - 70) / 34) ** 2) + 0.7 * math.exp(-((x - 178) / 40) ** 2)) * dice.uniform(0.86, 1):.0f}" for x in range(0, 253, 3))
    return f'<svg viewBox="0 0 252 96" style="display:block;width:100%;background:#18191b;border-radius:6px"><path d="M0 96 {humps} L252 96Z" fill="#4a4c53"/><path d="M63 0V96M126 0V96M189 0V96M0 48H252" stroke="#2c2d32"/><path d="M0 96C60 82 84 60 126 44S200 10 252 0" fill="none" stroke="#e9e9ec" stroke-width="1.600"/></svg>'


def wide(lights, icon):
    """1440 by 838 of editor: clips, picture, colour, and the whole cut across the foot."""
    bin_clips = "".join(f'<div><div class="s-{shot}" style="height:66px;border-radius:5px;background-size:cover;position:relative{";box-shadow:0 0 0 2px #e3b34a" if name == "The crossing" else ""}"><span style="position:absolute;right:5px;bottom:3px;font-size:10px;color:#fff;text-shadow:0 0 3px #000">0:{int(long) + 9:02d}</span></div><div style="margin-top:4px;font-size:11px;white-space:nowrap;overflow:hidden">{name}</div></div>' for shot, _, long, name in SHOTS)
    said = TITLE_CARD.format(size=21, words="You said an hour. It has been three.")
    heads = "".join(f'<div class="track quiet" style="height:{h}px;display:flex;align-items:center;gap:6px;padding:0 9px;white-space:nowrap">{icon(i)}{n}</div>' for h, i, n in ((34, "text", "Titles"), (84, "disc", "Film"), (62, "person", "Voices"), (56, "clock", "Sound"), (52, "music", "Music")))
    return f"""<div class="cut" style="display:flex;flex-direction:column;flex:1"><div class="bar" style="height:44px;padding:0 16px">{lights}<h1>Trip film</h1><span class="quiet">Edited 9:38</span><span style="flex:1"></span><span class="quiet">1080p, 25 fps</span>{icon("text")}{icon("music")}{icon("share")}<div class="go">Export</div></div>
<div style="display:flex;height:436px;flex:none"><div class="panel" style="width:276px;padding:12px 14px;border-right:1px solid #101113"><div style="display:flex;gap:16px;margin-bottom:12px;font-weight:600"><span style="color:#ececee">Clips</span><span class="quiet">Sound</span><span class="quiet">Titles</span><span style="flex:1"></span><span class="quiet">214</span></div><div style="display:grid;grid-template-columns:1fr 1fr;gap:12px">{bin_clips}</div></div>
<div style="flex:1;display:flex;flex-direction:column;background:#141517"><div class="b-sea" style="margin:auto;width:672px;height:378px;position:relative">{said}</div><div style="height:44px;display:flex;align-items:center;gap:20px;padding:0 22px"><span class="code" style="font-size:15px">0:17.12</span><span style="flex:1"></span>{transport(("back", "pause", "next"), 18)}<span style="flex:1"></span><span class="quiet">2:46</span></div></div>
<div class="panel" style="width:280px;padding:12px 14px;border-left:1px solid #101113"><div style="font-weight:600;color:#ececee;margin-bottom:10px">Colour, The crossing</div>{curve()}<div style="margin-top:10px">{slider("Exposure", "+0.3", 56)}{slider("Contrast", "12", 60)}{slider("Highlights", "-24", 34)}{slider("Shadows", "+18", 64)}{slider("Warmth", "5400", 48)}{slider("Saturation", "-8", 42)}{slider("Grain", "10", 14)}</div></div></div>
<div style="display:flex;flex:1;border-top:1px solid #101113"><div style="width:104px;flex:none;border-right:1px solid #131416"><div style="height:24px;border-bottom:1px solid #131416"></div>{heads}</div>{timeline(1336, 84, 62, 56, 52, 34)}</div></div>"""
