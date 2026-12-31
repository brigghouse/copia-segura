"""Mide en la foto lo que el árbol de accesibilidad no dice: contraste de los textos y textos cortados con puntos suspensivos."""
from PIL import Image

MINIMO, GRANDE = 4.5, 3.0      # WCAG 2.2, criterio 1.4.3: texto normal y texto grande


def luz(c):
    r, g, b = (v / 255 / 12.92 if v / 255 <= .04045 else ((v / 255 + .055) / 1.055) ** 2.4 for v in c[:3])
    return .2126 * r + .7152 * g + .0722 * b


def razon(a, b):
    a, b = luz(a), luz(b); return (max(a, b) + .05) / (min(a, b) + .05)


def tinta(im):
    """Fondo (el color que más se repite) y, por color, cuántos píxeles hay y cuánto contrastan. None si el fondo no es liso."""
    im = im.convert("RGB").point(lambda v: v & 0xFC | 2); cuenta = im.getcolors(im.width * im.height)
    total = im.width * im.height; _, fondo = max(cuenta)
    cerca = sum(n for n, c in cuenta if max(abs(a - b) for a, b in zip(c, fondo)) <= 8)
    if cerca < .4 * total: return None
    return im, fondo, {c: (n, razon(c, fondo)) for n, c in cuenta}


def renglones(im, fondo, colores):
    """Franjas de la foto con letra: [(arriba, abajo, máscara)]."""
    marca = {c for c, (_, r) in colores.items() if r > 1.35}; px = im.load(); filas = []
    llenas = [[x for x in range(im.width) if px[x, y] in marca] for y in range(im.height)]
    y = 0
    while y < im.height:
        if llenas[y]:
            a = y
            while y < im.height and llenas[y]: y += 1
            filas.append((a, y, llenas[a:y]))
        y += 1
    return filas


def contraste(im):
    """Contraste del texto con su fondo, o None si no se puede medir. Se mira la parte más marcada: los bordes de cada letra son medias tintas."""
    t = tinta(im)
    if not t: return None
    colores = sorted(((r, n) for n, r in t[2].values() if r > 1.15), reverse=True); hay = sum(n for _, n in colores)
    if hay < 40: return None
    van = 0
    for r, n in colores:
        van += n
        if van >= .2 * hay: return r


def manchas(filas):
    """Trozos sueltos de tinta de un renglón: (izquierda, arriba, derecha, abajo)."""
    quedan = {(x, y) for y, f in enumerate(filas) for x in f}; sal = []
    while quedan:
        pila = [quedan.pop()]; x0 = x1 = pila[0][0]; y0 = y1 = pila[0][1]
        while pila:
            x, y = pila.pop(); x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y)
            for v in ((x + a, y + b) for a in (-1, 0, 1) for b in (-1, 0, 1)):
                if v in quedan: quedan.discard(v); pila.append(v)
        sal.append((x0, y0, x1 + 1, y1 + 1))
    return sorted(sal)


def cortado(im):
    """El último renglón acaba en tres puntos iguales, seguidos y a la misma altura."""
    t = tinta(im)
    if not t: return False
    filas = [f for f in renglones(*t) if f[1] - f[0] > 1]
    if not filas: return False
    arriba, abajo, llenas = filas[-1]; alto = abajo - arriba; m = manchas(llenas)
    if len(m) < 4: return False
    p = m[-3:]; lados = [v for q in p for v in (q[2] - q[0], q[3] - q[1])]; ancho = sum(lados) / 6
    if min(lados) < 2 or max(lados) > 1.6 * min(lados) or ancho > .3 * alto: return False
    s1, s2 = p[1][0] - p[0][0], p[2][0] - p[1][0]
    return abs(p[0][3] - p[2][3]) <= 2 and abs(p[0][3] - p[1][3]) <= 2 and abs(s1 - s2) <= max(2, .25 * s1) and 1.2 * ancho < s1 < 4 * ancho \
        and p[0][1] > .4 * alto      # abajo, donde la línea de escritura: no a media altura


def mide(foto, m):
    """Defectos de una foto a partir de los textos que se leían en ella."""
    im = Image.open(foto).convert("RGB"); e = im.width / m["ancho"]; sal = []; grande = " con letra máxima" if "extra-extra-extra" in m["letra"] and "access" in m["letra"] else ""
    for t in m["textos"]:
        x, y, w, h = t["caja"]; trozo = im.crop((round(x * e), round(y * e), round((x + w) * e), round((y + h) * e))); r = contraste(trozo)
        if r is None: continue
        icono = t["tipo"] in ("Button", "Link") and w < 70 and h < 70
        alto = max((f[1] - f[0] for f in renglones(*tinta(trozo))), default=0) / e      # una letra de 24 puntos mide unos 17 de alto sin contar rabillos
        pide = GRANDE if icono or alto >= 17 else MINIMO
        if r < pide * .97: sal.append(("poco contraste", f"«{t['texto'][:60]}» {r:.1f} a 1, hacen falta {pide:.1f}"))
        if not t["texto"].rstrip().endswith(("…", "...")) and cortado(trozo): sal.append(("texto cortado" + grande, f"«{t['texto'][:80]}»"))
    return sorted(set(sal))
