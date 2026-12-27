# The package tiles

*(Español: [ASSETS.es.md](ASSETS.es.md))*

`package/Assets/` is **empty on purpose**. The tiles of the real package were made from the game's
own artwork, and that is Nintendo's — see [`../NOTICE.md`](../NOTICE.md). You supply your own.

## The short way: four images

Make these four PNG images, put them in a folder of yours and let the script cut the thirteen out of
them. Plain colours are fine for testing.

| File | Size | Where you see it |
|---|---|---|
| `xbox-sq1.png` | 150 × 150 | The small square |
| `xbox-sq2.png` | 300 × 300 | The tile in **My games & apps** |
| `xbox-ss1.png` | 620 × 300 | The wide tile |
| `xbox-ss2.png` | 1240 × 600 | The splash screen |

If one comes in another size, it is cropped at the centre and scaled.

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from this
> repository's folder.

```powershell
py -3 -m pip install pillow
py -3 tools\generar_assets.py D:\my-images
```

`D:\my-images` is the folder with your four. It ends by saying `13 mosaicos`, and they are left in
`package\Assets\`.

## The long way: all thirteen

`empaquetar_uwp.py` stops if any of these is missing, and says which one.

| File | Size |
|---|---|
| `Square150x150Logo.png` | 300 × 300 |
| `Square150x150Logo.scale-200.png` | 300 × 300 |
| `Square44x44Logo.png` | 88 × 88 |
| `Square44x44Logo.scale-200.png` | 88 × 88 |
| `Square44x44Logo.targetsize-24_altform-unplated.png` | 24 × 24 |
| `Wide310x150Logo.png` | 620 × 300 |
| `Wide310x150Logo.scale-200.png` | 620 × 300 |
| `SplashScreen.png` | 1240 × 600 |
| `SplashScreen.scale-200.png` | 1240 × 600 |
| `StoreLogo.png` | 50 × 50 |
| `StoreLogo.scale-200.png` | 100 × 100 |
| `LockScreenLogo.png` | 48 × 48 |
| `LockScreenLogo.scale-200.png` | 48 × 48 |

Thirteen files. The `.scale-200` variants are listed at the same size as their base on purpose:
the manifest asks for the assets by logical name and the console picks the scale it wants, so
shipping both at the larger size is the simple, working arrangement.

⚠ **Keep each tile under 200 KB** if you ever package through MSBuild instead of `makeappx`:
`APPX3207` fires above that. `makeappx` does not check, which is why this recipe uses it.
