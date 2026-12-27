# -*- coding: utf-8 -*-
r"""Arma la semilla de shaders del port: package\initial_pipeline_cache.db.

    python semilla_pipelines.py --consola=192.168.0.10          # lo jugado en la consola, y en el PC
    python semilla_pipelines.py                                 # solo lo jugado en el PC
    python semilla_pipelines.py --consola=… extra1.db extra2.db # añade más partidas

Lo jugado en el PC se busca en BRAWL_PLAY\UserData\Cache, si esa variable está puesta.

EL PROBLEMA
-----------
El Wii no tiene shaders: tiene el TEV, una unidad de combinacion de texturas que se configura
con registros. Aurora traduce cada combinacion que el juego usa a un shader WGSL y se lo pasa a
Dawn para que lo compile a HLSL y de ahi al binario de la GPU. Eso pasa la PRIMERA vez que un
material aparece en pantalla: un personaje nuevo, un escenario nuevo, un efecto nuevo. De ahi
los microtirones de la primera partida, que es el mismo fenomeno que el «shader compilation
stutter» de Dolphin.

No se congela, porque el runtime trae `skip_unready_pipelines` (activado por defecto, y tambien
en el menu de opciones como «Skip draws while shaders compile»): mientras el shader no esta
listo, ese dibujo se salta en vez de bloquear el hilo. Por eso se nota como una bajada de FPS y
no como un paron.

COMO SE ARREGLA SOLO
--------------------
Aurora guarda cada pipeline que construye en:

    \LocalState\WiiCompiled\Cache\pipeline_cache.db     descripciones GX, PORTABLES entre maquinas
    \LocalState\WiiCompiled\Cache\dawn_cache.db         el binario ya compilado, SOLO para esa GPU

Al arrancar recompila de una vez todo lo que haya en el primero (sin limite: lee todas las filas
que casen con su config_version, ordenadas por first_frame_used), asi que cada sesion arranca
sabiendose mas shaders que la anterior y los tirones se van apagando solos.

LO QUE HACE ESTE GUION
----------------------
Adelantar ese aprendizaje a la primera partida: fusiona varios pipeline_cache.db de partidas ya
jugadas en una semilla que viaja DENTRO del paquete, junto al exe, donde el runtime la busca con
SDL_GetBasePath(). Al arrancar, aurora la fusiona con la cache del jugador.

⚠ La semilla tiene que ser DE ESTE JUEGO. WiiCompiled trae una en runtime/assets/pipeline y su CMake
  la copia para los cuatro proyectos, pero es de New Super Mario Bros. Wii: de los 393 pipelines que
  genero una partida de Brawl compartia exactamente UNO. Son 1.155 shaders que Brawl no pide:
  alargan el arranque y no quitan ni un tiron.

⚠ Las filas llevan config_version. Aurora carga con `WHERE type = ? AND config_version = ?`, asi
  que una semilla hecha con otra version del runtime se ignora en silencio. El guion avisa.

No contiene codigo compilado ni datos del juego: son descripciones de pipeline.
"""
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

# Con la salida a un archivo, Windows usa su página de códigos y un simple aviso con «⚠» corta el guion.
for _salida in (sys.stdout, sys.stderr):
    _salida.reconfigure(encoding="utf-8", errors="replace")

AQUI = Path(__file__).resolve().parent
DESTINO = AQUI.parent / "package" / "initial_pipeline_cache.db"
CACHE_CONSOLA = r"\LocalState\WiiCompiled\Cache"


def copiar_con_wal(origen: Path, destino: Path) -> bool:
    """El .db se lee con su -wal al lado: sqlite lo aplica al abrir. Sin el, faltan las
    ultimas partidas, que son justo las que interesan."""
    if not origen.is_file():
        return False
    destino.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(origen, destino)
    for sufijo in ("-wal", "-shm"):
        extra = origen.with_name(origen.name + sufijo)
        if extra.is_file():
            shutil.copy2(extra, destino.with_name(destino.name + sufijo))
    return True


