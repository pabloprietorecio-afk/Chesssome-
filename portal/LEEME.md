# Portal web de A Chess Way

Portal de referencia (decisión de Pablo, 30 nov 2026): demo gratuita, historia de las máquinas contra los humanos,
partidas históricas con «¿Qué jugarías?», el cine de finales y enlaces de interés.

## Dónde está la verdad de cada cosa (3 dic 2026)

La web publicada vive en el repositorio público `pabloprietorecio-afk/achessway-web` (GitHub Pages, achessway.com).

- **Portadas (10 idiomas), vídeo del tutor y selector de idioma:** se retocan **sobre la propia web publicada**
  (desde el 2 dic; las traducciones se generan con `tools/web_i18n/` de la rama `main` a partir de `en/index.html`).
  `build.py` completo genera unas portadas más antiguas (es/en, sin vídeo): **no hay que publicarlo encima**.
  `portal.yml` lo impide: si la web tiene `/fr/` o el vídeo, solo publica los temas.
- **Temas tácticos, su índice, la 404, `robots.txt` y `sitemap.xml`:** salen de aquí y se publican encima de una copia
  de la web, sin tocar lo demás:

      python3 portal/build.py --temas /ruta/a/achessway-web     # después: git add -A, commit y push en achessway-web

  También añade a la hoja de estilos publicada el bloque de los temas y pone todos los temas en las portadas es/en.
- **Demo (`/demo/`):** rama `web` (`web.yml`); su cabecera está en `godot/web_shell/shell.html`.
- **Cine (`/cine/`) y prototipo (`/app/`):** compilados antiguos. `/app/` está excluido en `robots.txt`.

## Archivos

- `contenido.py`: textos de la portada (es/en). Cada hecho histórico lleva su fuente, que se enseña en la página.
- `temas.py` (seis primeros temas) y `temas_extra.py` (los demás, preguntas frecuentes de los quince, índice y textos de
  interfaz). Quince temas en es (`/tactica/<tema>/`) y en (`/en/tactics/<theme>/`), cada uno con uno a tres problemas
  reales de la app.
- `temas_build.py`: genera las páginas de tema, los índices (`/tactica/`, `/en/tactics/`), la 404, robots y el mapa
  del sitio (con `<lastmod>` sacado del historial de git de la web). La fecha de cada página solo avanza si cambia su
  contenido.
- `tools/verificar_problemas.py`: python-chess + Stockfish. Para cada paso: que la solución sea la mejor jugada y la
  valoración de todas las legales → `datos/problemas.json`. La rama `portal` no trae `godot/`, así que:
  `ACW_PUZZLES=/ruta/demo_puzzles.json python3 portal/tools/verificar_problemas.py /usr/games/stockfish`
  (el JSON está en `godot/data/demo_puzzles.json` de `main`). Los ya comprobados no se repiten (`ACW_TODO=1` los rehace).
- `tools/comprobar_textos.py`: comprueba lo que **afirman** los textos de los problemas (respuestas únicas, casillas
  cubiertas, amenazas, material, líneas de apertura). Hay que pasarlo antes de publicar y ampliarlo con cada texto nuevo.
- `tools/verificar_partidas.py`: lo mismo para las partidas históricas → `datos/partidas.json`.
- `src/`: CSS y JS **copiados de la web publicada** (el tablero es propio), fuentes (Inter, Caveat: OFL) e imágenes.

## Reglas para los textos

- En la web siempre resuelven las blancas (el tablero no gira): solo problemas en los que mueve antes el negro.
- Nada se afirma sin comprobar. Los datos históricos llevan fuente y, si están discutidos, se dice (Legal, Boden).
- No fabricar páginas en serie: cada tema nuevo lleva explicación propia y problemas revisados a mano.

## Añadir un tema

1. Elegir problemas de `demo_puzzles.json` (juegan las blancas) y añadir sus ids a `IDS` en `verificar_problemas.py`.
2. Escribir el tema en `temas_extra.py` (`NEW_THEMES`, `SHORT`, `FAQ`, `GROUPS`, `ORDER_ALL`, `PUZZLES_EXTRA`).
3. Añadir a `comprobar_textos.py` las afirmaciones de los textos y pasar los dos comprobadores.
4. `python3 portal/build.py --temas <copia de achessway-web>`, revisar en el navegador y publicar.
5. Avisar a los buscadores: IndexNow (clave en la raíz de la web) y, si corre prisa, «Solicitar indexación» en Search Console.

## Lecciones: reglas y mates famosos (3 dic 2026)

Además de los temas tácticos hay «lecciones»: texto con tableros de ejemplo intercalados.

- `lecciones.py`: los textos (es/en). `RULES` son las páginas de `/reglas/` y `/en/rules/` (con su índice);
  `MATES` son los mates del pastor, del loco y de la coz, que se publican dentro de `/tactica/` y `/en/tactics/`.
- `tools/verificar_lecciones.py`: define los 27 tableros y comprueba con python-chess y Stockfish lo que las páginas
  dicen de ellos (jugadas legales, mates, ahogados, qué enroque se puede y por qué, que el mate del loco es el más
  rápido y tiene 8 versiones…). Escribe `datos/lecciones.json`. Las posiciones son de ejemplo, no de partidas reales.
- Tipos de tablero (los pinta `src/app.js`): `explorer` (una pieza y adónde llega), `diagram`, `stepper` (secuencia
  con «Siguiente») y `drill` (ejercicio; puede verse desde las negras, admitir varias jugadas buenas, explicar una
  jugada legal que no vale o un intento ilegal, y avisar de un ahogado).
- En los textos, `[[clave|texto]]` enlaza a otra página (regla, mate o tema).
- `tools/prueba_lecciones.py`: 73 comprobaciones en un navegador real (Playwright) contra `http://localhost:8765/`.

Para añadir una regla: el tablero en `verificar_lecciones.py`, sus textos en `BOARDS`, la página en `PAGES`, la
clave en `RULES`, y `python3 portal/build.py --temas <copia de achessway-web>`.

## Vídeo del tutor (`tools/video_tutor/`)

El vídeo de la portada (`assets/video/tutor-ia*.mp4`, en la web publicada) se corrigió el 3 dic 2026:

- `oir.py`: transcribe cada tramo de voz (Whisper, vía sherpa-onnx) para saber qué se dice y cuándo. Con eso se vio
  que los subtítulos en español iban un paso por delante de la voz entre los segundos 19 y 55, y que en los nueve
  idiomas doblados la locución se había colocado en esos tramos equivocados (la voz explicaba la jugada siguiente
  mientras la pantalla seguía en la anterior).
- `retiempo.py`: vuelve a montar la pista de imagen para los idiomas doblados, quitando o repitiendo solo fotogramas
  quietos. El audio de cada idioma no se toca. La versión española (grabación original) no cambia.
- `marco.py` y `montar.py`: versión horizontal 16:9 para YouTube (un vídeo vertical de menos de 3 minutos se
  clasifica como Short y los enlaces de su descripción no se pueden pulsar).

Si se vuelve a doblar el vídeo: los tramos buenos son 1,4–12,5 (Cc3), 12,7–24,4 (Axe3), 25,0–34,1 (fxe3),
35,0–39,8 (d6), 40,3–54,1 (Axa7), 54,7–63,9 (b6) y, desde 64,3, la pregunta y la respuesta.
