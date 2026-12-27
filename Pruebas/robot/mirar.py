"""Defectos que se ven en el árbol de accesibilidad de una pantalla."""
import re

TOCABLES = {"Button", "Link", "Cell", "Switch", "Toggle", "CheckBox", "RadioButton", "PopUpButton", "MenuItem", "MenuButton",
            "TextField", "SecureTextField", "SearchField", "TextArea", "TextView", "Slider", "Stepper", "Tab", "DisclosureTriangle"}
CLAVE = re.compile(r"^[a-z][a-zA-Z0-9]*(\.[a-zA-Z0-9]+)+$")            # «ajustes.borrarTodo» a la vista: falta la traducción
FORMATO = re.compile(r"%(\d+\$)?(@|lld|d|\.\d+f)|\bOptional\(|\bnil\b|\bNaN\b")
INGLES = re.compile(r"\b(the|your|you|with|this|that|have|from|delete|settings|cancel|save|share|close|back)\b", re.I)
ESPANOL = re.compile(r"\b(los|las|una|para|con|que|tus?|ajustes|cancelar|guardar|borrar|cerrar|está|más)\b", re.I)


def tocable(n):
    return n.tipo in TOCABLES or n.rol in ("button", "link", "tab", "switch", "botón", "enlace", "pestaña")


def teclado(nodos):
    """Altura a la que empieza el teclado (infinito si no hay): son muchas teclas de una letra."""
    teclas = [n.y for n in nodos if len(n.label) == 1 and n.label.isalpha() and n.w < 60 and n.h < 70]
    return min(teclas) - 50 if len(teclas) >= 15 else float("inf")


def defectos(sim, nodos, idioma):
    d = []; tope = teclado(nodos)
    dentro = lambda n: n.y >= tope or n.y + n.h <= 48        # el teclado y la barra de estado son del sistema
    for n in nodos:
        if not sim.visible(n) or dentro(n): continue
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
