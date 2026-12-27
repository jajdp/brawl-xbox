"""Enlaza los objetos compilados por compile_check.py en un SuperSmashBrosBrawl.exe para UWP/Xbox
(AppContainer), con el lld de llvm-mingw en modo link. Al lado deja el mapa de direcciones (.map),
que es lo que permite leer las pilas de un parón (pilas.py).
Brawl trae un solo producto, asi que --excluir= no hace falta aqui.

Uso:  python enlazar_uwp.py <obj_runtime> <obj_deps> <salida.exe> [--excluir=a,b,c]
Hay que lanzarlo con el entorno «store» de Visual Studio (LIB apuntando a las bibliotecas
de la tienda): ver enlazar.cmd.

`--excluir=` aparta los objetos cuyo nombre contenga alguno de esos textos. Esta para el
caso de un arbol que compile DOS productos a la vez en la misma carpeta de objetos —un
juego y un mod suyo, por ejemplo, que es algo que este runtime permite—: comparten runtime,
aurora y los shards comunes, y solo se diferencian en unos pocos grupos. Enlazarlos todos
juntos duplica simbolos, asi que cada ejecutable tiene que apartar los grupos del otro. Los
nombres de esos grupos salen de la orden de enlazado real del build de PC, en `build.ninja`.
"""
import os
import subprocess
import sys
import time
from pathlib import Path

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

TOOLKIT = _ruta("BRAWL_LLVM_MINGW", "el llvm-mingw de WiiCompiled") / "bin"
LLD = TOOLKIT / "ld.lld.exe"
UWP_DEP = _ruta("BRAWL_UWP_DEP", "worleydl/uwp-dep, rama dawn-dev") / "x64"

# Objetos que no van al ejecutable: pruebas, el main() de aurora (el runtime trae el suyo), el
# escritorio de aurora que no aplica, y el cargador del DLL del motor: aqui se enlaza todo en un
# solo binario, asi que no hay engine_usa.dll ni cargador que lo abra.
EXCLUIR = ("runtime_tests_", "aurora-main_lib_main.cpp", "aurora-main_examples_",
           "product_engine_loader.cpp")

# La rama dawn-dev del depot no trae libpng16.lib ni z.lib, aunque otras ramas si las traen:
# en Brawl zlib y libpng salen de los objetos del propio arbol, con el grupo deps.
LIBS_UWP_DEP = ["SDL3.lib", "webgpu_dawn.lib", "nod.lib", "libuwp.lib", "dxcompiler.lib"]
LIBS_SISTEMA = ["WindowsApp.lib", "OneCore.lib", "ntdll.lib", "dxgi.lib", "ws2_32.lib", "msvcrt.lib", "msvcprt.lib", "vcruntime.lib", "ucrt.lib"]


