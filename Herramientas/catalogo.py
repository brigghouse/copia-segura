#!/usr/bin/env python3
"""Regenera los catálogos de cadenas (sin Mac no hay Xcode que las extraiga).

Uso: python3 Herramientas/catalogo.py
Busca las llamadas L("…") del código, exige que cada clave tenga traducción en
traducciones.json y escribe Localizable.xcstrings de la app y de la extensión.
Falla (salida 1) si falta alguna traducción.
"""
import glob, json, os, re, sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESTINOS = {
    "Trasluz/Recursos/Localizable.xcstrings": ["Trasluz"],
    "Compartir/Localizable.xcstrings": ["Compartir", "Trasluz/Componentes", "Trasluz/Tema", "Trasluz/Servicios"],
}

def claves(carpetas):
    halladas = []
    for carpeta in carpetas:
        for ruta in sorted(glob.glob(os.path.join(RAIZ, carpeta, "**", "*.swift"), recursive=True)):
            texto = open(ruta, encoding="utf-8").read()
            for m in re.finditer(r'\bL\(\s*"((?:[^"\\]|\\.)*)"', texto):
                clave = m.group(1).replace('\\"', '"')
                if clave not in halladas:
                    halladas.append(clave)
    return halladas

def main():
    traducciones = json.load(open(os.path.join(RAIZ, "Herramientas", "traducciones.json"), encoding="utf-8"))
    faltan = []
    for destino, carpetas in DESTINOS.items():
        cadenas = {}
        for clave in sorted(claves(carpetas)):
            if clave not in traducciones:
                faltan.append(clave)
                continue
            unidad = lambda valor: {"stringUnit": {"state": "translated", "value": valor}}
            cadenas[clave] = {"localizations": {"en": unidad(traducciones[clave]), "en-GB": unidad(traducciones[clave]), "es": unidad(clave)}}
        with open(os.path.join(RAIZ, destino), "w", encoding="utf-8", newline="\n") as f:
            json.dump({"sourceLanguage": "es", "strings": cadenas, "version": "1.0"}, f, ensure_ascii=False, indent=2, sort_keys=True)
            f.write("\n")
    if faltan:
        print("Faltan traducciones:", *sorted(set(faltan)), sep="\n  ")
        sys.exit(1)
    print("Catálogos al día.")

if __name__ == "__main__":
    main()
