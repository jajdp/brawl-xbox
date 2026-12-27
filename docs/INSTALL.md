# Building and installing it, step by step

*(Español: [INSTALL.es.md](INSTALL.es.md))*

This guide starts from your own disc and ends with the game running on the console. It was followed
from an empty folder before being published, with the commands exactly as they are written here.

The port runs on **an Xbox Series X** and on **an Xbox Series S**, both in Developer Mode; what was
measured on each one is in the [README](../README.md).

## 0. Where the commands go

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from this
> repository's folder.

That note is repeated before every block of commands, so each one stands on its own. Three things
worth knowing before the first one:

- **It has to be PowerShell 7**, which does not come with Windows. If typing `pwsh` finds nothing,
  install it with `winget install Microsoft.PowerShell` and open it again. In the PowerShell that
  Windows does ship (the one with the blue background), these scripts fail.
- **Do not use an administrator window.** Nothing here needs it, and it *breaks* one step: the
  certificate is created for whoever runs the command, so from an administrator window it ends up in
  another account and signing fails without saying why.
- **To open the window already in the right folder**, go to that folder in File Explorer, click on the
  address bar, type `pwsh` and press Enter.

To know whether a command worked, type `$?` right after it: `True` means it did.

## 1. The PC build has to work first

This repository ports **the result** of
[BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled), so first get that building
and running on your PC, following *its* instructions («Building from source», in its README). Done
here with **version 0.5.3**. If the game does not run on your PC, it will not run on the console.

Its three folders `wiicompiled\native-build`, `wiicompiled\generated` and `toolchain` come out of that
build and are used here. **Do not delete them.**

Four things that cost time, and that its instructions do not say:

- **Its disc extractor only accepts `.wbfs`** (`tools\extract_wbfs.py`). An `.iso` has to be converted
  first.
- **The disc is `RSBE01` revision 1** (USA), and extracting it is not enough: the translation starts
  from a `main_translate.dol` that is not the disc's `main.dol`. Its `build_modules.py` makes it.
