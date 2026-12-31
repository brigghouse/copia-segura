#!/usr/bin/env python3
"""Junta los resultados de todos los iPhone en un informe corto y una hoja de pantallas por iPhone."""
import json, re, sys
from collections import Counter, defaultdict
from pathlib import Path
from PIL import Image
from medir import mide

d, sale = Path(sys.argv[1]), Path(sys.argv[2]); sale.mkdir(parents=True, exist_ok=True)
L = ["# Prueba en iPhone simulado", ""]; defectos = defaultdict(set); ident = 0
for f in sorted(d.glob("**/resultado.json")):
    r = json.loads(f.read_text(encoding="utf-8")); c = f.parent; ident += 1; nombre = r["perfil"] or c.name
    L += [f"## {nombre}", ""]
    if r.get("camara"): L.append(f"- **Sin cámara simulada**: {r['camara']}")
    for g, pasos in r["recorridos"].items():
        for p in pasos:      # para comparar con la próxima prueba
            if p["paso"].startswith("captura ") and p["foto"] and (c / p["foto"]).exists():
                k = sale / "capturas" / re.sub(r"\W+", "-", nombre); k.mkdir(parents=True, exist_ok=True)
                i = Image.open(c / p["foto"]).convert("RGB"); i.thumbnail((1100, 1100), Image.LANCZOS)
                i.save(k / (re.sub(r"\W+", "-", g + "-" + p["paso"][8:]) + ".jpg"), quality=90)
        malos = [p for p in pasos if not p["ok"]]
        L.append(f"- Recorrido {g}: " + ("bien" if not malos else f"**falla en «{malos[0]['paso']}»**: {malos[0]['nota']}"))
        if g in (r.get("repetidos") or {}): L.append(f"  - A la segunda. La primera: {r['repetidos'][g]}")
    for m in r.get("medidas") or []:      # fotos con sus textos: contraste y textos cortados
        if not (c / m["foto"]).exists(): continue
        for x in [tuple(d) for d in m["defectos"]] + mide(c / m["foto"], m): defectos[x].add(f"{nombre}, «{m['titulo']}», foto {m['foto'][:3]}")
    e = r["explorado"]; fotos = [p["foto"] for ps in r["recorridos"].values() for p in ps if p["foto"]] + [m["foto"] for m in r.get("medidas") or [] if m["titulo"].startswith("accesible")]
    if e:
        graves = [x for x in e["sucesos"]]
        if e.get("fallida"): L.append(f"- **Exploración sin valor**: {e['fallida']}")
        L.append(f"- Explorado: {len(e['pantallas'])} pantallas, {e['toques']} toques, " + (f"**{len(graves)} sucesos**" if graves else "ningún cierre ni bloqueo"))
        L += [f"  - {x['clase']}: {x['que']}" for x in graves[:12]]
        L += [f"  - lento ({t} s): {q}" for q, t in e["lentas"][:6]]
        L += [f"  - sale a {q}: {v[0]}" for q, v in e["fuera"].items()]
        L += [f"  - iOS pide permiso: {q}" for q in dict.fromkeys(e.get("permisos", []))]
        for p in e["pantallas"]:
            for a, b in p["defectos"]: defectos[(a, b)].add(f"{nombre}, «{p['titulo']}»")
        fotos += [p["foto"] for p in e["pantallas"]]
    L.append("")
    ims = [Image.open(c / x).convert("RGB") for x in fotos if x and (c / x).exists()][:60]
    if ims:
        w = 230; col = 10; t = [i.resize((w, round(i.height * w / i.width))) for i in ims]; h = max(i.height for i in t)
        o = Image.new("RGB", (col * (w + 8), -(-len(t) // col) * (h + 8)), "#dcdce0")
        for k, i in enumerate(t): o.paste(i, ((k % col) * (w + 8) + 4, (k // col) * (h + 8) + 4))
        o.save(sale / (("".join(x if x.isalnum() else "-" for x in nombre)) + ".jpg"), quality=84)
if defectos:
    L += ["## Defectos", ""]
    for clase, n in Counter(k[0] for k in defectos).most_common():
        L.append(f"### {clase} ({n})")
        L += [f"- {b}  ({len(v)}x, {sorted(v)[0]})" for (a, b), v in sorted(defectos.items()) if a == clase][:25]
        L.append("")
(sale / "informe.md").write_text("\n".join(L) + "\n", encoding="utf-8"); print("\n".join(L))
