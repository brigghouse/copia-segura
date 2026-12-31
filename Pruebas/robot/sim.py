"""Un iPhone simulado que se maneja con órdenes sencillas (serve-sim + simctl)."""
import hashlib, json, os, re, subprocess, time, unicodedata, urllib.request
from pathlib import Path

LENTO = float(os.environ.get("LENTO", "1"))
PUERTO = os.environ.get("PUERTO_SERVE", "3100")


def corre(*a, plazo=60, entrada=None, entorno=None):
    try:
        return subprocess.run(a, capture_output=True, text=True, timeout=plazo * LENTO, input=entrada,
                              env={**os.environ, **entorno} if entorno else None)
    except subprocess.TimeoutExpired as e:
        return subprocess.CompletedProcess(a, 124, "", f"sin respuesta en {plazo * LENTO:.0f} s: {e.cmd[:3]}")


class Nodo:
    """Un control de la pantalla. Entiende las tres formas de serve-sim: rápida, completa y en bruto (AX…)."""
    def __init__(self, n):
        self.id = str(n.get("AXUniqueId") or n.get("id") or "").strip()
        if self.id == n.get("path"): self.id = ""          # sin identificador, serve-sim pone el camino
        self.label = str(n.get("AXLabel") or n.get("label") or "").strip()
        self.valor = str(n.get("AXValue") or n.get("value") or "").strip()
        self.tipo = n.get("type") or ""
        self.rol = (n.get("role_description") or n.get("role") or "").lower()
        self.activo = n.get("enabled", True)
        f = n.get("frame") or {}
        self.x, self.y, self.w, self.h = (float(f.get(a) or f.get(b) or 0) for a, b in (("x", "x"), ("y", "y"), ("width", "w"), ("height", "h")))

    @property
    def centro(self): return self.x + self.w / 2, self.y + self.h / 2

    @property
    def dedo(self):
        """Dónde lo tocaría una persona. En una fila con interruptor, tocar el texto no hace nada: hay que ir a la derecha."""
        if self.tipo in ("CheckBox", "Switch") and self.w > 120: return self.x + self.w - 48, self.y + self.h / 2
        return self.centro

    @property
    def nombre(self): return self.id or self.label

    def __repr__(self): return f"{self.tipo}:{self.nombre[:50]}"


