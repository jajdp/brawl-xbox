# Compilarlo e instalarlo, paso a paso

*(English: [INSTALL.md](INSTALL.md))*

Esta guía parte de tu propio disco y termina con el juego funcionando en la consola. Se siguió desde
una carpeta vacía antes de publicarla, con las órdenes tal como están escritas aquí.

El port funciona en **una Xbox Series X** y en **una Xbox Series S**, las dos en modo desarrollador; lo
que se midió en cada una está en el [README](../README.es.md).

## 0. Dónde se escriben las órdenes

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde la carpeta
> de este repositorio.

Ese aviso se repite delante de cada bloque de órdenes, para que cada uno se entienda solo. Tres cosas que
conviene saber antes del primero:

- **Tiene que ser PowerShell 7**, que no viene con Windows. Si al escribir `pwsh` no aparece nada,
  instálalo con `winget install Microsoft.PowerShell` y vuelve a abrirlo. En el PowerShell que sí trae
  Windows (el del fondo azul) estos guiones fallan.
- **No uses una ventana de administrador.** Nada de esto la necesita, y **estropea** un paso: el
  certificado se crea para quien ejecuta la orden, así que desde una ventana de administrador acaba en
  otra cuenta y la firma falla sin decir por qué.
- **Para abrir la ventana ya en la carpeta que toca**, ve a esa carpeta en el Explorador de archivos,
  haz clic en la barra de direcciones, escribe `pwsh` y pulsa Enter.

Para saber si una orden funcionó, escribe `$?` justo después: `True` quiere decir que sí.

## 1. Antes, la versión de PC tiene que funcionar

Este repositorio porta **el resultado** de
[BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled), así que primero hay que
tenerlo compilado y funcionando en el PC, siguiendo *sus* instrucciones («Building from source», en su
README). Aquí se hizo con la **versión 0.5.3**. Si el juego no funciona en tu PC, tampoco lo hará en la
consola.

De esa compilación salen tres carpetas que aquí se usan: `wiicompiled\native-build`,
`wiicompiled\generated` y `toolchain`. **No las borres.**

Cuatro cosas que cuestan tiempo y que sus instrucciones no dicen:

- **Su extractor de discos solo acepta `.wbfs`** (`tools\extract_wbfs.py`). Un `.iso` hay que
  convertirlo antes.
- **El disco es el `RSBE01` revisión 1** (EE. UU.), y no basta con extraerlo: la traducción parte de un
  `main_translate.dol` que no es el `main.dol` del disco. Lo arma su `build_modules.py`.
