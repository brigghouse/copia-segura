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
a.add_argument("--idioma", default="es-ES"); a.add_argument("--args", default=""); a.add_argument("--perfil", default="")
o = a.parse_args()
s = Sim(o.udid, o.bundle, o.salida, ["-AppleLanguages", f"({o.idioma})", "-AppleLocale", o.idioma.replace("-", "_"), *shlex.split(o.args)])
r = {"perfil": o.perfil, "idioma": o.idioma, "recorridos": {}, "explorado": None}
mal = 0
for g in sorted(Path(o.guiones).glob("*.txt")) if o.guiones and Path(o.guiones).is_dir() else []:
    print(f"== {g.stem}", flush=True)
    s.abre()
    p = recorre(s, g.read_text(encoding="utf-8").splitlines(), o.idioma, Path(o.escenas) if o.escenas else None)
    r["recorridos"][g.stem] = p; mal += not all(x["ok"] for x in p)
if o.explorar:
    print("== explorar", flush=True)
    e = Explorador(s, o.idioma, o.explorar)
    try:
        e.explora()
    except Exception as x:
        e.apunta("motor", repr(x)[:300])
    r["explorado"] = {"toques": e.toques, "sucesos": e.sucesos, "lentas": e.lentas, "fuera": e.fuera,
                      "pantallas": [{k: p[k] for k in ("titulo", "foto", "camino", "defectos")} for p in e.pantallas]}
    mal += any(x["clase"] in ("cierre", "sin respuesta", "informe de cierre") for x in e.sucesos)
(s.salida / "resultado.json").write_text(json.dumps(r, ensure_ascii=False, indent=1), encoding="utf-8")
sys.exit(1 if mal else 0)
