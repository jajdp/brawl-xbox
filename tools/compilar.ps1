<#
.SYNOPSIS
  Construye el port UWP de Super Smash Bros. Brawl, del árbol de PC al .msix firmado.

.DESCRIPTION
  Pasos, en orden:

    overlay     copia runtime\, aurora-main\ y projects\ de -Wiicompiled a -Build\port
    parchar     aplica los parches de tools\parchar_uwp.py sobre esa copia
    compdb      saca la lista de órdenes de compilación (compile_commands.json) con ninja
    compilar    compila todo con clang y el ABI de MSVC (tools\lanzar.cmd)
    enlazar     enlaza SuperSmashBrosBrawl.exe con lld (tools\enlazar.cmd)
    empaquetar  arma y firma el .msix
    todo        los seis, en ese orden

  Y aparte, porque solo hace falta la PRIMERA vez que se instala en una consola:

    semilla     arma el paquete mínimo 0.1.0.0

  El árbol original no se toca nunca: todo se hace en -Build.

.EXAMPLE
  tools\compilar.ps1 todo -Wiicompiled D:\brawl\wiicompiled -Build D:\brawl-uwp
  tools\compilar.ps1 enlazar -Wiicompiled D:\brawl\wiicompiled -Build D:\brawl-uwp
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('overlay', 'parchar', 'compdb', 'compilar', 'enlazar', 'semilla', 'empaquetar', 'todo')]
    [string]$Paso,
    # El árbol de WiiCompiled ya compilado para PC (el que tiene runtime\, aurora-main\ y projects\).
    [Parameter(Mandatory = $true)][string]$Wiicompiled,
    # Carpeta de trabajo del port: ahí van la copia parcheada, los objetos y el .msix.
    [Parameter(Mandatory = $true)][string]$Build,
    # Compilaciones a la vez. Con 24 se midió un máximo de 5,6 GB de memoria entre todas.
    [int]$Jobs = [Environment]::ProcessorCount
)
$ErrorActionPreference = 'Stop'

$arbol = (Resolve-Path -LiteralPath $Wiicompiled).Path
New-Item -ItemType Directory -Force -Path $Build | Out-Null
$uwp = (Resolve-Path -LiteralPath $Build).Path
$env:BRAWL_WIICOMPILED = $arbol   # lo leen empaquetar_uwp.py y semilla.ps1
$overlay = Join-Path $uwp 'port'
$obj = Join-Path $uwp 'obj'
$salida = Join-Path $uwp 'build'
$compdb = Join-Path $uwp 'compile_commands.json'
$exe = Join-Path $salida 'SuperSmashBrosBrawl.exe'
$paquete = & (Join-Path $PSScriptRoot 'paquete.ps1')
$msix = Join-Path $salida "$($paquete.Nombre)_$($paquete.Version)_x64.msix"

function Paso-Overlay {
    "== overlay: copiando el árbol limpio a $overlay"
    New-Item -ItemType Directory -Force -Path $overlay | Out-Null
    foreach ($sub in 'runtime', 'aurora-main', 'projects') {
        # /IS /IT copia también lo que parece igual: así un archivo ya parcheado vuelve a estar limpio.
        robocopy "$arbol\$sub" "$overlay\$sub" /E /IS /IT /NFL /NDL /NJH /NJS /NP `
            /XD build native-build .git /R:1 /W:1 | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "robocopy no pudo copiar $sub (código $LASTEXITCODE)" }
    }
    # Cuatro archivos del runtime incluyen este por su ruta relativa. Lo demás de generated\ se compila donde está.
    New-Item -ItemType Directory -Force -Path (Join-Path $overlay 'generated') | Out-Null
    Copy-Item -LiteralPath (Join-Path $arbol 'generated\RuntimeConfig.h') -Destination (Join-Path $overlay 'generated') -Force
    $propio = Join-Path $overlay 'runtime\src\uwp_main.cpp'
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\src\uwp_main.cpp') -Destination $propio -Force
    '   listo'
}

function Paso-Parchar {
    '== parchar'
    py -3 -X utf8 (Join-Path $PSScriptRoot 'parchar_uwp.py') $overlay
    if ($LASTEXITCODE) { throw 'algún parche no se aplicó: mira arriba cuál' }
}

function Paso-Compdb {
    '== compdb: la lista de órdenes de compilación'
    # Ninja viene con BrawlRecompiled, en toolchain\, al lado de wiicompiled\.
    $ninja = Join-Path (Split-Path $arbol -Parent) 'toolchain\Ninja\ninja.exe'
    if (-not (Test-Path -LiteralPath $ninja)) {
        $ninja = (Get-Command ninja -ErrorAction SilentlyContinue).Source
        if (-not $ninja) { throw 'no encuentro ninja.exe: ni en toolchain\Ninja ni en el PATH' }
    }
    Push-Location (Join-Path $arbol 'native-build')
    try { & $ninja -t compdb | Set-Content -LiteralPath $compdb -Encoding utf8 }
    finally { Pop-Location }
    if ($LASTEXITCODE) { throw 'ninja no pudo sacar la lista' }
    '   {0:N1} MB' -f ((Get-Item -LiteralPath $compdb).Length / 1MB)
}

function Paso-Compilar {
    "== compilar: clang con el ABI de MSVC, $Jobs a la vez"
    New-Item -ItemType Directory -Force -Path $obj | Out-Null
    & (Join-Path $PSScriptRoot 'lanzar.cmd') $compdb $obj --jobs $Jobs `
        '--solo=runtime,aurora,generated,third_party,deps' "--overlay=$($overlay -replace '\\', '/')"
    if ($LASTEXITCODE) { throw "hay archivos que no compilaron: mira $obj\informe.json" }
}

function Paso-Enlazar {
    '== enlazar: lld, un solo binario con todo dentro'
    New-Item -ItemType Directory -Force -Path $salida | Out-Null
    & (Join-Path $PSScriptRoot 'enlazar.cmd') $obj $obj $exe
    if ($LASTEXITCODE) { throw "no se enlazó el ejecutable: mira $salida\enlace.log" }
}

function Paso-Empaquetar {
    "== empaquetar: $($paquete.Nombre) $($paquete.Version), firmado por $($paquete.Editor)"
    py -3 -X utf8 (Join-Path $PSScriptRoot 'empaquetar_uwp.py') $exe $msix
    if ($LASTEXITCODE) { throw 'no se pudo hacer el paquete' }
    # El mapa de esta versión, para leer las pilas que deja un parón en la consola (tools\pilas.py).
    Copy-Item -LiteralPath ([IO.Path]::ChangeExtension($exe, '.map')) `
        -Destination (Join-Path $salida "SuperSmashBrosBrawl-$($paquete.Version).map") -Force
}

switch ($Paso) {
    'overlay' { Paso-Overlay }
    'parchar' { Paso-Parchar }
    'compdb' { Paso-Compdb }
    'compilar' { Paso-Compilar }
    'enlazar' { Paso-Enlazar }
    'semilla' { & (Join-Path $PSScriptRoot 'semilla.ps1') -Build $uwp }
    'empaquetar' { Paso-Empaquetar }
    'todo' { Paso-Overlay; Paso-Parchar; Paso-Compdb; Paso-Compilar; Paso-Enlazar; Paso-Empaquetar }
}
