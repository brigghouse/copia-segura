#!/usr/bin/env python3
"""Compone la foto de las pruebas de interfaz: el DNI de muestra sobre una mesa, torcido, con
sombra, luz desigual, algo de ruido y ubicación inventada en sus metadatos.

Uso: python3 Herramientas/muestras/escena.py   (necesita Pillow y numpy)
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, TiffImagePlugin

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
W, H = 1512, 2016
azar = np.random.default_rng(7)


def coeficientes(destino, origen):
    m = []
    for (x, y), (u, v) in zip(destino, origen):
        m += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
    return np.linalg.solve(np.array(m, float), np.array(origen, float).reshape(8))


# Mesa: ruido estirado en horizontal a varias escalas, como la veta de un tablero oscuro.
veta = np.zeros((H, W))
for ancho, alto, peso in ((6, 260, 1.0), (14, 700, .7), (40, 90, .5)):
    capa = Image.fromarray((azar.random((alto, ancho)) * 255).astype("uint8")).resize((W, H), Image.BICUBIC)
    veta += (np.asarray(capa) / 255 - .5) * peso
mesa = Image.fromarray((np.array([78, 60, 47])[None, None] + veta[..., None] * np.array([26, 21, 17])).clip(0, 255).astype("uint8"))

tarjeta = Image.open(os.path.join(RAIZ, "Nucleo/Sources/Nucleo/Recursos/Muestras/dniAnverso.jpg")).convert("RGB")
tw, th = tarjeta.size
redonda = Image.new("L", tarjeta.size, 0)
ImageDraw.Draw(redonda).rounded_rectangle((0, 0, tw - 1, th - 1), 58, fill=255)
c = coeficientes([(172, 742), (1318, 640), (1372, 1352), (196, 1428)], [(0, 0), (tw, 0), (tw, th), (0, th)])
puesta = tarjeta.transform((W, H), Image.PERSPECTIVE, c, Image.BICUBIC)
mascara = redonda.transform((W, H), Image.PERSPECTIVE, c, Image.BICUBIC)
sombra = Image.new("L", (W, H), 0)
sombra.paste(mascara, (10, 16))
sombra = sombra.filter(ImageFilter.GaussianBlur(14)).point(lambda v: int(v * .6))
mesa.paste(Image.new("RGB", (W, H), (12, 9, 7)), (0, 0), sombra)
mesa.paste(puesta, (0, 0), mascara)

# Luz de ventana desde arriba a la izquierda y ruido de sensor.
y, x = np.mgrid[0:H, 0:W]
luz = 1.06 - .30 * ((x / W) * .5 + (y / H) * .5)
final = np.asarray(mesa.filter(ImageFilter.GaussianBlur(.7)), float) * luz[..., None] + azar.normal(0, 3.2, (H, W, 1))
foto = Image.fromarray(final.clip(0, 255).astype("uint8"))
exif = Image.Exif()
exif[0x010F], exif[0x0110] = "Trasluz", "Camara de muestra"
R = TiffImagePlugin.IFDRational
exif[0x8825] = {1: "N", 2: (R(0), R(30), R(0)), 3: "E", 4: (R(0), R(30), R(0))}
foto.save(os.path.join(RAIZ, "TrasluzUITests/Recursos/muestra-dni.jpg"), quality=88, exif=exif)
