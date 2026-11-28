#!/usr/bin/env python3
"""Erzeugt die Balancing-Diagramme (SVG) und Tabellen aus den CSVs des Simulators.

Aufruf (nach scripts/verify.sh oder einem Simulator-Lauf):
    python3 scripts/plot_balance.py [--sim build/sim] [--out docs/balancing] [--tables]

Benötigt matplotlib (pip install matplotlib). --tables gibt die Markdown-Tabellen für
docs/BALANCING.md auf stdout aus (Freischaltzeiten je Profil, Wahrzeichen).
"""
import argparse
import csv
import os
import sys

PROFILES = ["aktiv", "idle", "ungeschickt"]
# Kategoriale Farben in fester Reihenfolge (dataviz-Referenzpalette, Slots 1–3, auf Weiß
# geprüft); Linienstile als zweite Kodierung, damit die Profile nicht nur über Farbe
# unterscheidbar sind.
COLORS = {"aktiv": "#257de0", "idle": "#f47230", "ungeschickt": "#00b894"}
STYLES = {"aktiv": "-", "idle": "--", "ungeschickt": ":"}
TEXT = "#191919"
TEXT2 = "#666666"
GRID = "#e5e5e5"


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def load(sim_dir):
    curves = {}
    for p in PROFILES:
        path = os.path.join(sim_dir, f"curves_{p}.csv")
        if os.path.exists(path):
            curves[p] = read_csv(path)
    unlocks = read_csv(os.path.join(sim_dir, "unlocks.csv"))
    landmarks_path = os.path.join(sim_dir, "landmarks.csv")
    landmarks = read_csv(landmarks_path) if os.path.exists(landmarks_path) else []
    return curves, unlocks, landmarks


def hms(seconds):
    s = int(float(seconds))
    if s < 0:
        return "–"
    return f"{s // 3600}:{(s // 60) % 60:02d}:{s % 60:02d}"


def de_num(x, digits=2):
    """Zahl im deutschen Format, groß als Zehnerpotenz (1,23e7)."""
    x = float(x)
    if x == 0:
        return "0"
    if abs(x) >= 1e5 or abs(x) < 0.01:
        m, e = f"{x:.{digits}e}".split("e")
        return f"{m.replace('.', ',')}e{int(e)}"
    return f"{x:,.{digits}f}".replace(",", "X").replace(".", ",").replace("X", ".")


def plot(curves, unlocks, out_dir, fmt="svg"):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plt.rcParams.update(
        {
            "font.family": "DejaVu Sans",
            "font.size": 10,
            "axes.edgecolor": TEXT2,
            "axes.labelcolor": TEXT,
            "xtick.color": TEXT2,
            "ytick.color": TEXT2,
            "axes.spines.top": False,
            "axes.spines.right": False,
            "svg.fonttype": "none",
            "svg.hashsalt": "kahlschlag",
        }
    )
    os.makedirs(out_dir, exist_ok=True)

    def series(rows, key, transform=float):
        xs, ys = [], []
        for r in rows:
            y = transform(r[key])
            if y > 0:
                xs.append(float(r["t_min"]))
                ys.append(y)
        return xs, ys

    charts = [
        ("trees_per_s", "Automatische Baumrate (Bäume/s, log)", "trees_per_s", float, True),
        ("auto_income_per_s", "Automatisches Einkommen ($/s ohne Klicks, log)", "auto_income_per_s",
         float, True),
        ("capital", "Kapital ($, log)", "capital", float, True),
        ("progress", "Gerodeter Anteil des Waldes (log)", "progress", float, True),
        ("price_per_tree", "Preis pro Baum ($, log)", "price_per_tree", float, True),
        ("tier", "Höchste gekaufte Produzentenstufe", "tier", float, False),
    ]
    written = []
    for name, title, key, tf, log in charts:
        fig, ax = plt.subplots(figsize=(8, 4.2))
        for p, rows in curves.items():
            xs, ys = series(rows, key, tf)
            if not xs:
                continue
            draw = ax.step if name == "tier" else ax.plot
            kwargs = {"where": "post"} if name == "tier" else {}
            draw(xs, ys, STYLES[p], color=COLORS[p], linewidth=2, label=p, **kwargs)
            ax.annotate(
                p, (xs[-1], ys[-1]), xytext=(4, 0), textcoords="offset points",
                color=TEXT, fontsize=9, va="center",
            )
        if log:
            ax.set_yscale("log")
        if name == "progress":
            for frac, label in [(0.02, "2 %"), (0.10, "10 %")]:
                ax.axhline(frac, color=TEXT2, linewidth=1, linestyle=(0, (2, 3)))
                ax.annotate(label, (0.99, frac), xycoords=ax.get_yaxis_transform(),
                            xytext=(0, 3), textcoords="offset points", ha="right",
                            color=TEXT2, fontsize=8)
        if name == "trees_per_s":
            ax.axhspan(2e7, 4e7, color=GRID, zorder=0)
            ax.annotate("Budget bei P10: 2–4e7", (0, 2e7), xytext=(2, 3),
                        textcoords="offset points", color=TEXT2, fontsize=8)
        if name == "capital":
            ax.axhline(1e15, color=TEXT2, linewidth=1, linestyle=(0, (2, 3)))
            ax.annotate("1e15", (0.99, 1e15), xycoords=ax.get_yaxis_transform(),
                        xytext=(0, 3), textcoords="offset points", ha="right",
                        color=TEXT2, fontsize=8)
        # Freischaltungen des Profils "aktiv" als dezente Markierungen.
        for u in unlocks:
            if u["profile"] == "aktiv" and float(u["t_s"]) >= 0 and u["tier"] != "1":
                ax.axvline(float(u["t_s"]) / 60.0, color=GRID, linewidth=1, zorder=0)
        ax.set_title(title, color=TEXT, loc="left", fontsize=11)
        ax.set_xlabel("Spielzeit (min)")
        ax.grid(axis="y", color=GRID, linewidth=0.8)
        ax.legend(frameon=False, loc="lower right" if name in ("tier", "progress") else "upper left",
                  fontsize=9)
        fig.text(0.99, 0.01, "Senkrechte Linien: Stufen-Freischaltungen (aktiv)",
                 ha="right", color=TEXT2, fontsize=7)
        fig.tight_layout()
        path = os.path.join(out_dir, f"{name}.{fmt}")
        meta = {"Date": None} if fmt == "svg" else {}
        fig.savefig(path, format=fmt, metadata=meta, dpi=110)
        plt.close(fig)
        written.append(path)
    return written


