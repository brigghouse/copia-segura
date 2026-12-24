#!/usr/bin/env python3
"""Genera los SVG del icono de Trasluz (obra propia, sin recursos de terceros).

Uso:  python3 generar_icono.py <carpeta de salida>
PNG:  rsvg-convert -w 1024 -h 1024 icono.svg -o tmp.png  y aplanar a RGB (sin alfa).
"""
import sys

W = 1024
CW = 720
CH = round(CW / 1.586)            # tarjeta ID-1 (ISO/IEC 7810): 85,60 x 53,98 mm
CX = (W - CW) // 2
CY = (W - CH) // 2
CR = 27                           # 3,18 mm / 85,60 mm * 720
PITCH = 112                       # separacion entre renglones de la marca
STROKE = 34                       # grosor de cada renglon; giro de -30 grados
BAR = (CX + 60, CY + 78, 372, 88)                     # campo tapado
L1 = (CX + 60, CY + 78 + 88 + 52, 300, 34)
L2 = (CX + 60, CY + 78 + 88 + 52 + 34 + 40, 216, 34)
PH = (CX + CW - 60 - 168, CY + 78, 168, 214)          # hueco de la foto


def rect(t, fill, rx=0):
    x, y, w, h = t
    r = f' rx="{rx}"' if rx else ''
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}"{r} fill="{fill}"/>'


def svg(v):
    lines = ''.join(
        f'<rect x="-400" y="{y}" width="1824" height="{STROKE}"/>'
        for y in range(-400 + (PITCH - STROKE) // 2, 1424, PITCH))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1024" height="1024" viewBox="0 0 1024 1024">
<title>Trasluz</title>
<desc>Icono de Trasluz. Una tarjeta con un campo tapado, cruzada por los renglones diagonales (-30 grados) de la marca de agua, que siguen fuera de ella como se ve un papel al trasluz. Obra propia, sin recursos de terceros.</desc>
<defs>
<g id="renglones" transform="rotate(-30 512 512)">{lines}</g>
<clipPath id="tarjeta"><rect x="{CX}" y="{CY}" width="{CW}" height="{CH}" rx="{CR}"/></clipPath>
<clipPath id="barra"><rect x="{BAR[0]}" y="{BAR[1]}" width="{BAR[2]}" height="{BAR[3]}"/></clipPath>
</defs>
<rect width="1024" height="1024" fill="{v['fondo']}"/>
<use xlink:href="#renglones" fill="{v['renglonFondo']}"/>
<rect x="{CX}" y="{CY}" width="{CW}" height="{CH}" rx="{CR}" fill="{v['tarjeta']}"/>
{rect(PH, v['foto'], 6)}
{rect(L1, v['linea'])}
{rect(L2, v['linea'])}
<g clip-path="url(#tarjeta)"><use xlink:href="#renglones" fill="{v['renglonTarjeta']}" fill-opacity="{v['opTarjeta']}"/></g>
{rect(BAR, v['barra'])}
<g clip-path="url(#barra)"><use xlink:href="#renglones" fill="{v['renglonBarra']}" fill-opacity="{v['opBarra']}"/></g>
</svg>
'''


VARIANTES = {
    'icono': dict(fondo='#6A2A8C', renglonFondo='#8246A3', tarjeta='#FAFBF8', foto='#DFE3DC', linea='#B4BAB1',
                  renglonTarjeta='#6A2A8C', opTarjeta='0.20', barra='#0A0A0B', renglonBarra='#FFFFFF', opBarra='0.30'),
    'icono-oscuro': dict(fondo='#241030', renglonFondo='#3A1C4C', tarjeta='#E7E2EC', foto='#C4BFCB', linea='#9D97A6',
                         renglonTarjeta='#6A2A8C', opTarjeta='0.26', barra='#0A0A0B', renglonBarra='#FFFFFF', opBarra='0.30'),
    'icono-tintado': dict(fondo='#101010', renglonFondo='#262626', tarjeta='#E6E6E6', foto='#BDBDBD', linea='#9A9A9A',
                          renglonTarjeta='#000000', opTarjeta='0.16', barra='#3A3A3A', renglonBarra='#FFFFFF', opBarra='0.30'),
}

if __name__ == '__main__':
    out = sys.argv[1]
    for nombre, v in VARIANTES.items():
        with open(f'{out}/{nombre}.svg', 'w', newline='\n') as f:
            f.write(svg(v))
