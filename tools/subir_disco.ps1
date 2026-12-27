<#
.SYNOPSIS
  Sube el disco extraido de Brawl al LocalState de la Xbox, en ZIP y por lotes de tamano acotado.

.DESCRIPTION
  Son 6,70 GB en 5.319 archivos: de uno en uno seria una peticion por archivo. El portal acepta un
  ZIP y lo extrae en la consola (extract=true), asi que se agrupa.

  ⚠⚠ **El portal no extrae los ZIP grandes**: contesta InternalServerError, sin explicacion, y no deja
  nada en la consola. El tamano a partir del cual falla CAMBIA: un dia entraron los de 117 y 122 MB y no
  el de 150; otro dia entraron todos hasta 360 MB y no el de 400. Por eso aqui los lotes se cortan por
  tamano (-LoteMB, 100 por defecto) y al final se verifica, archivo por archivo, lo que hay de verdad
  en la consola.

  **Se puede repetir.** Antes de enviar mira que hay ya en la consola y solo manda lo que falta: si la
  subida se corta, basta con dar otra vez la misma orden.

  Los ZIP se hacen SIN comprimir: los datos del juego ya vienen comprimidos (.pac, .brres, .thp),
  asi que comprimir no baja el tamano y si cuesta CPU.

  Lo normal es no llamarlo a mano: lo hace `desplegar.ps1 -Paso disco`.

