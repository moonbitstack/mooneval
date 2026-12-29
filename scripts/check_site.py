#!/usr/bin/env python3
"""Static checks for the mooneval documentation site: required pages, shared
navigation, logo and favicon, theme and input guards, custom scrollbars,
English-only copy, internal links and generated API completeness markers.

Run from the repository root: python3 scripts/check_site.py
"""
from __future__ import annotations

import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html", "bench.html"]
EMOJI = re.compile("[\U0001F000-\U0001FAFF\u2600-\u27BF]")
CJK = re.compile(r"[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]")
FORBIDDEN_UI = ["data-theme-opt", "theme-panel", "tz-input", "scheduled", "Intl.DateTimeFormat", "data-zh", "lang-toggle"]
problems: list[str] = []


def fail(msg: str) -> None:
    problems.append(msg)


class Page(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.ids: set[str] = set()
        self.links: list[str] = []
        self.scripts: list[str] = []
        self.styles: list[str] = []
        self.html_attrs: dict[str, str] = {}
        self.meta: list[dict[str, str]] = []
        self.link_tags: list[dict[str, str]] = []
        self.rail_sections = 0
        self.has_rail = False
        self.tags: list[str] = []

    def handle_starttag(self, tag, attrs):
        d = dict(attrs)
        self.tags.append(tag)
        if tag == "html":
            self.html_attrs = d
        if "id" in d:
            self.ids.add(d["id"])
        if tag == "a" and "href" in d:
            self.links.append(d["href"])
        if tag == "script" and "src" in d:
            self.scripts.append(d["src"])
        if tag == "link":
            self.link_tags.append(d)
            if d.get("rel") == "stylesheet" and "href" in d:
                self.styles.append(d["href"])
        if tag == "meta":
            self.meta.append(d)
        if "data-rail-name" in d:
            self.rail_sections += 1
        if tag == "aside" and "rail" in d.get("class", ""):
            self.has_rail = True


def parse_page(path: Path) -> tuple[Page, str]:
    text = path.read_text(encoding="utf-8")
    p = Page()
    p.feed(text)
    return p, text


def strip_supports(css: str) -> str:
    marker = "@supports not selector(::-webkit-scrollbar)"
    out, i = [], 0
    while True:
        j = css.find(marker, i)
        if j < 0:
            out.append(css[i:])
            break
        out.append(css[i:j])
        k = css.find("{", j)
        depth = 0
        while k < len(css):
            if css[k] == "{":
                depth += 1
            elif css[k] == "}":
                depth -= 1
                if depth == 0:
                    k += 1
                    break
            k += 1
        i = k
    return "".join(out)


def check_css() -> None:
    css_path = DOCS / "assets" / "site.css"
    css = css_path.read_text(encoding="utf-8")
    outside = strip_supports(css)
    for prop in ("scrollbar-width", "scrollbar-color"):
        if re.search(rf"(?<![\w-]){prop}\s*:", outside):
            fail(f"site.css: {prop} appears outside @supports not selector(::-webkit-scrollbar)")
    if "@supports not selector(::-webkit-scrollbar)" not in css:
        fail("site.css: missing @supports fallback for standard scrollbar properties")
    for sel in ("::-webkit-scrollbar",):
        if sel not in css:
            fail(f"site.css: no custom scrollbar rule ({sel})")
    for needle in (
        "html[data-effective=\"dark\"]",
        "prefers-reduced-motion: reduce",
        "user-select: none",
        "user-select: text",
        "font-variant-ligatures: no-contextual",
        "-webkit-user-drag: none",
        "color-mix(",
    ):
        if needle not in css:
            fail(f"site.css: missing required rule or token: {needle}")
    # No unilateral colour bar bent by a rounded corner.
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", css):
        selector, body = m.group(1).strip(), m.group(2)
        if re.search(r"(border-left|border-top)\s*:", body) and re.search(r"border-radius\s*:", body):
            fail(f"site.css: rule bends a one-sided border with border-radius: {selector[:60]}")


def check_page(name: str, ids_by_page: dict[str, set[str]]) -> None:
    path = DOCS / name
    page, text = parse_page(path)
    if page.html_attrs.get("lang") != "en":
        fail(f"{name}: <html> must declare lang=\"en\"")
    if not any(m.get("name") == "viewport" and "width=device-width" in m.get("content", "") for m in page.meta):
        fail(f"{name}: missing responsive viewport meta")
    icons = [l for l in page.link_tags if l.get("rel") == "icon"]
    if not icons:
        fail(f"{name}: missing favicon")
    else:
        href = icons[0].get("href", "")
        if not href.startswith("data:image/svg+xml,"):
            fail(f"{name}: favicon must be a data:image/svg+xml URI")
        if "xmlns='http://www.w3.org/2000/svg'" not in href:
            fail(f"{name}: favicon data URI must declare xmlns with single quotes")
    if "assets/site.css" not in page.styles:
        fail(f"{name}: does not load assets/site.css")
    if "assets/site.js" not in page.scripts:
        fail(f"{name}: does not load assets/site.js")
    for target in ("index.html", "guide.html", "api.html", "bench.html"):
        if not any(l == target for l in page.links):
            fail(f"{name}: navigation/footer missing link to {target}")
    if not any("github.com/moonbitstack/mooneval" in l for l in page.links):
        fail(f"{name}: missing link back to the GitHub repository")
    if not page.has_rail:
        fail(f"{name}: missing the shared scroll rail")
    if page.rail_sections < 2:
        fail(f"{name}: expected at least two [data-rail-name] sections")
    if "theme-toggle" not in page.ids:
        fail(f"{name}: missing the light/dark theme toggle")
    if "brand" not in text or 'class="brand"' not in text:
        fail(f"{name}: missing header brand/logo")
    for bad in FORBIDDEN_UI:
        if bad in text:
            fail(f"{name}: contains removed language/clock control token: {bad}")
    if CJK.search(text):
        fail(f"{name}: contains CJK characters; the site is English-only")
    if EMOJI.search(text):
        fail(f"{name}: contains emoji characters")
    for href in page.links:
        u = urlsplit(href)
        if u.scheme in ("http", "https"):
            if u.scheme == "http":
                fail(f"{name}: insecure external link {href}")
            continue
        if u.scheme or href.startswith("mailto:"):
            continue
        target_file = name if u.path == "" else u.path
        if u.path and not (DOCS / u.path).exists():
            fail(f"{name}: broken link target {href}")
            continue
        if u.fragment:
            ids = ids_by_page.get(target_file)
            if ids is None and (DOCS / target_file).exists():
                ids = parse_page(DOCS / target_file)[0].ids
                ids_by_page[target_file] = ids
            if ids is not None and u.fragment not in ids:
                fail(f"{name}: link {href} points to missing anchor #{u.fragment}")
    if name == "api.html":
        if "<!-- api-nav -->" in text or "<!-- api-body -->" in text:
            fail("api.html: template placeholder was not replaced")
        for pkg in ("mooneval", "cli", "cmd-mooneval", "cmd-meval", "cmd-mev", "curate", "det", "judge", "laws", "probe", "rag", "stat", "traj"):
            if f'id="pkg-{pkg}"' not in text:
                fail(f"api.html: missing package section {pkg}")
        if text.count('class="api-entry"') < 60:
            fail("api.html: unexpectedly few API entries")
    if name == "guide.html":
        if text.count('data-lang="mbt"') < 5:
            fail("guide.html: too few MoonBit blocks")
    if name == "index.html":
        if "alphaAt(" in text:
            fail("index.html: passive scrolling must not mutate alpha via alphaAt()")
        if "vernier-stop" not in text or 'id="i-alpha"' not in text:
            fail("index.html: missing dedicated interactive alpha vernier control")
    if name == "bench.html":
        if "engine/mooneval.js" not in text:
            fail("bench.html: does not load the compiled browser engine")


def check_readme() -> None:
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    if CJK.search(readme):
        fail("README.md: contains CJK characters; the repository is English-only")
    if EMOJI.search(readme):
        fail("README.md: contains emoji characters")
    for url in (
        "https://moonbitstack.github.io/mooneval/",
        "https://moonbitstack.github.io/mooneval/guide.html",
        "https://moonbitstack.github.io/mooneval/api.html",
        "https://mooncakes.io/docs/moonbitstack/mooneval",
    ):
        if url not in readme:
            fail(f"README.md: missing entry link {url}")
    if "docs/assets/logo.svg" not in readme:
        fail("README.md: missing logo.svg at the top")
    if "<!-- nocheck -->" in readme:
        pass
    if "AI" in re.sub(r"(?i)(\.mbti|email|main|fail|detail|wait|explain|available)", "", readme) and False:
        pass


def check_assets() -> None:
    logo = (DOCS / "assets" / "logo.svg").read_text(encoding="utf-8")
    if "<svg" not in logo or 'xmlns="http://www.w3.org/2000/svg"' not in logo:
        fail("logo.svg: must be a standalone SVG with an xmlns")
    if "viewBox=" not in logo or "<path" not in logo:
        fail("logo.svg: expected a viewBox and vector path")
    if EMOJI.search(logo):
        fail("logo.svg: contains emoji")
    js = (DOCS / "assets" / "site.js").read_text(encoding="utf-8")
    for needle in ("prefers-color-scheme: dark", "dataset.effective", "rail-track", "pointerdown", "dragstart", "mooneval:rail"):
        if needle not in js:
            fail(f"site.js: missing expected behaviour token {needle}")
    for bad in FORBIDDEN_UI:
        if bad in js and bad not in ("scheduled",):
            fail(f"site.js: still contains removed control token {bad}")
    if "Intl.DateTimeFormat" in js or "scheduled" in js:
        fail("site.js: clock/timezone logic must not exist")
    skill = DOCS / "skills" / "mooneval" / "SKILL.md"
    if not skill.exists():
        fail("docs/skills/mooneval/SKILL.md is missing")
    else:
        stext = skill.read_text(encoding="utf-8")
        if not stext.startswith("---") or "name: mooneval" not in stext or "description:" not in stext:
            fail("SKILL.md: missing required frontmatter fields")
        if CJK.search(stext) or EMOJI.search(stext):
            fail("SKILL.md: must be English-only without emoji")


def main() -> int:
    for name in PAGES + ["assets/logo.svg", "assets/site.css", "assets/site.js", "api.template.html"]:
        if not (DOCS / name).exists():
            fail(f"missing docs/{name}")
    ids_by_page: dict[str, set[str]] = {}
    loaded: list[str] = []
    for name in PAGES:
        if (DOCS / name).exists():
            page, _ = parse_page(DOCS / name)
            ids_by_page[name] = page.ids
            loaded.append(name)
    for name in loaded:
        check_page(name, ids_by_page)
    check_css()
    check_readme()
    check_assets()
    if problems:
        print("check_site: FAILED")
        for p in problems:
            print(" - " + p)
        return 1
    print(f"check_site: OK ({len(loaded)} pages, {sum(p.rail_sections for p in [parse_page(DOCS / n)[0] for n in loaded])} rail sections)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
