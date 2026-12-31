#!/usr/bin/env python3
"""Prueba una app en el iPhone simulado encendido.

    probar.py --udid U --bundle com.x --salida D [--explorar 8] [--guiones carpeta] [--idioma es-ES] [--args "-a -b"]
"""
import argparse, json, shlex, sys, time
from pathlib import Path
from sim import Sim, corre
from explorar import Explorador
from recorrido import recorre

a = argparse.ArgumentParser()
for x in ("udid", "bundle", "salida"): a.add_argument("--" + x, required=True)
a.add_argument("--explorar", type=float, default=0); a.add_argument("--guiones"); a.add_argument("--escenas")
a.add_argument("--solo", default=""); a.add_argument("--idioma", default="es-ES"); a.add_argument("--args", default=""); a.add_argument("--perfil", default="")
a.add_argument("--aspecto", default="light"); a.add_argument("--letra", default="large")
o = a.parse_args()
s = Sim(o.udid, o.bundle, o.salida, ["-AppleLanguages", f"({o.idioma})", "-AppleLocale", o.idioma.replace("-", "_")])
r = {"perfil": o.perfil, "idioma": o.idioma, "recorridos": {}, "explorado": None}
mal = 0


def como_nuevo():
    s.simctl("ui", s.u, "appearance", o.aspecto); s.simctl("ui", s.u, "content_size", o.letra); s.letra = o.letra


# Con fotos para la cámara, la app se abre siempre con ella: sin cámara muchas esconden el botón.
fotos = sorted(Path(o.escenas).glob("*.jpg")) if o.escenas and Path(o.escenas).is_dir() else []
if fotos:
    try: s.simctl("privacy", s.u, "grant", "camera", s.bundle); s.escena(fotos[0])
    except RuntimeError as x: print("!!", x, flush=True); r["camara"] = str(x)
for g in sorted(Path(o.guiones).glob(o.solo + "*.txt")) if o.guiones and Path(o.guiones).is_dir() else []:
    print(f"== {g.stem}", flush=True)
    # Tras un selector de Archivos, el lector de pantalla del simulador a veces se queda a ciegas. Se repite una
    # vez desde el principio; lo que falla de verdad vuelve a fallar, y el primer intento queda apuntado.
    for intento in (1, 2):
        como_nuevo(); s.abre()
        p = recorre(s, g.read_text(encoding="utf-8").splitlines(), o.idioma, Path(o.escenas) if o.escenas else None)
        malo = next((x for x in p if not x["ok"]), None)
        if not malo or malo["nota"] == "la app se ha cerrado": break      # un cierre no se repite: es un fallo
        if intento == 1:
            print(f"!! repito {g.stem}: {malo['paso']} ({malo['nota']})", flush=True); r.setdefault("repetidos", {})[g.stem] = f"{malo['paso']}: {malo['nota']}"
    r["recorridos"][g.stem] = p; mal += not all(x["ok"] for x in p)
if o.explorar:
    print("== explorar", flush=True)
    como_nuevo()
    s.args += shlex.split(o.args)      # los recorridos traen los suyos
    e = Explorador(s, o.idioma, o.explorar)
    try:
        e.explora()
    except Exception as x:
        e.apunta("motor", repr(x)[:300])
    r["explorado"] = {"toques": e.toques, "sucesos": e.sucesos, "lentas": e.lentas, "fuera": e.fuera, "permisos": e.permisos,
                      "pantallas": [{k: p[k] for k in ("titulo", "foto", "camino", "defectos")} for p in e.pantallas]}
    mal += any(x["clase"] in ("cierre", "informe de cierre") for x in e.sucesos)
    if not e.toques:      # no haber mirado no es estar bien
        r["explorado"]["fallida"] = "no se pudo tocar nada: esta exploración no dice nada de la app"; mal += 1
lee = sorted(s.lecturas); r["lectura"] = round(lee[len(lee) // 2], 1) if lee else None
r["medidas"] = s.medidas
print(f"leer la pantalla: {r['lectura']} s de mediana, {len(lee)} lecturas y {s.aciertos} ahorradas", flush=True)
(s.salida / "resultado.json").write_text(json.dumps(r, ensure_ascii=False, indent=1), encoding="utf-8")
sys.exit(1 if mal else 0)