- **El traductor no viene compilado.** Hace falta el [SDK de .NET](https://dotnet.microsoft.com/download)
  8 o posterior, y un parámetro más, porque una de sus bibliotecas tiene un aviso de seguridad y la
  compilación se detiene con `error NU1903`. Ese aviso habla de leer archivos de los que uno no se fía, y
  aquí solo lee los del propio proyecto.

  > **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
  > **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde la
  > carpeta de BrawlRecompiled.

  ```powershell
  dotnet build wiicompiled\translator\Translator.sln -c Release -p:NuGetAudit=false
  ```

- **Pide 16 GB de memoria**, y este port compila la misma cantidad de código.

## 2. Las credenciales del Device Portal

Los guiones hablan con la consola por su Device Portal, que pide un usuario y una contraseña. Se ponen en
la consola, en **Dev Home**: en la pestaña *Home*, dentro de *Remote Access*, abre **Remote Access
Settings**, marca **Enable Xbox Device Portal** y, en *Authentication*, elige **Set username and
password**. De vuelta en la pestaña *Home*, *Remote Access* enseña una dirección como
`https://192.168.0.10:11443`: lo del medio es la **dirección IP** de tu consola, que hará falta después.

Los guiones las leen de un archivo que está **fuera de este repositorio**, con una sola línea,
`usuario:contraseña`:

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde cualquier
> carpeta.

```powershell
New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\xbox-devportal" | Out-Null
Set-Content "$env:LOCALAPPDATA\xbox-devportal\credenciales.txt" 'tuusuario:tucontraseña' -NoNewline
```

⚠ **No las pongas nunca en un guion, ni en un commit, ni en una issue.** Son la llave de tu consola
desde tu red.

## 3. Tu certificado de firma

Un paquete tiene que ir firmado. El certificado es tuyo, se hace una vez y vale cinco años:

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde cualquier
> carpeta.

```powershell
$c = New-SelfSignedCertificate -Type Custom -Subject 'CN=TuNombre' -KeyUsage DigitalSignature `
  -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddYears(5) `
  -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
$c.Thumbprint
```

(La comilla invertida al final de una línea quiere decir que la orden sigue en la siguiente.)

Enseña **la huella**, cuarenta letras y números. Apúntala: va en el paso siguiente. No hay que tocar el
manifiesto: los guiones ponen tu nombre en él, que es lo que exige Windows para aceptar la firma. Tampoco
hay que instalar el certificado en la consola: en modo desarrollador no lo pide.

⚠ **Firma siempre con el mismo.** La consola distingue una aplicación de otra por el nombre del paquete
y por quién lo firma: con otro certificado sería una aplicación distinta, sin tus partidas.

## 4. Las bibliotecas y las carpetas

La consola necesita sus propias versiones de las bibliotecas de gráficos y de mando. Ya están hechas, en
[`worleydl/uwp-dep`](https://github.com/worleydl/uwp-dep), rama **`dawn-dev`** (aquí se usó el commit
`efa294f`):

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde cualquier
> carpeta.

```powershell
git clone --branch dawn-dev --depth 1 https://github.com/worleydl/uwp-dep.git D:\uwp-dep
```

Y los guiones tienen que saber dónde está cada cosa. Cambia las rutas por las tuyas, y la última línea por
la huella de tu certificado:

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde la carpeta
> de este repositorio.

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
$env:BRAWL_WIICOMPILED     = 'D:\brawl\wiicompiled'            # dentro de BrawlRecompiled
$env:BRAWL_LLVM_MINGW      = 'D:\brawl\toolchain\llvm-mingw'   # dentro de BrawlRecompiled
$env:BRAWL_UWP_DEP         = 'D:\uwp-dep'                      # la que acabas de bajar
$env:BRAWL_CERT_THUMBPRINT = 'la huella de tu certificado'
```

⚠ **Esto dura lo que dure abierta la ventana.** Haz el resto en la misma; si la cierras, repite este
bloque en la nueva. La primera línea deja que esa ventana, y solo esa, ejecute los guiones.

Para comprobarlo, esto dice cómo se va a llamar tu paquete:

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** que el bloque anterior, en la carpeta de
> este repositorio.

```powershell
tools\paquete.ps1
```

## 5. Los mosaicos

El paquete no se arma sin sus trece imágenes, y aquí no están: las de verdad se hicieron con arte del
juego, que es de Nintendo. Pon las tuyas en `package\Assets\`: los nombres, las medidas y un guion que saca
las trece de cuatro, en [`ASSETS.es.md`](ASSETS.es.md).

## 6. Compilar

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
tools\compilar.ps1 todo -Wiicompiled $env:BRAWL_WIICOMPILED -Build D:\brawl-uwp
```

Copia el árbol, lo parchea, compila 1.253 archivos, los enlaza y deja el paquete firmado en
`D:\brawl-uwp\build\`. En un PC de 12 núcleos llevó menos de 4 minutos y gastó 6 GB de memoria como mucho;
si el tuyo se queda corto, `-Jobs 8` compila de ocho en ocho. Tu carpeta de BrawlRecompiled no se modifica.

Si algo falla a medias, no hay que empezar de cero. Cada paso se puede repetir solo, poniendo su nombre en
vez de `todo`:

| Paso | Qué hace |
|---|---|
| `overlay` | Copia `runtime\`, `aurora-main\` y `projects\` a `D:\brawl-uwp\port` |
| `parchar` | Aplica los parches a esa copia. Se puede pasar dos veces: lo que ya está no lo toca |
| `compdb` | Saca la lista de órdenes del compilador de la compilación de PC |
| `compilar` | Compila, contra las bibliotecas *store* de Windows |
| `enlazar` | Enlaza un único `SuperSmashBrosBrawl.exe` de unos 177 MB: al contrario que en el PC, el juego va dentro |
| `empaquetar` | Arma y firma el `.msix` |

Si un archivo no compila, el motivo está en `D:\brawl-uwp\obj\informe.json`.

## 7. Instalar en la consola

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
tools\desplegar.ps1 -Paso instalar -Host_ 192.168.0.10 -Build D:\brawl-uwp -Semilla
```

`192.168.0.10` es la dirección IP de tu consola, la del paso 2.

**`-Semilla` es solo para la primera vez en cada consola.** El primer paquete de una aplicación nueva va a
una zona de 5 GB que suele estar llena, y la consola contesta «There is not enough space on the disk»
aunque parezca vacía. La semilla es un paquete diminuto con el mismo nombre: entra primero, y el bueno
entra después **como actualización**, que se guarda en otro sitio. A partir de ahí, quita `-Semilla`.

**Para instalar una versión nueva**, sube el `Version` de `package\Package.appxmanifest` antes de armarla:
la consola rechaza un paquete distinto con el mismo número. Tus partidas se conservan.

## 8. Subir el disco

El juego lee sus datos del almacenamiento de la consola, no de dentro del paquete: son 6,7 GB que se suben
una vez y se quedan ahí cuando actualizas.

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
tools\desplegar.ps1 -Paso disco -Host_ 192.168.0.10 -Build D:\brawl-uwp -Disco D:\brawl\Disc\DATA
```

`D:\brawl\Disc\DATA` es el disco que extrajiste para BrawlRecompiled: la carpeta que tiene dentro `sys` y
`files`. La primera vez puede que el juego se abra en la consola unos segundos y se cierre: es lo que hace
que la consola cree su carpeta de datos.

**Al terminar se comprueba sola**, archivo por archivo, y tiene que acabar con `DISCO COMPLETO`. No te lo
saltes: si faltan los de la música, el juego arranca y se juega igual, en silencio, y nada lo avisa.

**Si la subida se corta, o si faltan archivos, da otra vez la misma orden**: solo manda lo que no está. ⚠
No subas el disco encima de sí mismo por otro medio. Al extraer un ZIP, la consola no sobrescribe: deja
una segunda copia de cada archivo, y el juego, que elige tu partida por el contenido de esa carpeta,
empezaría con una vacía (sección 7 de [`HOW-IT-WORKS.es.md`](HOW-IT-WORKS.es.md)).

Si la consola contesta que no hay espacio, no se refiere al de los juegos: **las aplicaciones en modo
desarrollador comparten una partición fija de 30 GB**. El guion de abajo hace sitio sin perder partidas.
Sin `-Ejecutar` solo dice cuánto hay; lo primero que conviene mirar son los registros del propio port, que
aquí llegaron a 480 MB:

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
tools\xbox-vaciar-carpeta.ps1 -Host_ 192.168.0.10 -Ruta '\LocalState\WiiCompiled\Logs'
```

## 9. Ajustes y arranque

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
tools\desplegar.ps1 -Paso config -Host_ 192.168.0.10 -Build D:\brawl-uwp
tools\desplegar.ps1 -Paso lanzar -Host_ 192.168.0.10 -Build D:\brawl-uwp
```

La primera sube `package\Config.toml`, con los ajustes: la resolución (1080p), los botones y dónde está el
disco. ⚠ **Sin ese archivo, el juego se cierra en la pantalla de carga sin decir por qué.** Para cambiar
algo, edítalo y repite esa orden: en la consola no hay teclado con el que abrir el menú de opciones del
juego.

La segunda lo arranca y deja una captura en `D:\brawl-uwp\capturas\`. A partir de ahí se abre desde la
consola, en **Mis juegos y aplicaciones**, como cualquier otro.

**Pulsar la palanca derecha** enseña y esconde el contador de FPS.

## 10. La primera partida: los shaders

La primera vez que aparece cada personaje, escenario o efecto, la consola tiene que preparar cómo
dibujarlo, y los FPS bajan. **Es normal y se quita solo**: todo lo preparado queda apuntado y se rehace, de
fondo, la próxima vez que se abre el juego.

Para saltarse ese principio áspero en otra consola, o después de reinstalar, puedes meter en el paquete lo
que ya has jugado:

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
py -3 tools\semilla_pipelines.py --consola=192.168.0.10
```

Deja `package\initial_pipeline_cache.db`; sube la versión y vuelve a empaquetar (`empaquetar`).

⚠ **No uses el `initial_pipeline_cache.db` que trae WiiCompiled.** Es de New Super Mario Bros. Wii: de los
393 que generó una partida de Brawl, comparte **uno**.

## 11. Si alguna vez se para del todo

No debería. Hasta el paquete 0.1.0.6 el juego podía congelarse al hacer una captura de pantalla en plena
partida, y la 0.1.0.7 lo arregla (sección 10 de [`HOW-IT-WORKS.es.md`](HOW-IT-WORKS.es.md)). Si se vuelve
a parar, el propio port escribe a qué estaba esperando cada parte del programa. **Antes de volver a abrir
el juego**, que lo borra, espera diez segundos y da estas órdenes. La segunda baja lo que escribió,
`uwp-console.txt`, a la carpeta de este repositorio, y la tercera lo lee:

> **Dónde se escribe:** en la misma ventana de **PowerShell 7** del paso 4, en la carpeta de este
> repositorio.

```powershell
$p = tools\paquete.ps1
tools\xbox-portal.ps1 descargar -Host_ 192.168.0.10 -Pfn $p.Pfn -Ruta '\LocalState\WiiCompiled\Logs' -Nombre uwp-console.txt
py -3 tools\pilas.py uwp-console.txt "D:\brawl-uwp\build\SuperSmashBrosBrawl-$($p.Version).map"
```

Lo que salga merece una issue.
