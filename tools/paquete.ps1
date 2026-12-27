<#
.SYNOPSIS
  Dice cómo se llama el paquete que se está haciendo: versión, familia y nombre completo.

.DESCRIPTION
  Todo sale de dos sitios, para que no haya números ni nombres repetidos por los guiones:

    - la versión, de package\Package.appxmanifest;
    - el editor (Publisher), del certificado de BRAWL_CERT_THUMBPRINT. Windows exige que los dos
      sean idénticos, así que el manifiesto que viaja en el paquete se escribe con ese nombre y no
      hay que editarlo a mano.

  El final del nombre de la familia (13 letras) lo calcula Windows a partir del editor: SHA-256 de
  su texto en UTF-16, los 8 primeros bytes, en base 32 de Crockford. Aquí se calcula igual.

  Lo usan los demás guiones. Suelto sirve para ver los datos:

.EXAMPLE
  tools\paquete.ps1
  tools\paquete.ps1 -Version 0.1.0.0 -Manifiesto D:\brawl-uwp\AppxManifest.xml
#>
[CmdletBinding()]
param(
    # Otra versión que la del manifiesto (la semilla usa la 0.1.0.0).
    [string]$Version,
    # Si se da, escribe ahí el manifiesto definitivo, con el editor y la versión puestos.
    [string]$Manifiesto,
    # Para llamarlo desde Python.
    [switch]$Json
)
$ErrorActionPreference = 'Stop'

$plantilla = Join-Path (Split-Path $PSScriptRoot -Parent) 'package\Package.appxmanifest'
$texto = [IO.File]::ReadAllText($plantilla)
$identidad = [regex]::Match($texto, '<Identity\b[^>]*>').Value
$nombre = [regex]::Match($identidad, '\bName="([^"]+)"').Groups[1].Value
if (-not $Version) { $Version = [regex]::Match($identidad, '\bVersion="([^"]+)"').Groups[1].Value }

$huella = ($env:BRAWL_CERT_THUMBPRINT -replace '\s', '')
if (-not $huella) { throw 'falta BRAWL_CERT_THUMBPRINT: la huella SHA-1 de tu certificado de firma (docs\INSTALL.md, §3)' }
$certificado = Get-Item -LiteralPath "Cert:\CurrentUser\My\$huella" -ErrorAction SilentlyContinue
if (-not $certificado) { throw "no hay ningún certificado con la huella $huella en Cert:\CurrentUser\My" }
$editor = $certificado.Subject

$bytes = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::Unicode.GetBytes($editor))
$bits = (-join ($bytes[0..7] | ForEach-Object { [Convert]::ToString($_, 2).PadLeft(8, '0') })) + '0'
$sufijo = -join (0..12 | ForEach-Object { '0123456789abcdefghjkmnpqrstvwxyz'[[Convert]::ToInt32($bits.Substring($_ * 5, 5), 2)] })

if ($Manifiesto) {
    $seguro = [Security.SecurityElement]::Escape($editor)
    $visible = [Security.SecurityElement]::Escape(($editor -replace '^CN=([^,]+).*$', '$1'))
    $nueva = $identidad -replace '\bPublisher="[^"]*"', "Publisher=`"$seguro`"" -replace '\bVersion="[^"]*"', "Version=`"$Version`""
    $final = $texto.Replace($identidad, $nueva) -replace '<PublisherDisplayName>[^<]*<', "<PublisherDisplayName>$visible<"
    New-Item -ItemType Directory -Force -Path (Split-Path $Manifiesto -Parent) | Out-Null
    [IO.File]::WriteAllText($Manifiesto, $final)
}

$datos = [pscustomobject]@{
    Nombre  = $nombre
    Version = $Version
    Editor  = $editor
    Familia = "${nombre}_$sufijo"
    Pfn     = "${nombre}_${Version}_x64__$sufijo"
    AppId   = "${nombre}_$sufijo!App"
}
if ($Json) { $datos | ConvertTo-Json -Compress } else { $datos }
