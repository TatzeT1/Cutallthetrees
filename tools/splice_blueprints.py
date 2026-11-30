#!/usr/bin/env python3
"""Setzt die Musterwerke aus build/blueprints.json (tools/make_blueprints.gd) in
data/balance.json unter factory.blueprints ein (M5.7 Holzwirtschaft Teil 1).

Schreibt balance.json im üblichen Format: zwei Leerzeichen Einzug, kurze Listen aus Zahlen
oder Texten in einer Zeile (wie bisher z. B. log_yard_piles), jede Musterwerk-Zelle eine Zeile.
Aufruf (aus dem Projektordner): python3 tools/splice_blueprints.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BALANCE = os.path.join(ROOT, "data", "balance.json")
SOURCE = os.path.join(ROOT, "build", "blueprints.json")


def dumps(o, ind=0):
    sp = "  " * ind
    if isinstance(o, dict):
        if not o:
            return "{}"
        items = [f"{sp}  {json.dumps(k, ensure_ascii=False)}: {dumps(v, ind + 1)}" for k, v in o.items()]
        return "{\n" + ",\n".join(items) + "\n" + sp + "}"
    if isinstance(o, list):
        if not o:
            return "[]"
        if all(not isinstance(x, (dict, list)) for x in o):
            line = "[" + ", ".join(json.dumps(x, ensure_ascii=False) for x in o) + "]"
            if len(line) <= 90 or all(isinstance(x, (int, float)) for x in o):
                return line
            return "[\n" + ",\n".join(sp + "  " + json.dumps(x, ensure_ascii=False) for x in o) + "\n" + sp + "]"
        return "[\n" + ",\n".join(sp + "  " + dumps(x, ind + 1) for x in o) + "\n" + sp + "]"
    return json.dumps(o, ensure_ascii=False)


def main():
    data = json.load(open(BALANCE, encoding="utf-8"))
    bps = json.load(open(SOURCE, encoding="utf-8"))
    for bp in bps:
        for g in bp["groups"]:
            for c in g:
                for i in (0, 1, 2, 4, 6):
                    c[i] = int(c[i])
    data["factory"]["blueprints"] = bps
    with open(BALANCE, "w", encoding="utf-8") as f:
        f.write(dumps(data) + "\n")
    print("Musterwerke eingesetzt:", len(bps))


if __name__ == "__main__":
    main()
