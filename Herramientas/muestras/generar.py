#!/usr/bin/env python3
"""Maqueta los documentos de muestra y escribe imagen y verdad de referencia en el núcleo.

Uso: python3 Herramientas/muestras/generar.py <carpeta node_modules/@fontsource> [retrato.jpg]
Necesita Google Chrome, Playwright o `chrome --headless`, y Pillow. Los documentos son ficticios:
disposición, colores y textos propios, sin escudos ni emblemas, con «MUESTRA» impreso.
Fuentes (SIL OFL 1.1): Archivo Narrow, B612 Mono y Mrs Saint Delafield. No viajan en la app.
"""
import base64, html, json, os, re, subprocess, sys, tempfile
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
NUCLEO = os.path.join(AQUI, "..", "..", "Nucleo", "Sources", "Nucleo", "Recursos")
SALIDA = os.path.join(NUCLEO, "Muestras")
CHROME = ["google-chrome", "--headless=new", "--no-sandbox", "--disable-gpu", "--allow-file-access-from-files",
          "--hide-scrollbars", "--force-color-profile=srgb", "--virtual-time-budget=8000"]

TEMAS = {
    "dni": dict(papel=["#e6eef6", "#f1eef7", "#f8ecee"], tinta=["#5f93c4", "#8f86c8", "#c98199"], fuerte="#2f5485", roseta=[.86, .42], sobre=.80),
    "tie": dict(papel=["#eaf3e8", "#f5f2e2", "#f7eadc"], tinta=["#6da678", "#b3a052", "#cc8f5a"], fuerte="#3d6b4b", roseta=[.86, .55], sobre=.80),
    "pasaporteES": dict(papel=["#f4eee2", "#f3ecee", "#e8ecf4"], tinta=["#bf9a5c", "#bb8392", "#7f94c0"], fuerte="#7a4a3a", roseta=[.80, .36], sobre=.68),
    "pasaporteGB": dict(papel=["#e6eff0", "#eeeef5", "#f4ecf0"], tinta=["#5fa0a6", "#8591c4", "#b886a8"], fuerte="#28566a", roseta=[.62, .40], sobre=.68),
    "permiso": dict(papel=["#eef3e4", "#e6f1ee", "#e6eaf4"], tinta=["#97a95a", "#5fa89a", "#7d93c4"], fuerte="#35615c", roseta=[.86, .45], sobre=.72),
}
DNI, NIE, SOPORTE, CAN, PAS_ES, PAS_GB, PERMISO = "12345678Z", "X1234567L", "AAA000000", "123456", "PAA000000", "123456789", "SAMPL912345AS9ZZ"


def control(s):
    v = lambda c: 0 if c == "<" else int(c) if c.isdigit() else ord(c) - 55
    return str(sum(v(c) * (7, 3, 1)[i % 3] for i, c in enumerate(s)) % 10)


def td1(tipo, opcional):
    r = lambda s, n: (s + "<" * n)[:n]
    l1 = r(tipo + "ESP" + SOPORTE + control(SOPORTE) + opcional, 30)
    c = "900101" + control("900101") + "F" + "300101" + control("300101") + "ESP" + "<" * 11
    return [l1, c + control(l1[5:30] + c[0:7] + c[8:15] + c[18:29]), r("EJEMPLO<PRUEBA<<MARTA", 30)]


def td3(pais, numero, titular):
    r = lambda s, n: (s + "<" * n)[:n]
    c = numero + control(numero) + pais + "900101" + control("900101") + "F" + "300101" + control("300101") + "<" * 14 + "<"
    return [r("P<" + pais + titular, 44), c + control(c[0:10] + c[13:20] + c[21:43])]


