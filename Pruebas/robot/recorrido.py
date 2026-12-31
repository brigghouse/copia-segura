"""Pasos escritos: una orden por línea, con identificadores o textos de la app.

    abre | toca X | quiza X (toca solo si está) | espera X | falta X | escribe X = texto | ve X = A, B (toca A y B hasta ver X) | baja | sube
    captura nombre | defectos | fondo 3 | memoria | aspecto dark | letra accessibility-large
    permiso camera quita | aviso Título = Texto | escena nombre (foto delante de la cámara) | fichero nombre (en Archivos) | gira landscape_left | url https://...
    icono Nombre (toca el icono en la pantalla de inicio) | sistema com.apple.x (abre una app de Apple) | vuelve (trae la app delante)
    hora 22:29 (adelanta el reloj: los avisos programados llegan solos) | dias 3 | programado Texto (hay un aviso pendiente que lo dice)
    registro Texto (la app lo ha escrito en el registro: vibración, llamadas) | toca @x,y (un punto) | mira (apunta lo que se ve)
"""
import json, plistlib, shutil, subprocess, time
from datetime import datetime, timedelta
from pathlib import Path
from mirar import de_ios, defectos, solapes, tapado
from sim import LENTO


def pon_reloj(cuando=None):
    """Cambia la hora del Mac, que es la del iPhone simulado. Sin fecha, la vuelve a poner bien."""
    if cuando is None:
        if not getattr(pon_reloj, "movido", None): return
        real = pon_reloj.movido[0] + timedelta(seconds=time.monotonic() - pon_reloj.movido[1]); pon_reloj.movido = None
        cuando = real
    elif not getattr(pon_reloj, "movido", None):
        subprocess.run(["sudo", "systemsetup", "-setusingnetworktime", "off"], capture_output=True)
        pon_reloj.movido = (datetime.now(), time.monotonic())
    r = subprocess.run(["sudo", "date", cuando.strftime("%m%d%H%M%Y.%S")], capture_output=True, text=True)
    if r.returncode: raise RuntimeError(f"no pude cambiar la hora: {r.stderr[:200]}")


def pendientes(s):
    """Textos de los avisos que la app ha dejado programados y aún no han llegado."""
    raiz = Path.home() / f"Library/Developer/CoreSimulator/Devices/{s.u}/data/Library/UserNotifications"; sal = []
    for f in raiz.glob("**/PendingNotifications.plist"):
        try: d = plistlib.loads(f.read_bytes())
        except Exception: continue
        sal += [x for x in d.get("$objects", []) if isinstance(x, str)] if isinstance(d, dict) else [str(d)]
    return sal


def recorre(s, lineas, idioma, escenas=None):
    try: return _recorre(s, lineas, idioma, escenas)
    finally: pon_reloj()


def _recorre(s, lineas, idioma, escenas=None):
    pasos = []
    for linea in (l.strip() for l in lineas):
        if not linea or linea.startswith("#"): continue
        orden, _, resto = linea.partition(" "); a, _, b = (x.strip() for x in resto.partition(" = "))
        t = time.monotonic(); ok, nota = True, ""; s.punto = None
        try:
            nota = _haz(s, orden, resto.strip(), a, b, idioma, escenas) or ""
            if not s.viva() and orden not in ("permiso", "escena", "sistema", "icono"): ok, nota = False, "la app se ha cerrado"
        except Exception as e:
            ok, nota = False, str(e)[:300]
            if getattr(s, "ciegas", 0): nota += " [pantalla ilegible: fallo del lector, no de la app]"
        foto = s.foto(("mal-" if not ok else "") + linea) if (not ok or orden == "captura") else None
        pasos.append({"paso": linea, "ok": ok, "nota": nota, "seg": round(time.monotonic() - t, 1), "foto": foto, "punto": s.punto})
        print(("bien " if ok else "MAL  ") + linea + (f"   ({nota})" if nota else ""), flush=True)
        if not ok:
            break
    return pasos


