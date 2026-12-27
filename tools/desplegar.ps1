<#
.SYNOPSIS
  Instala el port de Brawl en una Xbox en modo desarrollador, sube lo que necesita y lo lanza.

.DESCRIPTION
  Pasos:

    instalar   sube el .msix y lo instala por el Device Portal
    config     copia package\Config.toml a \LocalState\WiiCompiled (sustituye al que haya)
    disco      sube el disco extraído a \LocalState\GameAssets\DATA, por lotes, y comprueba que llegó
    lanzar     arranca el juego y deja una captura en <Build>\capturas
    todo       los cuatro, en ese orden; si la consola ya tiene un Config.toml, lo respeta

  ⚠ CUATRO cosas que cuestan caro y están resueltas aquí:

  1. **La PRIMERA instalación de la familia** va a D:\DevelopmentFiles (5 GB casi llenos) y falla
     con «There is not enough space on the disk». Con -Semilla se instala antes un paquete mínimo
     (tools\semilla.ps1) y el completo entra encima, como actualización.

  2. **El espacio de desarrollo son 30 GB FIJOS** para todos los paquetes juntos, y no tiene nada que
     ver con el almacenamiento de juegos. El disco de Brawl son 6,7 GB: hay que tener sitio ANTES.
     Para hacerlo: tools\xbox-vaciar-carpeta.ps1.

  3. **Lanzar por el portal falla a veces** con -2147023880 y al segundo intento va. Se reintenta.

  4. **Recién instalado, el juego puede no tener todavía su carpeta de datos** (LocalState): la consola
     la crea al abrirlo por primera vez. Hasta entonces el portal contesta OK al crear carpetas, no crea
     ninguna, y toda subida falla con «The system cannot find the path specified». Antes de subir nada se
     comprueba y, si hace falta, se abre el juego unos segundos.

.EXAMPLE
  tools\desplegar.ps1 -Paso todo -Host_ 192.168.0.10 -Build D:\brawl-uwp -Disco D:\brawl\Disc\DATA -Semilla
  tools\desplegar.ps1 -Paso lanzar -Host_ 192.168.0.10 -Build D:\brawl-uwp
#>
[CmdletBinding()]
param(
    [ValidateSet('instalar', 'config', 'disco', 'lanzar', 'todo')]
    [string]$Paso = 'todo',
    # La IP de la consola, sin puerto.
    [Parameter(Mandatory = $true)][string]$Host_,
    # Carpeta de trabajo del port, la misma que se le dio a compilar.ps1: de ahí sale el .msix.
    [Parameter(Mandatory = $true)][string]$Build,
    # El disco extraído con el que se construyó (su carpeta DATA), para el paso 'disco'.
    [string]$Disco,
    # Solo en la primera instalación en esa consola.
    [switch]$Semilla,
    # La biblioteca de C++ que exige el manifiesto. Viene con Visual Studio.
    [string]$VCLibs = "${env:ProgramFiles(x86)}\Microsoft SDKs\Windows Kits\10\ExtensionSDKs\Microsoft.VCLibs\14.0\Appx\Retail\x64\Microsoft.VCLibs.x64.14.00.appx"
)
$ErrorActionPreference = 'Stop'

if ($Paso -in 'disco', 'todo' -and -not $Disco) { throw "el paso '$Paso' necesita -Disco <carpeta DATA del disco extraído>" }
$paquete = & (Join-Path $PSScriptRoot 'paquete.ps1')
$msix = Join-Path $Build "build\$($paquete.Nombre)_$($paquete.Version)_x64.msix"
$portal = Join-Path $PSScriptRoot 'xbox-portal.ps1'

function Portal { pwsh -NoProfile -File $portal @args }

function Instalar-Paquete([string]$ruta) {
    if (-not (Test-Path -LiteralPath $ruta)) { throw "no existe $ruta" }
    $dependencias = @()
    if (Test-Path -LiteralPath $VCLibs) { $dependencias = '-Dependencias', $VCLibs }
    else { Write-Warning "no encuentro ${VCLibs}: si la consola no tiene ya esa biblioteca, la instalación fallará" }
    $r = Portal instalar -Host_ $Host_ -Paquete $ruta @dependencias
    $r | Select-Object -Last 1
    # El portal informa del resultado DENTRO de la respuesta: hay que leerlo, no fiarse del POST.
    if (($r -join ' ') -notmatch '"Success"\s*:\s*true') { throw 'la instalación no terminó bien' }
}