def valor(cat, tipo):
    gb = tipo in ("pasaporteGB", "permisoGBAnverso", "permisoGBReverso")
    if cat == "nombre": return ("SURNAME / GIVEN NAMES", ["SAMPLE", "ALEX"]) if gb else ("APELLIDOS / NOMBRE", ["EJEMPLO PRUEBA", "MARTA"])
    if cat == "numeroDocumento":
        return {"tieAnverso": ("NIE", [NIE]), "pasaporteES": ("PASAPORTE N.", [PAS_ES]), "pasaporteGB": ("PASSPORT NO.", [PAS_GB]),
                "permisoGBAnverso": ("5. LICENCE NO.", [PERMISO])}.get(tipo, ("DNI", [DNI]))
    if cat == "categoriasPermiso":
        return ("9. CATEGORIES", ["AM  01.01.2010  03.03.2030", "B   01.01.2010  03.03.2030", "BE  01.01.2010  03.03.2030"]) if tipo == "permisoGBReverso" else ("9. CATEGORIES", ["AM/B/BE"])
    if cat == "mrz":
        return ("", {"dniReverso": td1("ID", DNI), "tieReverso": td1("IR", NIE), "pasaporteES": td3("ESP", PAS_ES, "EJEMPLO<PRUEBA<<MARTA"),
                     "pasaporteGB": td3("GBR", PAS_GB, "SAMPLE<<ALEX")}[tipo])
    es, en = {
        "numeroSoporte": (("N. SOPORTE", [SOPORTE]),) * 2, "can": (("CAN", [CAN]),) * 2,
        "fechaNacimiento": (("NACIMIENTO", ["01 01 1990"]), ("DATE OF BIRTH", ["01.01.1990"])),
        "fechaExpedicion": (("EXPEDICION", ["02 02 2020"]), ("DATE OF ISSUE", ["02.02.2020"])),
        "fechaValidez": (("VALIDEZ", ["03 03 2030"]), ("DATE OF EXPIRY", ["03.03.2030"])),
        "sexo": (("SEXO", ["F"]),) * 2, "nacionalidad": (("NACIONALIDAD", ["ESP"]), ("NATIONALITY", ["GBR"])),
        "domicilio": (("DOMICILIO", ["CALLE INVENTADA 1", "00000 NINGUNA"]), ("8. ADDRESS", ["1 INVENTED STREET", "NOWHERE ZZ99 9ZZ"])),
        "lugarNacimiento": (("LUGAR DE NACIMIENTO", ["NINGUNA PARTE"]), ("PLACE OF BIRTH", ["NOWHERE"])),
        "padres": (("HIJA DE", ["ALEX Y CRIS"]),) * 2,
    }.get(cat, (("", []),) * 2)
    return en if gb else es


def main():
    fuentes = os.path.abspath(sys.argv[1])
    foto = None
    if len(sys.argv) > 2:
        foto = "data:image/jpeg;base64," + base64.b64encode(open(sys.argv[2], "rb").read()).decode()
    os.makedirs(SALIDA, exist_ok=True)
    plantilla = open(os.path.join(AQUI, "documento.html"), encoding="utf-8").read().replace("FUENTES", "file://" + fuentes)
    verdad, vistos = {}, set()
    for p in json.load(open(os.path.join(NUCLEO, "Datos", "Plantillas.json"), encoding="utf-8")):
        tipo = p["tipo"]
        if tipo in vistos: continue
        vistos.add(tipo)
        gb = tipo in ("pasaporteGB", "permisoGBAnverso", "permisoGBReverso")
        tema = next(v for k, v in TEMAS.items() if tipo.startswith(k))
        campos = []
        for c in p["campos"]:
            rotulo, lineas = valor(c["categoria"], tipo)
            campos.append(dict(c["rect"], categoria=c["categoria"], rotulo=rotulo, lineas=lineas))
        datos = dict(proporcion=p["proporcion"], tema=tema, campos=campos, foto=foto, firma="Alex Sample" if gb else "Marta Ejemplo",
                     cabecera=["MUESTRA · SPECIMEN", "NOT A REAL DOCUMENT" if gb else "SIN VALOR, DATOS INVENTADOS"],
                     micro="SPECIMEN NOT A REAL DOCUMENT " if gb else "MUESTRA SIN VALOR DATOS INVENTADOS ")
        alto = round(1600 / p["proporcion"])
        with tempfile.TemporaryDirectory() as tmp:
            pagina = os.path.join(tmp, "d.html")
            open(pagina, "w", encoding="utf-8").write(plantilla.replace("const D = DATOS;", "const D = " + json.dumps(datos, ensure_ascii=False) + ";"))
            dom = subprocess.run(CHROME + ["--dump-dom", "file://" + pagina], capture_output=True, text=True, check=True).stdout
            medidas = json.loads(html.unescape(re.search(r'data-campos="([^"]*)"', dom)[1]))
            png = os.path.join(tmp, "d.png")
            subprocess.run(CHROME + [f"--window-size=1600,{alto}", "--screenshot=" + png, "file://" + pagina], capture_output=True, check=True)
            Image.open(png).convert("RGB").crop((0, 0, 1600, alto)).save(os.path.join(SALIDA, tipo + ".jpg"), quality=88, subsampling=0)
        for c in medidas["campos"]:
            for k in ("x", "y", "ancho", "alto"): c[k] = round(c[k], 5)
        verdad[tipo] = medidas["campos"]
        print(tipo, len(medidas["campos"]))
    ruta = os.path.join(NUCLEO, "Datos", "Muestras.json")
    anterior = json.load(open(ruta, encoding="utf-8")) if os.path.exists(ruta) else {}
    if "foto" in anterior: verdad["foto"] = anterior["foto"]
    json.dump(verdad, open(ruta, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
