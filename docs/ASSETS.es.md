# Los mosaicos del paquete

*(English: [ASSETS.md](ASSETS.md))*

`package/Assets/` está **vacía a propósito**. Los mosaicos del paquete real se hicieron con arte
del propio juego, y eso es de Nintendo: mira [`../NOTICE.es.md`](../NOTICE.es.md). Los tuyos los
pones tú.

## El camino corto: cuatro imágenes

Haz estas cuatro imágenes PNG, ponlas en una carpeta tuya y deja que el guion saque de ellas las trece.
Para probar valen colores planos.

| Archivo | Tamaño | Dónde se ve |
|---|---|---|
| `xbox-sq1.png` | 150 × 150 | El cuadrado pequeño |
| `xbox-sq2.png` | 300 × 300 | El cuadro en **Mis juegos y aplicaciones** |
| `xbox-ss1.png` | 620 × 300 | El cuadro ancho |
| `xbox-ss2.png` | 1240 × 600 | La pantalla de carga |

Si alguna viene en otra medida, se recorta por el centro y se escala.

> **Dónde se escribe:** en **PowerShell 7** —pulsa la tecla **Windows**, escribe `pwsh` y pulsa
> **Enter**—, en una ventana **normal**: no hace falta «ejecutar como administrador», desde la carpeta
> de este repositorio.

```powershell
py -3 -m pip install pillow
py -3 tools\generar_assets.py D:\mis-imagenes
```

`D:\mis-imagenes` es la carpeta con tus cuatro. Termina diciendo `13 mosaicos`, y quedan en
`package\Assets\`.

## El camino largo: las trece

`empaquetar_uwp.py` se detiene si falta alguna, y dice cuál.

| Archivo | Tamaño |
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

Trece archivos. Las variantes `.scale-200` aparecen con el mismo tamaño que su base a propósito:
el manifiesto pide los recursos por nombre lógico y la consola elige la escala que quiere, así que
entregar las dos al tamaño mayor es el arreglo simple que funciona.

⚠ **Cada mosaico por debajo de 200 KB** si alguna vez empaquetas con MSBuild en vez de `makeappx`:
por encima salta `APPX3207`. `makeappx` no lo comprueba, y por eso esta receta lo usa a él.
