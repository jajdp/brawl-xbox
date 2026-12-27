# How the port works, and what it had to solve

*(Español: [HOW-IT-WORKS.es.md](HOW-IT-WORKS.es.md))*

WiiCompiled recompiles the PowerPC code of a Wii disc into native C++. Its product is a desktop
Windows program. An Xbox in Developer Mode will not run that: it runs **UWP packages inside an App
Container**, a sandbox where a good part of Win32 simply is not there.

So the port is not a rewrite. It is **57 patches over 23 files**, a UWP entry point, and a build
that uses clang against the MSVC ABI instead of the normal desktop toolchain.

## The shape of it

| | |
|---|---|
| Compiler | clang from WiiCompiled's llvm-mingw, `--target=x86_64-pc-windows-msvc`, with `-DWINAPI_FAMILY=WINAPI_FAMILY_APP`, inside `vcvarsall x64 store` |
| Linker | `ld.lld -flavor link /appcontainer /subsystem:windows,10.0` |
| Graphics | Aurora over Dawn (WebGPU), from `worleydl/uwp-dep`, branch `dawn-dev` |
| Entry point | `src/uwp_main.cpp`: `SDL_RunApp` → the runtime's `main` |
| Result | 1,253 files compiled, one `.exe` of about 177 MB with the game inside it |

The feature macro is **`MKW_UWP`**, and it stays that way. The whole WiiCompiled runtime uses the
`MKW_` prefix (`MKW_PPC_*`, `MKW_FLAT_GUEST_BASE`, `MKW_CRYPTOPP_ALLOW_CLANG_MSVC_ABI`), so it is
the runtime's prefix, not the game's. Renaming it would just make the patches diverge from
upstream for nothing.

## 1. The disc indexes as zero files

The worst one, because it looks like a packaging problem. The runtime walks the disc directory and
builds its index with:

```cpp
const fs::path relative = fs::relative(entry.path(), root, entryEc);
```

Inside an App Container, **`std::filesystem::relative()` returns an empty path**. No exception, no
error code worth reading: the index comes out with zero entries, the log says
`[dvd] disc index: 0 disc file(s)`, and the game dies on its first read. The fix is to compute it
lexically, which needs no filesystem access at all:

```cpp
#if defined(MKW_UWP)
        const fs::path relative = entry.path().lexically_relative(root);
        if (relative.empty()) { return; }
#else
        const fs::path relative = fs::relative(entry.path(), root, entryEc);
        if (entryEc) { return; }
#endif
```

## 2. Two units that compile without a standard

`host_platform.cpp` and `input_expr.cpp` come out of the compile database with no `-std=` flag,
because they belong to targets of their own. Against libc++ the default was good enough; against
MSVC's STL it means `<filesystem>`, `<optional>` and `<algorithm>` come up **empty** and you get a
wall of errors that look like missing headers. `compile_check.py` adds `-std=gnu++20` to any unit
that arrives without one.

## 3. Win32 that does not exist in the APP family

Seven places, each walled off behind `#if !defined(MKW_UWP)`:

| Where | What |
|---|---|
| `hle/vi.cpp` | `DWM_TIMING_INFO` |
| `game_folder.cpp` | `IFileOpenDialog` and `shobjidl.h` — it already had an `#else` returning true |
| `product/engine_loader.cpp` | `MessageBoxW` → `OutputDebugStringW`, and `LoadLibraryExW` → `LoadPackagedLibrary` |
| `hle/sampling_profiler.cpp` | `CreateToolhelp32Snapshot` |
| `netplay/netplay_lobby.cpp` | `CreateProcessW` |
| `product/engine_loader.cpp` | `cpuid.h` is a GCC header and clashes with `intrin.h` under the MSVC ABI: `__cpuid_count` rewritten with `__cpuidex` |
| `runtime_config.h` | `SHGetKnownFolderPath` — data goes to the package's `LocalState` |

## 4. TLS needed a third branch

