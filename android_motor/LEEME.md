# MotorStockfish: Stockfish 19 dentro del móvil

Decisión de Pablo (21 nov 2026): valorar las jugadas del tutor con Stockfish en el propio móvil (gratis, sin
límites, sin depender de chess-api.com, que solo da 100 ms por análisis).

- **Qué es**: Stockfish 19 (etiqueta `sf_19`, commit `edb0d9db6731067ec50ce619ff372b463bc4dd5d`), **sin cambios**,
  compilado por la CI con el NDK de Android (`make build ARCH=arm64-universal COMP=ndk`: elige la variante más rápida del procesador). Pesa ~96 MB, casi todo la red neuronal: el APK pasa de ~61 a ~152 MB. Pablo prefiere lo más potente aunque pese (21 nov).
  Va en el APK como `lib/arm64-v8a/libstockfish.so`: Android solo deja ejecutar programas que vienen como librerías
  nativas, y por eso la plantilla de Gradle se ajusta para que se extraigan al instalar (`useLegacyPackaging`).
- `MotorStockfish.java` (complemento de Godot v2) arranca el programa y habla con él por UCI. GDScript:
  `core/local_engine.gd` (`LocalEngine.analyze(fen, ms)`), 800 ms por posición. El tutor analiza la posición de
  antes y la de después de la jugada; el servidor solo prepara las líneas y las flechas con esos análisis
  (`engine` en `/tutor`), y Claude escribe. Sin conexión, la valoración se hace en el móvil (`CoachAI.local_judge`).
- Las preguntas libres a Claude siguen usando el Stockfish del servidor (Claude analiza desde allí).
- Sin el complemento (escritorio, pruebas, APK sin Gradle) todo sigue como antes, con el Stockfish del servidor.

## Licencia (GPL v3)
Stockfish es software libre bajo la GPL v3 o posterior. La app cumple así (no es asesoramiento legal; revisar
antes de publicar):
- Opciones → **Licencias**: el aviso de copyright de Stockfish, que va sin garantía, el texto entero de la licencia
  (`godot/data/licencias/gpl-3.0.txt`, copia de su `Copying.txt`) y el enlace al código de la versión exacta
  (https://github.com/official-stockfish/Stockfish/tree/sf_19). Como no se cambia nada, ese código es el que va en
  la app; las órdenes de compilación están en `.github/workflows/ci.yml`.
- Si algún día se cambia el código de Stockfish, hay que publicar esos cambios y enlazarlos ahí.
- La app habla con Stockfish como programa aparte (UCI), como cualquier interfaz de ajedrez.

## Más allá del tutor (22 nov)

- **Rival «Experto»** (core/bot.gd, niveles 13–16). Solo se ofrece si Stockfish está en el móvil y fuera de Kids y
  War Chess. Desde el 3 dic 2026 (`docs/errores-rival.md`):
  - «Experto» 1, 2 y 3: `play_nodes(id, fen, millis, nodes)`, Stockfish **a toda fuerza con el cálculo cortado** en
    600, 2.000 y 6.000 posiciones por jugada (con un vaivén del 80 al 125 %). Antes de cada una se pasa a **un solo
    hilo** y se vacía la memoria del motor (`ucinewgame`): con más hilos Stockfish se pasa del límite (con 4 hilos y
    límite 200 gastaba 2.000 nodos de mediana y hasta 12.000) y con la memoria llena aprovecharía el análisis del
    tutor; en los dos casos jugaría más fuerte de lo medido y distinto en cada móvil. Así la fuerza no depende de
    lo rápido que sea el móvil.
  - Con la partida ya ganada (para Stockfish, una pieza de ventaja o más), «Experto» 1 a 3 **rematan**: la app pide
    la jugada con `play(id, fen, 300, 0)`, a toda fuerza y sin vaciar la memoria (`LocalEngine.play_cut`). Cortado y
    con la memoria vacía, Stockfish no sabe dar mate ni con torre y rey: da vueltas hasta las tablas.
  - «Experto 4»: `play(id, fen, millis, 0)`, sin límite (2 s).
  - `play(id, fen, millis, elo)` con `elo` > 0 (`UCI_LimitStrength` y `UCI_Elo`) sigue en el complemento, pero la
    app ya no lo usa: ese modo elige adrede jugadas peores, también las evidentes.
- **«Pista»**: la mejor jugada de Stockfish (600 ms); sin él, la del rival «Medio» de la app.
- **Análisis de la partida**: cada posición una vez (500 ms) y la nota por la caída de la probabilidad de ganar,
  con los umbrales de chess.com, como el tutor (GameDetail.pre_from_engine).

## Cómo se prueba sin móvil (3 dic)

El complemento no se puede probar en la CI (hace falta Android), pero sí ejecutar de verdad en un PC, con un
Stockfish de escritorio en el sitio del que va en el móvil y unas clases de pega de Godot y Android:

    android_motor/pruebas/probar.sh /ruta/a/stockfish

Comprueba (`pruebas/PruebaMotor.java`) que el rival cortado por nodos no se pasa de su límite aunque el análisis
use dos hilos, que juega lo mismo tras un análisis largo que con el motor recién abierto, que el análisis sigue a
toda fuerza después, y que todo vuelve a funcionar tras cerrar y reabrir el motor (la app en segundo plano). Hace
falta un JDK. Lo mismo para el PC (`core/desktop_stockfish.gd`):
`ACW_STOCKFISH=/ruta/a/stockfish godot --headless --path godot -s tests/test_stockfish_real.gd`.

En el móvil, al pie de Opciones se ve `Stockfish: OK (d21) · 34/34 · n=612`: responde, llega a profundidad 21 en
0,3 s, ha contestado 34 de las 34 jugadas de «Experto» de la sesión y en la última jugada cortada calculó 612
posiciones (tiene que quedar cerca de las del escalón: 600, 2.000 o 6.000, con su vaivén). `n=max`: la última fue
de remate.