function Paso-Instalar {
    if ($Semilla) {
        '== semilla (primera instalación en esta consola)'
        & (Join-Path $PSScriptRoot 'semilla.ps1') -Build $Build
        Instalar-Paquete (Join-Path $Build "semilla\$($paquete.Nombre)_0.1.0.0_x64-semilla.msix")
    }
    "== instalar $($paquete.Version)"
    Instalar-Paquete $msix
}

# Crea una carpeta dentro de LocalState y MIRA que esté: si la consola aún no ha creado LocalState, el
# portal contesta OK igual. En ese caso se abre el juego un momento, que es lo que hace que la cree.
function Asegurar-Carpeta([string]$nombre) {
    foreach ($i in 1..3) {
        Portal carpeta -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState' -Nombre $nombre | Out-Null
        if ((Portal listar -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState') -match "\b$nombre\b") { return }
        if ($i -eq 3) { throw 'la consola no crea la carpeta de datos del juego: ábrelo una vez con el mando y repite este paso' }
        '   la consola todavía no ha creado la carpeta de datos del juego: se abre un momento y se cierra'
        Portal lanzar -Host_ $Host_ -Pfn $paquete.Pfn -AppId $paquete.AppId | Out-Null
        Start-Sleep -Seconds 10
        Portal parar -Host_ $Host_ -Pfn $paquete.Pfn -AppId $paquete.AppId | Out-Null
        Start-Sleep -Seconds 3
        # Sin disco, el juego se cierra solo y deja un volcado de memoria de 152 MB: no sirve de nada.
        & (Join-Path $PSScriptRoot 'xbox-vaciar-carpeta.ps1') -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState\WiiCompiled\Logs' -Ejecutar | Out-Null
    }
}

function Paso-Config([switch]$Respetar) {
    '== Config.toml a \LocalState\WiiCompiled'
    Asegurar-Carpeta 'WiiCompiled'
    $hay = (Portal listar -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState\WiiCompiled') -match '\bConfig\.toml\b'
    if ($hay -and $Respetar) { '   ya hay uno en la consola: se queda como está'; return }
    # El portal no sobrescribe: subir uno que ya existe crea Config_0.toml, y el juego no lo lee.
    if ($hay) { Portal borrar -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState\WiiCompiled' -Nombre 'Config.toml' | Out-Null }
    $r = Portal subir -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState\WiiCompiled' `
        -Archivo (Join-Path (Split-Path $PSScriptRoot -Parent) 'package\Config.toml')
    if (($r -join ' ') -notmatch '->\s*OK') { throw "el portal no aceptó el Config.toml: $r" }
    '   listo'
}

function Paso-Disco {
    '== disco extraído a \LocalState\GameAssets\DATA'
    Asegurar-Carpeta 'GameAssets'
    Portal carpeta -Host_ $Host_ -Pfn $paquete.Pfn -Ruta '\LocalState\GameAssets' -Nombre 'DATA' | Out-Null
    pwsh -NoProfile -File (Join-Path $PSScriptRoot 'subir_disco.ps1') -Host_ $Host_ -Pfn $paquete.Pfn -Origen $Disco
    if ($LASTEXITCODE) { throw 'el disco no quedó completo: mira arriba qué falta' }
}

function Paso-Lanzar {
    '== lanzar'
    foreach ($i in 1..3) {
        $r = (Portal lanzar -Host_ $Host_ -Pfn $paquete.Pfn -AppId $paquete.AppId) -join ' '
        if ($r -match '->\s*OK') { "   lanzado (intento $i)"; break }
        if ($i -eq 3) { throw "no se pudo lanzar: $r" }
        "   intento $i rechazado, se reintenta"
        Start-Sleep -Seconds 2
    }
    $capturas = Join-Path $Build 'capturas'
    New-Item -ItemType Directory -Force -Path $capturas | Out-Null
    '   esperando 40 s para la captura'
    Start-Sleep -Seconds 40
    $salida = Join-Path $capturas ('despliegue-{0}.png' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    # La captura vuelve vacía mientras la pantalla está en transición: se reintenta.
    foreach ($i in 1..3) {
        Portal captura -Host_ $Host_ -Salida $salida | Select-Object -Last 1
        if ((Test-Path -LiteralPath $salida) -and (Get-Item -LiteralPath $salida).Length) { return }
        "   captura vacía (intento $i)"
        Start-Sleep -Seconds 5
    }
}

switch ($Paso) {
    'instalar' { Paso-Instalar }
    'config' { Paso-Config }
    'disco' { Paso-Disco }
    'lanzar' { Paso-Lanzar }
    'todo' { Paso-Instalar; Paso-Config -Respetar; Paso-Disco; Paso-Lanzar }
}