`hle/net/network_ssl.cpp` has two paths and **neither compiles here**. Schannel (`CredHandle`,
`SCHANNEL_CRED`) is not in the APP family, and the `#include <mbedtls/*>` path only enters under
`#ifndef _WIN32`. So a third branch was added with stubs returning `SSL_ERR_FAILED`
(`ClearSslSession`, `SslHandshakeImpl`, `SslWrite`, `SslRead`). Nothing is lost: Nintendo WFC shut
down in 2014.

## 5. zlib against the MSVC ABI

`third_party/cryptopp/zdeflate.cpp` pulls in `<unistd.h>`, which MSVC does not have.
`src/compat/unistd.h` is a three-line bridge to `<io.h>` and `<process.h>`, added to the include
path only for those units.

## 6. The first install does not fit

The first package of a **family** is placed in `D:\DevelopmentFiles`, about 5 GB and usually full,
and the portal answers «There is not enough space on the disk» even when the console looks empty.

The way around it is the **seed**: a minimal package with the same identity at version 0.1.0.0
(`src/semilla.cpp` is a program that does nothing). Install that first; the real package then goes
in **as an update**, which is placed elsewhere. `tools/semilla.ps1` builds and signs it.

## 7. The portal: large ZIPs, and files that are already there

`subir_disco.ps1` sends the disc as ZIPs that the console extracts. Past a certain size it stops doing
so: it answers `InternalServerError`, with no explanation, and leaves nothing on the console. **That
size is not fixed.** On 2026-11-02, batches of 117 MB and 122 MB went in and one of 150 MB did not; on
2026-12-26, everything up to 360 MB went in and 400 MB did not. We do not know what it depends on, so
batches are capped at 100 MB and any single file above that is uploaded **without** extraction. In
Brawl there are seven: four movies, the sound bank and the two dummy files.

**When it extracts a ZIP, it does not overwrite, either.** If a file was already there, the portal keeps
both: `main.dol` and `main_0.dol`. (One uploaded on its own does replace the old one.) With a whole disc
that is twice the space, and something harder to spot: the game picks which save to use from a
fingerprint of that folder, the name and size of every file in it (`GameSaveKey`, in WiiCompiled's
`nand_path.h`). With one file missing, or one extra copy, the fingerprint is a different one, and the
game starts with an empty save. The old one is not lost: it comes back when the folder is as it was. That
is why the script looks at what the console already has and sends only what is missing, why it removes
the repeated copies, and why the two `dummy*.dat`, 381 MB of padding that the game never opens, are
uploaded like everything else.

And a separate limit that is easy to confuse with the one for ZIPs: the dev storage is a **fixed ~30 GB
partition** for every dev package on the console, nothing to do with the 800 GB of games.

## 8. The silent failure: a game with no music

This one is worth its own section, because it did not look like a failure at all.

With the dev partition full, the disc upload stopped part-way. The script checked each batch's
response, so it reported no error for what it sent — but **it never reported what it had not
sent**. The result: 91 of the 314 `.brstm` files made it, cut off cleanly in alphabetical order.
The package installed, the game booted, ran at 60 FPS and played a full match. It just had no
background music, and nothing anywhere said so: the game asks for a stream file, it is not there,
and it carries on in silence.

The lesson is in `auditar_disco.ps1`, which `subir_disco.ps1` now calls when it finishes: **an
upload is not done when the portal says OK, it is done when the destination has been read back and
matches the source**, name and size, file by file.

Two things about the portal that came out of fixing it:

- **When it extracts a ZIP, it does not overwrite.** A file that was already there ends up repeated, as
  `name_0.ext`, `name_1.ext`… So re-uploading everything "just in case" duplicates and eats the very
  space you are short of.
- The size field in its JSON is **`FileSize`**, not `Size`. Reading the wrong one gives zero for
  every file, without an error.

## 9. The shaders, and the seed

The Wii has no shaders: it has the **TEV**, configured through registers. Aurora translates each
combination the game uses into WGSL, and Dawn compiles it — the first time that material appears
on screen. Hence the stutter in a first match, the same phenomenon as Dolphin's shader compilation
stutter.

