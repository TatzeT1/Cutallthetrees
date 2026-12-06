"""Vergleichsmontage der vier Ausbaustufen (B13): basis_s1..s4_totale nebeneinander (2 x 2).

Aufruf: python tools/make_montage.py [Eingabeordner] [Ausgabedatei]
Standard: build/screenshots -> docs/art/basis/basis_stufen_vergleich.png
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

src = Path(sys.argv[1] if len(sys.argv) > 1 else "build/screenshots")
out = Path(sys.argv[2] if len(sys.argv) > 2 else "docs/art/basis/basis_stufen_vergleich.png")
tiles = []
for n in (1, 2, 3, 4):
    files = sorted(src.glob(f"basis_s{n}_totale_de_*.png"))
    if not files:
        sys.exit(f"fehlt: basis_s{n}_totale in {src}")
    tiles.append(Image.open(files[0]).convert("RGB"))
w, h = tiles[0].size
sheet = Image.new("RGB", (w * 2, h * 2))
draw = ImageDraw.Draw(sheet)
for i, img in enumerate(tiles):
    x, y = (i % 2) * w, (i // 2) * h
    sheet.paste(img, (x, y))
    draw.rectangle([x + 8, y + h - 40, x + 70, y + h - 8], fill=(20, 24, 40))
    draw.text((x + 18, y + h - 32), f"S{i + 1}", fill=(255, 255, 255))
out.parent.mkdir(parents=True, exist_ok=True)
sheet.save(out)
print("geschrieben:", out, sheet.size)
