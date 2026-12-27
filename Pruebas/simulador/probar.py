#!/usr/bin/env python3
"""Maneja la app en el simulador con la cámara simulada y comprueba qué lee.

    UDID=... probar.py guion.json carpeta-de-escenas carpeta-de-salida

Guion: {"bundle": "com...", "antes": ["id a tocar", ...], "despues": ["id a tocar", ...],
        "listo": "id que aparece al leer", "casos": {"escena": "texto que debe verse" | null}}
En cada caso abre la app de cero con esa escena, toca «antes», y espera.
null: no debe llegar a «listo».
"""
import json, os, subprocess, sys, time
from pathlib import Path

U = os.environ["UDID"]; AQUI = Path(__file__).parent; PANTALLA = {}
LENTO = float(os.environ.get("LENTO", "1"))   # un Mac Intel de GitHub va unas cuatro veces más lento


def orden(*a, falla=False):
    r = subprocess.run(["serve-sim", *a, "-d", U], capture_output=True, text=True, timeout=60 * LENTO)
    if falla and r.returncode:
        raise RuntimeError(r.stderr.strip() or r.stdout.strip())
    return r.stdout


def nodos():
    try:
        pila = json.loads(orden("ax"))
    except (json.JSONDecodeError, subprocess.TimeoutExpired):
        return []
    if isinstance(pila, dict):
        pila = pila.get("elements") or pila.get("children") or [pila]
    pila, sal = list(pila), []
    while pila:
        n = pila.pop(0); sal.append(n); pila[:0] = n.get("children") or []
    return sal


def de(n, *claves):
    return next((str(n[c]) for c in claves if n.get(c)), "")


def busca(ident):
    for n in nodos():
        if ident in (de(n, "AXUniqueId", "identifier", "id"), de(n, "AXLabel", "label")):
            return n


def espera(ident, seg):
    fin = time.time() + seg
    while time.time() < fin:
        n = busca(ident)
        if n: return n
        time.sleep(.7)


def pantalla():
    if not PANTALLA:
        PANTALLA.update(json.loads(orden("ax", "--refs"))["screen"])
    return PANTALLA


def toca(ident, siguiente=None):
    """Un «?» delante: si no está, se sigue (una bienvenida que ya se vio)."""
    quiza = ident.startswith("?"); ident = ident.lstrip("?")
    fin = time.time() + 40 * LENTO; n = None
    while not n and time.time() < fin:
        n = busca(ident)
        if not n and quiza and siguiente and busca(siguiente): return
    if not n: raise RuntimeError(f"no aparece «{ident}»")
    m = n["frame"]; p = pantalla()
    orden("tap", f'{(m["x"] + m["width"] / 2) / p["width"]:.4f}', f'{(m["y"] + m["height"] / 2) / p["height"]:.4f}', falla=True)
    time.sleep(1.2)


def foto(f): subprocess.run(["xcrun", "simctl", "io", U, "screenshot", str(f)], capture_output=True)


def junto(t):
    """VoiceOver deletrea códigos y nombres («M U E S T R A»): se compara sin espacios."""
    return "".join(t.lower().split())


def main():
    g = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")); esc, sal = Path(sys.argv[2]).resolve(), Path(sys.argv[3])
    sal.mkdir(parents=True, exist_ok=True); mal = 0
    for nombre, debe in g["casos"].items():
        archivo = next(esc.glob(nombre + ".*"))
        try:
            subprocess.run(["xcrun", "simctl", "terminate", U, g["bundle"]], capture_output=True)
            subprocess.run(["bash", str(AQUI / "camara.sh"), "abrir", g["bundle"], str(archivo)], check=True, capture_output=True, text=True, timeout=150 * LENTO)
            antes = g.get("antes", [])
            for k, i in enumerate(antes): toca(i, (antes + [None])[k + 1])
            time.sleep(1); foto(sal / f"{nombre}-1-camara.png")
            n = espera(g["listo"], (60 if debe else 10) * LENTO)
            for i in g.get("despues", []) if n else []: toca(i)
            visto, fin = "", time.time() + 20 * LENTO
            while debe and n:
                visto = " ".join(de(x, "AXLabel", "label") + " " + de(x, "AXValue", "value") for x in nodos())
                if junto(debe) in junto(visto) or time.time() > fin: break
                time.sleep(1)
            foto(sal / f"{nombre}-2-fin.png")
            if debe is None:
                ok, nota = not n, "no debía leer nada"
            else:
                ok, nota = bool(n) and junto(debe) in junto(visto), visto[:300] or f"no aparece «{g['listo']}»"
        except (RuntimeError, subprocess.SubprocessError) as e:
            foto(sal / f"{nombre}-error.png"); ok, nota = False, f"{e} {getattr(e, 'stderr', '') or ''}"
        mal += not ok; print("bien" if ok else "MAL ", nombre, "" if ok else nota, flush=True)
    sys.exit(bool(mal))


if __name__ == "__main__":
    main()
