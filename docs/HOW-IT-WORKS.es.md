# Cómo funciona el port, y qué hubo que resolver

*(English: [HOW-IT-WORKS.md](HOW-IT-WORKS.md))*

WiiCompiled recompila el código PowerPC de un disco de Wii a C++ nativo. Su producto es un
programa de Windows de escritorio. Una Xbox en modo desarrollador no ejecuta eso: ejecuta
**paquetes UWP dentro de un App Container**, una caja donde buena parte de Win32 sencillamente no
está.

Así que el port no es una reescritura. Son **57 parches sobre 23 archivos**, una entrada UWP y una
compilación con clang contra el ABI de MSVC en vez de la cadena de escritorio.

## La forma de la cosa

| | |
|---|---|
| Compilador | clang del llvm-mingw de WiiCompiled, `--target=x86_64-pc-windows-msvc`, con `-DWINAPI_FAMILY=WINAPI_FAMILY_APP`, dentro de `vcvarsall x64 store` |
| Enlazador | `ld.lld -flavor link /appcontainer /subsystem:windows,10.0` |
| Gráficos | Aurora sobre Dawn (WebGPU), de `worleydl/uwp-dep`, rama `dawn-dev` |
| Entrada | `src/uwp_main.cpp`: `SDL_RunApp` → el `main` del runtime |
| Resultado | 1.253 archivos compilados, un `.exe` de unos 177 MB con el juego dentro |

La macro de la variante es **`MKW_UWP`**, y se queda así. Todo el runtime de WiiCompiled usa el
prefijo `MKW_` (`MKW_PPC_*`, `MKW_FLAT_GUEST_BASE`, `MKW_CRYPTOPP_ALLOW_CLANG_MSVC_ABI`), o sea
que es el prefijo del runtime y no el del juego. Renombrarlo solo separaría los parches de
upstream para nada.

## 1. El disco se indexa en cero archivos

El peor, porque parece un problema de empaquetado. El runtime recorre el directorio del disco y
arma su índice con:

```cpp
const fs::path relative = fs::relative(entry.path(), root, entryEc);
```

Dentro de un App Container, **`std::filesystem::relative()` devuelve una ruta vacía**. Sin
excepción y sin un código de error que mirar: el índice sale con cero entradas, el registro dice
`[dvd] disc index: 0 disc file(s)` y el juego muere en su primera lectura. El arreglo es
calcularlo léxicamente, que no toca el sistema de archivos:

```cpp
#if defined(MKW_UWP)
        const fs::path relative = entry.path().lexically_relative(root);
        if (relative.empty()) { return; }
#else
        const fs::path relative = fs::relative(entry.path(), root, entryEc);
        if (entryEc) { return; }
#endif
```

## 2. Dos unidades que compilan sin estándar

`host_platform.cpp` e `input_expr.cpp` salen de la base de compilación sin `-std=`, porque son de
targets propios. Contra libc++ el valor por defecto bastaba; contra la STL de MSVC significa que
`<filesystem>`, `<optional>` y `<algorithm>` salen **vacíos**, y aparece un muro de errores con
pinta de cabeceras que faltan. `compile_check.py` añade `-std=gnu++20` a toda unidad que llegue
sin uno.

## 3. Win32 que no existe en la familia APP

Siete sitios, cada uno apartado tras `#if !defined(MKW_UWP)`:

| Dónde | Qué |
|---|---|
| `hle/vi.cpp` | `DWM_TIMING_INFO` |
| `game_folder.cpp` | `IFileOpenDialog` y `shobjidl.h` — ya tenía un `#else` que devolvía true |
| `product/engine_loader.cpp` | `MessageBoxW` → `OutputDebugStringW`, y `LoadLibraryExW` → `LoadPackagedLibrary` |
| `hle/sampling_profiler.cpp` | `CreateToolhelp32Snapshot` |
| `netplay/netplay_lobby.cpp` | `CreateProcessW` |
| `product/engine_loader.cpp` | `cpuid.h` es una cabecera de GCC y choca con `intrin.h` bajo el ABI de MSVC: `__cpuid_count` reescrito con `__cpuidex` |
| `runtime_config.h` | `SHGetKnownFolderPath` — los datos van al `LocalState` del paquete |

## 4. El TLS necesitaba una tercera rama

`hle/net/network_ssl.cpp` tiene dos caminos y **no compila por ninguno**. Schannel (`CredHandle`,
`SCHANNEL_CRED`) no está en la familia APP, y los `#include <mbedtls/*>` solo entran bajo
`#ifndef _WIN32`. Se añadió una tercera rama con stubs que devuelven `SSL_ERR_FAILED`
(`ClearSslSession`, `SslHandshakeImpl`, `SslWrite`, `SslRead`). No se pierde nada: Nintendo WFC
cerró en 2014.