.EXAMPLE
  tools\subir_disco.ps1 -Host_ 192.168.0.10 -Origen D:\brawl\Disc\DATA                      # todo
  tools\subir_disco.ps1 -Host_ 192.168.0.10 -Origen D:\brawl\Disc\DATA -Solo 'files\sound'  # una carpeta
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Host_,
    # La carpeta DATA del disco extraido.
    [Parameter(Mandatory = $true)][string]$Origen,
    # El nombre completo del paquete. Lleva la VERSION dentro: con una que no este instalada, el portal
    # responde InternalServerError a todo. Por defecto, la del manifiesto (tools\paquete.ps1).
    [string]$Pfn,
    [string]$Trabajo = (Join-Path $env:TEMP 'brawl-subida'),
    [string]$Destino = '\LocalState\GameAssets\DATA',
    [int]$LoteMB = 100,
    [string[]]$Solo,
    # Archivo de texto con una ruta completa por linea: sube EXACTAMENTE esas y nada mas.
    # Es lo que produce auditar_disco.ps1 cuando una subida se queda corta.
    [string]$Lista,
    # Salta la comprobacion final contra el origen. No usar salvo para una prueba rapida.
    [switch]$SinVerificar
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not $Pfn) { $Pfn = (& (Join-Path $PSScriptRoot 'paquete.ps1')).Pfn }
$Origen = (Resolve-Path -LiteralPath $Origen).Path.TrimEnd('\')
$portal = Join-Path $PSScriptRoot 'xbox-portal.ps1'
$limite = $LoteMB * 1MB

# Que archivos entran
if ($Lista) {
    if (-not (Test-Path -LiteralPath $Lista)) { throw "no existe la lista: $Lista" }
    $archivos = Get-Content -LiteralPath $Lista | Where-Object { $_.Trim() } | ForEach-Object {
        $p = $_.Trim()
        if (-not (Test-Path -LiteralPath $p)) { Write-Warning "no existe: $p"; return }
        Get-Item -LiteralPath $p
    }
} else {
    $raices = if ($Solo) { $Solo } else { @('sys', 'files') }
    $archivos = foreach ($r in $raices) {
        $ruta = Join-Path $Origen $r
        if (-not (Test-Path -LiteralPath $ruta)) { Write-Warning "no existe: $ruta"; continue }
        $item = Get-Item -LiteralPath $ruta
        if ($item.PSIsContainer) { Get-ChildItem -LiteralPath $ruta -Recurse -File } else { $item }
    }
}
$archivos = @($archivos)

New-Item -ItemType Directory -Force -Path $Trabajo | Out-Null
$auditor = Join-Path $PSScriptRoot 'auditar_disco.ps1'

# ⚠ Al extraer un ZIP, el portal NO sobrescribe: si un archivo ya está, deja al lado `nombre_0.ext`. (Los
# que se suben sueltos sí sustituyen al viejo.) Eso ocupa el doble y cambia la clave con la que el juego
# elige la partida (ver auditar_disco.ps1), así que primero se mira qué hay y solo va lo que falta.
if (-not $Lista) {
    $pendientes = Join-Path $Trabajo ('pendientes-{0}.txt' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $previo = pwsh -NoProfile -File $auditor -Host_ $Host_ -Pfn $Pfn -Origen $Origen -Destino $Destino -Reparar -Informe $pendientes
    if ($LASTEXITCODE -and -not (Test-Path -LiteralPath $pendientes)) { throw "no se pudo mirar que hay en la consola: $previo" }
    $previo | Where-Object { $_ -like 'quitad*' }
    $faltan = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if (Test-Path -LiteralPath $pendientes) { Get-Content -LiteralPath $pendientes | ForEach-Object { [void]$faltan.Add($_) } }
    $todos = $archivos.Count
    $archivos = @($archivos | Where-Object { $faltan.Contains($_.FullName) })
    if ($archivos.Count -lt $todos) { "{0:N0} archivos ya estan en la consola y no se vuelven a subir" -f ($todos - $archivos.Count) }
}
"{0:N0} archivos, {1:N2} GB, lotes de hasta {2} MB" -f $archivos.Count,
    (($archivos | Measure-Object -Property Length -Sum).Sum / 1GB), $LoteMB

$lote = [System.Collections.Generic.List[object]]::new()
$peso = 0L
$n = 0
$subidos = 0

function Enviar-Lote($items, $indice) {
    if ($items.Count -eq 0) { return 0 }
    $zip = Join-Path $Trabajo ("lote{0:d3}.zip" -f $indice)
    if (Test-Path $zip) { Remove-Item -LiteralPath $zip -Force }
    $a = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
    try {
        foreach ($f in $items) {
            $entrada = $f.FullName.Substring($Origen.Length + 1).Replace('\', '/')
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $a, $f.FullName, $entrada, [System.IO.Compression.CompressionLevel]::NoCompression)
        }
    } finally { $a.Dispose() }
    $mb = (Get-Item -LiteralPath $zip).Length / 1MB
    $t = Get-Date
    # ⚠ La respuesta del portal se MIRA: con el almacenamiento lleno, cada lote contesta
    # «InternalServerError … There is not enough space on the disk», y sin mirarla el fallo solo
    # aparece despues, con el juego muriendo al pedir un archivo que no esta.
    $respuesta = pwsh -NoProfile -File $portal subir -Host_ $Host_ -Pfn $Pfn -Ruta $Destino -Archivo $zip -Extraer 2>&1
    if ($respuesta -notmatch '->\s*OK') {
        Write-Host ("lote {0:d3}  FALLO: {1}" -f $indice, (($respuesta | Select-Object -Last 1) -replace '\s+', ' '))
        Remove-Item -LiteralPath $zip -Force
        throw "el portal rechazo el lote $indice; se para aqui para no dejar el disco a medias"
    }
    # Write-Host y no la salida normal: lo que una funcion escribe a la salida se DEVUELVE, y
    # entonces el contador de arriba recibe un array en vez de un numero.
    Write-Host ("lote {0:d3}  {1,5:N0} archivos  {2,7:N1} MB  {3,5:N1} s" -f $indice, $items.Count, $mb, ((Get-Date) - $t).TotalSeconds)
    Remove-Item -LiteralPath $zip -Force
    return $items.Count
}

# ⚠ El portal tiene DOS topes distintos, y conviene no confundirlos:
#   - el espacio libre del almacenamiento de desarrollo (30 GB fijos para todos los ports);
#   - y un tope de tamano para el ZIP que extrae, que no es siempre el mismo (esta arriba, en la ayuda).
# Un archivo que ya pase del lote no cabe en ningun ZIP, asi que se sube TAL CUAL (sin
# -Extraer) a su carpeta: el tope es de la extraccion, no de la subida. Entre ellos esta el video
# de apertura, movie\OPMovie.thp (140 MB): sin el, el juego ni arranca.
$grandes = @($archivos | Where-Object { $_.Length -gt $limite })
$archivos = @($archivos | Where-Object { $_.Length -le $limite })
if ($grandes.Count) {
    "{0} archivo(s) pasan del lote y van sueltos, sin extraer" -f $grandes.Count
}

foreach ($f in $archivos) {
    if ($peso + $f.Length -gt $limite -and $lote.Count -gt 0) {
        $subidos += Enviar-Lote $lote (++$n)
        $lote.Clear(); $peso = 0
    }
    $lote.Add($f); $peso += $f.Length
}
if ($lote.Count) { $subidos += Enviar-Lote $lote (++$n) }

# ⚠ Al extraer un lote, la consola crea sus carpetas; al subir un archivo suelto, NO: si la suya no
# existe todavia, el portal contesta «cannot find the path specified». Se crean antes, nivel a nivel.
$creadas = @{ '\LocalState' = $true }
function Crear-Carpeta([string]$ruta) {
    if ($creadas[$ruta]) { return }
    $padre = Split-Path $ruta -Parent
    Crear-Carpeta $padre
    pwsh -NoProfile -File $portal carpeta -Host_ $Host_ -Pfn $Pfn -Ruta $padre -Nombre (Split-Path $ruta -Leaf) 2>&1 | Out-Null
    $creadas[$ruta] = $true
}

foreach ($f in $grandes) {
    $rel = $f.FullName.Substring($Origen.Length + 1)
    $carpeta = ($Destino + '\' + (Split-Path $rel -Parent)).TrimEnd('\')
    Crear-Carpeta $carpeta
    $t = Get-Date
    $r = pwsh -NoProfile -File $portal subir -Host_ $Host_ -Pfn $Pfn -Ruta $carpeta -Archivo $f.FullName 2>&1
    if ($r -notmatch '->\s*OK') {
        Write-Host ("suelto   {0,-24} FALLO: {1}" -f $f.Name, (($r | Select-Object -Last 1) -replace '\s+', ' '))
        throw "el portal rechazo $($f.Name)"
    }
    Write-Host ("suelto   {0,-24} {1,7:N1} MB  {2,5:N1} s" -f $f.Name, ($f.Length / 1MB), ((Get-Date) - $t).TotalSeconds)
    $subidos++
}

"TOTAL enviado: $subidos archivos en $n lotes"

# ⚠ ESTO NO ES ADORNO. Una subida cortada por falta de espacio dejo fuera 223 de los 314 `.brstm`:
# el juego se instalo, arranco y se jugo **sin musica de fondo**, y nada lo decia. El portal responde
# OK a lo que entra y el guion no puede saber lo que no envio: la unica prueba es volver a mirar.
if (-not $SinVerificar) {
    "`n== verificando contra el origen"
    pwsh -NoProfile -File $auditor -Host_ $Host_ -Pfn $Pfn -Origen $Origen -Destino $Destino
    if ($LASTEXITCODE -ne 0) {
        Write-Warning ("El disco NO quedo completo. Si fue por espacio, libera sitio y repite la " +
                       "misma orden: solo sube lo que falte. Para hacer hueco sin perder partidas: " +
                       "tools\xbox-vaciar-carpeta.ps1 (la carpeta \LocalState\WiiCompiled\Logs " +
                       "del propio port llega a tener cientos de MB de volcados).")
        exit 1
    }
}
