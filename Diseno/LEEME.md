# Diseno/

Material del diseñador. La especificación completa está en `equipos/copia-segura/DISENO.md`.

| Archivo | Qué es | Licencia |
|---|---|---|
| `icono.svg`, `AppIcon-1024.png` | Icono de la app (1024 × 1024, RGB sin alfa) | Obra propia del proyecto (misma licencia que el repo) |
| `icono-oscuro.svg`, `AppIcon-1024-oscuro.png` | Variante para apariencia oscura | Ídem |
| `icono-tintado.svg`, `AppIcon-1024-tintado.png` | Variante en grises para apariencia tintada | Ídem |
| `generar_icono.py` | Genera los tres SVG (geometría documentada dentro) | Ídem |
| `Fuentes/CourierPrime-Regular.ttf`, `CourierPrime-Bold.ttf` | Tipografía de títulos, rótulos, códigos y marca de agua | SIL OFL 1.1, © 2015 The Courier Prime Project Authors. Origen: github.com/quoteunquoteapps/CourierPrime, commit 7fd585a (2019-12-05), carpeta `fonts/ttf`, sin modificar |
| `Fuentes/OFL-CourierPrime.txt` | Texto de la licencia, que debe viajar con las fuentes | — |

Regenerar los PNG: `python3 generar_icono.py . && rsvg-convert -w 1024 -h 1024 icono.svg -o x.png`
y aplanar a RGB (Pillow: `Image.open('x.png').convert('RGB')`). El PNG no debe llevar canal alfa.

Las fuentes que usa la app están en `Trasluz/Tema/Fuentes/` (copia idéntica) y se registran con `Tipografia.registrar()` (ver DISENO.md, sección 3). Hasta el 2026-12-25 el diseño usaba Atkinson Hyperlegible; se cambió para no coincidir con otra app del estudio.
