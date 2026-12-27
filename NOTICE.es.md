# Aviso

*(English: [NOTICE.md](NOTICE.md))*

## Sin afiliación

Es un proyecto de aficionado, no oficial y sin ánimo de lucro. **No está afiliado, ni respaldado,
ni conectado con Nintendo ni con Microsoft**, ni con el autor de WiiCompiled, ni con JosiahG
(BrawlRecompiled), ni con el autor de [Aurora](https://github.com/encounter/aurora).
*Super Smash Bros. Brawl*, *Xbox* y todos los nombres y marcas relacionados son propiedad de sus
titulares, y aquí se usan solo para decir con qué funciona esto.

Nada de esto está a la venta ni se monetiza.

## Qué NO distribuye este repositorio

Ninguna imagen de disco. Ningún dato del juego: ni `.pac`, ni `.brres`, ni `.brstm`, ni `.thp`, ni
`.brsar`. Ningún ejecutable compilado. Ningún `.msix`. Ninguna partida. Ningún mosaico del paquete
(`package/Assets/` está vacía y [`docs/ASSETS.es.md`](docs/ASSETS.es.md) pide que pongas los tuyos).

**Tampoco la semilla de shaders.** El `initial_pipeline_cache.db` sale de ejecutar tu propio disco;
`tools/semilla_pipelines.py` arma el tuyo a partir de tus propias partidas.

**Ni ninguna de las bibliotecas UWP**: Dawn, SDL3, `nod`, `libuwp`, `dxcompiler`, libpng y zlib son
binarios de otros. La guía dice de dónde salen.

**Aquí no hay capturas de pantalla.** Una captura de esto funcionando sería, en su mayor parte,
arte de Nintendo.

## Qué contiene de obra ajena, y con qué permiso

Esto se midió archivo por archivo antes de publicar. **57 parches sobre 23 archivos:**

| Árbol | Parches | Su licencia | Por qué se puede |
|---|---|---|---|
| El `runtime/` de WiiCompiled | **46**, en 16 archivos | **GPL-3.0** (`wiicompiled/LICENSE`, el texto de la FSF) | La GPL concede el derecho a modificar y redistribuir, siempre que la obra derivada lleve la misma licencia. Este repositorio es **GPL-3.0** |
| Crypto++, dentro de ese mismo `runtime/` | **2**, en 1 archivo | **Boost Software License 1.0**, y dominio público archivo por archivo | Permite versiones modificadas y es compatible con la GPL-3.0 |
| [Aurora](https://github.com/encounter/aurora) | **9**, en 6 archivos | **MIT**, © 2022 Luke Street | MIT permite versiones modificadas y es compatible con la GPL-3.0 que usa este repositorio. Su aviso de copyright está más abajo |
| BrawlRecompiled, el proyecto contenedor | **0** | ninguna declarada | Sin una licencia que lo permita, **no se reproduce ni una línea**: ni como diff, ni como anclas de parche, ni como líneas citadas |

Esa última fila es lo importante. [BrawlRecompiled](https://github.com/josiahg2502-glitch/BrawlRecompiled)
no declara licencia propia; lo que sí la tiene es el código **que lleva dentro**:
`wiicompiled/LICENSE` es la GPL-3.0 y `aurora-main/LICENSE` es MIT. Los parches de aquí tocan solo
esos dos árboles (Crypto++ va dentro del primero, con su propia licencia), y eso es lo que los hace
publicables. Del código propio del proyecto contenedor no hay nada.

`src/uwp_main.cpp` sigue el esquema del punto de entrada UWP de Dusklight, de SternXD. Las herramientas de
`tools/` y el resto de `src/` son de cosecha propia.

### La licencia de Aurora

> The MIT License
>
> Copyright (c) 2022 Luke Street
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Retirada y contacto

Si tienes derechos sobre este material y quieres que se quite o se cambie algo, escribe a
**jajdpmail@gmail.com**, diciendo a qué te opones y en calidad de qué escribes.

Las peticiones de los titulares de derechos se atienden: se retira la parte en disputa, o el
repositorio entero, sin discutir, y recibirás una respuesta confirmándolo. No hace falta ningún
aviso ni procedimiento legal más allá de ese correo para llegar a quien mantiene esto.