class Sim:
    def __init__(self, udid, bundle, salida, args=()):
        self.u, self.bundle, self.salida = udid, bundle, Path(salida)
        self.args = list(args)
        self.salida.mkdir(parents=True, exist_ok=True)
        self.ancho = self.alto = 0
        self.fotos = []; self.lecturas = []; self.ciegas = 0; self.muestra = False
        self.entorno = None    # con qué se abre la app para que vea la cámara simulada
        self.inicio = time.time(); self.punto = None

    # ---- órdenes
    def serve(self, *a, plazo=60): return corre("serve-sim", *a, "-d", self.u, plazo=plazo)
    def simctl(self, *a, plazo=90, entorno=None): return corre("xcrun", "simctl", *a, plazo=plazo, entorno=entorno)

    def nodos(self):
        """Lo que hay en pantalla. Un árbol sin ningún nombre es una lectura fallida, no una pantalla vacía."""
        for vez in range(4):
            t = time.monotonic(); texto = (self.pide("ax/snapshot?all=1") if vez < 2 else "") or self.pide("ax") or self.serve("ax").stdout; self.lecturas.append(time.monotonic() - t)
            try:
                raiz = json.loads(texto)
            except json.JSONDecodeError:
                time.sleep(1); continue
            if isinstance(raiz, dict):
                pant, pila = raiz.get("screen") or {}, list(raiz.get("nodes") or raiz.get("elements") or [])
            else:
                pant, pila = (raiz[0].get("frame") if raiz else None) or {}, list(raiz)
            sal = []
            while pila:
                n = pila.pop(0); sal.append(Nodo(n)); pila[:0] = n.get("children") or []
            if pant.get("width", 0) > 1:
                self.ancho, self.alto = float(pant["width"]), float(pant["height"])
                if not self.muestra and len(sal) > 3:
                    self.muestra = True; (self.salida / "arbol.json").write_text(texto)
                if any(n.nombre for n in sal if n.tipo not in ("Application", "Window")): self.ciegas = 0; return sal
            time.sleep(1 + vez)
        self.ciegas += 1
        if self.ciegas in (1, 5):
            (self.salida / f"lectura-fallida-{self.ciegas}.txt").write_text(texto[:8000])
            print(f"!! no leo la pantalla ({self.lecturas[-1]:.0f} s): {texto[:200]}", flush=True)
        return []

    def pide(self, que):
        """Pregunta directamente al servidor: se ahorra arrancar un programa en cada lectura."""
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{PUERTO}/helper/{self.u}/{que}", timeout=30 * LENTO) as r:
                return r.read().decode()
        except (OSError, ValueError):
            return ""

    def delante(self):
        """El identificador de la app que está delante, o vacío si no se sabe."""
        try:
            return json.loads(self.pide("foreground") or "{}").get("bundleId") or ""
        except (ValueError, AttributeError):
            return ""

    def visible(self, n):
        cx, cy = n.centro
        if n.h > self.alto / 3: cy = min(max(cy, 0), self.alto) if min(n.y + n.h, self.alto) - max(n.y, 0) > 90 else cy      # un texto alto: basta con ver un trozo
        return n.w > 0 and n.h > 0 and 0 <= cx <= self.ancho and 0 <= cy <= self.alto

    def busca(self, que, nodos=None):
        nodos = nodos if nodos is not None else self.nodos()
        for prueba in (lambda n: n.id == que, lambda n: n.label == que, lambda n: que.lower() in n.label.lower()):
            hay = [n for n in nodos if prueba(n) and self.visible(n)]
            if hay: return hay[0]

    def espera(self, que, seg=20):
        fin = time.monotonic() + seg * LENTO
        while time.monotonic() < fin:
            n = self.busca(que)
            if n: return n
            time.sleep(.4)

    def quieto(self, seg=6):
        """Espera a que la pantalla deje de cambiar y dice cuánto ha tardado."""
        t = time.monotonic(); antes = None
        while time.monotonic() - t < seg * LENTO:
            ahora = [(n.tipo, n.label, round(n.x), round(n.y)) for n in self.nodos()]
            if ahora and ahora == antes: break
            antes = ahora; time.sleep(.25)
        return time.monotonic() - t

    def toca(self, n):
        x, y = n.dedo if isinstance(n, Nodo) else n
        r = self.serve("tap", f"{x / self.ancho:.4f}", f"{y / self.alto:.4f}")
        if r.returncode: raise RuntimeError(f"no pude tocar: {(r.stderr or r.stdout)[:200]}")

    def desliza(self, x1, y1, x2, y2):
        ws = f"ws://127.0.0.1:{PUERTO}/helper/{self.u}/ws"
        for _ in range(2):
            r = corre("node", str(Path(__file__).with_name("dedo.mjs")), ws, *(f"{v:.4f}" for v in (x1, y1, x2, y2)), plazo=25)
            if not r.returncode: return
            time.sleep(1)
        print(f"!! no pude deslizar: {r.stderr[:200]}", flush=True)

    def escribe(self, texto):
        r = self.serve("type", texto) if texto.isascii() else self.serve("paste", texto)
        if r.returncode: raise RuntimeError(f"no pude escribir: {(r.stderr or r.stdout)[:200]}")

    # ---- cámara
    def escena(self, foto):
        """Pone una foto delante de la cámara. La primera vez reinicia la app, que luego se abre siempre con cámara."""
        if self.entorno:
            for _ in range(3):
                r = self.serve("camera", "switch", str(foto))
                if not r.returncode: break
                time.sleep(4)
        else:
            for _ in range(2):     # el ayudante a veces tarda más de lo que espera
                r = self.serve("camera", self.bundle, "--file", str(foto), "--no-mirror")
                if not r.returncode: break
                time.sleep(3)
            lib = next(iter(Path(corre("npm", "root", "-g").stdout.strip()).glob("serve-sim/dist/simcam/*.dylib")), None)
            if not r.returncode and lib:
                self.entorno = {"SIMCTL_CHILD_DYLD_INSERT_LIBRARIES": str(lib), "SIMCTL_CHILD_SIMCAM_MIRROR_MODE": "off",
                                "SIMCTL_CHILD_SIMCAM_SHM_NAME": "/serve-sim-cam-" + hashlib.sha1(self.u.encode()).hexdigest()[:8]}
        if r.returncode: raise RuntimeError(f"sin cámara: {(r.stderr or r.stdout)[:200]}")
        time.sleep(LENTO)

    # ---- app
    def abre(self, extra=()):
        self.simctl("terminate", self.u, self.bundle)
        r = self.simctl("launch", self.u, self.bundle, *self.args, *extra, entorno=self.entorno)
        if r.returncode: raise RuntimeError(f"la app no abre: {r.stderr[:300]}")
        time.sleep(1.5 * LENTO); self.quieto(12)

    def proceso(self):
        """Nombre del ejecutable, que es con el que firma en el registro."""
        r = self.simctl("get_app_container", self.u, self.bundle, "app")
        return Path(r.stdout.strip()).stem

    def viva(self):
        r = self.simctl("spawn", self.u, "launchctl", "list")
        return r.returncode != 0 or f"UIKitApplication:{self.bundle}" in r.stdout

    def cierres(self):
        """Informes de cierre de esta app escritos desde que empezó la prueba."""
        d = Path.home() / "Library/Logs/DiagnosticReports"; hay = []
        for f in d.glob("**/*.ips") if d.exists() else []:
            if f.stat().st_mtime >= self.inicio and self.bundle in f.read_text(errors="replace")[:3000]:
                hay.append(f)
        return hay

    def huella(self):
        """Resumen de lo que se ve, para saber si la pantalla se ha movido."""
        f = self.salida / ".huella.png"; self.simctl("io", self.u, "screenshot", "--type=png", str(f))
        if not f.exists(): return None
        h = hashlib.md5(f.read_bytes()).hexdigest(); f.unlink(); return h

    def foto(self, nombre):
        nombre = unicodedata.normalize("NFKD", nombre).encode("ascii", "ignore").decode()      # una «ñ» en el nombre se rompe al pasar por zip a Windows
        nombre = re.sub(r"[^\w-]+", "-", nombre)[:60].strip("-")
        f = self.salida / f"{len(self.fotos):03}-{nombre}.jpg"
        self.simctl("io", self.u, "screenshot", "--type=jpeg", str(f))
        if f.exists():
            corre("sips", "-Z", "1100", str(f)); self.fotos.append(f.name)
        return f.name