## 5. zlib contra el ABI de MSVC

`third_party/cryptopp/zdeflate.cpp` incluye `<unistd.h>`, que MSVC no tiene.
`src/compat/unistd.h` es un puente de tres líneas a `<io.h>` y `<process.h>`, añadido a la ruta de
inclusión solo para esas unidades.

## 6. La primera instalación no cabe

El primer paquete de una **familia** se coloca en `D:\DevelopmentFiles`, unos 5 GB y normalmente
llenos, y el portal responde «There is not enough space on the disk» aunque la consola parezca
vacía.

La salida es la **semilla**: un paquete mínimo con la misma identidad en la versión 0.1.0.0
(`src/semilla.cpp` es un programa que no hace nada). Se instala eso primero; el paquete bueno entra
después **como actualización**, que va a otro sitio. `tools/semilla.ps1` lo arma y lo firma.

## 7. El portal: los ZIP grandes y los archivos que ya están

`subir_disco.ps1` manda el disco en ZIP que la consola extrae. A partir de cierto tamaño deja de
hacerlo: contesta `InternalServerError`, sin explicación, y no deja nada en la consola. **Ese tamaño no
es fijo.** El 2026-11-02 entraron lotes de 117 y 122 MB y no entró uno de 150; el 2026-12-26 entró todo
hasta 360 MB y no entró uno de 400. No sabemos de qué depende, así que los lotes se cortan en 100 MB y
cualquier archivo más grande sube **sin** extraer. En Brawl son siete: cuatro vídeos, el banco de sonido
y los dos archivos de relleno.

**Al extraer un ZIP, tampoco sobrescribe.** Si un archivo ya estaba, el portal se queda con los dos:
`main.dol` y `main_0.dol`. (Uno que se sube suelto sí sustituye al viejo.) Con un disco entero eso es el
doble de espacio, y algo más difícil de ver: el juego elige qué partida usar con una huella de esa
carpeta, hecha con el nombre y el tamaño de todos sus archivos (`GameSaveKey`, en el `nand_path.h` de
WiiCompiled). Si falta un archivo, o si sobra una copia, la huella es otra y el juego empieza con una
partida vacía. La anterior no se pierde: vuelve cuando la carpeta queda como estaba. Por eso el guion
mira primero qué hay en la consola y solo manda lo que falta, por eso quita las copias repetidas, y por
eso los dos `dummy*.dat`, 381 MB de relleno que el juego no abre nunca, se suben como todo lo demás.

Y un tope distinto que es fácil confundir con el de los ZIP: el almacenamiento de desarrollo es una
**partición fija de ~30 GB** para todos los paquetes de desarrollo de la consola, nada que ver con
los 800 GB de juegos.

## 8. El fallo mudo: un juego sin música

Este merece sección propia, porque no parecía un fallo.

Con la partición de desarrollo llena, la subida del disco se cortó a medias. El guion miraba la
respuesta de cada lote, así que no informó de ningún error en lo que mandó — pero **nunca informó
de lo que no llegó a mandar**. Resultado: 91 de los 314 `.brstm` entraron, cortados limpiamente en
orden alfabético. El paquete se instaló, el juego arrancó, fue a 60 FPS y se jugó una partida
entera. Solo que sin música de fondo, y sin que nada lo dijera: el juego pide el archivo de
stream, no está, y sigue tocando en silencio.

La lección está en `auditar_disco.ps1`, al que `subir_disco.ps1` llama ahora al terminar: **una
subida no está hecha cuando el portal dice OK, sino cuando se ha vuelto a leer el destino y cuadra
con el origen**, nombre y tamaño, archivo por archivo.

Dos cosas del portal que salieron de arreglarlo:

- **Al extraer un ZIP, no sobrescribe.** Un archivo que ya estaba queda repetido, como `nombre_0.ext`,
  `nombre_1.ext`… Así que resubirlo todo «por si acaso» duplica y se come justo el espacio que falta.
- El campo del tamaño en su JSON es **`FileSize`**, no `Size`. Leer el que no es da cero en todos
  los archivos, sin ningún error.

## 9. Los shaders, y la semilla

La Wii no tiene shaders: tiene el **TEV**, que se configura con registros. Aurora traduce cada
combinación que el juego usa a WGSL, y Dawn la compila, la primera vez que ese material aparece en
pantalla. De ahí el tirón de la primera partida, el mismo fenómeno que el «shader compilation
stutter» de Dolphin.

No se congela porque `skip_unready_pipelines` viene activado (y está en el menú F10 como «Skip
draws while shaders compile»): mientras un pipeline no está listo, ese dibujo **se salta** en vez
de bloquear. Por eso se lee como una bajada de FPS y no como un parón.

