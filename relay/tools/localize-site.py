#!/usr/bin/env python3
"""Wire the translated pages into the site: hreflang alternates, a language row in the footer,
and the sitemap. Idempotent, so it is safe to run after every edit of any page.

The translations themselves live in relay/site/<dir>/<page>.html, one file per English page.
A page with no translation carries no hreflang and no language row.

The sitemap lists every page a search engine may index and nothing else, each with the date its
file last changed in git. A date that is the same for every URL, or a priority, is read as noise.
"""
from __future__ import annotations

import datetime
import pathlib
import re
import subprocess

SITE = pathlib.Path(__file__).resolve().parent.parent / "site"
ORIGIN = "https://getpeering.app"
# directory, hreflang, name in its own language
LANGS = [
    ("de", "de", "Deutsch"),
    ("es", "es", "Español"),
    ("fr", "fr", "Français"),
    ("it", "it", "Italiano"),
    ("ja", "ja", "日本語"),
    ("ko", "ko", "한국어"),
    ("pt", "pt-BR", "Português"),
    ("ru", "ru", "Русский"),
    ("zh", "zh-Hans", "简体中文"),
]


def url(page: str, lang_dir: str | None) -> str:
    """The one URL the relay serves a page at: no `.html`, no `index`, no trailing slash."""
    prefix = f"/{lang_dir}" if lang_dir else ""
    if page == "index":
        return f"{ORIGIN}{prefix or '/'}"
    return f"{ORIGIN}{prefix}/{page.removesuffix('/index')}"


def path_of(page: str, lang_dir: str | None) -> str:
    return url(page, lang_dir)[len(ORIGIN):]


def strip(html: str) -> str:
    html = re.sub(r'<link rel="alternate" hreflang="[^"]*" href="[^"]*">\n', "", html)
    return re.sub(r'    <nav class="foot-links" aria-label="Languages">.*?</nav>\n', "", html, flags=re.S)


def process(page: str) -> None:
    present = [(None, "en", "English")] + [l for l in LANGS if (SITE / l[0] / f"{page}.html").exists()]
    if len(present) == 1:
        file = SITE / f"{page}.html"
        html = file.read_text(encoding="utf-8")
        if strip(html) != html:
            file.write_text(strip(html), encoding="utf-8")
        return
    hreflang = "".join(
        f'<link rel="alternate" hreflang="{code}" href="{url(page, d)}">\n'
        for d, code, _ in present
    ) + f'<link rel="alternate" hreflang="x-default" href="{url(page, None)}">\n'
    switcher = (
        '    <nav class="foot-links" aria-label="Languages">\n'
        + "".join(
            f'      <a href="{path_of(page, d)}" hreflang="{code}" lang="{code}">{name}</a>\n'
            for d, code, name in present
        )
        + "    </nav>\n"
    )
    for d, _, _ in present:
        file = SITE / (f"{d}/" if d else "") / f"{page}.html"
        before = file.read_text(encoding="utf-8")
        html = strip(before)
        html, n = re.subn(r'(<link rel="canonical"[^>]*>\n)', lambda m: m.group(1) + hreflang, html, count=1)
        if n != 1:
            raise SystemExit(f"{file}: no canonical link to hang hreflang on")
        html, n = re.subn(r'(    <p class="foot-fine">)', lambda m: switcher + m.group(1), html, count=1)
        if n != 1:
            raise SystemExit(f"{file}: no foot-fine paragraph to put the language row above")
        if html != before:
            file.write_text(html, encoding="utf-8")


def indexable(file: pathlib.Path) -> bool:
    robots = re.search(r'<meta name="robots" content="([^"]*)"', file.read_text(encoding="utf-8"))
    return file.name != "404.html" and not (robots and "noindex" in robots.group(1))


def last_changed(file: pathlib.Path) -> str:
    """The day the file last changed: its last commit, or today while it has uncommitted edits."""
    clean = subprocess.run(["git", "diff", "--quiet", "HEAD", "--", file], cwd=SITE).returncode == 0
    day = subprocess.run(["git", "log", "-1", "--format=%cs", "--", file], cwd=SITE, capture_output=True, text=True).stdout.strip()
    return day if clean and day else datetime.date.today().isoformat()


def sitemap() -> None:
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">']
    for page in pages():
        variants = [(d, c) for d, c in [(None, "en")] + [(d, c) for d, c, _ in LANGS]
                    if (SITE / (d or "") / f"{page}.html").exists() and indexable(SITE / (d or "") / f"{page}.html")]
        links = ""
        if len(variants) > 1:
            links = "".join(f'<xhtml:link rel="alternate" hreflang="{c}" href="{url(page, d)}"/>' for d, c in variants)
            links += f'<xhtml:link rel="alternate" hreflang="x-default" href="{url(page, None)}"/>'
        for d, _ in variants:
            out.append(f"  <url><loc>{url(page, d)}</loc><lastmod>{last_changed(SITE / (d or '') / f'{page}.html')}</lastmod>{links}</url>")
    out.append("</urlset>")
    (SITE / "sitemap.xml").write_text("\n".join(out) + "\n", encoding="utf-8")


def pages() -> list[str]:
    """Every English page, the home page first: the root's files and the blog's."""
    found = sorted(str(f.relative_to(SITE))[:-5] for pattern in ("*.html", "blog/*.html") for f in SITE.glob(pattern))
    return sorted(found, key=lambda page: (page != "index", page.startswith("blog/"), page))


if __name__ == "__main__":
    for page in pages():
        process(page)
    sitemap()
    print("done")
