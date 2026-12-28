"""Pasos escritos: una orden por línea, con identificadores o textos de la app.

    abre | toca X | quiza X (toca solo si está) | espera X | falta X | escribe X = texto | ve X = A, B (toca A y B hasta ver X) | baja | sube
    captura nombre | defectos | fondo 3 | memoria | aspecto dark | letra accessibility-large
    permiso camera quita | aviso Título = Texto | escena nombre (foto delante de la cámara) | fichero nombre (en Archivos) | gira landscape_left | url https://...
"""
import json, shutil, time
from pathlib import Path
from mirar import de_ios, defectos, solapes, tapado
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
        cerraria = de_ios(s.nodos())      # en una hoja de iOS, tirar hacia abajo la cierra
        for arriba, abajo in ((.7, .3),) if cerraria else ((.7, .3), (.3, .75)):      # baja hasta el final y luego sube
            quieta, antes = 0, s.huella()
            for _ in range(30):
                if n: break
                s.desliza(.5, arriba, .5, abajo); s.quieto(2); n = s.busca(x); ahora = s.huella()
                quieta = quieta + 1 if ahora == antes else 0; antes = ahora
                if quieta == 3: break      # el final de la lista
        if not n: raise RuntimeError(f"no aparece «{x}»")
        for _ in range(3):      # detrás de la barra de abajo: se sube un poco, como haría cualquiera
            if not tapado(s, n, s.nodos()): break
            s.desliza(.5, .6, .5, .42); s.quieto(2); n = s.busca(x) or n
        return n
    if orden == "abre": s.abre(todo.split())
    elif orden == "toca":
        n = encuentra(todo); punto = n.centro
        if n.tipo == "StaticText" and de_ios(s.nodos()): punto = (n.centro[0], n.y + min(45, n.h / 2))   # en Archivos el marco incluye la miniatura, arriba
        antes = s.huella(); s.toca(punto); s.quieto(5)
        if antes and s.huella() == antes:      # el primer toque se pierde a veces si la app aún se está abriendo
            time.sleep(LENTO); s.toca(punto); s.quieto(5); return "hicieron falta dos toques"
        return f"{n.tipo} en {n.centro[0]:.0f},{n.centro[1]:.0f} de {s.ancho:.0f}x{s.alto:.0f}"
    elif orden == "quiza":
        n = s.espera(todo, 3)
        if n: s.toca(n); s.quieto(5)
        else: return "no estaba"
    elif orden == "ve":        # ve X = A, B: toca A y luego B, hasta que X esté a la vista
        for paso in ([""] + [x.strip() for x in b.split(",")]) * 3:
            if paso and (n := s.espera(paso, 4)): s.toca(n); s.quieto(4)
            if s.espera(a, 4): return
        raise RuntimeError(f"no llego a «{a}»")
    elif orden == "espera":
        if not s.espera(todo, 25): encuentra(todo)      # puede estar más abajo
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
    elif orden == "fichero":   # lo deja en Archivos, «En mi iPhone»
        f = next((x for x in (escenas or s.salida).glob("*") if todo in (x.name, x.stem)), None)
        if not f: raise RuntimeError(f"no hay fichero {todo}")
        raiz = Path.home() / f"Library/Developer/CoreSimulator/Devices/{s.u}/data/Containers/Shared/AppGroup"
        sitios = list(raiz.glob("*/File Provider Storage"))
        if not sitios:         # se crea la primera vez que se abre Archivos
            s.simctl("launch", s.u, "com.apple.DocumentsApp"); time.sleep(8 * LENTO); sitios = list(raiz.glob("*/File Provider Storage"))
        if not sitios: raise RuntimeError("Archivos no tiene todavía «En mi iPhone»")
        for d in sitios: shutil.copy(f, d / f.name)
    elif orden == "gira": s.serve("rotate", todo); s.quieto(4)
    elif orden == "url": s.simctl("openurl", s.u, todo); s.quieto(6)
    else: raise RuntimeError(f"no conozco la orden «{orden}»")
