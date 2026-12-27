"""Arma el paquete .msix del port UWP de Super Smash Bros. Brawl y lo firma.

Uso:  python empaquetar_uwp.py <SuperSmashBrosBrawl.exe enlazado> <salida.msix> [carpeta_package]

`carpeta_package` (por defecto `package\\`) aporta el `Package.appxmanifest`, los trece mosaicos de
`Assets\\` (docs\\ASSETS.md) y, si la hay, la semilla de shaders.

En el PC, Brawl son DOS binarios: `SuperSmashBrosBrawl.exe` es solo el cargador (283 KB) y el
juego vive en `engine_usa.dll`, que el cargador abre con `LoadLibraryExW`. Eso esta pensado para
elegir region (usa/pal) y variante de CPU (v2/v3) en caliente.

Aqui **no**: en la consola solo hace falta la region USA y una CPU, asi que se enlaza todo en un
unico `SuperSmashBrosBrawl.exe` de unos 177 MB (`enlazar_uwp.py` aparta `product_engine_loader.cpp`)
y la entrada es `uwp_main.cpp` -> `SDL_RunApp` -> `RuntimeMain`. Un binario menos que cargar y
ningun `LoadPackagedLibrary` de por medio.

Necesita makeappx.exe y signtool.exe, que vienen con el SDK de Windows (se usa el mas nuevo que
haya), y un certificado de firma propio en Cert:\\CurrentUser\\My, con su huella en la variable
BRAWL_CERT_THUMBPRINT. El editor (Publisher) del manifiesto tiene que ser identico al sujeto de ese
certificado: lo escribe `paquete.ps1`, asi que no hay que tocar nada a mano.

Lo que NO va dentro: los assets del juego (el disco extraido). Esos se suben una sola vez a
`LocalState\\GameAssets\\DATA` por el Device Portal y sobreviven a reinstalar el paquete, porque
es la misma familia. El `Config.toml` va aparte, en `LocalState\\WiiCompiled\\`.
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

from generar_assets import TILES

# Con la salida a un archivo, Windows usa su página de códigos y un simple aviso con «⚠» corta el guion.
for _salida in (sys.stdout, sys.stderr):
    _salida.reconfigure(encoding="utf-8", errors="replace")

# --- Configuracion del entorno ------------------------------------------------------------
# Las rutas del arbol de trabajo NO van aqui escritas: cada quien tiene la suya. Se leen de
# variables de entorno, que se ponen una vez por sesion (docs/INSTALL.md, §4).


def _ruta(variable: str, para_que: str) -> Path:
    valor = os.environ.get(variable)
    if not valor:
        raise SystemExit(
            f"Falta la variable de entorno {variable} ({para_que}).\n"
            f"  PowerShell:  $env:{variable} = 'D:\\ruta\\que\\sea'\n"
            f"  cmd:         set {variable}=D:\\ruta\\que\\sea")
    return Path(valor)
# ------------------------------------------------------------------------------------------


REPO = Path(__file__).resolve().parent.parent
UWP_DEP_BIN = _ruta("BRAWL_UWP_DEP", "worleydl/uwp-dep, rama dawn-dev") / "x64" / "bin"

# libpng16.dll y z.dll NO estan en la rama dawn-dev del depot: en este port zlib y libpng se
# enlazan desde los objetos del propio arbol (ver enlazar_uwp.py), asi que no hacen falta aqui.
DLLS = ["SDL3.dll", "webgpu_dawn.dll", "nod.dll", "dxcompiler.dll", "dxil.dll", "libuwp.dll"]

# Lo que el runtime lee junto al ejecutable. La compilacion de PC lo deja en native-build\; segun la
# version del proyecto, tambien en Play\.
RECURSOS = ["dsp_coef.bin", "wii_bootstrap"]
DONDE_RECURSOS = [_ruta("BRAWL_WIICOMPILED", "el arbol de WiiCompiled ya compilado para PC") / "native-build"]
if os.environ.get("BRAWL_PLAY"):
    DONDE_RECURSOS.append(Path(os.environ["BRAWL_PLAY"]))

# initial_pipeline_cache.db: la semilla de shaders, y va junto al exe DENTRO del paquete.
#
# Aurora traduce cada material del Wii (TEV) a un shader WGSL la primera vez que aparece, y
# compilarlo cuesta. Lo guarda en \LocalState\WiiCompiled\Cache\pipeline_cache.db y al arrancar
# recompila de golpe todo lo que haya ahi, asi que el juego se va puliendo solo; pero la PRIMERA
# partida de una instalacion nueva paga el precio en plena pelea. La semilla es ese .db ya hecho,
# que aurora fusiona con el del jugador al arrancar: la primera partida ya sale sin tirones.
#
# ⚠ Tiene que ser de ESTE juego. WiiCompiled trae una en runtime/assets/pipeline (1.156 pipelines) y
# su CMake la copia para los cuatro proyectos, pero es de New Super Mario Bros. Wii: comparte UN
# pipeline con los 393 que genero una partida de Brawl. Ponerla equivaldria a compilar 1.155 shaders
# que Brawl nunca pide, alargando el arranque sin quitar un solo tiron. La de aqui se genera con
# tools\semilla_pipelines.py a partir de partidas de Brawl.
SEMILLA_PIPELINES = "initial_pipeline_cache.db"


def herramienta_sdk(nombre: str) -> Path:
    """La del SDK de Windows mas nuevo que este instalado."""
    kits = Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "Windows Kits" / "10" / "bin"
    halladas = sorted(kits.glob(f"10.*/x64/{nombre}"),
                      key=lambda p: [int(n) for n in p.parent.parent.name.split(".")])
    if not halladas:
        raise SystemExit(f"no encuentro {nombre} en {kits}: falta el SDK de Windows")
    return halladas[-1]


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    exe = Path(sys.argv[1])
    salida = Path(sys.argv[2])
    paquete = Path(sys.argv[3]) if len(sys.argv) > 3 else (REPO / "package")
    huella = os.environ.get("BRAWL_CERT_THUMBPRINT", "").replace(" ", "")
    makeappx, signtool = herramienta_sdk("makeappx.exe"), herramienta_sdk("signtool.exe")

    if not exe.is_file():
        print(f"no existe el ejecutable enlazado: {exe}")
        return 2
    # El exe lleva el juego dentro: si llega uno del tamano del de PC (283 KB) es el cargador, no el
    # binario enlazado para UWP.
    if exe.stat().st_size < 50 * 1024 * 1024:
        print(f"el ejecutable solo pesa {exe.stat().st_size:,} bytes: es el cargador de PC, no el")
        print("binario UWP con todo dentro. Usa el que deja el paso enlazar.")
        return 2
    faltan = [n for n in TILES if not (paquete / "Assets" / n).is_file()]
    if faltan:
        print(f"faltan mosaicos en {paquete / 'Assets'} (docs\\ASSETS.md dice como hacerlos):")
        for n in faltan:
            print("   " + n)
        return 2

    raiz = salida.parent / "contenido"
    if raiz.exists():
        shutil.rmtree(raiz)  # carpeta de trabajo propia, regenerable
    (raiz / "Assets").mkdir(parents=True)

    shutil.copy2(exe, raiz / "SuperSmashBrosBrawl.exe")
    for d in DLLS:
        origen = UWP_DEP_BIN / d
        if not origen.is_file():
            print(f"falta en el depot: {origen}")
            return 2
        shutil.copy2(origen, raiz / d)
    for r in RECURSOS:
        origen = next((c / r for c in DONDE_RECURSOS if (c / r).exists()), None)
        if origen is None:
            print(f"no encuentro {r} en: " + ", ".join(str(c) for c in DONDE_RECURSOS))
            return 2
        if origen.is_dir():
            shutil.copytree(origen, raiz / r)
        else:
            shutil.copy2(origen, raiz / r)
    # El runtime la busca por SDL_GetBasePath(), o sea la carpeta del exe dentro del paquete. Si
    # falta, el log lo dice al arrancar: «No bundled initial pipeline cache found at ...».
    semilla = paquete / SEMILLA_PIPELINES
    if semilla.is_file():
        shutil.copy2(semilla, raiz / SEMILLA_PIPELINES)
        print(f"semilla de shaders: {semilla.stat().st_size / 1048576:.1f} MB")
    else:
        print(f"sin {SEMILLA_PIPELINES}: en la primera partida habra bajones mientras compila shaders.")
        print("  No es un error. Despues de jugar, tools\\semilla_pipelines.py la genera.")
    for n in TILES:
        shutil.copy2(paquete / "Assets" / n, raiz / "Assets" / n)

    p = subprocess.run(["pwsh", "-NoProfile", "-File", str(REPO / "tools" / "paquete.ps1"),
                        "-Manifiesto", str(raiz / "AppxManifest.xml"), "-Json"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    if p.returncode != 0:
        print(p.stdout, p.stderr)
        return p.returncode
    archivos = [p for p in raiz.rglob("*") if p.is_file()]
    total = sum(p.stat().st_size for p in archivos)
    print(f"contenido: {len(archivos)} archivos, {total / 1048576:.1f} MB")

    if salida.exists():
        salida.unlink()
    p = subprocess.run([str(makeappx), "pack", "/o", "/d", str(raiz), "/p", str(salida)],
                       capture_output=True, text=True, errors="replace")
    if p.returncode != 0:
        print("makeappx fallo:", p.stdout[-1500:], p.stderr[-1500:])
        return p.returncode
    p = subprocess.run([str(signtool), "sign", "/fd", "SHA256", "/sha1", huella, "/s", "My", str(salida)],
                       capture_output=True, text=True, errors="replace")
    if p.returncode != 0:
        print("signtool fallo:", p.stdout[-800:], p.stderr[-800:])
        return p.returncode
    print(f"OK: {salida} ({salida.stat().st_size:,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