- **The translator does not come built.** You need the [.NET SDK](https://dotnet.microsoft.com/download)
  8 or later, and one extra parameter, because one of its libraries has a security notice and the build
  stops with `error NU1903`. That notice is about reading files you do not trust, and here it only
  reads the project's own.

  > **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
  > **Enter** — in an **ordinary** window: you do not need "run as administrator", from
  > BrawlRecompiled's folder.

  ```powershell
  dotnet build wiicompiled\translator\Translator.sln -c Release -p:NuGetAudit=false
  ```

- **It asks for 16 GB of memory**, and this port compiles the same amount of code.

## 2. The Device Portal credentials

The scripts talk to the console through its Device Portal, which asks for a user and a password. They
are set on the console, in **Dev Home**: on the *Home* tab, under *Remote Access*, open **Remote Access
Settings**, tick **Enable Xbox Device Portal** and, under *Authentication*, choose **Set username and
password**. Back on the *Home* tab, *Remote Access* shows an address such as `https://192.168.0.10:11443`:
the middle part is your console's **IP address**, which you will need later.

The scripts read them from a file **outside this repository**, with a single line, `user:password`:

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from any folder.

```powershell
New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\xbox-devportal" | Out-Null
Set-Content "$env:LOCALAPPDATA\xbox-devportal\credenciales.txt" 'youruser:yourpassword' -NoNewline
```

⚠ **Never put them in a script, a commit or an issue.** They are the keys to your console over your
network.

## 3. Your signing certificate

A package has to be signed. The certificate is yours, you make it once and it is good for five years:

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from any folder.

```powershell
$c = New-SelfSignedCertificate -Type Custom -Subject 'CN=YourName' -KeyUsage DigitalSignature `
  -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddYears(5) `
  -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
$c.Thumbprint
```

(The backtick at the end of a line means that the command goes on in the next one.)

It prints **the thumbprint**, forty letters and numbers. Write it down: it goes in the next step. You
do not have to touch the manifest: the scripts put your name in it, which is what Windows requires to
accept the signature. Nor do you have to install the certificate on the console: in Developer Mode it
does not ask for it.

⚠ **Always sign with the same one.** The console tells one app from another by the package name and by
who signs it: with another certificate it would be a different app, without your saves.

## 4. The libraries and the folders

The console needs its own builds of the graphics and input libraries. They are already built, in
[`worleydl/uwp-dep`](https://github.com/worleydl/uwp-dep), branch **`dawn-dev`** (used here at commit
`efa294f`):

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from any folder.

```powershell
git clone --branch dawn-dev --depth 1 https://github.com/worleydl/uwp-dep.git D:\uwp-dep
```

And the scripts need to know where everything is. Change the paths to yours, and the last line to your
certificate's thumbprint:

> **Where to type this:** in **PowerShell 7** — press the **Windows** key, type `pwsh` and press
> **Enter** — in an **ordinary** window: you do not need "run as administrator", from this
> repository's folder.

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
$env:BRAWL_WIICOMPILED     = 'D:\brawl\wiicompiled'            # inside BrawlRecompiled
$env:BRAWL_LLVM_MINGW      = 'D:\brawl\toolchain\llvm-mingw'   # inside BrawlRecompiled
$env:BRAWL_UWP_DEP         = 'D:\uwp-dep'                      # the one you just downloaded
$env:BRAWL_CERT_THUMBPRINT = 'your certificate thumbprint'
```

⚠ **This lasts as long as the window is open.** Do the rest in the same one; if you close it, repeat
this block in the new one. The first line lets that window, and only that one, run the scripts.

To check it, this says what your package is going to be called:

> **Where to type this:** in the same **PowerShell 7** window as the previous block, in this
> repository's folder.

```powershell
tools\paquete.ps1
```

## 5. The tiles

The package does not build without its thirteen images, and they are not here: the real ones were made
with artwork from the game, which is Nintendo's. Put your own in `package\Assets\`: names and sizes, and
a script that makes the thirteen out of four, in [`ASSETS.md`](ASSETS.md).

## 6. Build

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
tools\compilar.ps1 todo -Wiicompiled $env:BRAWL_WIICOMPILED -Build D:\brawl-uwp
```

It copies the tree, patches it, compiles 1,253 files, links them and leaves the signed package in
`D:\brawl-uwp\build\`. On a 12-core PC it took under 4 minutes and used 6 GB of memory at most; if
yours runs short, `-Jobs 8` compiles eight files at a time. Your BrawlRecompiled folder is not
modified.

If something fails halfway you do not have to start over. Each step can be repeated on its own by
putting its name instead of `todo`:

| Step | What it does |
|---|---|
| `overlay` | Copies `runtime\`, `aurora-main\` and `projects\` to `D:\brawl-uwp\port` |
| `parchar` | Applies the patches to that copy. It can be run twice: what is already there is left alone |
| `compdb` | Takes the list of compiler commands from the PC build |
| `compilar` | Compiles, against Windows' *store* libraries |
| `enlazar` | Links a single `SuperSmashBrosBrawl.exe` of about 177 MB: unlike on the PC, the game is inside it |
| `empaquetar` | Makes and signs the `.msix` |

If a file does not compile, the reason is in `D:\brawl-uwp\obj\informe.json`.

## 7. Install on the console

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
tools\desplegar.ps1 -Paso instalar -Host_ 192.168.0.10 -Build D:\brawl-uwp -Semilla
```

`192.168.0.10` is your console's IP address, the one from step 2.

**`-Semilla` is only for the first time on each console.** The first package of a new app goes to a 5 GB
area that tends to be full, and the console answers «There is not enough space on the disk» even when it
looks empty. The seed is a tiny package with the same name: it goes in first, and the real one enters
**as an update**, which is stored elsewhere. From then on, leave `-Semilla` out.

**To install a new version**, raise `Version` in `package\Package.appxmanifest` before building it: the
console rejects a different package with the same number. Your saves stay.

## 8. Push the disc

The game reads its data from the console's storage, not from inside the package: 6.7 GB that are
uploaded once and stay there when you update.

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
tools\desplegar.ps1 -Paso disco -Host_ 192.168.0.10 -Build D:\brawl-uwp -Disco D:\brawl\Disc\DATA
```

`D:\brawl\Disc\DATA` is the disc you extracted for BrawlRecompiled: the folder that has `sys` and
`files` inside. The first time, the game may open on the console for a few seconds and close: that is what
makes the console create its data folder.

**When it finishes it checks itself**, file by file, and has to end with `DISCO COMPLETO` («disc
complete»). Do not skip it: with music files missing the game starts and plays the same, in silence, and
nothing warns you.

**If the upload is cut short, or files are missing, give the same command again**: it only sends what is
not there yet. ⚠ Do not upload the disc over itself by any other means. When it extracts a ZIP, the
console does not overwrite: it leaves a second copy of every file, and the game, which picks your save by
the contents of that folder, would start with an empty one (section 7 of
[`HOW-IT-WORKS.md`](HOW-IT-WORKS.md)).

If the console answers that there is no space, it is not the games' storage: **apps in Developer Mode
share a fixed 30 GB partition**. The script below frees space without losing saves. Without `-Ejecutar`
it only says how much there is; the port's own logs are the first thing to look at, and they reached
480 MB here:

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
tools\xbox-vaciar-carpeta.ps1 -Host_ 192.168.0.10 -Ruta '\LocalState\WiiCompiled\Logs'
```

## 9. Settings and launch

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
tools\desplegar.ps1 -Paso config -Host_ 192.168.0.10 -Build D:\brawl-uwp
tools\desplegar.ps1 -Paso lanzar -Host_ 192.168.0.10 -Build D:\brawl-uwp
```

The first one uploads `package\Config.toml`, with the settings: the resolution (1080p), the buttons and
where the disc is. ⚠ **Without that file the game closes on its splash screen without saying why.** To
change something, edit it and run that command again: on the console there is no keyboard to open the
game's options menu.

The second one starts it and leaves a screenshot in `D:\brawl-uwp\capturas\`. From then on you can open
it from the console, in **My games & apps**, like any other.

**Clicking the right stick** shows and hides the frame rate counter.

## 10. The first match: the shaders

The first time each character, stage or effect appears, the console has to prepare how to draw it, and
the frame rate dips. **It is normal and it goes away by itself**: everything prepared is written down
and gets rebuilt, in the background, the next time the game starts.

To skip that rough start on another console, or after reinstalling, you can put what you have already
played inside the package:

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
py -3 tools\semilla_pipelines.py --consola=192.168.0.10
```

It leaves `package\initial_pipeline_cache.db`; raise the version and package again (`empaquetar`).

⚠ **Do not use the `initial_pipeline_cache.db` that WiiCompiled ships.** It belongs to New Super Mario
Bros. Wii: out of the 393 that a match of Brawl generated, it shares **one**.

## 11. If it ever stops for good

It should not. Up to package 0.1.0.6 the game could freeze when a screenshot was taken during a match,
and 0.1.0.7 fixes it (section 10 of [`HOW-IT-WORKS.md`](HOW-IT-WORKS.md)). If it stops again, the port
itself writes down what every part of the program was waiting for. **Before opening the game again**,
which erases it, wait ten seconds and run this. The second line downloads what it wrote,
`uwp-console.txt`, to this repository's folder, and the third one reads it:

> **Where to type this:** in the same **PowerShell 7** window as step 4, in this repository's folder.

```powershell
$p = tools\paquete.ps1
tools\xbox-portal.ps1 descargar -Host_ 192.168.0.10 -Pfn $p.Pfn -Ruta '\LocalState\WiiCompiled\Logs' -Nombre uwp-console.txt
py -3 tools\pilas.py uwp-console.txt "D:\brawl-uwp\build\SuperSmashBrosBrawl-$($p.Version).map"
```

What that prints is worth an issue.