Se cura solo porque hay dos cachés, y son cosas distintas:

| Archivo | Qué | Portable |
|---|---|---|
| `Cache/pipeline_cache.db` | **descripciones** de pipeline GX, sin código ni datos del juego | **sí**, entre máquinas, y entre PC y Xbox |
| `Cache/dawn_cache.db` | el blob que Dawn ya compiló | no, solo para esa GPU |

Al arrancar, Aurora reconstruye **todo** lo que haya en `pipeline_cache.db` —sin `LIMIT`, ordenado
por `first_frame_used`—, así que cada sesión empieza sabiendo más. Medido aquí: un arranque pasó
de precalentar 12 pipelines a **434 en 21,7 s** tras sembrarlo, y a 1.298 con el juego ya más
jugado.

`tools/semilla_pipelines.py` fusiona cachés de sesiones ya jugadas en una semilla que viaja dentro
del paquete. Tres trampas:

- **El `-wal` cuenta.** Copia el `.db` **con su `-wal` al lado** o pierdes justo las sesiones más
  recientes. Y al instalar uno en la consola: para la app, borra el `-wal` y el `-shm` viejos, y
  *entonces* sube — si no, SQLite le aplica el journal anterior encima del archivo nuevo.
- **`config_version`.** Aurora carga con `WHERE type = ? AND config_version = ?`; una semilla hecha
  con otra versión del runtime **se ignora en silencio**.
- **Tiene que ser de este juego.** La que trae WiiCompiled es de NSMBW: 1 pipeline compartido de
  393.

## 10. El congelamiento: dos hilos esperándose el uno al otro

Hasta el paquete 0.1.0.6, hacer una captura de pantalla en plena partida podía parar el juego del todo:
la imagen se quedaba quieta y solo se salía cerrándolo desde la consola. La culpa no era de la captura.
Ella solo hacía probable algo que ya estaba ahí.

Intervienen tres hilos:

| Hilo | Qué tiene cogido | Qué espera |
|---|---|---|
| El que **muestra** la imagen: `present_presentation_job` → `Queue::Submit` | El cerrojo de Dawn | A que el otro termine de entregar respuestas |
| El que **dibuja**: `begin_frame_impl` → `ProcessEvents` → `complete_async_slot` → `Unmap` | La entrega de respuestas, a medias | El cerrojo de Dawn |
| El del **juego**: `GXEnd` → `drain` | Nada | Al que dibuja |

Una «respuesta» es Dawn avisando de que ya está lista una copia de la pantalla que el juego quiere en su
memoria. Aurora la pedía con `CallbackMode::AllowSpontaneous`, «llámame cuando quieras», y Dawn lo hace
desde dentro de su propio recuento de trabajos terminados, que es también lo que espera `Submit`, con el
cerrojo ya cogido. Si coinciden, ninguno de los dos vuelve a moverse.

Una captura detiene la gráfica un momento: unos 470 ms en una Series S y de 25 a 45 en una Series X.
Cuando se reanuda, los dos hilos arrancan a la vez y se encuentran justo en ese punto. Según el código,
también podía pasar sin capturas; no se vio nunca.

**El arreglo es una palabra en dos sitios**, `efb_ram_copy.cpp` y `depth_peek.cpp`: `AllowProcessEvents`
en vez de `AllowSpontaneous`. Ahora la respuesta la recoge el hilo que dibuja, cuando él la pide y sin
ningún cerrojo de Dawn cogido.

Partidas de cuatro, con una captura detrás de otra:

| | Series S | Series X |
|---|---|---|
| 0.1.0.6, sin el arreglo | Se paró tras la 4.ª | Se paró tras la 3.ª |
| 0.1.0.7, capturas durante la partida | 42, no se paró nunca | 41, no se paró nunca |
| 0.1.0.7, capturas en los resultados | 5, no se paró nunca | 6, no se paró nunca |

### Cómo se encontró: el port escribe a qué estaba esperando

WiiCompiled tiene en `hle/vi.cpp` un vigilante que se da cuenta de que han pasado diez segundos sin un
fotograma nuevo. Aquí, además, escribe en el registro la pila de llamadas de cada hilo, dos veces y con un
segundo entre medias (`MkwUwpDumpStacks`, en `src/uwp_main.cpp`). Si las dos copias son iguales, no
avanzaba nada: es un interbloqueo y no algo lento.

Las direcciones salen como módulo más desplazamiento. `tools/pilas.py` las convierte en nombres de función
con el archivo `.map` que deja el enlazador; `compilar.ps1` guarda uno por versión, porque el mapa de otra
da nombres que parecen buenos y no lo son. Las órdenes están en el paso 11 de
[`INSTALL.es.md`](INSTALL.es.md).
