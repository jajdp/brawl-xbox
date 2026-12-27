<#
.SYNOPSIS
  Compara el disco extraido del PC con lo que hay DE VERDAD en el LocalState de la Xbox.

.DESCRIPTION
  Por que existe: una subida que se queda a medias no da la cara. Si el almacenamiento de desarrollo
  se llena, faltan archivos y el juego arranca igual; por ejemplo, sin musica de fondo (de los 314
  `.brstm` de `files\sound\strm` habian llegado 91, y nada lo decia).

  Esta herramienta recorre las dos partes y dice, carpeta por carpeta, cuantos archivos y cuantos
  MB faltan. Escribe la lista de rutas que faltan en un .txt que `subir_disco.ps1 -Lista` come
  directamente, asi que reparar es: auditar -> subir -> auditar.

  Usa el API JSON del portal (`/api/filesystem/apps/files`), no el listado en tabla: parsear la
  tabla de texto da falsos positivos con los nombres largos.

  ⚠ Tres cosas que conviene saber:
    - **Al extraer un ZIP, el portal no sobrescribe.** Si trae un archivo que ya existe, crea
      `nombre_0.ext`, `nombre_1.ext`… Aqui se cuentan como copias repetidas.
    - **El juego elige la partida por el contenido de esta carpeta.** Saca una clave de los nombres y
      los tamanos de todos los archivos (`GameSaveKey`, en el `nand_path.h` de WiiCompiled): si falta
      uno, o si hay copias repetidas, la clave es otra y empieza una partida nueva. La de antes no se
      pierde; vuelve cuando la carpeta queda como estaba.
    - El ZIP que extrae tiene un tope de tamano, aparte del espacio libre. Ver subir_disco.ps1.

.PARAMETER Excluir
  Patrones que NO se comprueban. Por defecto, ninguno. Los dos `dummy*.dat` (381 MB) son relleno y el
  juego no los abre, pero cuentan para la clave de la partida: por eso se suben y se comprueban.

.PARAMETER Reparar
  Borra de la consola las copias repetidas y los archivos que tengan otro tamano, para que
  subir_disco.ps1 pueda poner los buenos. No toca nada mas.

.EXAMPLE
  tools\auditar_disco.ps1 -Host_ 192.168.0.10 -Origen D:\brawl\Disc\DATA
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Host_,
    [int]$Puerto = 11443,
    # La carpeta DATA del disco extraido.
    [Parameter(Mandatory = $true)][string]$Origen,
    # El nombre completo del paquete instalado. Por defecto, el del manifiesto (tools\paquete.ps1).
    [string]$Pfn,
    [string]$Destino = '\LocalState\GameAssets\DATA',
    [string[]]$Excluir = @(),
    [string]$Informe,
    [switch]$Reparar
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

if (-not $Pfn) { $Pfn = (& (Join-Path $PSScriptRoot 'paquete.ps1')).Pfn }
$Origen = (Resolve-Path -LiteralPath $Origen).Path.TrimEnd('\')
$credenciales = "$env:LOCALAPPDATA\xbox-devportal\credenciales.txt"
if (-not (Test-Path -LiteralPath $credenciales)) { throw "falta $credenciales, con una línea «usuario:contraseña» (docs\INSTALL.md, §2)" }
$base = "https://${Host_}:$Puerto"
$auth = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(
    (Get-Content -LiteralPath $credenciales -Raw).Trim()))
$h = [System.Net.Http.HttpClientHandler]::new()
$h.ServerCertificateCustomValidationCallback = [System.Net.Http.HttpClientHandler]::DangerousAcceptAnyServerCertificateValidator
$h.UseCookies = $false
$cliente = [System.Net.Http.HttpClient]::new($h)
$cliente.Timeout = [TimeSpan]::FromMinutes(10)
$cliente.DefaultRequestHeaders.Add('Authorization', $auth)
# Para borrar, el portal pide el token que el mismo entrega en cualquier respuesta.
$r = $cliente.GetAsync("$base/api/app/packagemanager/packages").Result
if (-not $r) { throw "la consola $Host_ no contesta" }
$token = [regex]::Match(($r.Headers.GetValues('Set-Cookie') -join ','), 'CSRF-Token=([^;,\s]+)').Groups[1].Value
$cliente.DefaultRequestHeaders.Add('X-CSRF-Token', $token)
$cliente.DefaultRequestHeaders.Add('Cookie', "CSRF-Token=$token")

function Contenido([string]$ruta) {
    $url = "$base/api/filesystem/apps/files?knownfolderid=LocalAppData" +
           "&packagefullname=$Pfn&path=$([Uri]::EscapeDataString($ruta))"
    $r = $cliente.GetAsync($url).Result
    # Sin respuesta no se sabe que hay: tomarlo por «vacio» haria subirlo todo otra vez.
    if (-not $r) { throw "la consola $Host_ dejo de contestar" }
    if (-not $r.IsSuccessStatusCode) { return @() }     # la carpeta no existe todavia
    return @(($r.Content.ReadAsStringAsync().Result | ConvertFrom-Json).Items)
}

