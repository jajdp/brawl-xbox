<#
.SYNOPSIS
  Arma y firma la SEMILLA del paquete: la misma identidad en la versión 0.1.0.0, con el manifiesto y
  los mosaicos de verdad y un ejecutable que no hace nada.

.DESCRIPTION
  La primera instalación de una familia nueva en una consola va a D:\DevelopmentFiles, que tiene 5 GB
  y suele estar casi llena, y falla con «There is not enough space on the disk» (-2147024784). Las
  actualizaciones de una familia YA registrada van a otro sitio. Por eso: primero la semilla, que
  ocupa muy poco, y el paquete completo encima, como actualización.

  La deja en <Build>\semilla\. Con `desplegar.ps1 -Semilla` se hace y se instala sola.

.EXAMPLE
  tools\semilla.ps1 -Build D:\brawl-uwp
#>
[CmdletBinding()]
param(
    # La misma carpeta de trabajo que se le da a compilar.ps1.
    [Parameter(Mandatory = $true)][string]$Build,
    [string]$Version = '0.1.0.0'
)
$ErrorActionPreference = 'Stop'

foreach ($v in 'BRAWL_LLVM_MINGW', 'BRAWL_UWP_DEP') {
    if (-not [Environment]::GetEnvironmentVariable($v)) { throw "falta la variable de entorno $v (docs\INSTALL.md, §4)" }
}
$clang = Join-Path $env:BRAWL_LLVM_MINGW 'bin\clang.exe'
$lld = Join-Path $env:BRAWL_LLVM_MINGW 'bin\ld.lld.exe'
$repo = Split-Path $PSScriptRoot -Parent
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty DirectoryName
if (-not $sdk) { throw 'no encuentro makeappx.exe: falta el SDK de Windows' }

$trabajo = Join-Path $Build 'semilla'
$contenido = Join-Path $trabajo 'contenido'
if (Test-Path -LiteralPath $contenido) { Remove-Item -LiteralPath $contenido -Recurse -Force }
New-Item -ItemType Directory -Force -Path $contenido | Out-Null

# 1. El ejecutable mínimo, con el ABI de MSVC y marcado como AppContainer.
$obj = Join-Path $trabajo 'semilla.obj'
$exe = Join-Path $contenido 'SuperSmashBrosBrawl.exe'
$ordenes = @(
    "call `"$(Join-Path $PSScriptRoot 'entorno.cmd')`"",
    "`"$clang`" --target=x86_64-pc-windows-msvc -fms-runtime-lib=dll -DWINAPI_FAMILY=WINAPI_FAMILY_APP -c `"$(Join-Path $repo 'src\semilla.cpp')`" -o `"$obj`"",
    "`"$lld`" -flavor link /nologo /machine:x64 /subsystem:windows,10.0 /appcontainer /dynamicbase /nxcompat /out:`"$exe`" `"$obj`" WindowsApp.lib msvcrt.lib vcruntime.lib ucrt.lib"
) -join ' && '
cmd /c $ordenes
if ($LASTEXITCODE -or -not (Test-Path -LiteralPath $exe)) { throw 'no se enlazó el ejecutable de la semilla' }

# 2. El manifiesto de verdad, con la versión de la semilla, y los mosaicos.
$paquete = & (Join-Path $PSScriptRoot 'paquete.ps1') -Version $Version -Manifiesto (Join-Path $contenido 'AppxManifest.xml')
New-Item -ItemType Directory -Force -Path (Join-Path $contenido 'Assets') | Out-Null
$mosaicos = @(Get-ChildItem -LiteralPath (Join-Path $repo 'package\Assets') -Filter '*.png')
if ($mosaicos.Count -eq 0) { throw 'package\Assets está vacía: pon antes los mosaicos (docs\ASSETS.md)' }
$mosaicos | Copy-Item -Destination (Join-Path $contenido 'Assets')

# 3. libuwp, que es lo único que necesita al lado: el manifiesto declara EntryPoint="uwp.App", que
#    vive ahí.
Copy-Item -LiteralPath (Join-Path $env:BRAWL_UWP_DEP 'x64\bin\libuwp.dll') -Destination $contenido

# 4. Empaquetar y firmar.
$msix = Join-Path $trabajo "$($paquete.Nombre)_${Version}_x64-semilla.msix"
$r = & (Join-Path $sdk 'makeappx.exe') pack /o /d $contenido /p $msix
if ($LASTEXITCODE) { $r; throw 'makeappx falló (semilla)' }
$r = & (Join-Path $sdk 'signtool.exe') sign /fd SHA256 /sha1 ($env:BRAWL_CERT_THUMBPRINT -replace '\s', '') /s My $msix
if ($LASTEXITCODE) { $r; throw 'signtool falló (semilla)' }
"semilla lista: $msix ({0:N0} B)" -f (Get-Item -LiteralPath $msix).Length
