#!/usr/bin/env python3
"""Prepara las dos fotos de las muestras a partir de los originales, que no se guardan en el repo.

Uso: python3 Herramientas/muestras/fotos.py calle.jpg busto.jpg retrato-salida.jpg FiraSans-Medium.ttf
Necesita opencv-python, numpy y Pillow. Fira Sans (SIL OFL 1.1) solo dibuja la matrícula.

calle.jpg  Nilo Velez, CC0: https://wordpress.org/photos/photo/2476710fa7/
           Se recortan los peatones, se borran pegatinas y marcas y se añade una matrícula inventada.
busto.jpg  The Metropolitan Museum of Art, dominio público: https://www.metmuseum.org/art/collection/search/251350
           Retrato romano de mármol. Hace de foto de los documentos: así no sale ninguna persona.
"""
import json, os, sys
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

NUCLEO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Nucleo", "Sources", "Nucleo", "Recursos")
calle, busto, retrato, tipo = sys.argv[1:5]


def hacer_retrato():
    im = cv2.imread(busto)
    m = np.full(im.shape[:2], cv2.GC_BGD, np.uint8)
    m[255:1036, 200:716] = cv2.GC_PR_BGD
    claro = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY) > 70
    m[255:1036, 200:716][claro[255:1036, 200:716]] = cv2.GC_PR_FGD
    m[990:, :300] = cv2.GC_BGD
    m[1000:, 592:] = cv2.GC_BGD
    m[1036:] = cv2.GC_BGD
    cv2.ellipse(m, (458, 640), (190, 330), 0, 0, 360, cv2.GC_FGD, -1)
    cv2.grabCut(im, m, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
    alfa = np.where((m == 1) | (m == 3), 255, 0).astype(np.uint8)
    alfa = cv2.morphologyEx(alfa, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    alfa = cv2.GaussianBlur(cv2.erode(alfa, np.ones((3, 3), np.uint8)), (0, 0), 1.4)[..., None] / 255
    gris = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY).astype(float)
    gris = 255 * np.clip((gris - 18) / 215, 0, 1) ** 1.06
    fondo = np.full(gris.shape, 226.0)
    final = gris * alfa[..., 0] + fondo * (1 - alfa[..., 0])
    Image.fromarray(final.clip(0, 255).astype(np.uint8)).crop((118, 196, 798, 1016)).save(retrato, quality=92)


def hacer_calle():
    im = cv2.imread(calle)
    borrar = np.zeros(im.shape[:2], np.uint8)
    for x0, y0, x1, y1 in ((1062, 588, 1158, 632), (1086, 632, 1250, 752), (1284, 660, 1324, 700), (988, 614, 1046, 678), (1366, 780, 1432, 806)):
        borrar[y0:y1, x0:x1] = 255
    # Las pintadas del morro, para que la chapa quede limpia alrededor.
    zona = np.zeros_like(borrar)
    cv2.fillPoly(zona, [np.array([(1040, 585), (1425, 575), (1490, 715), (1050, 765)])], 255)
    gris = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY)
    trazos = cv2.dilate(((gris < 172) & (zona > 0)).astype(np.uint8) * 255, np.ones((9, 9), np.uint8))
    trazos[:612, 1240:1320] = 0  # la base del limpiaparabrisas
    borrar |= trazos & zona
    limpia = cv2.inpaint(im, borrar, 9, cv2.INPAINT_TELEA)
    suave = cv2.GaussianBlur(limpia, (0, 0), 6)
    peso = cv2.GaussianBlur(borrar, (0, 0), 3)[..., None] / 255
    grano = np.random.default_rng(3).normal(0, 2.0, im.shape)
    limpia = (limpia * (1 - peso) + (suave + grano) * peso).clip(0, 255).astype(np.uint8)

    # Matrícula inventada: blanca con canto azul, en la perspectiva del guardabarros.
    pw, ph = 1040, 240
    placa = Image.new("RGB", (pw, ph), "#eceeec")
    d = ImageDraw.Draw(placa)
    d.rectangle((0, 0, 92, ph), fill="#1f3f8f")
    d.rounded_rectangle((5, 5, pw - 6, ph - 6), 22, outline="#1a1a1a", width=7)
    f = ImageFont.truetype(tipo, 214)
    texto = "1234 BCD"
    a = d.textbbox((0, 0), texto, font=f)
    tx, ty = 92 + (pw - 92 - (a[2] - a[0])) / 2 - a[0], (ph - (a[3] - a[1])) / 2 - a[1]
    d.text((tx, ty), texto, font=f, fill="#16171a")
    caja = [(tx + a[0], ty + a[1]), (tx + a[2], ty + a[1]), (tx + a[2], ty + a[3]), (tx + a[0], ty + a[3])]
    esquinas = np.float32([(1222, 944), (1482, 910), (1487, 972), (1227, 1008)])
    M = cv2.getPerspectiveTransform(np.float32([(0, 0), (pw, 0), (pw, ph), (0, ph)]), esquinas)
    sobre = cv2.warpPerspective(cv2.cvtColor(np.asarray(placa), cv2.COLOR_RGB2BGR), M, (im.shape[1], im.shape[0]), flags=cv2.INTER_AREA)
    alfa = cv2.warpPerspective(np.full((ph, pw), 255, np.uint8), M, (im.shape[1], im.shape[0]), flags=cv2.INTER_AREA)
    alfa = cv2.GaussianBlur(alfa, (0, 0), .8)[..., None] / 255
    sombra = cv2.GaussianBlur(np.roll(alfa[..., 0], (7, 3), (0, 1)), (0, 0), 6)[..., None] * .55
    base = limpia * (1 - sombra)
    luz = np.array([.80, .82, .84])
    final = base * (1 - alfa) + cv2.GaussianBlur(sobre, (0, 0), .9) * luz * alfa
    puntos = cv2.perspectiveTransform(np.float32([caja]), M)[0]

    x0, y0, x1, y1 = 216, 96, 1540, 1346
    recorte = Image.fromarray(cv2.cvtColor(final.clip(0, 255).astype(np.uint8), cv2.COLOR_BGR2RGB)).crop((x0, y0, x1, y1))
    W, H = x1 - x0, y1 - y0
    recorte = recorte.resize((1600, round(1600 * H / W)), Image.LANCZOS)
    recorte.save(os.path.join(NUCLEO, "Muestras", "foto.jpg"), quality=86)

    def norma(px0, py0, px1, py1):
        return dict(x=round((px0 - x0) / W, 5), y=round((py0 - y0) / H, 5), ancho=round((px1 - px0) / W, 5), alto=round((py1 - py0) / H, 5))
    xs, ys = puntos[:, 0], puntos[:, 1]
    ruta = os.path.join(NUCLEO, "Datos", "Muestras.json")
    datos = json.load(open(ruta, encoding="utf-8")) if os.path.exists(ruta) else {}
    datos["foto"] = [
        dict(categoria="matricula", **norma(float(xs.min()), float(ys.min()), float(xs.max()), float(ys.max())), texto=texto),
        dict(categoria="texto", **norma(528, 142, 1012, 224), texto="LIBRERIA ANTICUARIA"),
    ]
    json.dump(datos, open(ruta, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=1)


hacer_retrato()
hacer_calle()
