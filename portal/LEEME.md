# Portal web de A Chess Way

Portal de referencia (decisión de Pablo, 30 nov 2026): demo gratuita, historia de las máquinas contra los humanos,
partidas históricas con «¿Qué jugarías?», el cine de finales y enlaces de interés. Español en la raíz e inglés en `/en/`.

- `contenido.py`: todos los textos. Cada hecho histórico lleva su fuente, que se enseña en la página.
- `tools/verificar_partidas.py`: comprueba las partidas con python-chess (legalidad y final) y Stockfish (la jugada de
  cada «¿Qué jugarías?» y la valoración de todas las jugadas legales) → `datos/partidas.json`.
  `python3 portal/tools/verificar_partidas.py /usr/games/stockfish portal/datos/partidas.json`
- `temas.py`: seis páginas de tema táctico (es `/tactica/<tema>/`, en `/en/tactics/<tema>/`), cada una con un problema real. Los problemas salen de `datos/problemas.json`, generado con `tools/verificar_problemas.py` (python-chess + Stockfish; elige los ids en `IDS`, `ACW_PUZZLES` cambia el origen). Los textos de cada problema solo afirman hechos comprobados en la posición.
- `build.py`: genera `out/` (estático, sin dependencias en el navegador). `python3 portal/build.py`
- `src/`: CSS, JS (tablero propio con las piezas 2D de `src/ui/pieces.tsx`), fuentes (Inter, Caveat: OFL) e imágenes.
- Publicación: `.github/workflows/portal.yml` → GitHub Pages en la raíz de **achessway.com** (CNAME); el cine en `/cine/` y el prototipo en `/app/`.
