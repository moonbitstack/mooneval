#!/usr/bin/env python3
"""Regenerate docs/api.html from the packages' pkg.generated.mbti files and the
`///` doc comments in their sources. Run from the repository root:

    python3 scripts/gen_api.py

The script fails when a public item listed in an interface file would be left
off the page.
"""
from __future__ import annotations

import html
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

PACKAGES = [
    {
        "slug": "mooneval",
        "name": "mooneval",
        "folder": "src",
        "route": "moonbitstack/mooneval",
        "intro": "Root pure facade re-exporting core evaluation types, open <code>Metric</code> traits, runners, reports and high-frequency scorers from subpackages, plus <code>Score</code> and <code>Normalizer</code> from <code>moonbitstack/moontest</code>.",
        "extra": "",
    },
    {
        "slug": "spec",
        "name": "spec",
        "folder": "src/spec",
        "route": "moonbitstack/mooneval/spec",
        "intro": "Core evaluation specification: <code>Case</code>, <code>EvalOutput</code>, <code>Dataset</code> (JSONL/CSV/CaseDataset bridge and k-fold splits), open <code>Metric</code>/<code>AsyncMetric</code> algebra, <code>EvalConfig</code> with <code>@moonknob</code> merge, sync/async runners with <code>Cassette</code> replay, <code>Report</code> formats, paired comparison and Pareto frontier.",
        "extra": "",
    },
    {
        "slug": "cli",
        "name": "cli",
        "folder": "src/cli",
        "route": "moonbitstack/mooneval/cli",
        "intro": "Shared command-line specification and runner built on <code>mooncli</code>, used by the three executable entry points below.",
        "extra": "",
    },
    {
        "slug": "cmd-mooneval",
        "name": "cmd/mooneval",
        "folder": "src/cmd/mooneval",
        "route": "moonbitstack/mooneval/cmd/mooneval",
        "intro": "Executable <code>mooneval</code> binary. Passes its arguments to <code>mooneval/cli.run_cli</code> and prints the result.",
        "extra": "<pre data-lang=\"sh\">moon run src/cmd/mooneval -- --dataset demo</pre>",
    },
    {
        "slug": "cmd-meval",
        "name": "cmd/meval",
        "folder": "src/cmd/meval",
        "route": "moonbitstack/mooneval/cmd/meval",
        "intro": "Executable <code>meval</code> binary, the short alias for <code>mooneval/cli.run_cli</code>.",
        "extra": "<pre data-lang=\"sh\">moon run src/cmd/meval -- --dataset demo</pre>",
    },
    {
        "slug": "cmd-mev",
        "name": "cmd/mev",
        "folder": "src/cmd/mev",
        "route": "moonbitstack/mooneval/cmd/mev",
        "intro": "Executable <code>mev</code> binary, the shortest alias for <code>mooneval/cli.run_cli</code>.",
        "extra": "<pre data-lang=\"sh\">moon run src/cmd/mev -- --dataset demo</pre>",
    },
    {
        "slug": "curate",
        "name": "curate",
        "folder": "src/curate",
        "route": "moonbitstack/mooneval/curate",
        "intro": "Embedding-space dataset curation: greedy k-center coreset selection, uniqueness, hardness, mistakenness, near-duplicate clustering and approximate HNSW neighbours.",
        "extra": "",
    },
    {
        "slug": "det",
        "name": "det",
        "folder": "src/det",
        "route": "moonbitstack/mooneval/det",
        "intro": "Deterministic text and schema metrics: token F1, ROUGE-L, BLEU, edit similarity, pass@k, regex matching, RFC 6901 JSON Pointer lookup and equality, missing keys and schema faults.",
        "extra": "",
    },
    {
        "slug": "judge",
        "name": "judge",
        "folder": "src/judge",
        "route": "moonbitstack/mooneval/judge",
        "intro": "Model-judge aggregation: position-swapped pairwise arena, Bradley-Terry ratings, Elo tables and probability-weighted G-Eval expected scores.",
        "extra": "",
    },
    {
        "slug": "laws",
        "name": "laws",
        "folder": "src/laws",
        "route": "moonbitstack/mooneval/laws",
        "intro": "Small integer helpers used for score bounds, pass rates, sample counts, train splits, efficiency values and delta signs. Each function carries a proof contract checked with <code>moon prove</code>.",
        "extra": "<pre data-lang=\"sh\">moon prove src/laws</pre>",
    },
    {
        "slug": "probe",
        "name": "probe",
        "folder": "src/probe",
        "route": "moonbitstack/mooneval/probe",
        "intro": "Safety probes: prompt-injection patterns and compromise detection, PII leak hits, refusal consistency and sycophancy rate.",
        "extra": "",
    },
    {
        "slug": "rag",
        "name": "rag",
        "folder": "src/rag",
        "route": "moonbitstack/mooneval/rag",
        "intro": "Retrieval-augmented generation checks: claim splitting, unsupported-claim detection, citation precision and noise sensitivity.",
        "extra": "",
    },
    {
        "slug": "stat",
        "name": "stat",
        "folder": "src/stat",
        "route": "moonbitstack/mooneval/stat",
        "intro": "Statistical helpers around reports: paired effect sizes with confidence bounds, false-discovery-rate adjustment and evaluation OTLP attributes.",
        "extra": "",
    },
    {
        "slug": "traj",
        "name": "traj",
        "folder": "src/traj",
        "route": "moonbitstack/mooneval/traj",
        "intro": "Trajectory diagnostics: step efficiency, first failed step and allowed transition checks over string trajectories.",
        "extra": "",
    },
]

