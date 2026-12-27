# Super Smash Bros. Brawl on Xbox — the UWP port

How to take what **WiiCompiled** produces from your own *Super Smash Bros. Brawl* disc — a native
executable, not an emulator — and run it **on an Xbox Series X or Series S in Developer Mode**, as a
UWP package you build and sign yourself.

*(Español: [README.es.md](README.es.md))*

It is not a theory. The port boots, draws, plays its music and its videos, reads the controller and
keeps its saves, and whole matches have been played on both consoles.

## Which consoles this was tested on

**An Xbox Series X** and **an Xbox Series S**, both in Developer Mode and at 1080p. That is the only
hardware any claim here covers.

| | Series X | Series S |
|---|---|---|
| Frame rate in four-player matches | 60 | 56 to 60 on one stage, 53 to 60 on another |
| Screenshots in a row during matches | 41, it never stopped | 42, it never stopped |

The frame rate was read while taking a screenshot every two to four seconds. What nobody has verified
is the whole game, from beginning to end: every stage, every character and the adventure mode.

The Xbox controller works as a GameCube one: **A**, **B**, **X** and **Y** as they are, the triggers are
**L** and **R**, and the right bumper is **Z**. **Clicking the right stick** shows and hides the frame
rate. The buttons can be changed in `package/Config.toml`.

## What this repository is

**The whole UWP recipe**: the patches, the UWP entry point, and the tools that compile, link,
package and deploy. WiiCompiled builds for the desktop; this is everything that has to change so
the result lives inside an Xbox App Container.

| Piece | What it is |
|---|---|
| `tools/parchar_uwp.py` | **57 patches over 23 files** — 48 in WiiCompiled's runtime (GPL-3.0; the 2 in Crypto++, Boost 1.0) and 9 in [Aurora](https://github.com/encounter/aurora) (MIT). This is the port |
| `src/uwp_main.cpp` | The UWP entry point: `SDL_RunApp` → the runtime's `main`. It also writes down what every thread was doing if the game ever stops |
| `src/compat/unistd.h` | A three-line bridge so zlib compiles against the MSVC ABI |
| `tools/compilar.ps1` | Everything on the PC side, in order: copy, patch, compile, link and package |
| `tools/compile_check.py` | The compile pass, inside Visual Studio's **store** environment |
| `tools/enlazar_uwp.py` | The link, with `ld.lld`. The port's worst traps live here |
| `tools/empaquetar_uwp.py` | Package layout, `makeappx` and `signtool` |
| `tools/paquete.ps1` | Works out the package's identity from your certificate, so there is nothing to edit by hand |
| `tools/semilla.ps1` + `src/semilla.cpp` | The **seed package** trick, for when the first install of a package family will not fit |
| `tools/desplegar.ps1` | Everything on the console side: install, settings, disc and launch |
| `tools/subir_disco.ps1` + `auditar_disco.ps1` | Push the extracted disc to `LocalState`, in batches — **and check afterwards that it all arrived** |
| `tools/semilla_pipelines.py` | Build the shader seed, so the first match does not stutter |
| `tools/xbox-portal.ps1` | A Device Portal client: install, upload, download, list, launch, screenshot |
| `tools/pilas.py` | Turns the call stacks of a freeze into function names |
| `package/` | The manifest, with `CHANGE-ME` where the scripts put your identity, and the runtime's `Config.toml` |

## What it is not

There is no **disc, no executable, no `.msix`, no tiles, no shader seed and none of the UWP
libraries** (Dawn, SDL3, `nod`, `libuwp`) here — those are either yours or other people's
binaries. `package/Assets/` is empty on purpose and [`docs/ASSETS.md`](docs/ASSETS.md) tells you
what to put in it.

## What you need first