def main() -> int:
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    dirs = [Path(sys.argv[1]), Path(sys.argv[2])]
    salida = Path(sys.argv[3])
    excluir = EXCLUIR + tuple(
        x for a in sys.argv[4:] if a.startswith("--excluir=")
        for x in a.split("=", 1)[1].split(",") if x)
    if len(excluir) > len(EXCLUIR):
        print("excluidos ademas: " + ", ".join(excluir[len(EXCLUIR):]))
    salida.parent.mkdir(parents=True, exist_ok=True)
    objetos = []
    vistos = set()
    apartados = 0
    for d in dirs:
        for o in sorted(d.glob("*.obj")):
            if any(x in o.name for x in excluir):
                apartados += 1
                continue
            # zlib y libpng los aporta uwp-dep (z.lib, libpng16.lib): sus objetos propios duplican símbolos
            # SDL3 lo aporta el depot y libusb (adaptador de mando de GameCube) no aplica en
            # consola. zlib y libpng NO vienen en la rama dawn-dev, asi que aqui SI entran.
            # Con «in» y no «startswith»: en Brawl el nombre del objeto lleva la ruta entera
            # (F__brawl_wiicompiled_Dependencies_...), porque compile_check.py corta por
            # «/BuildWorkspace/», y ese tramo no existe en este arbol.
            if any(x in o.name for x in ("_Dependencies_SDL_", "_Dependencies_libusb",
                                         "Dependencies_SDL_", "Dependencies_libusb")):
                continue
            if o.name in vistos:  # el mismo TU compilado en las dos carpetas (uwp_main.cpp)
                continue
            vistos.add(o.name)
            objetos.append(str(o))
    # Aurora y las dependencias van en archivos estáticos, como en el build de PC: el enlazador
    # toma solo lo que el runtime usa (los módulos dvd/gd de Aurora, por ejemplo, reclaman
    # OSPanic/DCFlushRange y en PC nunca se enlazan).
    directos, en_aurora, en_deps = [], [], []
    for o in objetos:
        n = Path(o).name
        if "_port_aurora-main_" in n:
            en_aurora.append(o)
        elif "Dependencies_" in n or "native-build_" in n:
            en_deps.append(o)
        else:
            directos.append(o)
    AR = TOOLKIT / "llvm-ar.exe"
    libs_propias = []
    for nombre, miembros in (("aurora_uwp.lib", en_aurora), ("deps_uwp.lib", en_deps)):
        lib = salida.parent / nombre
        if lib.exists():
            lib.unlink()
        rsp_ar = salida.parent / (nombre + ".rsp")
        rsp_ar.write_text("\n".join(f'"{m}"' for m in miembros), encoding="utf-8")
        p = subprocess.run([str(AR), "rcs", str(lib), f"@{rsp_ar}"], capture_output=True, text=True, errors="replace")
        if p.returncode != 0:
            print("llvm-ar falló:", p.stderr[-500:])
            return 3
        libs_propias.append(str(lib))
    objetos = directos
    print(f"objetos directos: {len(directos)}  aurora_uwp.lib: {len(en_aurora)}  "
          f"deps_uwp.lib: {len(en_deps)}  apartados: {apartados}")
    rsp = salida.with_suffix(".rsp")
    lineas = [f'"{o}"' for o in objetos] + [f'"{l}"' for l in libs_propias]
    # El SDL3 de la rama dawn-dev SI vale para AppContainer: importa MSVCP140_APP,
    # VCRUNTIME140_APP, vccorlib140_app y api-ms-win-core-winrt (comprobado el 2026-11-02 con
    # llvm-objdump -p, y sale identico al del uwp-dep-sdl que hace falta con la rama
    # dawnlight). Asi que no hace falta un depot de SDL aparte.
    lineas += [f'"{UWP_DEP / "lib" / l}"' for l in LIBS_UWP_DEP]
    lineas += LIBS_SISTEMA
    rsp.write_text("\n".join(lineas), encoding="utf-8")
    # /subsystem:windows,10.0: un AppContainer exige versión de subsistema/OS >= 6.2 en la cabecera
    # PE; lld pone 6.0 por defecto y el activador de UWP responde 0x8027025B sin más explicación.
    cmd = [str(LLD), "-flavor", "link", "/nologo", "/machine:x64", "/subsystem:windows,10.0", "/appcontainer",
           "/dynamicbase", "/nxcompat", "/largeaddressaware", "/opt:ref", "/opt:icf",
           "/nodefaultlib:libcmt", "/nodefaultlib:libcpmt", "/nodefaultlib:libvcruntime", "/nodefaultlib:libucrt",
           f"/libpath:{UWP_DEP / 'lib'}", f"/out:{salida}",
           # El mapa de direcciones: sin él no se pueden leer las pilas que escribe el vigilante.
           f"/map:{salida.with_suffix('.map')}", f"@{rsp}"]
    t0 = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    err = p.stderr + p.stdout
    (salida.parent / "enlace.log").write_text(err, encoding="utf-8")
    faltan = sorted(set(l.split("undefined symbol:", 1)[-1].strip() for l in err.splitlines() if "undefined symbol:" in l))
    print(f"lld rc={p.returncode} en {time.time() - t0:.1f} s; símbolos sin resolver: {len(faltan)}")
    for s in faltan[:60]:
        print("  ", s[:160])
    if p.returncode == 0 and salida.exists():
        print(f"OK: {salida} ({salida.stat().st_size:,} bytes)")
    return p.returncode


if __name__ == "__main__":
    sys.exit(main())
