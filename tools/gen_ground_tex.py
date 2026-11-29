#!/usr/bin/env python3
"""KAHLSCHLAG – Helligkeitskarte des Bodens aus vier ambientCG-Texturen (M5.5 Teil 2).

Konzept docs/FREIE_WELT.md 6.4: Die Fotos liefern nur Helligkeit, die Farbe kommt aus der
Palette (Cartoon-Look). Dieses Skript verkleinert die Albedo-Texturen auf 512 × 512, rechnet
sie in Helligkeit um, gleicht Mittelwert und Kontrast an (Mittel 0,5, Streuung 0,17) und packt
sie in die vier Kanäle einer PNG:

  R = Ground037 (Waldboden)   G = Grass004 (Lichtung, frische Rodung)
  B = Ground111 (trockene Rodung)   A = Rock030 (Fels, Tafelberg-Wände)

Quellen: assets/textures/ambientcg/*/…_1K-JPG_Color.jpg (CC0 1.0, ambientCG). Das Ergebnis
ist eine Bearbeitung derselben CC0-Werke (assets/textures/ground/ground_luma.png).
Deterministisch: derselbe Lauf ergibt dieselbe Datei.
Aufruf:  python3 tools/gen_ground_tex.py
Benötigt: Python 3.10+, numpy, Pillow.
"""

from __future__ import annotations

import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "textures" / "ambientcg"
OUT = ROOT / "assets" / "textures" / "ground" / "ground_luma.png"
SIZE = 512
CHANNELS = ["Ground037", "Grass004", "Ground111", "Rock030"]
MEAN = 0.5
SPREAD = 0.17


def luma(name: str) -> np.ndarray:
    img = Image.open(SRC / name / f"{name}_1K-JPG_Color.jpg").convert("RGB")
    img = img.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    rgb = np.asarray(img, dtype=np.float64) / 255.0
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    lum = (lum - lum.mean()) / max(lum.std(), 1e-6) * SPREAD + MEAN
    return np.clip(lum, 0.0, 1.0)


def main() -> None:
    planes = [luma(n) for n in CHANNELS]
    data = np.stack(planes, axis=-1)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.round(data * 255.0).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print(f"geschrieben: {OUT.relative_to(ROOT)} ({SIZE}x{SIZE}, Kanäle {', '.join(CHANNELS)})")


if __name__ == "__main__":
    main()