def pwsh(guion: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["pwsh", "-NoProfile", "-File", str(AQUI / guion), *args],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")


def bajar_de_consola(ip: str, trabajo: Path) -> Path | None:
    """Trae el pipeline_cache.db de la Xbox. Lo que se jugo en la consola es lo que mejor
    representa lo que un jugador vera ahi."""
    p = pwsh("paquete.ps1", "-Json")
    if p.returncode != 0:
        print(f"  {p.stderr.strip()[-300:]}")
        return None
    pfn = json.loads(p.stdout)["Pfn"]
    destino = trabajo / "consola.db"
    for nombre, local in (("pipeline_cache.db", destino),
                          ("pipeline_cache.db-wal", destino.with_name("consola.db-wal"))):
        p = pwsh("xbox-portal.ps1", "descargar", "-Host_", ip, "-Pfn", pfn,
                 "-Ruta", CACHE_CONSOLA, "-Nombre", nombre, "-Salida", str(local))
        if p.returncode != 0 and nombre.endswith(".db"):
            print(f"  no pude bajar {nombre} de {pfn}: {p.stderr.strip()[-300:]}")
            return None
    return destino if destino.is_file() else None


def inventario(ruta: Path) -> dict:
    db = sqlite3.connect(ruta)
    try:
        filas = db.execute("SELECT type, config_version, COUNT(*) FROM pipeline_cache "
                           "GROUP BY type, config_version").fetchall()
    finally:
        db.close()
    return {(t, v): n for t, v, n in filas}


def main() -> int:
    if "--help" in sys.argv or "-h" in sys.argv:
        print(__doc__)
        return 0
    extras = [Path(a) for a in sys.argv[1:] if not a.startswith("--")]
    ip = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--consola=")), "")
    play = os.environ.get("BRAWL_PLAY")

    with tempfile.TemporaryDirectory(prefix="semilla-brawl-", ignore_cleanup_errors=True) as tmp:
        trabajo = Path(tmp)
        fuentes: list[tuple[str, Path]] = []

        if ip:
            print("== bajando la cache de la consola")
            c = bajar_de_consola(ip, trabajo)
            if c:
                fuentes.append(("consola", c))
                print(f"  {c.stat().st_size // 1024} KiB")

        if play:
            cache_pc = Path(play) / "UserData" / "Cache" / "pipeline_cache.db"
            local = trabajo / "pc.db"
            if copiar_con_wal(cache_pc, local):
                fuentes.append(("PC", local))
            else:
                print(f"  sin cache de PC en {cache_pc}")

        for e in extras:
            d = trabajo / f"extra-{len(fuentes)}.db"
            if copiar_con_wal(e, d):
                fuentes.append((e.name, d))
            else:
                print(f"  no existe: {e}")

        if not fuentes:
            print("\nno hay ninguna cache que fusionar. Juega una partida primero (la cache se escribe\n"
                  "sola mientras se juega) y dime de donde: --consola=<IP>, o BRAWL_PLAY para el PC.")
            return 1

        print("\n== fuentes")
        versiones: dict[int, set] = {}
        for etiqueta, ruta in fuentes:
            inv = inventario(ruta)
            print(f"  {etiqueta:<10} {sum(inv.values()):>5} pipelines   {inv}")
            for (tipo, ver) in inv:
                versiones.setdefault(tipo, set()).add(ver)
        malas = {t: v for t, v in versiones.items() if len(v) > 1}
        if malas:
            print(f"\n⚠ config_version distintas para el mismo tipo: {malas}")
            print("  aurora solo precargara la que compile el binario; el resto es peso muerto.")
            print("  Suele pasar al mezclar caches de antes y despues de recompilar el runtime.")

        # La primera se clona entera (trae el esquema y la tabla aurora_schema).
        salida = trabajo / "semilla.db"
        base = sqlite3.connect(fuentes[0][1])
        base.execute(f"VACUUM INTO '{salida.as_posix()}'")
        base.close()

        print("\n== fusion")
        print(f"  base {fuentes[0][0]}: {sum(inventario(salida).values())}")
        db = sqlite3.connect(salida)
        for etiqueta, ruta in fuentes[1:]:
            db.execute("ATTACH DATABASE ? AS otra", (str(ruta),))
            antes = db.execute("SELECT COUNT(*) FROM pipeline_cache").fetchone()[0]
            # Mismo upsert que aurora: ante un duplicado gana el first_frame_used menor, que es
            # el orden en que los recompila al arrancar.
            db.execute(
                "INSERT INTO pipeline_cache "
                "(type, hash, config_version, config_size, config, first_frame_used) "
                "SELECT type, hash, config_version, config_size, config, first_frame_used "
                "FROM otra.pipeline_cache WHERE true "
                "ON CONFLICT(type, hash) DO UPDATE SET "
                "first_frame_used = MIN(pipeline_cache.first_frame_used, excluded.first_frame_used)")
            db.commit()
            despues = db.execute("SELECT COUNT(*) FROM pipeline_cache").fetchone()[0]
            db.execute("DETACH DATABASE otra")
            print(f"  + {etiqueta}: +{despues - antes} nuevos")

        # Sin WAL: el archivo que viaja en el paquete tiene que valerse solo.
        db.execute("PRAGMA journal_mode=DELETE")
        db.execute("VACUUM")
        total = db.execute("SELECT COUNT(*) FROM pipeline_cache").fetchone()[0]
        db.close()

        DESTINO.parent.mkdir(parents=True, exist_ok=True)
        tmp_final = DESTINO.with_suffix(".db.tmp")
        shutil.copy2(salida, tmp_final)
        tmp_final.replace(DESTINO)

    print(f"\n{DESTINO}")
    print(f"  {total} pipelines, {DESTINO.stat().st_size // 1024} KiB")
    print("  Vuelve a empaquetar (subiendo la version) para que viaje dentro. Al arrancar, el\n"
          "  registro debe decir «Pipeline prewarm finished: N pipelines» con N cerca de ese numero.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