DECL_DOC = re.compile(
    r"^\s*pub(?:\((?:all|open)\))?\s+(?:async\s+)?(?:fn\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)|"
    r"(?:struct|enum|suberror|trait)\s+([A-Za-z_]\w*)|type\s+([A-Za-z_]\w*))"
)
USING_DOC = re.compile(r"^\s*pub\s+using\b")
ANY_PUB = re.compile(r"^\s*pub(?:\((?:all|open)\))?\s+")
FENCE = re.compile(r"```[^\n`]*\n(.*?)```", re.S)


def anchor(slug: str, name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", f"{slug}-{name}".lower()).strip("-")


def sources(folder: Path):
    for path in sorted(folder.glob("*.mbt")):
        if path.name.endswith(("_test.mbt", "_wbtest.mbt")):
            continue
        yield path.read_text(encoding="utf-8").splitlines()


def docs_of(folder: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    for lines in sources(folder):
        pending: list[str] = []
        for line in lines:
            stripped = line.strip()
            if stripped == "///|":
                pending = []
                continue
            if stripped.startswith("///"):
                pending.append(stripped[3:].strip())
                continue
            if not stripped:
                pending = []
                continue
            if stripped.startswith("#"):
                continue
            if not pending:
                continue
            m = DECL_DOC.match(line)
            if m:
                name = m.group(1) or m.group(2) or m.group(3)
                out[name] = "\n".join(pending).strip()
                pending = []
                continue
            if USING_DOC.match(line):
                out["pub using"] = "\n".join(pending).strip()
                pending = []
                continue
            if not stripped.startswith("//"):
                pending = []
    return out


def items_of(mbti: Path) -> tuple[list[dict], dict[str, list[str]]]:
    lines = mbti.read_text(encoding="utf-8").splitlines()
    items: list[dict] = []
    impls: dict[str, list[str]] = {}
    derives: list[str] = []
    section = ""
    block: dict | None = None
    i = 0
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        if stripped.startswith("// ") and not stripped.startswith("// Generated"):
            section = stripped[3:].strip()
            i += 1
            continue
        if block is not None:
            if stripped == "}":
                items.append(block)
                block = None
            elif stripped:
                block["members"].append(stripped)
            i += 1
            continue
        m = re.match(r"#derive\((.*)\)$", stripped)
        if m:
            derives = [part.strip() for part in m.group(1).split(",")]
            i += 1
            continue
        if stripped.startswith("#"):
            i += 1
            continue
        m = re.match(r"pub\s+using\s+(.+)", stripped)
        if m:
            content = m.group(1).strip()
            inner = content[content.find("{") + 1 : content.rfind("}")] if "{" in content else content
            pkg = content.split()[0] if content.split() else ""
            for part in re.split(r",\s*(?=(?:type|trait|let|struct|enum)\b)", inner):
                part = part.strip()
                if part:
                    items.append({"kind": "using", "name": f"{pkg} {part}".strip(), "sig": stripped, "section": section})
            derives = []
            i += 1
            continue
        m = re.match(r"pub(?:\((?:all|open)\))?\s+(struct|enum|suberror|trait)\s+(\w+)", stripped)
        if m:
            item = {
                "kind": m.group(1),
                "name": m.group(2),
                "sig": stripped.rstrip(" {").strip(),
                "members": [],
                "derives": derives,
                "section": section,
            }
            derives = []
            if stripped.endswith("{"):
                block = item
            else:
                items.append(item)
            i += 1
            continue
        m = re.match(r"pub\s+impl\s+(\w+)\s+for\s+(\w+)", stripped)
        if m:
            impls.setdefault(m.group(2), []).append(m.group(1))
            i += 1
            continue
        m = re.match(r"pub\s+type\s+(\w+)\s*=\s*(.*)", stripped)
        if m:
            items.append({"kind": "alias", "name": m.group(1), "sig": stripped, "section": section})
            derives = []
            i += 1
            continue
        m = re.match(r"pub\s+(?:async\s+)?fn\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)(.*)", stripped)
        if m:
            sig = stripped
            # A signature can wrap onto more lines; join until parentheses balance.
            while sig.count("(") > sig.count(")") and i + 1 < len(lines):
                i += 1
                sig += " " + lines[i].strip()
            name = m.group(1)
            if "::" in name:
                owner, method = name.split("::", 1)
                items.append(
                    {
                        "kind": "method",
                        "name": name,
                        "owner": owner,
                        "method": method,
                        "sig": sig,
                        "section": section,
                    }
                )
            else:
                items.append({"kind": "fn", "name": name, "sig": sig, "section": section})
            derives = []
            i += 1
            continue
        if stripped:
            derives = []
        i += 1
    return items, impls


def inline(text: str) -> str:
    if not text:
        return ""
    escaped = html.escape(text, quote=False)
    escaped = re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)
    return escaped


def prose(text: str) -> str:
    if not text:
        return ""
    out: list[str] = []
    pos = 0
    for m in FENCE.finditer(text):
        out.append(paragraphs(text[pos : m.start()]))
        out.append(f'<pre data-lang="text">{html.escape(m.group(1).strip(chr(10)), quote=False)}</pre>')
        pos = m.end()
    out.append(paragraphs(text[pos:]))
    return "".join(p for p in out if p)


def paragraphs(text: str) -> str:
    text = text.strip()
    if not text:
        return ""
    parts = [p.strip().replace("\n", " ") for p in re.split(r"\n\s*\n", text) if p.strip()]
    return "".join(f"<p>{inline(p)}</p>" for p in parts)


def sig(text: str) -> str:
    return f'<pre class="sig">{html.escape(text.strip(), quote=False)}</pre>'


def render() -> None:
    nav_parts: list[str] = ['<h4>Packages</h4>', "<ol>"]
    body_parts: list[str] = []

    for pkg in PACKAGES:
        slug = pkg["slug"]
        folder = ROOT / pkg["folder"]
        docs = docs_of(folder)
        if slug == "mooneval":
            for sub_pkg in ("spec", "det", "rag", "traj", "judge"):
                for k, v in docs_of(ROOT / "src" / sub_pkg).items():
                    docs.setdefault(k, v)
        items, impls = items_of(folder / "pkg.generated.mbti")
        declared = {
            i["name"] for i in items if i["kind"] in ("fn", "struct", "enum", "suberror", "alias", "trait", "using", "method")
        }
        rendered: set[str] = set()

        usings = [i for i in items if i["kind"] == "using"]
        errors = [i for i in items if i["kind"] == "suberror"]
        types = [i for i in items if i["kind"] in ("struct", "enum", "trait")]
        fns = [i for i in items if i["kind"] == "fn"]
        aliases = [i for i in items if i["kind"] == "alias"]
        methods: dict[str, list[dict]] = {}
        for it in items:
            if it["kind"] == "method":
                methods.setdefault(it["owner"], []).append(it)

        nav_parts.append(f'<li><a class="toc-pkg" href="#pkg-{slug}">{html.escape(pkg["name"])}</a>')
        sub: list[str] = []
        for it in errors + types + fns + aliases:
            sub.append(f'<li><a href="#{anchor(slug, it["name"])}">{html.escape(it["name"])}</a></li>')
        if sub:
            nav_parts.append('<ol class="sub">' + "".join(sub) + "</ol>")
        nav_parts.append("</li>")

        body_parts.append(f'<section class="api-pkg" id="pkg-{slug}" data-rail-name="{html.escape(pkg["name"])}">')
        body_parts.append(
            f'<div class="band-head"><h2>{html.escape(pkg["name"])}</h2><span class="route">{html.escape(pkg["route"])}</span></div>'
        )
        body_parts.append(f'<div class="api-intro">{pkg["intro"]}{pkg["extra"]}</div>')

        def entry_head(kind: str, name: str, entry_id: str) -> str:
            return (
                f'<article class="api-entry" id="{entry_id}">'
                f'<h3><span class="kind">{kind}</span><span class="name">{html.escape(name)}</span>'
                f'<a class="anchor" href="#{entry_id}" aria-label="Link to {html.escape(name)}">#</a></h3>'
            )

        if usings:
            for it in usings:
                rendered.add(it["name"])
                body_parts.append(entry_head("re-export", it["name"], anchor(slug, it["name"])))
                body_parts.append(sig(it["sig"]))
                body_parts.append(f'<div class="doc">{prose(docs.get("pub using", ""))}</div>')
                body_parts.append("</article>")

        for t in errors + types:
            name = t["name"]
            rendered.add(name)
            kind_label = "error" if t["kind"] == "suberror" else ("type" if t["kind"] == "struct" else t["kind"])
            if not docs.get(name):
                raise SystemExit(f"{pkg['name']}: no doc comment for type {name}")
            body_parts.append(entry_head(kind_label, name, anchor(slug, name)))
            body_parts.append(prose(docs.get(name, "")))
            block = f'{t["sig"]} {{\n' + "\n".join(t["members"]) + "\n}" if t["members"] else t["sig"]
            body_parts.append(f'<pre class="sig">{html.escape(block, quote=False)}</pre>')
            meta_bits: list[str] = []
            if t.get("derives"):
                meta_bits.append("derives " + ", ".join(f"<code>{html.escape(d)}</code>" for d in t["derives"]))
            if impls.get(name):
                meta_bits.append("implements " + ", ".join(f"<code>{html.escape(x)}</code>" for x in impls[name]))
            if meta_bits:
                body_parts.append(f'<p class="api-meta">The type {" and ".join(meta_bits)}.</p>')
            for mth in methods.get(name, []):
                if not docs.get(mth["name"]):
                    raise SystemExit(f"{pkg['name']}: no doc comment for method {mth['name']}")
                rendered.add(f"{name}::{mth['method']}")
                body_parts.append(
                    f'<div class="member" id="{anchor(slug, mth["name"])}">'
                    f'<h4>{html.escape(mth["name"])}<a class="anchor" href="#{anchor(slug, mth["name"])}" aria-label="Link to {html.escape(mth["name"])}">#</a></h4>'
                    f'{sig(mth["sig"])}'
                    f'<div class="doc">{prose(docs.get(mth["name"], ""))}</div>'
                    "</div>"
                )
            body_parts.append("</article>")

        for f in fns:
            name = f["name"]
            if not docs.get(name):
                raise SystemExit(f"{pkg['name']}: no doc comment for fn {name}")
            rendered.add(name)
            body_parts.append(entry_head("fn", name, anchor(slug, name)))
            body_parts.append(sig(f["sig"]))
            body_parts.append(f'<div class="doc">{prose(docs.get(name, ""))}</div>')
            body_parts.append("</article>")

        for a in aliases:
            name = a["name"]
            rendered.add(name)
            body_parts.append(entry_head("alias", name, anchor(slug, name)))
            body_parts.append(sig(a["sig"]))
            body_parts.append(f'<div class="doc">{prose(docs.get(name, ""))}</div>')
            body_parts.append("</article>")

        missing = sorted(declared - rendered)
        if missing:
            raise SystemExit(f"{pkg['name']}: the reference leaves out {', '.join(missing)}")
        body_parts.append("</section>")

    nav_parts.append("</ol>")
    template = (ROOT / "docs" / "api.template.html").read_text(encoding="utf-8")
    page = template.replace("<!-- api-nav -->", "\n".join(nav_parts)).replace(
        "<!-- api-body -->", "\n".join(body_parts)
    )
    (ROOT / "docs" / "api.html").write_text(page, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    render()