def _haz(s, orden, todo, a, b, idioma, escenas):
    def encuentra(x, seg=15):
        n = s.espera(x, seg / 3)
        rastro = []      # qué se veía en cada parada: sin esto, un «no aparece» no dice si falla la app o la lectura
        cerraria = de_ios(s.nodos())      # en una hoja de iOS, tirar hacia abajo la cierra
        for arriba, abajo in ((.65, .42),) if cerraria else ((.65, .42), (.35, .58)):      # baja hasta el final y luego sube
            quieta, antes = 0, s.huella()
            for _ in range(45):
                if n: break
                s.desliza(.5, arriba, .5, abajo); s.quieto(2); n = s.busca(x)
                if not n and getattr(s, "ciegas", 0): time.sleep(3 * LENTO); n = s.busca(x)      # no se ha leído: mirar otra vez antes de seguir bajando
                if not n:
                    vistos = [f"{v.nombre[:28]}@{v.y:.0f}" for v in s.nodos() if v.nombre and s.visible(v) and v.y > 20]
                    rastro.append(("↓" if arriba > abajo else "↑") + " · ".join(vistos) if vistos else "(sin lectura)")
                ahora = s.huella()
                quieta = quieta + 1 if ahora == antes else 0; antes = ahora
                if quieta == 3: break      # el final de la lista
            if not n: s.foto(f"tope-{'abajo' if arriba > abajo else 'arriba'}-{x}")
        if not n:
            print(f"   rastro de «{x}»:", *rastro, sep="\n     ", flush=True)
            raise RuntimeError(f"no aparece «{x}»")
        for _ in range(3):      # detrás de la barra de abajo: se sube un poco, como haría cualquiera
            if not tapado(s, n, s.nodos()): break
            s.desliza(.5, .6, .5, .42); s.quieto(2); n = s.busca(x) or n
        return n
    if orden == "abre": s.abre(todo.split())
    elif orden == "toca" and todo.startswith("@"):
        x, y = (float(v) for v in todo[1:].split(",")); s.nodos(); s.toca((x, y)); s.quieto(5); s.punto = [x, y]
    elif orden == "toca":
        n = encuentra(todo); punto = n.dedo
        if n.tipo == "StaticText" and de_ios(s.nodos()): punto = (n.centro[0], n.y + min(45, n.h / 2))   # en Archivos el marco incluye la miniatura, arriba
        s.punto = [round(punto[0], 1), round(punto[1], 1)]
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
        for _ in range(8):      # la lista de Archivos es larga con letra grande
            s.desliza(.5, .75, .5, .5); s.quieto(3)
            if s.busca(a): return
        raise RuntimeError(f"no llego a «{a}»")
    elif orden == "espera":
        if not s.espera(todo, 25): encuentra(todo)      # puede estar más abajo
    elif orden == "falta":
        if s.busca(todo): raise RuntimeError(f"«{todo}» no debía estar")
    elif orden == "escribe": n = encuentra(a); s.punto = [round(v, 1) for v in n.centro]; s.toca(n); time.sleep(LENTO); s.escribe(b); s.quieto(3)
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
    elif orden == "icono":
        s.serve("button", "home"); time.sleep(2 * LENTO)
        for _ in range(6):      # la app puede estar en otra página
            n = next((x for x in s.nodos() if x.label.split(",")[0] == todo and s.visible(x)), None)
            if n: break
            s.desliza(.85, .5, .15, .5); s.quieto(3)
        if not n: raise RuntimeError(f"no está el icono de «{todo}»: " + " · ".join(x.label[:20] for x in s.nodos() if x.label)[:400])
        s.toca(n); time.sleep(LENTO); s.quieto(6)
    elif orden == "sistema":
        r = s.simctl("launch", s.u, todo); time.sleep(2 * LENTO); s.quieto(8)
        if r.returncode: raise RuntimeError(r.stderr[:200])
    elif orden == "vuelve": s.simctl("launch", s.u, s.bundle); s.quieto(6)
    elif orden == "mira": return " · ".join(f"{x.tipo[:8]}:{x.nombre[:30]}@{x.centro[0]:.0f},{x.centro[1]:.0f}" for x in s.nodos() if x.nombre and s.visible(x))[:1800]
    elif orden == "hora":
        h, m = (int(x) for x in todo.split(":")); d = datetime.now().replace(hour=h, minute=m, second=50)
        pon_reloj(d if d > datetime.now() else d + timedelta(days=1)); time.sleep(15 * LENTO); s.quieto(4)
    elif orden == "dias": pon_reloj(datetime.now() + timedelta(days=int(todo))); time.sleep(2)
    elif orden == "programado":
        hay = pendientes(s)
        if not any(todo.lower() in x.lower() for x in hay): raise RuntimeError(f"ningún aviso pendiente dice «{todo}»; hay: {hay[:20]}")
    elif orden == "registro":
        r = s.simctl("spawn", s.u, "log", "show", "--last", "3m", "--info", "--debug", "--style", "compact", "--predicate", f'process == "{s.proceso()}"', plazo=120)
        n = sum(todo.lower() in x.lower() for x in r.stdout.splitlines())
        if not n: raise RuntimeError(f"la app no ha escrito «{todo}» en el registro ({len(r.stdout.splitlines())} líneas)")
        return f"{n} veces"
    elif orden == "gira": s.serve("rotate", todo); s.quieto(4)
    elif orden == "url": s.simctl("openurl", s.u, todo); s.quieto(6)
    else: raise RuntimeError(f"no conozco la orden «{orden}»")
