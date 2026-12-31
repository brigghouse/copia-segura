#!/usr/bin/env python3
"""Decide si hace falta un Mac y reutiliza la app ya compilada.

  app.py huella                    identificador del código que se compila
  app.py decidir                   ci: ¿hay que pasar las pruebas en un Mac?
  app.py esperar                   capturas y robot: espera en Linux si otro flujo está compilando lo mismo
  app.py traer <carpeta>           descarga la app compilada, si existe
  app.py contenido <carpeta>       pone en la app compilada el contenido de este commit

La huella no cuenta lo que no se compila (documentos, flujos, contenido): dos commits con el mismo
código comparten la app compilada y el resultado de las pruebas. Ajustes de cada app: .github/app.json.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import time

FUERA = [".github/*", "docs/*", "Diseno/*", "Contenido/*", "Herramientas/*", "Pruebas/*", "Paquetes/*/Tests/*",
         "*.md", "LICENSE", ".gitignore", ".gitattributes"]
DENTRO = [".github/actions/app/action.yml"]     # cómo se compila sí cuenta
FLUJOS = (".github/workflows/ci.yml", ".github/workflows/capturas.yml", ".github/workflows/robot.yml")
REPO = os.environ.get("GITHUB_REPOSITORY", "")


def ajustes(raiz):
    f = pathlib.Path(raiz) / ".github/app.json"
    return json.loads(f.read_text(encoding="utf-8")) if f.exists() else {}


def huella(ficheros, conf):
    """ficheros: (modo, sha, ruta) de todo el árbol."""
    fuera = FUERA + conf.get("no_compila", []) + ([conf["contenido"] + "/*"] if conf.get("contenido") else [])
    h = hashlib.sha256()
    for modo, sha, ruta in sorted(ficheros, key=lambda x: x[2]):
        if ruta in DENTRO or not any(fnmatch.fnmatchcase(ruta, p) for p in fuera):
            h.update(f"{modo} {sha} {ruta}\n".encode())
    return h.hexdigest()[:32]


def arbol_local(raiz):
    s = subprocess.run(["git", "ls-tree", "-r", "-z", "HEAD"], cwd=raiz, check=True, capture_output=True).stdout.decode()
    for x in filter(None, s.split("\0")):
        datos, ruta = x.split("\t", 1)
        modo, _, sha = datos.split()
        yield modo, sha, ruta


def api(ruta):
    for i in range(4):
        r = subprocess.run(["gh", "api", ruta], capture_output=True, text=True)
        if r.returncode == 0:
            return json.loads(r.stdout)
        time.sleep(3 * i)
    raise RuntimeError(f"GitHub no responde: {ruta}: {r.stderr.strip()[:200]}")


def arbol_remoto(sha):
    d = api(f"repos/{REPO}/git/trees/{sha}?recursive=1")
    if d.get("truncated"):
        raise RuntimeError("árbol cortado")
    return [(x["mode"], x["sha"], x["path"]) for x in d["tree"] if x["type"] != "tree"]


def propio(a):
    """Un artefacto vale si no ha caducado y salió de este repositorio, no de una copia ajena."""
    w = a.get("workflow_run") or {}
    return not a["expired"] and w.get("repository_id") is not None and w["repository_id"] == w.get("head_repository_id")


def probada(h):
    return any(propio(a) for a in api(f"repos/{REPO}/actions/artifacts?name=probada-{h}&per_page=20")["artifacts"])


def compiladas(h):
    """{versión de Xcode: id del artefacto más nuevo}"""
    sal = {}
    for p in (1, 2, 3):
        lote = api(f"repos/{REPO}/actions/artifacts?per_page=100&page={p}")["artifacts"]
        for a in lote:
            if a["name"].startswith(f"app-{h}-xcode") and propio(a):
                sal.setdefault(a["name"].rsplit("-xcode", 1)[1], a["id"])
        if len(lote) < 100:
            break
    return sal


def elegir(hay, xcode):
    """Con pruebas de Xcode, solo la compilada con el mismo Xcode; para abrir la app vale cualquiera."""
    if xcode:
        return hay.get(xcode)
    return max(hay.items(), key=lambda v: [int(n) for n in v[0].split(".")])[1] if hay else None


def macs_vivos(h, conf, flujos, mio):
    """Trabajos de Mac sin terminar, de ejecuciones anteriores a esta y con el mismo código."""
    sal, vistos = [], {}
    for estado in ("in_progress", "queued"):
        for r in api(f"repos/{REPO}/actions/runs?status={estado}&per_page=50")["workflow_runs"]:
            if r["id"] >= mio or r["path"].split("@")[0] not in flujos:
                continue
            s = r["head_sha"]
            if s not in vistos:
                vistos[s] = huella(arbol_remoto(s), conf)
            if vistos[s] != h:
                continue
            for j in api(f"repos/{REPO}/actions/runs/{r['id']}/jobs?per_page=100")["jobs"]:
                if any("macos" in e for e in j["labels"]) and j["status"] != "completed":
                    sal.append((r["html_url"], j["status"]))
    return sal


def decidir(h, conf, mio, mac, forzar):
    if mac == "ninguno":
        return False, "se pidió solo Linux"
    if forzar:
        return True, "se pidió repetir las pruebas"
    if probada(h):
        return False, "este mismo código ya pasó las pruebas en un Mac; lo que cambia se valida en Linux"
    vivos = macs_vivos(h, conf, FLUJOS[:1], mio)
    if vivos:
        return False, f"este mismo código ya se está probando en {vivos[0][0]}"
    return True, "código sin probar"


def esperar(h, conf, mio, reloj=time.monotonic, dormir=time.sleep, en_cola=12 * 60, en_marcha=30 * 60):
    """True si ya hay app compilada. Se espera en Linux, que no gasta Mac."""
    t0 = reloj()
    while True:
        if compiladas(h):
            return True
        vivos = macs_vivos(h, conf, FLUJOS, mio)
        tope = en_marcha if any(e == "in_progress" for _, e in vivos) else en_cola
        if not vivos or reloj() - t0 >= tope:
            return False
        print(f"Se está compilando en {vivos[0][0]}; se espera sin gastar Mac", flush=True)
        dormir(20)


def traer(h, carpeta, xcode):
    a = elegir(compiladas(h), xcode)
    if not a:
        return False
    z = pathlib.Path(carpeta).with_suffix(".zip")
    with open(z, "wb") as f:
        subprocess.run(["gh", "api", f"repos/{REPO}/actions/artifacts/{a}/zip"], stdout=f, check=True)
    tmp = z.with_suffix(".tmp")
    shutil.unpack_archive(z, tmp, "zip")
    with tarfile.open(tmp / "app.tgz") as t:
        if hasattr(tarfile, "tar_filter"):
            t.extractall(carpeta, filter="tar")
        else:
            t.extractall(carpeta)
    return True


def resumen(carpeta):
    c = pathlib.Path(carpeta)
    return {str(f.relative_to(c)): hashlib.sha256(f.read_bytes()).hexdigest() for f in c.rglob("*") if f.is_file() and f.name != ".DS_Store"}


def contenido(raiz, conf, carpeta, firmar=True):
    if not conf.get("contenido"):
        return False
    origen = pathlib.Path(raiz) / conf["contenido"]
    cambiado = False
    for app in (pathlib.Path(carpeta) / "Debug-iphonesimulator").glob("*.app"):
        destino = app / origen.name
        if not destino.is_dir() or resumen(destino) == resumen(origen):
            continue
        shutil.rmtree(destino)
        shutil.copytree(origen, destino)
        if firmar:
            subprocess.run(["codesign", "--force", "--sign", "-", "--preserve-metadata=entitlements", str(app)], check=True)
        cambiado = True
    print("Contenido puesto al día sin recompilar" if cambiado else "El contenido de la app ya es el de este commit")
    return cambiado


def salida(**k):
    lineas = "".join(f"{a}={str(b).lower() if isinstance(b, bool) else b}\n" for a, b in k.items())
    print(lineas, end="")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f:
            f.write(lineas)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--raiz", default=".")
    s = p.add_subparsers(dest="que", required=True)
    s.add_parser("huella")
    d = s.add_parser("decidir")
    d.add_argument("--mac", default="")
    d.add_argument("--forzar", default="false")
    s.add_parser("esperar")
    t = s.add_parser("traer")
    t.add_argument("carpeta")
    t.add_argument("--xcode", default="")
    s.add_parser("contenido").add_argument("carpeta")
    a = p.parse_args()
    conf = ajustes(a.raiz)
    if a.que == "contenido":
        contenido(a.raiz, conf, a.carpeta)
        return
    h = huella(arbol_local(a.raiz), conf)
    mio = int(os.environ.get("GITHUB_RUN_ID", "0"))
    if a.que == "huella":
        salida(huella=h)
    elif a.que == "decidir":
        # Si GitHub no responde, se prueba: gastar un Mac de más es mejor que dejar algo sin probar.
        try:
            mac, motivo = decidir(h, conf, mio, a.mac, a.forzar == "true")
        except RuntimeError as e:
            mac, motivo = True, str(e)
        salida(huella=h, mac=mac)
        print("motivo:", motivo)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
                f.write(f"Mac: **{'sí' if mac else 'no'}**, {motivo}.\n")
    else:
        try:
            hay = esperar(h, conf, mio) if a.que == "esperar" else traer(h, a.carpeta, a.xcode)
        except (RuntimeError, subprocess.CalledProcessError, OSError, tarfile.TarError, shutil.ReadError) as e:
            print("::warning::no se pudo reutilizar la app, se compila:", e)
            hay = False
            if a.que == "traer":
                shutil.rmtree(a.carpeta, ignore_errors=True)
        salida(huella=h, hay=hay)


if __name__ == "__main__":
    sys.exit(main())
