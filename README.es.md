# Super Smash Bros. Brawl en Xbox — el port UWP

Cómo coger lo que **WiiCompiled** produce a partir de tu propio disco de *Super Smash Bros. Brawl*
—un ejecutable nativo, no un emulador— y hacerlo correr **en una Xbox Series X o Series S en modo
desarrollador**, como un paquete UWP que compilas y firmas tú.

*(English: [README.md](README.md))*

No es una teoría. El port arranca, dibuja, suena, reproduce los vídeos, lee el mando y guarda las
partidas, y en las dos consolas se han jugado combates enteros.

## En qué consolas se probó

**En una Xbox Series X** y **en una Xbox Series S**, las dos en modo desarrollador y a 1080p. Es el único
hardware que cubre cualquier cosa que se afirme aquí.

| | Series X | Series S |
|---|---|---|
| FPS en combates de cuatro | 60 | De 56 a 60 en un escenario y de 53 a 60 en otro |
| Capturas seguidas en combate | 41, no se paró nunca | 42, no se paró nunca |

Los FPS se leyeron haciendo una captura cada dos a cuatro segundos. Lo que nadie ha comprobado es el juego
entero, de principio a fin: todos los escenarios, todos los personajes y el modo aventura.

El mando de Xbox hace de mando de GameCube: **A**, **B**, **X** e **Y** tal cual, los gatillos son **L** y
**R**, y el botón superior derecho es **Z**. **Pulsar la palanca derecha** enseña y esconde los FPS. Los
botones se cambian en `package/Config.toml`.

## Qué es este repositorio

**La receta UWP entera**: los parches, la entrada UWP y las herramientas que compilan, enlazan,
empaquetan y despliegan. WiiCompiled compila para escritorio; esto es todo lo que hay que cambiar
para que el resultado viva dentro de un App Container de Xbox.

