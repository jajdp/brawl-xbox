# -*- coding: utf-8 -*-
"""Traduce las pilas que deja en el registro un parón del juego.

Uso:  python pilas.py <uwp-console.txt> <SuperSmashBrosBrawl-<versión>.map> [--todos]

Cuando el juego pasa 10 s sin presentar, `MkwUwpDumpStacks` (src/uwp_main.cpp) deja la pila de cada
hilo, como módulo+desplazamiento, en `\\LocalState\\WiiCompiled\\Logs\\uwp-console.txt`. Ese registro se
rehace cada vez que se abre el juego: hay que bajarlo antes de volver a abrirlo. Este guion pone
nombre a las direcciones:

  - las del ejecutable, con el .map que deja el enlace. Tiene que ser el del MISMO binario instalado:
    el paso empaquetar guarda uno por versión en <Build>\\build\\;
  - las de webgpu_dawn.dll, con sus funciones exportadas (las internas salen con «~», que quiere
    decir «después de tal exportada», y solo orientan). Para eso usa BRAWL_UWP_DEP y BRAWL_LLVM_MINGW;
    sin esas variables, esas direcciones salen en números.

Sin --todos se callan los hilos del sistema: los que no pasan por el ejecutable.

Cómo se lee: se buscan dos hilos que se esperen el uno al otro. Hay dos volcados con un segundo de
diferencia; si un hilo sale igual en los dos, está parado de verdad y no yendo despacio.
"""
import bisect
import ctypes
import os
import re
import subprocess
import sys
from pathlib import Path

# Con la salida a un archivo, Windows usa su página de códigos y un simple aviso con «⚠» corta el guion.
for _salida in (sys.stdout, sys.stderr):
    _salida.reconfigure(encoding="utf-8", errors="replace")


def leer_mapa(ruta: Path):
    """(desplazamientos, nombres) de los símbolos, desde la base de la imagen."""
    base = None
    dirs, noms = [], []
    simbolo = re.compile(r"^\s*[0-9a-fA-F]{4}:[0-9a-fA-F]{8,}\s+(\S+)\s+([0-9a-fA-F]{16})\b")
    with open(ruta, encoding="utf-8", errors="replace") as f:
        for linea in f:
            if base is None:
                m = re.search(r"Preferred load address is ([0-9a-fA-F]+)", linea)
                if m:
                    base = int(m.group(1), 16)
                continue
            m = simbolo.match(linea)
            if m:
                dirs.append(int(m.group(2), 16) - base)
                noms.append(m.group(1))
    orden = sorted(range(len(dirs)), key=dirs.__getitem__)
    return [dirs[i] for i in orden], [noms[i] for i in orden]


def leer_exportadas():
    """(desplazamientos, nombres) de lo que exporta webgpu_dawn.dll."""
    dll = Path(os.environ.get("BRAWL_UWP_DEP", "")) / "x64" / "bin" / "webgpu_dawn.dll"
    objdump = Path(os.environ.get("BRAWL_LLVM_MINGW", "")) / "bin" / "llvm-objdump.exe"
    if not dll.is_file() or not objdump.is_file():
        return [], []
    texto = subprocess.run([str(objdump), "-p", str(dll)], capture_output=True, text=True, errors="replace").stdout
    pares = sorted((int(d, 16), n) for d, n in re.findall(r"^\s+\d+\s+0x([0-9a-fA-F]+)\s+(\S+)", texto, re.M))
    return [p[0] for p in pares], [p[1] for p in pares]


def legible(nombre: str) -> str:
    """Deshace un nombre decorado de MSVC con la función de Windows que hace justo eso."""
    if not nombre.startswith("?"):
        return nombre
    sal = ctypes.create_string_buffer(1024)
    UNDNAME_NAME_ONLY = 0x1000
    n = ctypes.windll.dbghelp.UnDecorateSymbolName(nombre.encode(), sal, len(sal), UNDNAME_NAME_ONLY)
    return sal.value.decode(errors="replace") if n else nombre


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    todos = "--todos" in sys.argv
    if len(args) != 2:
        print(__doc__)
        return 2
    registro = Path(args[0]).read_text(encoding="utf-8", errors="replace").splitlines()
    exe = leer_mapa(Path(args[1]))
    dawn = leer_exportadas()

    def busca(tabla, off):
        i = bisect.bisect_right(tabla[0], off) - 1
        return (None, 0) if i < 0 else (tabla[1][i], off - tabla[0][i])

    bloques = []
    for linea in registro:
        m = re.match(r"\[pilas\] hilo (\d+) \"([^\"]*)\":(.*)$", linea)
        if m:
            marcos = []
            for t in m.group(3).split():
                mod, _, off = t.rpartition("+")
                off = int(off, 16)
                if mod.lower().startswith("supersmashbrosbrawl"):
                    n, d = busca(exe, off)
                    marcos.append(("exe", n or "?", d, off))
                elif mod.lower().startswith("webgpu_dawn"):
                    n, d = busca(dawn, off)
                    marcos.append(("dawn", n or "?", d, off))
                else:
                    marcos.append((mod, None, 0, off))
            bloques.append((m.group(1), m.group(2), marcos))
        elif linea.startswith("[pilas]"):
            bloques.append((None, linea[8:], []))
    if not bloques:
        print("el registro no tiene ninguna pila: en esa sesión no hubo ningún parón de 10 s")
        return 1
    for hilo, titulo, marcos in bloques:
        if hilo is None:
            print(f"\n########## {titulo}")
            continue
        if not todos and not any(q == "exe" for q, _, _, _ in marcos):
            continue
        print(f"\n== hilo {hilo} «{titulo}»")
        for q, n, d, off in marcos:
            if q == "exe":
                print(f"   juego  {legible(n)[:150]}  +{d:x}")
            elif q == "dawn":
                print(f"   DAWN   {'' if d < 0x600 else '~'}{n}  +{d:x}  [{off:x}]")
            else:
                print(f"   {q}+{off:x}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