def tables(unlocks, landmarks):
    out = []
    by_profile = {}
    for u in unlocks:
        by_profile.setdefault(u["profile"], []).append(u)
    for p in PROFILES:
        rows = by_profile.get(p)
        if not rows:
            continue
        out.append(f"#### Profil „{p}“ (Spielende nach {hms(rows[0]['total_s'])})\n")
        out.append("| Stufe | Freigeschaltet | Abstand | Bäume/s davor | Einkommen/s davor | $/Baum "
                   "| Fortschritt | Kapital |")
        out.append("|---|---|---|---|---|---|---|---|")
        prev = None
        for u in rows:
            t = float(u["t_s"])
            gap = f"{(t - prev) / 60:.1f} min".replace(".", ",") if prev is not None and t >= 0 else "–"
            prog = f"{float(u['progress']) * 100:.4f}".replace(".", ",")
            out.append(
                f"| {u['producer'].upper()} | {hms(t)} | {gap} | {de_num(u['trees_per_s'])} | "
                f"{de_num(u['income_per_s'])} | {de_num(u['price_per_tree'])} | {prog} % | "
                f"{de_num(u['capital'])} |"
            )
            prev = t if t >= 0 else prev
        out.append("")
    if landmarks:
        out.append("#### Wahrzeichen (Zeitpunkt des Erreichens)\n")
        names = []
        for lm in landmarks:
            if lm["landmark"] not in names:
                names.append(lm["landmark"])
        out.append("| Wahrzeichen | Bäume | " + " | ".join(PROFILES) + " |")
        out.append("|---|---|" + "---|" * len(PROFILES))
        for n in names:
            cells = []
            trees = ""
            for p in PROFILES:
                hit = [lm for lm in landmarks if lm["profile"] == p and lm["landmark"] == n]
                cells.append(hms(hit[0]["t_s"]) if hit else "–")
                if hit:
                    trees = de_num(hit[0]["trees"], 0)
            out.append(f"| {n} | {trees} | " + " | ".join(cells) + " |")
        out.append("")
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--sim", default="build/sim")
    ap.add_argument("--out", default="docs/balancing")
    ap.add_argument("--tables", action="store_true")
    ap.add_argument("--no-plots", action="store_true")
    ap.add_argument("--format", default="svg", help="svg (Standard) oder png zur Vorschau")
    args = ap.parse_args()
    curves, unlocks, landmarks = load(args.sim)
    if not curves:
        sys.exit(f"Keine CSVs in {args.sim} – erst den Simulator laufen lassen.")
    if not args.no_plots:
        for path in plot(curves, unlocks, args.out, args.format):
            print(f"geschrieben: {path}", file=sys.stderr)
    if args.tables:
        print(tables(unlocks, landmarks))


if __name__ == "__main__":
    main()
