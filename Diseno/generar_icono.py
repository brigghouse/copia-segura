#!/usr/bin/env python3
"""Genera el icono de la app en sus tres apariencias y lo copia al catálogo.

Uso: python3 Diseno/generar_icono.py   (necesita rsvg-convert y Pillow)
La persona es el glifo «user» (relleno) de Phosphor Icons, licencia MIT. La tarjeta y las dos
barras son geometría propia.
"""
import os, subprocess
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
CATALOGO = os.path.join(AQUI, "..", "Trasluz", "Recursos", "Assets.xcassets", "AppIcon.appiconset")
# Phosphor Icons 2, «user-fill», lienzo de 256.
PERSONA = "M230.93,220a8,8,0,0,1-6.93,4H32a8,8,0,0,1-6.92-12c15.23-26.33,38.7-45.21,66.09-54.16a72,72,0,1,1,73.66,0c27.39,8.95,50.86,27.83,66.09,54.16A8,8,0,0,1,230.93,220Z"

VARIANTES = {
    "icono": dict(arriba="#3E70E6", abajo="#1E4CB6", tarjeta="#FFFFFF", persona="#2A5AC8", dato="#B9C8EE", tapado="#0E0F12"),
    "icono-oscuro": dict(arriba="#22262F", abajo="#101216", tarjeta="#7FA3FA", persona="#17307A", dato="#4E74D6", tapado="#07080B"),
    "icono-tintado": dict(arriba="#1C1C1C", abajo="#000000", tarjeta="#F2F2F2", persona="#4A4A4A", dato="#A8A8A8", tapado="#000000"),
}
DESTINO = {"icono": "AppIcon-1024.png", "icono-oscuro": "AppIcon-1024-oscuro.png", "icono-tintado": "AppIcon-1024-tintado.png"}


def svg(v):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{v['arriba']}"/><stop offset="1" stop-color="{v['abajo']}"/></linearGradient></defs>
<rect width="1024" height="1024" fill="url(#f)"/>
<rect x="152" y="252" width="720" height="520" rx="76" fill="{v['tarjeta']}"/>
<path transform="translate(202 372) scale(1.12)" d="{PERSONA}" fill="{v['persona']}"/>
<rect x="524" y="396" width="276" height="92" rx="18" fill="{v['tapado']}"/>
<rect x="524" y="548" width="188" height="68" rx="34" fill="{v['dato']}"/>
</svg>
'''


for nombre, v in VARIANTES.items():
    ruta = os.path.join(AQUI, nombre + ".svg")
    with open(ruta, "w", encoding="utf-8", newline="\n") as f:
        f.write(svg(v))
    png = os.path.join(AQUI, DESTINO[nombre])
    subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", ruta, "-o", png], check=True)
    imagen = Image.open(png).convert("RGB")  # Apple no admite canal alfa.
    imagen.save(png)
    imagen.save(os.path.join(CATALOGO, DESTINO[nombre]))
