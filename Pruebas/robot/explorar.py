"""Usa la app por su cuenta: toca todo lo que encuentra y apunta lo que ve.

En cada pantalla nueva guarda una foto y busca defectos. Después de cada toque comprueba que la app
sigue viva, delante y respondiendo. Lo que borra datos lo deja para el final.
"""
import re, time
from mirar import tocable, defectos
from sim import LENTO

VOLVER = re.compile(r"^(atrás|volver|back|cancelar|cancel|cerrar|close|hecho|done|listo|ok|aceptar|entendido|ahora no|not now|todavía no|not yet)$", re.I)
PELIGRO = re.compile(r"borrar|eliminar|delete|erase|remove|restablecer|reset", re.I)
CAMPOS = {"TextField", "SecureTextField", "SearchField", "TextArea", "TextView"}


def firma(nodos, sim):
    """Identidad de una pantalla: sus controles y títulos, sin números ni posiciones finas."""
    p = set()
    for n in nodos:
        if not sim.visible(n) or n.tipo in ("Application", "Window", "Image", "Keyboard", "Key"): continue
        t = n.id or re.sub(r"[\d.,:/%]+", "#", n.label)[:40]
        if t and (tocable(n) or n.rol == "heading" or n.y < 160): p.add((n.tipo, t))
    return frozenset(p)


def parecidas(a, b):
    return bool(a or b) and len(a & b) / max(1, len(a | b)) > .8


class Explorador:
    def __init__(self, sim, idioma, minutos, tope=80):
        self.s, self.idioma, self.fin, self.tope = sim, idioma, time.time() + minutos * 60, tope
        self.pantallas = []   # {firma, foto, titulo, camino, hechas:set, defectos}
        self.sucesos = []; self.toques = 0; self.lentas = []; self.fuera = {}

    def apunta(self, clase, que, foto=True):
        self.sucesos.append({"clase": clase, "que": que, "foto": self.s.foto(clase) if foto else None})
        print(f"!! {clase}: {que}", flush=True)

    def reconoce(self, nodos, camino):
        f = firma(nodos, self.s)
        for p in self.pantallas:
            if parecidas(p["firma"], f): return p
        titulo = next((n.label for n in nodos if n.rol == "heading" and n.y < 200 and n.label), "") or \
            next((n.label for n in nodos if n.tipo == "StaticText" and n.y > 40 and n.label), "pantalla")
        p = {"firma": f, "titulo": titulo[:60], "camino": list(camino), "hechas": set(), "foto": self.s.foto(titulo),
             "defectos": sorted(set(defectos(self.s, nodos, self.idioma)))}
        self.pantallas.append(p)
        print(f"-- pantalla {len(self.pantallas)}: {titulo[:60]}" + "".join(f"\n     {a}: {b}" for a, b in p["defectos"]), flush=True)
        return p

    def acciones(self, nodos, p, peligro):
        vistas = set(); sal = []
        for n in nodos:
            if not tocable(n) or not n.activo or not self.s.visible(n): continue
            k = (n.tipo, n.id or re.sub(r"\d+", "#", n.label)[:60])
            if not k[1] or k in vistas or k in p["hechas"]: continue
            vistas.add(k)
            if n.y < 44 and n.h < 30: continue                        # barra de estado
            if VOLVER.match(n.label): continue                       # se usan para salir
            if bool(PELIGRO.search(n.label + " " + n.id)) != peligro: continue
            if any(q.tipo == "Keyboard" or q.rol == "keyboard" for q in _padres(n)): continue
            sal.append((k, n))
        # Una lista larga de filas iguales: con tres basta.
        filas = [a for a in sal if a[1].tipo == "Cell"]
        return [a for a in sal if a[1].tipo != "Cell"] + filas[:max(0, 3 - sum(1 for h in p["hechas"] if h[0] == "Cell"))]

    def comprueba(self, tras):
        """La app sigue viva, delante y contestando."""
        if not self.s.viva():
            self.apunta("cierre", tras); self.s.abre(); return False
        nodos = self.s.nodos()
        if not nodos:      # la app sigue viva: puede ser la lectura y no la app
            self.apunta("pantalla ilegible", tras); self.s.abre(); return False
        quien = self.s.delante(nodos)
        if self.s.app and quien and quien != self.s.app:
            self.fuera.setdefault(quien, []).append(tras); self.s.abre(); return False
        return True

    def vuelve(self, nodos):
        for n in nodos:
            if tocable(n) and VOLVER.match(n.label) and self.s.visible(n):
                self.s.toca(n); return True
        for n in nodos:     # la flecha de arriba a la izquierda
            if n.tipo == "Button" and n.x < 60 and 40 < n.y < 110 and n.w < 140:
                self.s.toca(n); return True
        return False

    def explora(self):
        for peligro in (False, True):
            camino, atascos = [], 0
            self.s.abre()
            while time.time() < self.fin and len(self.pantallas) < self.tope and atascos < 6:
                nodos = self.s.nodos()
                if not nodos:
                    if not self.comprueba("leer la pantalla"): camino = []
                    atascos += 1; continue
                p = self.reconoce(nodos, camino)
                quedan = self.acciones(nodos, p, peligro)
                if not quedan:
                    if not p.get("bajada", 0) >= 3:     # mirar más abajo antes de irse
                        p["bajada"] = p.get("bajada", 0) + 1
                        self.s.desliza(.5, .72, .5, .30); self.s.quieto(3); continue
                    pestana = self.pestana(nodos, peligro)
                    if pestana: self.s.toca(pestana); camino = [pestana.nombre]; self.s.quieto(4); atascos += 1; continue
                    if not self.vuelve(nodos): self.s.abre(); camino = []
                    else: camino = camino[:-1]
                    self.s.quieto(4); atascos += 1; continue
                atascos = 0
                k, n = quedan[0]; p["hechas"].add(k); self.toques += 1
                try:
                    self.s.toca(n)
                    if n.tipo in CAMPOS:
                        time.sleep(.6 * LENTO)
                        self.s.escribe("ana@example.com" if re.search(r"correo|mail", n.id + n.label, re.I) else "Prueba 12\n")
                except RuntimeError as e:
                    self.apunta("orden fallida", f"{n!r}: {e}", foto=False); continue
                t = self.s.quieto(8)
                if t > 5 * LENTO: self.lentas.append((n.nombre[:60], round(t / LENTO, 1)))
                camino.append(n.nombre)
                if not self.comprueba(f"{' > '.join(camino[-4:])}"): camino = []
        for f in self.s.cierres():
            self.sucesos.append({"clase": "informe de cierre", "que": f.name, "foto": None})
            (self.s.salida / f.name).write_bytes(f.read_bytes())

    def pestana(self, nodos, peligro):
        """Otra pestaña que todavía tenga algo por tocar."""
        self._t = getattr(self, "_t", {})
        abajo = [n for n in nodos if tocable(n) and n.y > self.s.alto * .86 and n.label and n.tipo != "Cell"]
        for n in sorted(abajo, key=lambda n: self._t.get((peligro, n.label), 0)):
            if self._t.get((peligro, n.label), 0) < 3:
                self._t[(peligro, n.label)] = self._t.get((peligro, n.label), 0) + 1
                return n


def _padres(n):
    while n.padre: n = n.padre; yield n
