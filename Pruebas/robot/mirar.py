"""Defectos que se ven en el árbol de accesibilidad de una pantalla."""
import re

TOCABLES = {"Button", "Link", "Cell", "Switch", "Toggle", "CheckBox", "RadioButton", "PopUpButton", "MenuItem", "MenuButton",
            "TextField", "SecureTextField", "SearchField", "TextArea", "TextView", "Slider", "Stepper", "Tab", "DisclosureTriangle"}
CLAVE = re.compile(r"^[a-z][a-zA-Z0-9]*(\.[a-zA-Z0-9]+)+$")            # «ajustes.borrarTodo» a la vista: falta la traducción
FORMATO = re.compile(r"%(\d+\$)?(@|lld|d|\.\d+f)|\bOptional\(|\bnil\b|\bNaN\b")
INGLES = re.compile(r"\b(the|your|you|with|this|that|have|from|delete|settings|cancel|save|share|close|back)\b", re.I)
ESPANOL = re.compile(r"\b(los|las|una|para|con|que|tus?|ajustes|cancelar|guardar|borrar|cerrar|está|más)\b", re.I)

# Piezas de iOS que aparecen dentro de la app y que la app no puede cambiar.
DE_IOS = re.compile(r"^(tirador de la hoja|sheet grabber|acceso privado a las fotos|private access to photos|colecciones|collections|cerrar|close)$", re.I)
SELECTOR = re.compile(r"^(colecciones|collections|recientes|recents|explorar|browse|compartidos|shared)$", re.I)
ALERTA = re.compile(r"^(permitir|allow|permitir al usar la app|allow while using app|permitir una vez|allow once|ok|aceptar|permitir acceso completo|allow full access)$", re.I)


def de_ios(nodos):
    """La pantalla es un selector de Fotos o de Archivos de Apple."""
    return any(n.id.startswith("DOC.") for n in nodos) or sum(bool(SELECTOR.match(n.label)) for n in nodos if n.tipo in ("Button", "RadioButton", "Tab", "")) >= 2 or \
        any(re.search(r"acceso privado a las fotos|private access to photos", n.label, re.I) for n in nodos)


def tocable(n):
    return n.tipo in TOCABLES or n.rol in ("button", "link", "tab", "switch", "botón", "enlace", "pestaña")


def teclado(nodos):
    """Altura a la que empieza el teclado (infinito si no hay): son muchas teclas de una letra, un número o un emoji."""
    teclas = [n.y for n in nodos if 0 < len(n.label) <= 2 and n.w < 60 and n.h < 70 and n.y > 200]
    return min(teclas) - 50 if len(teclas) >= 15 else float("inf")


def tapado(sim, n, nodos):
    """El centro del control queda detrás de una barra flotante de abajo: tocarlo pulsaría la barra."""
    # Dos o más pestañas en fila abajo son la barra entera, también los huecos entre ellas y su borde.
    abajo = [m for m in nodos if m.label and m.y > sim.alto * .82 and m.h < 90 and m.w < sim.ancho * .5
             and (m.tipo in ("RadioButton", "Tab", "TabButton") or m.rol in ("tab", "pestaña", "radio button"))]
    if any(m.nombre == n.nombre for m in abajo): return None      # es una de las pestañas
    if len(abajo) >= 2 and n.centro[1] > min(m.y for m in abajo) - 16: return abajo[0]
    if n.centro[1] < sim.alto * .84: return None
    return next((m for m in nodos if m is not n and tocable(m) and m.nombre != n.nombre and m.y > sim.alto * .82
                 and not (m.x <= n.x and m.x + m.w >= n.x + n.w)      # lo que lo contiene no lo tapa
                 and m.x <= n.centro[0] <= m.x + m.w and m.y <= n.centro[1] <= m.y + m.h), None)


def solapes(sim, nodos):
    """Botones pequeños encima de un texto que no es suyo. Solo sin bajar: al bajar, el texto pasa por debajo de las barras."""
    d = []; textos = [n for n in nodos if n.tipo in ("StaticText", "Heading") and n.label and sim.visible(n)]
    tope = teclado(nodos)
    for b in nodos:
        if b.tipo != "Button" or b.y >= tope or b.id == "breadcrumb" or not sim.visible(b) or b.w > 70 or b.h > 70: continue
        for t in textos:
            ancho, alto = min(b.x + b.w, t.x + t.w) - max(b.x, t.x), min(b.y + b.h, t.y + t.h) - max(b.y, t.y)
            dentro = t.x >= b.x - 2 and t.x + t.w <= b.x + b.w + 2           # el rótulo del propio botón
            if ancho > 6 and alto > 6 and ancho * alto > .2 * b.w * b.h and not dentro and t.label != b.label:
                d.append(("un botón pisa un texto", f"{b.nombre[:30]} sobre «{t.label[:40]}»"))
    return d


def defectos(sim, nodos, idioma):
    if de_ios(nodos): return []
    d = []; tope = teclado(nodos)
    dentro = lambda n: n.y >= tope or n.y + n.h <= 48        # el teclado y la barra de estado son del sistema
    for n in nodos:
        if not sim.visible(n) or dentro(n) or n.id == "breadcrumb" or DE_IOS.match(n.label): continue
        if tocable(n):
            if not (n.label or n.valor or n.id): d.append(("sin nombre para VoiceOver", f"{n.tipo} en {n.x:.0f},{n.y:.0f}"))
            elif n.id and not (n.label or n.valor): d.append(("sin nombre para VoiceOver", n.id))
            if n.tipo in ("Button", "Link", "Cell") and n.activo and min(n.w, n.h) < 28 and n.h * n.w < 44 * 44:
                d.append(("zona de toque pequeña", f"{n.nombre[:40]} {n.w:.0f}x{n.h:.0f}"))
            if n.x < -2 or n.x + n.w > sim.ancho + 2:
                if n.w <= sim.ancho: d.append(("se sale de la pantalla", n.nombre[:50]))
        t = n.label
        if t and CLAVE.match(t) and " " not in t and not re.search(r"\.(com|org|net|es|uk|json|pdf|io|app|ndjson|jpg)$", t) and t.count(".") <= 4 \
                and not re.match(r"^(com|org|net|api|cdn|www)\.", t) and n.tipo == "StaticText":
            d.append(("clave sin traducir", t))
        if t and FORMATO.search(t): d.append(("texto mal compuesto", t[:80]))
        if t and len(t) > 12 and n.tipo in ("StaticText", "Button"):
            if idioma.startswith("es") and len(INGLES.findall(t)) >= 2 and not ESPANOL.search(t): d.append(("texto en inglés", t[:80]))
            if idioma.startswith("en") and len(ESPANOL.findall(t)) >= 2 and not INGLES.search(t): d.append(("texto en español", t[:80]))
    return d


def cortos(sim, nodos):
    """Botones de menos de 44 puntos: se aciertan, pero peor. Los de menos de 28 ya salen en `defectos`."""
    if de_ios(nodos): return []
    tope = teclado(nodos)
    return defectos(sim, nodos, "") + [("zona de toque de menos de 44 puntos", f"{n.nombre[:40]} {n.w:.0f}x{n.h:.0f}") for n in nodos
            if n.tipo in ("Button", "Link") and n.activo and n.nombre and sim.visible(n) and 48 < n.y + n.h and n.y < tope and n.id != "breadcrumb"
            and not DE_IOS.match(n.label) and min(n.w, n.h) < 43.5 and not (min(n.w, n.h) < 28 and n.w * n.h < 44 * 44)]
