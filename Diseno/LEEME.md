# Diseno/

Material del diseñador. La especificación completa está en `equipos/copia-segura/DISENO.md`.

| Archivo | Qué es | Licencia |
|---|---|---|
| `icono.svg`, `AppIcon-1024.png` | Icono de la app (1024 × 1024, RGB sin alfa) | Obra propia del proyecto (misma licencia que el repo) |
| `icono-oscuro.svg`, `AppIcon-1024-oscuro.png` | Variante para apariencia oscura | Ídem |
| `icono-tintado.svg`, `AppIcon-1024-tintado.png` | Variante en grises para apariencia tintada | Ídem |
| `generar_icono.py` | Genera los tres SVG (geometría documentada dentro) | Ídem |
| `Fuentes/AtkinsonHyperlegibleNext-*.ttf` | Regular, Medium, SemiBold, Bold | SIL OFL 1.1, © 2020-2024 The Atkinson Hyperlegible Next Project Authors. Origen: github.com/googlefonts/atkinson-hyperlegible-next, commit 7925f50 (2025-02-21) |
| `Fuentes/AtkinsonHyperlegibleMono-*.ttf` | Regular, Bold | SIL OFL 1.1, © 2020-2024 The Atkinson Hyperlegible Mono Project Authors. Origen: github.com/googlefonts/atkinson-hyperlegible-next-mono, commit 154d503 (2024-11-20) |
| `Fuentes/OFL-*.txt` | Texto de la licencia, que debe viajar con las fuentes | — |

Regenerar los PNG: `python3 generar_icono.py . && rsvg-convert -w 1024 -h 1024 icono.svg -o x.png`
y aplanar a RGB (Pillow: `Image.open('x.png').convert('RGB')`). El PNG no debe llevar canal alfa.

Las fuentes se copian sin modificar a `Nucleo/Sources/Nucleo/Recursos/Fuentes/` (ver DISENO.md, sección 3).