| Pieza | Qué es |
|---|---|
| `tools/parchar_uwp.py` | **57 parches sobre 23 archivos** — 48 en el runtime de WiiCompiled (GPL-3.0; los 2 de Crypto++, Boost 1.0) y 9 en [Aurora](https://github.com/encounter/aurora) (MIT). Esto es el port |
| `src/uwp_main.cpp` | La entrada UWP: `SDL_RunApp` → el `main` del runtime. También apunta qué estaba haciendo cada hilo si el juego llega a pararse |
| `src/compat/unistd.h` | Un puente de tres líneas para que zlib compile contra el ABI de MSVC |
| `tools/compilar.ps1` | Todo lo del lado del PC, en orden: copiar, parchear, compilar, enlazar y empaquetar |
| `tools/compile_check.py` | La pasada de compilación, dentro del entorno **store** de Visual Studio |
| `tools/enlazar_uwp.py` | El enlace, con `ld.lld`. Aquí viven las peores trampas del port |
| `tools/empaquetar_uwp.py` | El armado del paquete, `makeappx` y `signtool` |
| `tools/paquete.ps1` | Saca la identidad del paquete de tu certificado, así que no hay nada que editar a mano |
| `tools/semilla.ps1` + `src/semilla.cpp` | El truco del **paquete semilla**, para cuando la primera instalación de una familia no cabe |
| `tools/desplegar.ps1` | Todo lo del lado de la consola: instalar, ajustes, disco y arranque |
| `tools/subir_disco.ps1` + `auditar_disco.ps1` | Suben el disco extraído al `LocalState`, por lotes, **y comprueban después que llegó entero** |
| `tools/semilla_pipelines.py` | Arma la semilla de shaders, para que la primera partida no dé tirones |
| `tools/xbox-portal.ps1` | Un cliente del Device Portal: instalar, subir, bajar, listar, lanzar, captura |
| `tools/pilas.py` | Convierte las pilas de llamadas de un parón en nombres de función |
| `package/` | El manifiesto, con `CHANGE-ME` donde los guiones ponen tu identidad, y el `Config.toml` del runtime |

## Qué no es

Aquí no hay **disco, ni ejecutable, ni `.msix`, ni mosaicos, ni semilla de shaders, ni ninguna de
las bibliotecas UWP** (Dawn, SDL3, `nod`, `libuwp`): son tuyos o son binarios de otros.
`package/Assets/` está vacía a propósito y [`docs/ASSETS.es.md`](docs/ASSETS.es.md) dice qué poner.

## Qué hace falta antes

| | |
|---|---|
| **BrawlRecompiled** | Hecho con la **0.5.3**. Compila tu disco a código nativo; sin él no hay nada que portar |
| **Tu propio disco** | *Super Smash Bros. Brawl* `RSBE01`, **revisión 1**. Ojo: su compilación quiere un `main_translate.dol` que **no** es el `main.dol` del disco; extraerlo no basta, mira las instrucciones del propio proyecto |
| **Visual Studio 2022** | Vale la edición Community, que es gratuita, con dos cargas de trabajo: **Desarrollo para el escritorio con C++** y **Desarrollo de aplicaciones WinUI** (en versiones anteriores, *Desarrollo de la Plataforma universal de Windows*). De ahí salen el entorno `store`, `makeappx` y `signtool` |
| **El llvm-mingw de WiiCompiled** | clang con el ABI de MSVC, que es lo que compila y enlaza aquí. Lo descarga la propia compilación de BrawlRecompiled |
| **El paquete UWP de dependencias** | [`worleydl/uwp-dep`](https://github.com/worleydl/uwp-dep), rama **`dawn-dev`**: Dawn, SDL3, `nod`, `dxcompiler` y `libuwp` ya compilados para UWP x64 |
| **Python 3**, **PowerShell 7**, **Git** y el **SDK de .NET** (8 o posterior) | Los guiones, y el traductor de BrawlRecompiled |
| **Una Xbox en modo desarrollador** | Con **6,7 GB** libres de los 30 GB que comparten las aplicaciones de ese modo |
| **Espacio y tiempo en el PC** | Este port ocupa **1,1 GB**, aparte de los 4 GB de BrawlRecompiled y los 6,7 del disco. Compilarlo llevó menos de **4 minutos** en un PC de 12 núcleos, y gastó 6 GB de memoria como mucho |

## Cómo va

1. Se compila BrawlRecompiled y se comprueba que el juego funciona en el PC.
2. Se bajan las bibliotecas UWP y se hace un certificado de firma propio.
3. Una orden copia el árbol, lo parchea, lo compila y deja un paquete firmado.
4. Otras tres lo instalan en la consola, suben el disco y lo arrancan.

Todas las órdenes, y dónde se escribe cada una, están en **[`docs/INSTALL.es.md`](docs/INSTALL.es.md)**. Se
sigue desde una carpeta vacía antes de publicar cada versión.

## Qué hubo que resolver

El detalle está en **[`docs/HOW-IT-WORKS.es.md`](docs/HOW-IT-WORKS.es.md)**.

| | Síntoma | Arreglo |
|---|---|---|
| 1 | El disco se indexa en **0 archivos** y el juego muere en su primera lectura | `std::filesystem::relative()` devuelve vacío dentro de un App Container. Se usa `lexically_relative()` |
| 2 | `<filesystem>`, `<optional>` y `<algorithm>` salen vacíos en dos unidades | Salen de la base de compilación sin `-std=`. Con libc++ valía; contra la STL de MSVC, no |
| 3 | Siete APIs de Win32 no existen en la familia APP | `DWM_TIMING_INFO`, `IFileOpenDialog`, `MessageBoxW`, `CreateToolhelp32Snapshot`, `CreateProcessW`, `LoadLibraryExW` y Schannel, cada una apartada |
| 4 | El TLS no compila por ninguna de las dos ramas | Schannel no está en la familia APP y mbedTLS solo entra bajo `#ifndef _WIN32`. Hizo falta una **tercera** rama con stubs; Nintendo WFC cerró en 2014 |
| 5 | La primera instalación falla por «falta espacio» aunque la consola esté vacía | El primer paquete de una familia va a `D:\DevelopmentFiles`, 5 GB. Se instala antes una **semilla** mínima y el bueno encima, como actualización |
| 6 | El portal rechaza parte del disco y no deja nada | No extrae un ZIP a partir de cierto tamaño, y ese tamaño cambia: un día falló uno de 150 MB y otro día entró uno de 360. Los lotes se cortan en 100 MB y los archivos mayores suben sin extraer |
| 7 | El juego se juega, pero **sin música de fondo** | La subida del disco se había cortado por tener llena la partición de desarrollo y nadie se enteró. Ahora la subida **se verifica contra el origen** |
| 8 | Los shaders compilan en plena pelea y bajan los FPS | Es normal y se cura solo, pero una **semilla propia** deja limpia la primera partida. ⚠ La que trae WiiCompiled es de NSMBW: comparte **1 pipeline de 393** con Brawl |
| 9 | Hacer una **captura en plena partida** podía congelar el juego del todo | Dos hilos esperándose el uno al otro, uno dentro de Aurora y otro dentro de Dawn. `AllowProcessEvents` en vez de `AllowSpontaneous`: tras 83 capturas en combate, en dos consolas, no se ha vuelto a parar |
| 10 | Subir el disco dos veces hace que **la partida parezca perdida** | Al extraer un ZIP, el portal no sobrescribe: deja una segunda copia de cada archivo, y el juego elige la partida por el contenido de esa carpeta. Ahora la subida solo manda lo que falta |

## Créditos

**Casi nada de lo que hace que esto funcione es nuestro.** Este repositorio es una receta que une
el trabajo de otros; sin cualquiera de estas piezas no habría port.

| Qué hace | Quién lo hizo | Licencia |
|---|---|---|
| **[BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled)** — recompila *Brawl*; el proyecto del que este port es un port | **JosiahG** ([josiahg2502-glitch](https://github.com/josiahg2502-glitch)) | sin licencia declarada |
| **[WiiCompiled](https://github.com/patchzyy/Wiicompiled)** — el motor que convierte el PowerPC del disco en C++ nativo, y el runtime que lo rodea | **patchzyy** | GPL-3.0 |
| **[Aurora](https://github.com/encounter/aurora)** — hace de GX de la Wii, de ventana y de entrada | **Luke Street** ([encounter](https://github.com/encounter)) | MIT, © 2022 |
| **El port UWP de [Dusklight](https://github.com/TwilitRealm/dusklight)** — `src/uwp_main.cpp` sigue el esquema de su punto de entrada | **SternXD** | Dusklight: CC0-1.0 |
| **[nod](https://github.com/encounter/nod)** — lee la imagen del disco | **Luke Street** | MIT, © 2021 |
| **[uwp-dep](https://github.com/worleydl/uwp-dep)** y **libuwp** — Dawn, SDL3, nod y dxcompiler **compilados para UWP**, que es la única razón por la que esto corre en una Xbox | **Daniel Worley** ([worleydl](https://github.com/worleydl)) | libuwp: zlib, © 2025 |
| **[Dawn](https://dawn.googlesource.com/dawn)** — la implementación de WebGPU por la que dibuja Aurora | **The Dawn & Tint Authors** (Google) | BSD-3-Clause |
| **[SDL](https://github.com/libsdl-org/SDL)** — ventana, mando y audio | **Sam Lantinga** y quienes contribuyen a SDL | zlib |
| **[Dear ImGui](https://github.com/ocornut/imgui)** — el menú de opciones dentro del juego | **Omar Cornut** | MIT |
| **[Dolphin](https://github.com/dolphin-emu/dolphin)** — los datos libres de sonido y de arranque que lee el runtime, y que acaban en tu paquete | el equipo de **Dolphin** | GPL-2.0 o posterior |
| **[Crypto++](https://github.com/weidai11/cryptopp)** | **Wei Dai** y colaboradores | Boost 1.0 |
| **[pugixml](https://github.com/zeux/pugixml)**, **[toml11](https://github.com/ToruNiina/toml11)**, **[fmt](https://github.com/fmtlib/fmt)** | **Arseny Kapoulkine**; **Toru Niina**; **Victor Zverovich** | MIT |
| **DirectX Shader Compiler** (`dxcompiler`, `dxil`) | **Microsoft** | sus propios términos |
| **Los parches, las herramientas y esta documentación** | **Recompilaciones** | GPL-3.0 |

Mención especial a **Daniel Worley**: las compilaciones UWP de Dawn y SDL3 que hay en `uwp-dep`
son lo que hace posible portar a Xbox cualquier cosa construida sobre Aurora. No las hicimos
nosotros, las usamos.

*Super Smash Bros. Brawl* es © Nintendo.

## Licencia

**[GPL-3.0](LICENSE)**, la misma licencia que WiiCompiled, que es lo que modifican 46 de los 57
parches. Los otros 11 tocan Aurora (9, MIT) y Crypto++ (2, Boost 1.0), y las dos licencias son
compatibles con ella.

**No se reproduce ni una línea de BrawlRecompiled**: el proyecto contenedor no declara licencia,
así que solo se tocan los árboles que lleva dentro y que sí la tienen. La cuenta está en
[`NOTICE.es.md`](NOTICE.es.md).

Este proyecto no está afiliado a ninguna de las personas o empresas de arriba, ni a Microsoft, y
no distribuye nada que les pertenezca. Los titulares de derechos pueden escribir a
**jajdpmail@gmail.com**.
