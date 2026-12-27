# Changelog

All notable changes to this recipe. Dates are `YYYY-MM-DD`.

## [1.1.1] — 2026-12-27

The recipe builds the same package. What changes is the portal client and the documentation: coming from
1.1.0, there is no need to build it again.

### Fixed

- **The last commands of the guide could save the game's log in one folder and look for it in another.**
  `xbox-portal.ps1` saved what it downloaded in the folder where the PowerShell window had been opened, not
  in the current one, and the command that reads it did not find it. Relative paths count from the current
  folder now, in downloads, uploads and screenshots.

- **The portal does replace a file that is uploaded on its own.** The documentation said that it never
  overwrites, and that is only true when it extracts a ZIP, which is how most of the disc goes up. How to
  use the scripts does not change.

- **Crypto++ is under the Boost license, not MIT**, and two of the 57 patches are in it. The credits and
  `NOTICE.md` say so now.

### Added

- Two credits that were missing: **Dolphin**, whose free sound and start-up data end up in the package, and
  **SternXD**, who wrote the UWP entry point whose outline `src/uwp_main.cpp` follows.
- The text of Aurora's license, in `NOTICE.md`.

## [1.1.0] — 2026-12-26

### Fixed

- **Taking a screenshot during a match could freeze the game for good.** Two threads ended up waiting
  for each other, one inside Aurora and one inside Dawn. Two lines, in `efb_ram_copy.cpp` and
  `depth_peek.cpp`. Without the fix the game stopped after three or four screenshots; with it, 83
  during matches and 11 on the results screen, on two consoles, and it never stopped. The whole
  story is in section 10 of `docs/HOW-IT-WORKS.md`.

- **The guide could not be followed to the end by anyone else.** It is now followed from an empty
  folder before publishing, with its own commands. What was in the way:
  - `compilar.ps1` looked for the entry point, for `ninja.exe` and for the seed's source in folders
    where they are not, and went on without saying so;
  - `desplegar.ps1` looked for the package in a folder where it was not left, and with the name that
    only the author's certificate gives; the console's C++ library was never sent;
  - the manifest carried the author's identity instead of `CHANGE-ME`;
  - `generar_assets.py` read its images from a folder outside this repository;
  - Visual Studio, the Windows SDK and Python had to be one exact edition, at one exact path;
  - building BrawlRecompiled's translator stops with `NU1903`, and the guide did not say how to get
    past it;
  - the game's data folder does not exist on the console until the game has been opened once. Until then
    the portal says `OK` to every new folder and creates none, and the disc upload stopped at its first
    batch. The script now checks, and opens the game for a moment if it has to;
  - a file too big for a batch was rejected if its folder was not on the console yet;
  - a script stopped at its first `⚠` when its output went to a file.

- **Uploading the disc twice left two copies of every file, and the save seemed lost.** The portal does
  not overwrite, and the game picks the save by the contents of that folder. The upload now sends only
  what is missing, so one that was cut short is resumed with the same command; repeated copies are found
  and removed; and the two `dummy*.dat` are checked like the rest, because they count too.

- **The portal's limit for a ZIP is not 128 MB**, as the documentation said. It is not fixed: 150 MB
  failed one day, 360 MB went in on another. Batches are still 100 MB.

- `package/Config.toml` explained an option with a scene from another game.

### Added

- **Tested on an Xbox Series S** as well, with the frame rate of each console in the README.
- **Clicking the right stick** shows and hides the frame rate counter.
- **If the game ever stops, it writes down what every thread was waiting for.** `tools/pilas.py` turns
  that into function names.
- `tools/paquete.ps1` works out the package's name, family and publisher from your certificate, so the
  manifest does not have to be edited by hand.
- `tools/entorno.cmd` finds Visual Studio 2022, whichever edition it is.

### Changed

- **57 patches over 23 files**: 48 in WiiCompiled's runtime and 9 in Aurora.
- `parchar_uwp.py` can be run twice on the same tree: what is already there is left alone.
- `compilar.ps1` stops at the first step that fails.
- The guide says, before every block of commands, which program to type it in, how to open it and
  from which folder.

## [1.0.2] — 2026-11-03

### Fixed

- **Two paths pointed at a folder that does not exist for anyone who downloads this.** The
  disk-space note in `tools/desplegar.ps1` and a message in `tools/subir_disco.ps1` cited
  `herramientas\xbox-vaciar-carpeta.ps1` — the working-tree folder this recipe was written in. The
  script itself does ship here, as `tools/xbox-vaciar-carpeta.ps1`, which is how `docs/INSTALL.md`
  has always cited it. Both now say `tools\`.

- **1.0.1 removed that mention instead of fixing it.** Checking whether the published zip still
  held the old wording showed the script present in `tools/`: the previous release had taken
  "a script that is not in this repository" at face value and replaced the line with a by-hand
  Device Portal procedure, dropping a tool the reader already has. The line is back, with the right
  path, and without the part that was genuinely unhelpful — it used to say "another port's
  GameAssets", naming no port.

## [1.0.1] — 2026-11-03

### Changed

- **Passages that introduced a fact as "the same as in the other port" now state the fact.** They
  named no repository, so there was nothing for the reader to go and look up, and the fact itself
  went unsaid. The disk-space warning told you to run a script that is **not in this repository**,
  over another port's folder. It now says how to free the space from the Device Portal.

  Still said, because the reader can act on it: everything that is **not** ours — the upstream
  project, the third-party forks, the files taken under their own license — and the sentences that
  place this port among others without naming any, which stand on their own.

## [1.0.0] — 2026-11-03

First public release. The port boots, draws, plays sound and reads the controller on an Xbox
Series X in Developer Mode at 60 FPS.

### The recipe

- **53 patches over 20 files** (`tools/parchar_uwp.py`): 46 in WiiCompiled's runtime and 7 in
  Aurora. Built against **BrawlRecompiled 0.5.3**.
- UWP entry point (`src/uwp_main.cpp`) and a zlib bridge for the MSVC ABI
  (`src/compat/unistd.h`).
- Compile, link, package and sign: `compile_check.py`, `enlazar_uwp.py`, `empaquetar_uwp.py`,
  driven by `compilar.ps1`.
- Deploy to the console: `desplegar.ps1`, `xbox-portal.ps1`, `subir_disco.ps1`,
  `auditar_disco.ps1`, `xbox-vaciar-carpeta.ps1`.
- The **seed package** trick for the first install of a package family (`semilla.ps1`,
  `src/semilla.cpp`).
- The **shader seed** builder (`semilla_pipelines.py`).

### What was solved along the way

- `std::filesystem::relative()` returns empty inside an App Container — the disc indexed as
  0 files. Replaced with `lexically_relative()`.
- Two units reaching the compiler with no `-std=`, fatal against MSVC's STL.
- Seven Win32 APIs absent from the APP family, plus a third TLS branch with stubs.
- The ~128 MB ceiling on ZIPs the portal will extract, and the fixed ~30 GB dev partition.
- **A disc upload that stopped part-way and said nothing**: 223 of 314 music files were missing
  and the game played on in silence. Uploads now verify against the source.
- The shader-compilation stutter of a first match, and why WiiCompiled's own seed does not help
  this game (1 shared pipeline out of 393).
