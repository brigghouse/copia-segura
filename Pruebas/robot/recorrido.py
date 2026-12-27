"""Pasos escritos: una orden por línea, con identificadores o textos de la app.

    abre | toca X | quiza X (toca solo si está) | espera X | falta X | escribe X = texto | baja | sube
    captura nombre | defectos | fondo 3 | memoria | aspecto dark | letra accessibility-large
    permiso camera quita | aviso Título = Texto | escena nombre (foto delante de la cámara) | gira landscape_left | url https://...
"""
import json, time
from mirar import defectos, solapes, tapado
from sim import LENTO


def recorre(s, lineas, idioma, escenas=None):
    pasos = []
    for linea in (l.strip() for l in lineas):
        if not linea or linea.startswith("#"): continue
        orden, _, resto = linea.partition(" "); a, _, b = (x.strip() for x in resto.partition(" = "))
        t = time.time(); ok, nota = True, ""
        try:
            nota = _haz(s, orden, resto.strip(), a, b, idioma, escenas) or ""
            if not s.viva() and orden not in ("permiso", "escena"): ok, nota = False, "la app se ha cerrado"
        except Exception as e:
            ok, nota = False, str(e)[:300]
        foto = s.foto(("mal-" if not ok else "") + linea) if (not ok or orden == "captura") else None
        pasos.append({"paso": linea, "ok": ok, "nota": nota, "seg": round(time.time() - t, 1), "foto": foto})
        print(("bien " if ok else "MAL  ") + linea + (f"   ({nota})" if nota else ""), flush=True)
        if not ok:
            break
    return pasos


def _haz(s, orden, todo, a, b, idioma, escenas):
    def encuentra(x, seg=15):
        n = s.espera(x, seg / 3)
        for arriba, abajo in ((.7, .3), (.3, .75)):      # baja hasta el final y luego sube
            quieta = 0
            for _ in range(20):
                if n: break
                antes = [(q.nombre, round(q.y)) for q in s.nodos()]
                s.desliza(.5, arriba, .5, abajo); s.quieto(2); ahora = s.nodos(); n = s.busca(x, ahora)
                quieta = quieta + 1 if [(q.nombre, round(q.y)) for q in ahora] == antes else 0
                if quieta == 2: break      # el final de la lista
        if not n: raise RuntimeError(f"no aparece «{x}»")
        for _ in range(3):      # detrás de la barra de abajo: se sube un poco, como haría cualquiera
            if not tapado(s, n, s.nodos()): break
            s.desliza(.5, .6, .5, .42); s.quieto(2); n = s.busca(x) or n
        return n
    if orden == "abre": s.abre(todo.split())
    elif orden == "toca": s.toca(encuentra(todo)); s.quieto(5)
    elif orden == "quiza":
        n = s.espera(todo, 3)
        if n: s.toca(n); s.quieto(5)
        else: return "no estaba"
    elif orden == "espera":
        if not s.espera(todo, 30): raise RuntimeError(f"no aparece «{todo}»")
    elif orden == "falta":
        if s.busca(todo): raise RuntimeError(f"«{todo}» no debía estar")
    elif orden == "escribe": s.toca(encuentra(a)); time.sleep(LENTO); s.escribe(b); s.quieto(3)
    elif orden == "baja": s.desliza(.5, .72, .5, .28); s.quieto(3)
    elif orden == "sube": s.desliza(.5, .30, .5, .75); s.quieto(3)
    elif orden == "captura": s.quieto(3)
    elif orden == "defectos":
        n = s.nodos(); d = sorted(set(defectos(s, n, idioma) + solapes(s, n)))
        if d: raise RuntimeError("; ".join(f"{x}: {y}" for x, y in d[:6]))
    elif orden == "pausa": time.sleep(float(todo))
    elif orden == "fondo":
        s.serve("button", "home"); time.sleep(float(todo or 2))
        s.simctl("launch", s.u, s.bundle); s.quieto(6)
    elif orden == "memoria": s.serve("memory-warning"); s.quieto(4)
    elif orden == "aspecto": s.simctl("ui", s.u, "appearance", todo); s.quieto(4)
    elif orden == "letra": s.simctl("ui", s.u, "content_size", todo); s.quieto(4)
    elif orden == "permiso":
        que, _, accion = todo.partition(" ")
        r = s.simctl("privacy", s.u, {"da": "grant", "quita": "revoke", "olvida": "reset"}[accion], que, s.bundle)
        if r.returncode: raise RuntimeError(r.stderr[:200])
    elif orden == "aviso":
        f = s.salida / "aviso.json"; f.write_text(json.dumps({"aps": {"alert": {"title": a, "body": b}, "sound": "default"}}))
        r = s.simctl("push", s.u, s.bundle, str(f)); f.unlink()
        if r.returncode: raise RuntimeError(r.stderr[:200])
    elif orden == "escena":
        f = next((x for x in (escenas or s.salida).glob(todo + ".*")), None)
        if not f: raise RuntimeError(f"no hay escena {todo}")
        s.escena(f)
    elif orden == "gira": s.serve("rotate", todo); s.quieto(4)
    elif orden == "url": s.simctl("openurl", s.u, todo); s.quieto(6)
    else: raise RuntimeError(f"no conozco la orden «{orden}»")