| | |
|---|---|
| **BrawlRecompiled** | Done with **0.5.3**. It compiles your disc to native code; without it there is nothing to port |
| **Your own disc** | *Super Smash Bros. Brawl* `RSBE01`, **revision 1**. Note its build wants a `main_translate.dol` that is **not** the disc's `main.dol`: extracting is not enough, see the project's own instructions |
| **Visual Studio 2022** | The free Community edition will do, with two workloads: **Desktop development with C++** and **WinUI application development** (older versions call it *Universal Windows Platform development*). They bring the `store` environment, `makeappx` and `signtool` |
| **WiiCompiled's llvm-mingw** | clang with the MSVC ABI, which is what compiles and links here. BrawlRecompiled's own build downloads it |
| **The UWP bundle** | [`worleydl/uwp-dep`](https://github.com/worleydl/uwp-dep), branch **`dawn-dev`**: Dawn, SDL3, `nod`, `dxcompiler` and `libuwp` already built for UWP x64 |
| **Python 3**, **PowerShell 7**, **Git** and the **.NET SDK** (8 or later) | The scripts, and BrawlRecompiled's translator |
| **An Xbox in Developer Mode** | With **6.7 GB** free out of the 30 GB that apps in that mode share |
| **Space and time on the PC** | This port takes **1.1 GB**, on top of BrawlRecompiled's 4 GB and the disc's 6.7. Building it took under **4 minutes** on a 12-core PC, and used 6 GB of memory at most |

## How it goes

1. Build BrawlRecompiled, and check that the game runs on your PC.
2. Download the UWP libraries and make a signing certificate of your own.
3. One command copies the tree, patches it, compiles it and leaves a signed package.
4. Three more install it on the console, push the disc and start it.

Every command, and where to type it, is in **[`docs/INSTALL.md`](docs/INSTALL.md)**. It is followed
from an empty folder before each version is published.

## What it had to solve

The detail is in **[`docs/HOW-IT-WORKS.md`](docs/HOW-IT-WORKS.md)**.

| | Symptom | Fix |
|---|---|---|
| 1 | The disc indexes as **0 files** and the game dies on its first read | `std::filesystem::relative()` returns empty inside an App Container. `lexically_relative()` instead |
| 2 | `<filesystem>`, `<optional>` and `<algorithm>` come up empty in two units | They leave the compile database with no `-std=`. Fine with libc++, fatal against MSVC's STL |
| 3 | Seven Win32 APIs do not exist in the APP family | `DWM_TIMING_INFO`, `IFileOpenDialog`, `MessageBoxW`, `CreateToolhelp32Snapshot`, `CreateProcessW`, `LoadLibraryExW` and Schannel, each walled off |
| 4 | TLS compiles in neither of the two branches | Schannel is not in the APP family and mbedTLS only enters under `#ifndef _WIN32`. It needed a **third** branch with stubs — Nintendo WFC closed in 2014 |
| 5 | The first install fails with «not enough space» although the console is empty | The first package of a family goes to `D:\DevelopmentFiles`, 5 GB. Install a tiny **seed** first and the real one as an update |
| 6 | The portal rejects part of the disc and leaves nothing behind | It will not extract a ZIP past a certain size, and that size moves: 150 MB failed one day, 360 MB went in on another. Batches are capped at 100 MB, and bigger files go up unextracted |
| 7 | The game plays, but **with no background music** | The disc upload had been cut short by a full dev partition and nobody noticed. Uploading now **verifies against the source** |
| 8 | Shaders compile mid-match and the frame rate dips | Normal, and it cures itself — but a **seed** of your own makes the first match clean. ⚠ The one WiiCompiled ships is NSMBW's: it shares **1 pipeline out of 393** with Brawl |
| 9 | Taking a **screenshot during a match** could freeze the game for good | Two threads waiting for each other, one inside Aurora and one inside Dawn. `AllowProcessEvents` instead of `AllowSpontaneous`: 83 screenshots in matches later, on two consoles, it has not stopped again |
| 10 | Uploading the disc twice makes **the save seem lost** | When it extracts a ZIP, the portal does not overwrite: it leaves a second copy of every file, and the game picks the save by the contents of that folder. Uploading now sends only what is missing |

## Credits

**Almost none of what makes this work is ours.** This repository is a recipe that glues together
other people's work; without any one of these pieces there would be no port at all.

| What it does | Who made it | License |
|---|---|---|
| **[BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled)** — recompiles *Brawl* itself; the project this port is of | **JosiahG** ([josiahg2502-glitch](https://github.com/josiahg2502-glitch)) | none declared |
| **[WiiCompiled](https://github.com/patchzyy/Wiicompiled)** — the engine that turns the disc's PowerPC into native C++, and the runtime around it | **patchzyy** | GPL-3.0 |
| **[Aurora](https://github.com/encounter/aurora)** — stands in for the Wii's GX, the window and input | **Luke Street** ([encounter](https://github.com/encounter)) | MIT, © 2022 |
| **The UWP port of [Dusklight](https://github.com/TwilitRealm/dusklight)** — `src/uwp_main.cpp` follows the outline of its entry point | **SternXD** | Dusklight: CC0-1.0 |
| **[nod](https://github.com/encounter/nod)** — reads the disc image | **Luke Street** | MIT, © 2021 |
| **[uwp-dep](https://github.com/worleydl/uwp-dep)** and **libuwp** — Dawn, SDL3, nod and dxcompiler **built for UWP**, which is the single reason this runs on an Xbox at all | **Daniel Worley** ([worleydl](https://github.com/worleydl)) | libuwp: zlib, © 2025 |
| **[Dawn](https://dawn.googlesource.com/dawn)** — the WebGPU implementation Aurora draws through | **The Dawn & Tint Authors** (Google) | BSD-3-Clause |
| **[SDL](https://github.com/libsdl-org/SDL)** — window, input and audio | **Sam Lantinga** and the SDL contributors | zlib |
| **[Dear ImGui](https://github.com/ocornut/imgui)** — the in-game options overlay | **Omar Cornut** | MIT |
| **[Dolphin](https://github.com/dolphin-emu/dolphin)** — the free sound and start-up data the runtime reads, which end up in your package | the **Dolphin** team | GPL-2.0-or-later |
| **[Crypto++](https://github.com/weidai11/cryptopp)** | **Wei Dai** and contributors | Boost 1.0 |
| **[pugixml](https://github.com/zeux/pugixml)**, **[toml11](https://github.com/ToruNiina/toml11)**, **[fmt](https://github.com/fmtlib/fmt)** | **Arseny Kapoulkine**; **Toru Niina**; **Victor Zverovich** | MIT |
| **DirectX Shader Compiler** (`dxcompiler`, `dxil`) | **Microsoft** | its own terms |
| **The patches, the tooling and this documentation** | **Recompilaciones** | GPL-3.0 |

Special mention to **Daniel Worley**: the UWP builds of Dawn and SDL3 in `uwp-dep` are what make
an Xbox port of anything built on Aurora possible. We did not build them, we used them.

*Super Smash Bros. Brawl* is © Nintendo.

## License

**[GPL-3.0](LICENSE)** — the same license as WiiCompiled, which is what 46 of the 57 patches modify.
The other 11 touch Aurora (9, MIT) and Crypto++ (2, Boost 1.0), and both licenses are compatible with
it.

**Not one line of BrawlRecompiled itself is reproduced here**: the outer project declares no
license, so only the trees it carries that do have one are touched. The count is in
[`NOTICE.md`](NOTICE.md).

This project is not affiliated with any of the people or companies above, nor with Microsoft, and
distributes nothing that belongs to them. Rights holders can write to **jajdpmail@gmail.com**.
