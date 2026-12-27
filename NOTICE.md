# Notice

*(Español: [NOTICE.es.md](NOTICE.es.md))*

## Not affiliated

This is an unofficial, noncommercial fan project. It is **not affiliated with, endorsed by or
connected to Nintendo or Microsoft**, nor to the author of WiiCompiled, nor to JosiahG
(BrawlRecompiled), nor to the author of [Aurora](https://github.com/encounter/aurora).
*Super Smash Bros. Brawl*, *Xbox* and all related names and marks are the property of their
respective owners, and are used here only to say what this works with.

Nothing here is for sale, and nothing here is monetized.

## What this repository does not distribute

No disc image. No game data — no `.pac`, no `.brres`, no `.brstm`, no `.thp`, no `.brsar`. No
built executable. No `.msix`. No save data. No package tiles (`package/Assets/` is empty, and
[`docs/ASSETS.md`](docs/ASSETS.md) asks you to supply your own).

**No shader seed either.** `initial_pipeline_cache.db` is derived from running your own disc;
`tools/semilla_pipelines.py` builds yours from your own play sessions.

**And none of the UWP libraries**: Dawn, SDL3, `nod`, `libuwp`, `dxcompiler`, libpng and zlib are
other people's binaries. The guide says where they come from.

**There are no screenshots here.** A screenshot of this running would be mostly Nintendo's artwork.

## What it does contain of other people's work, and under what permission

This was measured file by file before publishing. **57 patches over 23 files:**

| Tree | Patches | Its license | Why that is allowed |
|---|---|---|---|
| WiiCompiled's `runtime/` | **46**, over 16 files | **GPL-3.0** (`wiicompiled/LICENSE`, the FSF text) | The GPL grants the right to modify and redistribute, provided the derivative carries the same license. This repository is **GPL-3.0** |
| Crypto++, inside that same `runtime/` | **2**, over 1 file | **Boost Software License 1.0**, and public domain file by file | It permits modified versions, and is compatible with the GPL-3.0 |
| [Aurora](https://github.com/encounter/aurora) | **9**, over 6 files | **MIT**, © 2022 Luke Street | MIT permits modified versions, and is compatible with the GPL-3.0 this repository uses. Its copyright notice is below |
| BrawlRecompiled, the outer project | **0** | none declared | With no license granting it, **not one line** is reproduced: not as a diff, not as patch anchors, not as quoted lines |

That last row is the point. [BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled)
declares no license of its own; what carries one is the code **inside** it — `wiicompiled/LICENSE`
is the GPL-3.0, and `aurora-main/LICENSE` is MIT. The patches here touch only those two trees (Crypto++
comes inside the first one, with its own license), and that is what makes them publishable. Nothing of
the outer project's own code is here.

`src/uwp_main.cpp` follows the outline of the UWP entry point of Dusklight, by SternXD. The tooling in
`tools/` and the rest of `src/` are first-party.

### Aurora's license

> The MIT License
>
> Copyright (c) 2022 Luke Street
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Takedown and contact

If you hold rights in this material and want something here removed or changed, write to
**jajdpmail@gmail.com**, saying what you object to and in what capacity you are writing.

Requests from rights holders are honoured: the disputed part is removed, or the repository is
taken down, without argument, and you will get a reply confirming it. No notice or legal process
beyond that email is needed to reach the person who maintains this.