function Borrar([string]$ruta, [string]$nombre) {
    $url = "$base/api/filesystem/apps/file?knownfolderid=LocalAppData&packagefullname=$Pfn" +
           "&path=$([Uri]::EscapeDataString($ruta))&filename=$([Uri]::EscapeDataString($nombre))"
    $r = $cliente.SendAsync([System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Delete, $url)).Result
    return [bool]($r -and $r.IsSuccessStatusCode)
}

$carpetas = @('') + (Get-ChildItem -LiteralPath $Origen -Recurse -Directory |
    ForEach-Object { $_.FullName.Substring($Origen.Length + 1) })
"{0} carpetas que revisar en {1}" -f $carpetas.Count, $Origen

$faltan = [System.Collections.Generic.List[object]]::new()
$resumen = [System.Collections.Generic.List[object]]::new()
$repetidos = [System.Collections.Generic.List[object]]::new()
$cambiados = [System.Collections.Generic.List[object]]::new()

foreach ($rel in $carpetas) {
    $local = if ($rel) { Join-Path $Origen $rel } else { $Origen }
    $aqui = @(Get-ChildItem -LiteralPath $local -File | Where-Object {
        $nombre = $_.Name
        -not ($Excluir | Where-Object { $nombre -like $_ })
    })
    if ($aqui.Count -eq 0) { continue }

    $remoto = if ($rel) { $Destino + '\' + $rel } else { $Destino }
    $alla = @{}
    foreach ($i in (Contenido $remoto)) {
        if ($i.Type -eq 32) { $alla[$i.Name] = [long]$i.FileSize }
    }

    $suyos = @{}
    foreach ($f in $aqui) { $suyos[$f.Name] = $f.Length }
    foreach ($nombre in $alla.Keys) {
        $dato = [pscustomobject]@{ Ruta = $remoto; Nombre = $nombre; Tam = $alla[$nombre] }
        if ($suyos.ContainsKey($nombre)) {
            if ($suyos[$nombre] -ne $alla[$nombre]) { $cambiados.Add($dato) }
        } elseif ($nombre -match '^(.+)_\d+(\.[^.]*)?$' -and $suyos.ContainsKey($Matches[1] + $Matches[2])) {
            $repetidos.Add($dato)
        }
    }

    # Falta si no esta, o si esta con otro tamano (subida cortada a medias)
    $perdidos = @($aqui | Where-Object {
        -not $alla.ContainsKey($_.Name) -or $alla[$_.Name] -ne $_.Length
    })
    if ($perdidos.Count) {
        $resumen.Add([pscustomobject]@{
            Carpeta = if ($rel) { $rel } else { '(raiz)' }
            Hay     = $aqui.Count - $perdidos.Count
            Faltan  = $perdidos.Count
            MB      = [math]::Round((($perdidos | Measure-Object -Property Length -Sum).Sum / 1MB), 1)
        })
        foreach ($p in $perdidos) { $faltan.Add($p.FullName) }
    }
}

$mbRepetidos = ($repetidos | Measure-Object -Property Tam -Sum).Sum / 1MB
if ($Reparar) {
    $fallos = 0
    foreach ($x in @($repetidos) + @($cambiados)) { if (-not (Borrar $x.Ruta $x.Nombre)) { $fallos++ } }
    if ($repetidos.Count) { "quitadas {0:N0} copias repetidas, {1:N1} MB" -f $repetidos.Count, $mbRepetidos }
    if ($cambiados.Count) { "quitados {0:N0} archivos que tenian otro tamano" -f $cambiados.Count }
    if ($fallos) { throw "$fallos archivos no se pudieron borrar" }
} elseif ($repetidos.Count) {
    "`nSOBRAN {0:N0} copias repetidas, {1:N1} MB: ocupan sitio y cambian la clave de la partida." -f $repetidos.Count, $mbRepetidos
    "Para quitarlas:"
    "   tools\auditar_disco.ps1 -Host_ $Host_ -Origen `"$Origen`" -Reparar"
    if ($resumen.Count -eq 0) { exit 1 }
}

if ($resumen.Count -eq 0) {
    "`nDISCO COMPLETO: no falta nada$(if ($Excluir) { " (sin contar lo excluido: $($Excluir -join ', '))" })"
    exit 0
}

"`n=== carpetas incompletas ==="
$resumen | Sort-Object MB -Descending | Format-Table -AutoSize | Out-String -Width 160
$totalMb = ($resumen | Measure-Object -Property MB -Sum).Sum
"FALTAN {0} archivos, {1:N1} MB" -f $faltan.Count, $totalMb

if (-not $Informe) {
    $Informe = Join-Path $env:TEMP ("brawl-faltantes-{0}.txt" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
}
Set-Content -LiteralPath $Informe -Value $faltan -Encoding UTF8
"lista para reparar: $Informe"
"   tools\subir_disco.ps1 -Host_ $Host_ -Origen `"$Origen`" -Lista `"$Informe`""
exit 1
