"""Write one saved DataVidhya record (data/<slug>.json) as Markdown.

Usage: python build_markdown.py <record.json> --out <folder>
The HTML converter (_MD, html_to_md) is copied from the DataInterview extractor. Standard library only.
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
from html.parser import HTMLParser
from pathlib import Path


# --------------------------------------------------------------------------- HTML -> Markdown
class _MD(HTMLParser):
    """Small HTML-to-Markdown converter for the site's prose blocks."""

    BLOCK = {"p", "div", "section", "article", "header", "footer", "figure"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out: list[str] = []
        self.lists: list[list] = []          # stack of [kind, counter]
        self.pre = 0
        self.code_inline = 0
        self.link: list[str | None] = []
        self.table: list[list[list[str]]] | None = None
        self.cell: list[str] | None = None
        self.skip = 0                        # inside svg/script/style/button
        self.fence_nl = False                # opened ``` but language/newline not written yet
        # read-only CodeMirror viewers (code samples in statements): header label + gutter + one div per line
        self.divs: list[str | None] = []     # role of each open <div>: 'skip', 'cm', 'line' or None
        self.cm = 0                          # inside a .cm-editor
        self.want_label = False              # saw the header's code icon: the next .font-mono span is the language
        self.in_label = False
        self.cm_lang = ""
        # KaTeX math: a hidden MathML copy (with the LaTeX source) plus a visible HTML copy; keep only the source
        self.katex = 0                       # span depth inside a .katex
        self.katex_display = 0               # inside a .katex-display (a formula on its own line)
        self.in_tex = False
        self.tex = ""
        self.katex_html = 0                  # depth of the visible copy, 0 outside it
        self.katex_text = ["", ""]           # text of the hidden / visible copy, for formulas pasted without LaTeX source

    # helpers
    def w(self, s: str):
        if self.cell is not None:
            self.cell.append(s)
        else:
            self.out.append(s)

    def nl(self, n: int = 2):
        if self.cell is not None:
            self.cell.append(" ")
            return
        text = "".join(self.out)
        stripped = text.rstrip(" ")
        have = len(stripped) - len(stripped.rstrip("\n"))
        if stripped and have < n:
            self.out = [stripped + "\n" * (n - have)]
        elif stripped:
            self.out = [stripped]

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        cls = a.get("class", "") or ""
        if self.katex:
            if tag == "span":
                self.katex += 1
                if "katex-html" in cls and not self.katex_html:
                    self.katex_html = self.katex
            elif tag == "annotation" and "tex" in (a.get("encoding") or ""):
                self.in_tex = True
            return
        if tag == "span" and not self.skip:
            classes = cls.split()
            if "katex-display" in classes:
                self.katex_display += 1
            elif "katex" in classes:
                self.katex = 1; self.tex = ""; self.katex_html = 0; self.katex_text = ["", ""]
                return
        if tag == "div":
            role = None
            if self.skip:
                pass
            elif "cm-gutters" in cls or "cm-announced" in cls or "cm-panels" in cls:
                role = "skip"; self.skip += 1                    # line numbers, fold markers, screen-reader text
            elif "cm-editor" in cls:
                role = "cm"; self.cm += 1
                self.nl(); self.pre += 1; self.fence_nl = False
                self.w("```" + re.sub(r"[^\w+-]", "", self.cm_lang.strip().lower()) + "\n")
                self.cm_lang = ""
            elif self.cm and "cm-line" in cls:
                role = "line"
            self.divs.append(role)
            if role or self.skip or self.cm:                     # wrappers inside an editor add no breaks
                return
        if tag == "svg" and "lucide-code" in cls:
            self.want_label = True
        if tag == "span" and self.want_label and "font-mono" in cls and not self.skip:
            self.in_label = True; self.cm_lang = ""
            return
        if tag in ("svg", "script", "style", "button", "noscript"):
            self.skip += 1
            return
        if self.skip:
            return
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self.nl(); self.w("#" * max(3, int(tag[1])) + " ")   # keep below the file's ## sections
        elif tag in self.BLOCK:
            if not self.lists:
                self.nl()
        elif tag == "br":
            if not self.cm:                                      # an empty CodeMirror line holds a <br>
                self.w("  \n")
        elif tag == "hr":
            self.nl(); self.w("---"); self.nl()
        elif tag in ("strong", "b"):
            self.w("**")
        elif tag in ("em", "i"):
            self.w("*")
        elif tag == "code":
            if not self.pre:
                self.code_inline += 1; self.w("`")
            elif self.fence_nl:
                m = re.search(r"language-([\w+-]+)", a.get("class", "") or "")
                if m:
                    self.w(m.group(1))
        elif tag == "pre":
            self.nl(); self.pre += 1
            m = re.search(r"language-([\w+-]+)", a.get("class", "") or "")
            self.w("```" + (m.group(1) + "\n" if m else ""))
            self.fence_nl = not m
        elif tag in ("ul", "ol"):
            if not self.lists:
                self.nl()
            else:
                self.nl(1)
            self.lists.append([tag, 0])
        elif tag == "li":
            self.nl(1)
            indent = "".join("   " if k == "ol" else "  " for k, _ in self.lists[:-1])
            if self.lists and self.lists[-1][0] == "ol":
                self.lists[-1][1] += 1
                self.w(f"{indent}{self.lists[-1][1]}. ")
            else:
                self.w(f"{indent}- ")
        elif tag == "blockquote":
            self.nl(); self.w("> ")
        elif tag == "a":
            self.link.append(a.get("href")); self.w("[")
        elif tag == "img":
            alt = a.get("alt", "")
            src = a.get("src", "")
            if src:
                self.w(f"![{alt}]({src})")
        elif tag == "table":
            self.nl(); self.table = []
        elif tag == "tr" and self.table is not None:
            self.table.append([])
        elif tag in ("td", "th") and self.table is not None:
            self.cell = []

    def handle_endtag(self, tag):
        if self.katex:
            if tag == "annotation":
                self.in_tex = False
            elif tag == "span":
                if self.katex == self.katex_html:
                    self.katex_html = 0
                self.katex -= 1
                if not self.katex:
                    tex = self.tex.strip()
                    if tex and self.katex_display:
                        self.nl(); self.w(f"$$\n{tex}\n$$"); self.nl()
                    elif tex:
                        self.w(f"${tex}$")
                    else:
                        self.w((self.katex_text[0] or self.katex_text[1]).strip())
            return
        if tag == "span" and self.katex_display and not self.skip:
            # a .katex-display wraps exactly one .katex; its closing tag comes right after it
            self.katex_display -= 1
        if tag == "div" and self.divs:
            role = self.divs.pop()
            if role == "skip":
                self.skip = max(0, self.skip - 1); return
            if role == "line":
                self.w("\n"); return
            if role == "cm":
                self.cm -= 1; self.pre = max(0, self.pre - 1)
                text = "".join(self.out).rstrip("\n")
                self.out = [text + "\n```"]
                self.nl(); return
            if self.cm:
                return
        if tag == "span" and self.in_label:
            self.in_label = False; self.want_label = False
            return
        if tag in ("svg", "script", "style", "button", "noscript"):
            self.skip = max(0, self.skip - 1)
            return
        if self.skip:
            return
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self.nl()
        elif tag in self.BLOCK:
            if not self.lists:
                self.nl()
        elif tag in ("strong", "b"):
            self.w("**")
        elif tag in ("em", "i"):
            self.w("*")
        elif tag == "code":
            if not self.pre and self.code_inline:
                self.code_inline -= 1; self.w("`")
        elif tag == "pre":
            if self.fence_nl:
                self.w("\n"); self.fence_nl = False
            self.pre = max(0, self.pre - 1)
            text = "".join(self.out).rstrip("\n")
            self.out = [text + "\n```"]
            self.nl()
        elif tag in ("ul", "ol"):
            if self.lists:
                self.lists.pop()
            if not self.lists:
                self.nl()
        elif tag == "blockquote":
            self.nl()
        elif tag == "a":
            href = self.link.pop() if self.link else None
            self.w(f"]({href})" if href else "]")
        elif tag in ("td", "th") and self.table is not None and self.cell is not None:
            self.table[-1].append(re.sub(r"\s+", " ", "".join(self.cell)).strip().replace("|", "\\|"))
            self.cell = None
        elif tag == "table" and self.table is not None:
            rows = [r for r in self.table if r]
            self.table = None
            if rows:
                width = max(len(r) for r in rows)
                rows = [r + [""] * (width - len(r)) for r in rows]
                lines = ["| " + " | ".join(rows[0]) + " |", "|" + "---|" * width]
                lines += ["| " + " | ".join(r) + " |" for r in rows[1:]]
                self.w("\n".join(lines))
            self.nl()

    def handle_data(self, data):
        if self.katex:
            if self.in_tex:
                self.tex += data
            else:
                self.katex_text[bool(self.katex_html)] += data
            return
        if self.in_label:
            self.cm_lang += data
            return
        if self.skip:
            return
        if self.pre:
            if self.fence_nl or not "".join(self.out[-1:]).endswith("\n") and "".join(self.out).rstrip(" ").endswith(("```",)) :
                self.w("\n"); self.fence_nl = False
            self.w(data)
            return
        data = re.sub(r"\s+", " ", data)
        if not data.strip() and (not self.out or "".join(self.out[-1:]).endswith(("\n", " "))):
            return
        self.w(data)


def html_to_md(fragment: str | None) -> str:
    if not fragment:
        return ""
    p = _MD()
    p.feed(fragment)
    p.close()
    text = "".join(p.out)
    text = re.sub(r"[ \t]+\n", "\n", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()          # entities were already decoded by the parser (convert_charrefs)



# --------------------------------------------------------------------------- Coding Problems
LANGS = {"pyspark": ("PySpark", "python"), "python": ("Python", "python"), "sql": ("PostgreSQL", "sql"),
         "dbt": ("dbt", "sql"), "scala": ("Scala", "scala")}          # site's name: label (as in run.ps1), code block language


def rich(text: str, level: int = 5) -> str:
    """Site text that is either HTML or Markdown, as Markdown with its headings no higher than `level`."""
    if re.search(r"</(p|ul|ol|li|h[1-6]|pre|div|table)>", re.sub(r"```.*?```|`[^`\n]*`", "", text, flags=re.S)):
        text = re.sub(r"^```markup$", "```", html_to_md(text), flags=re.M)
    out, fence = [], False
    for line in text.replace("\r\n", "\n").strip().split("\n"):
        if line.lstrip().startswith("```"):
            fence = not fence
        m = None if fence else re.match(r"(#{1,6})\s+(.*)", line)
        out.append("#" * max(level, len(m.group(1))) + " " + m.group(2) if m else line)
    return "\n".join(out)


def code(lang: str, text: str) -> str:
    return f"```{LANGS.get(lang, ('', ''))[1]}\n{text.replace(chr(13), '').strip(chr(10)).rstrip()}\n```"


def render_coding(q: dict, chosen: list[str]) -> str:
    """chosen: languages to write; a problem that has none of them is written with all of its own."""
    langs = [x for x in LANGS if x in q["languages"] and x in chosen] or [x for x in LANGS if x in q["languages"]] or q["languages"]
    label = lambda x: LANGS.get(x, (x,))[0]
    facts = [("Difficulty", q["difficulty"].capitalize()), ("Companies", ", ".join(q.get("companies") or [])),
             ("Topics", ", ".join(q.get("topics") or [])), ("Languages", ", ".join(map(label, langs))),
             ("Source", f"<{q['url']}>"), ("Saved", q.get("savedAt", ""))]
    # the site names each schema table in a comment after it; show the name above instead
    text = re.sub(r"((?:^\|.*\n)+)\s*<!-- table: (.+?) -->", r"**\2**\n\n\1", rich(q["description"], 3) + "\n", flags=re.M)
    out = [f"# {q['title']}", "\n".join(f"- **{k}:** {v}" for k, v in facts if v), "## Question", text.strip()]
    if q.get("hints"):
        out.append("### Hints")
        for i, h in enumerate(q["hints"], 1):
            out += [f"#### Hint {i}", rich(h)]
    starters = [s for x in langs for s in q.get("starters", []) if s["language"] == x and (s["code"] or "").strip()]
    if starters:
        out.append("## Starter code")
        for s in starters:
            out += [f"### {label(s['language'])}", code(s["language"], s["code"])]
    out.append("## Solution")
    sol = q.get("solution") or {}
    if not sol.get("solutions"):
        out.append(f"*Not saved: {sol.get('status', 'not fetched')}.*")
        return "\n\n".join(out) + "\n"
    for x in langs:
        found = [s for s in sol["solutions"] if s["language"] == x]
        if not found:
            out += [f"### {label(x)}", "*DataVidhya has no solution in this language.*"]
        for s in found:
            out += [f"### {label(x)}", code(x, s["code"])]
            for part in ("explanation", "complexity", "optimization"):
                body = rich(s.get(part) or "")
                if body:
                    out += [f"#### {part.capitalize()}", body]
    return "\n\n".join(out) + "\n"


# --------------------------------------------------------------------------- files
def render(q: dict, assets: str) -> str:
    facts = [("Difficulty", q.get("difficulty", "").capitalize()), ("Companies", ", ".join(q.get("companies") or [])),
             ("Topics", ", ".join(q.get("topics") or [])), ("Source", f"<{q['url']}>"), ("Saved", q.get("savedAt", ""))]
    out = [f"# {q['title']}", "\n".join(f"- **{k}:** {v}" for k, v in facts if v), "## Question"]
    for s in q["sections"]:
        out += [f"### {s['title']}", html_to_md(s["html"])]
    if q.get("guide"):
        out += ["### Approach guide", "\n".join(f"{i}. {html_to_md(h)}" for i, h in enumerate(q["guide"], 1))]
    if q.get("hints"):
        out += ["### Hints", "\n".join(f"{i}. {html_to_md(h)}" for i, h in enumerate(q["hints"], 1))]
    out.append("## Solution")
    sol = q.get("solution") or {}
    if sol.get("status") == "none on the site for this problem":
        out.append("*DataVidhya has no solution for this problem (checked " + q.get("savedAt", "") + ").*")
    elif sol.get("html"):
        if sol.get("diagram") == "saved":
            out += [f"![Reference architecture]({assets}/architecture.png)",
                    f"Editable diagram: [architecture.drawio]({assets}/architecture.drawio) (open at draw.io)"]
        elif sol.get("hasDiagram"):
            out.append("*The architecture diagram was not saved.*")
        er = sol.get("schema")
        if er:
            out.append(f"![Reference schema]({assets}/schema.png)")
            if er.get("links"):
                out.append("### Relationships\n\n| Foreign key | References | Referenced : this table |\n|---|---|---|\n"
                           + "\n".join(f"| `{k['from']}` | `{k['to']}` | {k['kind']} |" for k in er["links"]))
        elif sol.get("noSchema"):
            out.append("*DataVidhya has no schema diagram for this problem.*")
        elif sol.get("hasSchema"):
            out.append("*The schema diagram was not saved.*")
        md = html_to_md(sol["html"])
        out.append(re.sub(r"dv-fig:(\d+)", lambda m: f"{assets}/figure-{m.group(1)}.png", md))
    else:
        out.append(f"*Not saved: {sol.get('status', 'not fetched')}.*")
    return "\n\n".join(x for x in out if x) + "\n"


def write(record: Path, out: Path, languages: list[str], flat: bool) -> Path:
    q = json.loads(record.read_text(encoding="utf-8-sig"))
    folder = out if flat else out / re.sub(r"[^a-z]+", "", q.get("difficulty", "").lower() or "unknown")
    folder.mkdir(parents=True, exist_ok=True)
    figs = record.with_suffix("")                        # data/<slug>/figure-N.png
    assets = f"{q['slug']}_files"
    if figs.is_dir():
        shutil.copytree(figs, folder / assets, dirs_exist_ok=True)
    target = folder / f"{q['slug']}.md"
    text = render_coding(q, languages) if q.get("kind") == "coding" else render(q, assets)
    target.write_text(text, encoding="utf-8")
    return target


# --------------------------------------------------------------------------- indexes
MARK = "<!-- generated by extraction_script/build_markdown.py -->"
RUN_RE = re.compile(r"\d{4}-\d\d-\d\d_\d{6}(_complete|_complete_old)?")
ITEM_RE = re.compile(r"^- \[(.)\] .*?\]\([^)]*?([^/)]+)\.md\)", re.M)     # a line's box and problem


def ticks(index: Path) -> set[str]:
    return {slug for box, slug in ITEM_RE.findall(index.read_text(encoding="utf-8")) if box in "xX"} if index.exists() else set()


def index_text(title: str, notes: list[str], items: list[tuple], ticked: set[str]) -> str:
    """items: (position or None, record, folder), in list order; grouped by the problem's first topic."""
    groups: dict[str, list[str]] = {}
    for pos, q, run in items:
        topics = q.get("topics") or ["Other"]
        facts = [", ".join(q.get("companies") or []), ", ".join(topics[1:]), no_solution(q)]
        groups.setdefault(topics[0], []).append(
            f"- [{'x' if q['slug'] in ticked else ' '}] {f'{pos}. ' if pos else ''}[{q['title']}]({run}/{q['slug']}.md) · "
            + " · ".join([x for x in facts if x] + [f"[site]({q['url']})"]))
    table = ["| Topic | Count |", "|---|---|"] + [f"| {t} | {len(g)} |" for t, g in groups.items()]
    out = [f"# {title}\n{MARK}", *notes, "\n".join(table)]
    for t, g in groups.items():
        out += [f"## {t} ({len(g)})", "\n".join(g)]
    return "\n\n".join(out) + "\n"


def no_solution(q: dict) -> str:
    status = (q.get("solution") or {}).get("status", "")
    return "" if status == "ok" else "no solution on the site" if status.startswith("none on the site") else "no solution saved"


def write_indexes(records: list[Path], base: Path, title: str, current: str):
    """<base>/<run>.md beside each run folder, and <base>/all_runs.md linking each problem to its newest copy.
    Run indexes that exist are left alone, except those of run `current`. Ticked boxes are kept; an index made new
    for a full copy starts with every box ticked anywhere in <base>."""
    by_address = title.endswith("By address")           # no list, so no positions
    order = {} if by_address else {r.stem: i for i, r in enumerate(records, 1)}
    runs = sorted(d for d in base.iterdir() if d.is_dir() and RUN_RE.fullmatch(d.name))
    held = {d.name: {f.stem for f in d.glob("*.md")} for d in runs}
    cache: dict[str, dict | None] = {}

    def load(slug):
        if slug not in cache:
            f = records[0].parent / f"{slug}.json"
            cache[slug] = json.loads(f.read_text(encoding="utf-8-sig")) if f.exists() else None
        return cache[slug]

    def rows(where: dict[str, str]) -> list[tuple]:        # problem: folder, as index_text items
        slugs = sorted(where, key=lambda s: (order.get(s, len(order) + 1), s))
        return [(order.get(s), load(s), where[s]) for s in slugs if load(s)]

    anywhere = set().union(*(ticks(f) for f in base.glob("*.md") if f.stem == "all_runs" or RUN_RE.fullmatch(f.stem)))
    for name, slugs in held.items():
        index, full = base / f"{name}.md", "_complete" in name
        if not slugs or index.exists() and not name.startswith(current):
            continue
        note = "Every problem of this list." if full else "Only the problems this run added; `all_runs.md` lists them all."
        mine = ticks(index) if index.exists() or not full else anywhere
        index.write_text(index_text(f"{title} ({len(slugs)}) · {'complete' if full else 'run'} {name[:17]}", [note],
                                    rows(dict.fromkeys(slugs, name)), mine), encoding="utf-8")
    newest = {}
    for name in sorted(held, key=lambda n: (n.endswith("_complete"), n)):   # the full copy wins, then the newest run
        if not name.endswith("_old"):
            newest.update(dict.fromkeys(held[name], name))
    if newest:
        target = base / "all_runs.md"
        saved = sum(s in newest for s in order)
        note = f"{saved} of {len(order)} problems of the list saved so far." if not by_address else "Every problem saved by address."
        target.write_text(index_text(f"{title} ({len(newest)}) · all runs", [note], rows(newest), ticks(target) if target.exists() else anywhere), encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("record", type=Path, nargs="?")
    ap.add_argument("--records", type=Path, help="a text file with one record path per line, instead of a single record")
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--flat", action="store_true", help="write straight into --out, without a difficulty folder")
    ap.add_argument("--languages", default=",".join(LANGS), help="Coding Problems: which to write, comma separated")
    ap.add_argument("--index", metavar="TITLE", help="write the indexes of the choices folder --out, for the list in --records")
    ap.add_argument("--run", default="", help="with --index: the run whose indexes to refresh")
    a = ap.parse_args()
    records = [Path(x) for x in a.records.read_text(encoding="utf-8-sig").splitlines() if x] if a.records else [a.record]
    if a.index:
        write_indexes(records, a.out, a.index, a.run)
        return
    for r in records:
        print(write(r, a.out, a.languages.split(","), a.flat))


if __name__ == "__main__":
    main()
