#!/usr/bin/env python3
"""Compara las capturas de los recorridos con las de la prueba anterior y junta las que cambian.

    comparar.py <informe de antes> <informe de ahora>      (cada uno con capturas/<iPhone>/<recorrido>-<nombre>.jpg)
"""
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw


def distinto(a, b):
    """Parte de la pantalla que ha cambiado (0 a 1) y dónde. No cuenta la barra de estado ni el ruido del JPEG."""
    if a.size != b.size: return 1.0, (0, 0, *b.size)
    d = ImageChops.difference(a.convert("L"), b.convert("L")).point(lambda v: 255 if v > 40 else 0)
    d.paste(0, (0, 0, d.width, d.height * 6 // 100))
    return sum(d.histogram()[255:]) / (d.width * d.height), d.getbbox()


def compara(antes, ahora, sale):
    cambios, iguales, nuevas = [], 0, []
    for f in sorted((ahora / "capturas").glob("*/*.jpg")):
        g = antes / "capturas" / f.parent.name / f.name
        if not g.exists(): nuevas.append(f"{f.parent.name}: {f.stem}"); continue
        a, b = Image.open(g).convert("RGB"), Image.open(f).convert("RGB"); parte, caja = distinto(a, b)
        if parte < .002: iguales += 1; continue
        ImageDraw.Draw(b).rectangle(caja, outline="#e5006d", width=4); cambios.append((parte, f"{f.parent.name}: {f.stem}", a, b))
    cambios.sort(key=lambda c: -c[0]); L = ["## Comparado con la prueba anterior", ""]
    if not (cambios or iguales): return L + ["- No hay capturas con las que comparar", ""]
    L += [f"- {iguales} pantallas iguales, {len(cambios)} distintas" + (f", {len(nuevas)} nuevas" if nuevas else "")]
    L += [f"  - {n}: cambia el {p * 100:.1f} %" for p, n, _, _ in cambios[:20]] + [""]
    if cambios:
        w = 260; t = [(x.resize((w, round(x.height * w / x.width))), y.resize((w, round(y.height * w / y.width)))) for _, _, x, y in cambios[:12]]
        h = max(max(x.height, y.height) for x, y in t); col = 4
        o = Image.new("RGB", (col * (2 * w + 36), -(-len(t) // col) * (h + 16)), "#dcdce0")
        for k, (x, y) in enumerate(t):
            X, Y = (k % col) * (2 * w + 36) + 8, (k // col) * (h + 16) + 8; o.paste(x, (X, Y)); o.paste(y, (X + w + 6, Y))
        o.save(sale / "cambios.jpg", quality=85)
    return L


if __name__ == "__main__":
    antes, ahora = map(Path, sys.argv[1:3]); L = compara(antes, ahora, ahora)
    with open(ahora / "informe.md", "a", encoding="utf-8") as f: f.write("\n".join(L) + "\n")
    print("\n".join(L))
