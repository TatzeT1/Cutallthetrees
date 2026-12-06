#!/usr/bin/env python3
"""Erzeugt docs/CODEMAP.md (Code-Überblick für Agenten). Nur Standardbibliothek.

  python tools/codemap.py          schreibt docs/CODEMAP.md
  python tools/codemap.py --check  Exit 1, wenn die Datei veraltet ist
"""
import os
import re
import sys
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "CODEMAP.md")
HEAD = os.path.join(ROOT, "docs", "codemap_head.md")
SECTIONS = [
    ("src/core", "Reine Logik (RefCounted, keine Nodes)"),
    ("src/world", "3D-Welt/Nodes"),
    ("src/world/base", "Basis-Stationen"),
    ("src/ui", "UI/HUD"),
    ("src/autoload", "Autoloads"),
    ("src", "Wurzel"),
    ("tools", "Werkzeuge (verify, Balancing, Screenshots)"),
]
MAX_FUNCS = 4
MAX_LOADS = 2
DOC_LEN = 30
RE_CLASS = re.compile(r"^class_name\s+(\w+)")
RE_EXT = re.compile(r"^extends\s+([\w.\"/:]+)")
RE_FUNC = re.compile(r"^(?:static\s+)?func\s+([A-Za-z]\w*)\s*\(")
RE_LOAD = re.compile(r"\b(?:preload|load)\(\s*\"res://([^\"]+)\"")
RE_BB = re.compile(r"\[/?(?:b|i|code|codeblock|member|method|constant|param|signal|class|enum)[^\]]*\]")


def pascal(stem):
    return "".join(p.capitalize() for p in stem.split("_"))


def read(path):
    with open(path, encoding="utf-8", errors="replace", newline="") as f:
        return f.read().replace("\r\n", "\n")


def list_gd(folder):
    d = os.path.join(ROOT, folder)
    if not os.path.isdir(d):
        return []
    return sorted(n for n in os.listdir(d) if n.endswith(".gd") and os.path.isfile(os.path.join(d, n)))


def first_doc(lines):
    for ln in lines[:40]:
        if ln.startswith("##"):
            t = RE_BB.sub("", ln[2:]).replace("[", "").replace("]", "").strip()
            if t:
                return t if len(t) <= DOC_LEN else t[: DOC_LEN - 1].rstrip() + "…"
    return ""


def describe(folder, name):
    lines = read(os.path.join(ROOT, folder, name)).split("\n")
    nlines = len(lines) - (1 if lines and lines[-1] == "" else 0)
    cls = ext = None
    funcs, loads = [], []
    for ln in lines:
        if cls is None:
            m = RE_CLASS.match(ln)
            if m:
                cls = m.group(1)
        if ext is None:
            m = RE_EXT.match(ln)
            if m:
                ext = m.group(1)
        m = RE_FUNC.match(ln)
        if m and not m.group(1).startswith("_") and m.group(1) not in funcs:
            funcs.append(m.group(1))
        for p in RE_LOAD.findall(ln):
            base = os.path.basename(p)
            if base not in loads:
                loads.append(base)
    head = name
    if cls and cls != pascal(name[:-3]):
        head += " " + cls
    if ext and ext != "RefCounted":
        head += " (" + ext + ")"
    head += " %d" % nlines
    doc = first_doc(lines)
    out = ["- " + head + (" — " + doc if doc else "")]
    nf = {"src/core": 3, "src/world": 2, "src/world/base": 2, "src/ui": 0}.get(folder, 0)
    if funcs and nf:
        s = ", ".join(funcs[:nf])
        if len(funcs) > nf:
            s += " …+%d" % (len(funcs) - nf)
        out.append("f: " + s)
    if loads:
        loads.sort()
        s = ", ".join(loads[:MAX_LOADS])
        if len(loads) > MAX_LOADS:
            s += " …+%d" % (len(loads) - MAX_LOADS)
        out.append("->: " + s)
    return " | ".join(out)


def tests_section():
    d = os.path.join(ROOT, "test", "unit")
    items = []
    for n in sorted(os.listdir(d)):
        if n.startswith("test_") and n.endswith(".gd"):
            c = len(re.findall(r"^func test_", read(os.path.join(d, n)), re.M))
            items.append((n[5:-3], c))
    tot = sum(c for _, c in items)
    body = ", ".join("%s:%d" % it for it in items)
    return "## test/unit (%d Dateien, %d Tests; Datei test_<x>.gd, Zahl = Anzahl `func test_`)\n%s\n" % (
        len(items), tot, body)


def index(all_files):
    groups = defaultdict(lambda: defaultdict(list))
    for folder, name in all_files:
        stem = name[:-3]
        pre = stem.split("_")[0]
        groups[pre][folder].append(stem[len(pre) + 1:] if "_" in stem else "")
    short = {"src/core": "core", "src/world": "world", "src/world/base": "base",
             "src/ui": "ui", "src/autoload": "auto", "src": "src", "tools": "tools"}
    out = ["## Index Thema -> Dateien (Präfix `<thema>_<suffix>.gd`; Ordner: core=src/core, world=src/world, "
           "base=src/world/base, ui=src/ui, auto=src/autoload, tools=tools)"]
    for pre in sorted(groups):
        if sum(len(v) for v in groups[pre].values()) < 3:
            continue
        parts = []
        for folder, _ in SECTIONS:
            if folder in groups[pre]:
                sufs = sorted(groups[pre][folder])
                shown = ",".join(s or "-" for s in sufs[:8])
                if len(sufs) > 8:
                    shown += ",…+%d" % (len(sufs) - 8)
                parts.append("%s[%s]" % (short[folder], shown))
        out.append("- %s: %s" % (pre, " ".join(parts)))
    kw = ["casino", "tool", "hand_fell", "base", "tube", "gym", "world_border", "fell", "save", "i18n",
          "crew", "factory", "build", "defs", "balance", "screenshot", "smoke", "vehicle", "forest", "audio"]
    out.append("")
    out.append("## Schlüsselwort im Dateinamen -> Anzahl Dateien (Suche: `ls src/*/*<wort>*`)")
    out.append(", ".join("%s:%d" % (k, n) for k in kw
                         for n in [sum(1 for _, nm in all_files if k in nm)] if n))
    return "\n".join(out) + "\n"


def build():
    parts = [read(HEAD).rstrip("\n"), ""]
    all_files = []
    for folder, title in SECTIONS:
        names = list_gd(folder)
        if not names:
            continue
        all_files += [(folder, n) for n in names]
        parts.append("## %s/ — %s (%d Dateien; Zeile: Datei [ClassName] [(extends)] Zeilen — Doc; "
                     "f: öffentliche Funktionen; ->: preload/load)" % (folder, title, len(names)))
        parts.append("\n".join(describe(folder, n) for n in names))
        parts.append("")
    parts.append(tests_section())
    parts.append(index(all_files))
    return "\n".join(parts).rstrip("\n") + "\n"


def main():
    text = build()
    if "--check" in sys.argv:
        cur = read(OUT) if os.path.exists(OUT) else ""
        if cur != text:
            print("docs/CODEMAP.md ist veraltet: tools/codemap.py ausführen")
            return 1
        print("CODEMAP ok (%d Bytes)" % len(text.encode("utf-8")))
        return 0
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("docs/CODEMAP.md geschrieben (%d Bytes)" % len(text.encode("utf-8")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