It does not freeze, because `skip_unready_pipelines` is on by default (and in the F10 menu as
«Skip draws while shaders compile»): while a pipeline is not ready that draw is **skipped** rather
than blocking. That is why it reads as a frame-rate dip and not as a hitch.

It cures itself because there are two caches, and they are different things:

| File | What | Portable |
|---|---|---|
| `Cache/pipeline_cache.db` | GX pipeline **descriptions**, no code and no game data | **yes**, between machines, and between PC and Xbox |
| `Cache/dawn_cache.db` | the blob Dawn already compiled | no, that GPU only |

At startup Aurora rebuilds **everything** in `pipeline_cache.db` — no `LIMIT`, ordered by
`first_frame_used` — so each session starts knowing more. Measured here: a boot went from
prewarming 12 pipelines to **434 in 21.7 s** after seeding it, and to 1,298 once the game had been
played more.

`tools/semilla_pipelines.py` merges caches from sessions already played into a seed that ships
inside the package. Three traps:

- **The `-wal` counts.** Copy the `.db` **with its `-wal` next to it** or you lose exactly the most
  recent sessions. And when installing one on the console: stop the app, delete the old `-wal` and
  `-shm`, *then* upload — otherwise SQLite replays the old journal over the new file.
- **`config_version`.** Aurora loads with `WHERE type = ? AND config_version = ?`; a seed built
  with another runtime version is **ignored in silence**.
- **It must be this game's.** The one WiiCompiled ships is NSMBW's: 1 shared pipeline out of 393.

## 10. The freeze: two threads waiting for each other

Up to package 0.1.0.6, taking a screenshot during a match could stop the game for good: the picture
stayed still and the only way out was to close it from the console. The screenshot was not at fault.
It only made likely something that was already there.

Three threads take part:

| Thread | What it holds | What it waits for |
|---|---|---|
| The one that **shows** the picture: `present_presentation_job` → `Queue::Submit` | Dawn's lock | The other one, to finish delivering answers |
| The one that **draws**: `begin_frame_impl` → `ProcessEvents` → `complete_async_slot` → `Unmap` | The delivery of answers, halfway through | Dawn's lock |
| The **game's**: `GXEnd` → `drain` | Nothing | The one that draws |

An «answer» is Dawn saying that a copy of the screen the game wants in its own memory is ready.
Aurora was asking for it with `CallbackMode::AllowSpontaneous`, «call me whenever you like», and Dawn
does so from inside its own count of finished work — which is also what `Submit` waits for, with the
lock already taken. If the two coincide, neither moves again.

Taking a screenshot stops the graphics for an instant: about 470 ms on a Series S, 25 to 45 on a
Series X. When they resume, both threads set off at the same time and meet at that exact point. From
the code, it could also happen without a screenshot; it was never seen.

**The fix is one word in two places**, `efb_ram_copy.cpp` and `depth_peek.cpp`: `AllowProcessEvents`
instead of `AllowSpontaneous`. The answer is now collected by the thread that draws, when it asks for
it and with none of Dawn's locks taken.

Four-player matches, with one screenshot after another:

| | Series S | Series X |
|---|---|---|
| 0.1.0.6, without the fix | Stopped after the 4th | Stopped after the 3rd |
| 0.1.0.7, screenshots during the match | 42, never stopped | 41, never stopped |
| 0.1.0.7, screenshots on the results screen | 5, never stopped | 6, never stopped |

### How it was found: the port writes down what it was waiting for

WiiCompiled has a watchdog in `hle/vi.cpp` that notices when ten seconds go by without a new frame.
Here it also writes to the log the call stack of every thread, twice and one second apart
(`MkwUwpDumpStacks`, in `src/uwp_main.cpp`). If both copies are the same, nothing was moving: it is a
deadlock, not something slow.

The addresses come out as module plus offset. `tools/pilas.py` turns them into function names with the
`.map` file the linker leaves; `compilar.ps1` keeps one per version, because the map of another version
gives names that look right and are not. The commands are in step 11 of [`INSTALL.md`](INSTALL.md).
