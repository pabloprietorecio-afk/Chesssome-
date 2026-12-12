# Prototipo híbrido Stockfish + rival interno (desde «Medio 1»)

Rama `mejora-de-muse`, 12 dic 2026. Prototipo para probar y calibrar, **no** una mejora ya medida:
los parámetros de fuerza son iniciales y la fuerza real de cada nivel está por volver a medir.

## El fallo que lo motiva

Partida sin reloj, «Medio 1» con negras y +13 de material: tablas por triple repetición. En Medio 1 no
juega Stockfish, juega el rival interno (`godot/core/bot.gd`, profundidad 1, ruido 60). La causa:
`Bot.choose(pos)` recibía solo la posición, sin el historial; `game_history` en `demo.gd` solo se usaba
después de la jugada para declarar las tablas. Con ventaja enorme, decenas de jugadas parecen igual de
ganadoras, el ruido desordena entre ellas y el ciclo se cierra por tercera vez.

## Diseño

1. **Anti-repetición común.** Quien lleva la partida pasa el conteo de posiciones vistas
   (`WarChess.count_positions(game_history)`, la misma clave que ya usa War Chess) al rival:
   `Bot.seen_positions` en el interno y el argumento `seen` en el híbrido. La jugada que repite por
   tercera vez (o llega a las 50 jugadas) se excluye si no se va perdiendo claramente
   (valoración > −150 cp: si se pierde, las tablas salvan y se permite); repetir por segunda vez yendo
   ganando se penaliza. El mate en una manda siempre. Aplica a todos los niveles internos, también a los
   bajos, y hay una guarda equivalente para «Experto» en `demo.gd` (Stockfish recibe solo el FEN: si su
   jugada repetiría por tercera vez sin ir perdiendo, decide el rival interno con el historial puesto).
2. **Híbrido desde «Medio 1»** (Medio 1–3, Difícil 1–2, Muy difícil; «Experto» ya es Stockfish y las
   variantes peones/War Chess siguen con el interno). Stockfish a toda fuerza, búsqueda corta por nodos
   y MultiPV; la debilidad la pone la elección entre candidatas (`godot/core/hybrid_rival.gd`):
   pérdida de evaluación sorteada por jugada (exponencial truncada en el máximo del nivel), filtros
   anti-regalo del rival interno (`material_guard` de Medio 1 y 2), libro de aperturas interno en las
   primeras jugadas y remate a toda fuerza cuando la partida ya está ganada (la misma idea que
   `LocalEngine.play_cut` en «Experto»: con la búsqueda corta no se sabe ganar lo ganado).
   No se usa `UCI_Elo`: su suelo es 1320 (Medio 1 mide 1252) y a 2100 ya fallaba el 12–15 % de las
   jugadas únicas evidentes (`docs/errores-rival.md`).
3. **MultiPV en el motor.** `MotorStockfish.java` (Android) y `desktop_stockfish.gd` (PC) ganan
   `play_multi(id, fen, millis, nodes, multipv)` y devuelven un campo más en la respuesta:
   `cand=e2e4:35,d2d4:28,g1f3:m2` (valoraciones desde el bando que mueve). `LocalEngine.play_multi`
   lo parsea a candidatas. MultiPV se resetea a 1 en el resto de búsquedas para no contaminar el
   análisis del tutor ni a «Experto». Con un complemento antiguo sin `play_multi`, o sin Stockfish
   (web, APK sin Gradle), el híbrido no se usa y juega el rival interno de siempre, ya con historial.

## Parámetros iniciales (sin calibrar)

| Nivel | Nodos | MultiPV | Pérdida media | Pérdida máxima |
|---|---|---|---|---|
| Medio 1 | 12.000 | 10 | 90 cp | 200 cp |
| Medio 2 | 20.000 | 10 | 60 cp | 150 cp |
| Medio 3 | 30.000 | 8 | 40 cp | 110 cp |
| Difícil 1 | 50.000 | 8 | 25 cp | 80 cp |
| Difícil 2 | 80.000 | 6 | 15 cp | 55 cp |
| Muy difícil | 120.000 | 6 | 8 cp | 35 cp |

La pérdida es frente a la mejor candidata de esa búsqueda corta, no frente a la verdad de Stockfish a
fondo: con pocos nodos las valoraciones ya traen error, y eso también debilita. Cuánto, hay que medirlo.

## Cómo probarlo

- Tests: `godot --headless --path godot -s tests/test_hybrid.gd` (selección de candidata,
  anti-repetición ganando/perdiendo, mate en una, filtro material, fallback sin candidatas) y los de
  siempre: `tests/test_bot.gd`, `tests/test_stockfish_app.gd`.
- En la app: partida contra «Medio 1» en un aparato con Stockfish (APK con Gradle o PC con el binario).
  Sin Stockfish debe jugar exactamente como antes, salvo que ya no regala la triple repetición.
- La posición del fallo (dama y rey contra rey ganando de sobra, con una jugada que repetiría por
  tercera vez) está en `tests/test_hybrid.gd` para el híbrido y para el rival interno.

Observación de humo (12 dic 2026, una sola partida, Stockfish 18 en escritorio, no calibración):
«Medio 1» híbrido con negras dio mate al «Medio 1» interno en 47 jugadas, a unos 148 ms por jugada
media en la máquina de pruebas. Sugiere que con pérdida media 90 cp el híbrido sale más fuerte que el
interno actual; la recalibración dirá cuánto hay que subir la pérdida (o bajar nodos) por nivel.

## Qué falta antes de darlo por bueno

1. **Recalibrar** Medio 1 a Muy difícil con el arnés de `tools/calibrar` y el protocolo de
   `docs/calibracion-rival.md`: el Elo medido guardado en `Bot.LEVELS` es del rival interno y dejará de
   ser el del híbrido donde haya Stockfish. Ojo al nivel de juego del jugador (Glicko contra el Elo del
   nivel): si la fuerza cambia y el número no, el nivel del jugador se mueve sin haber jugado distinto.
2. **Batería de jugadas evidentes** (la de `docs/errores-rival.md`) sobre el híbrido: la pérdida máxima
   de Medio 1 (200 cp) permite perder un peón y medio de valoración; hay que comprobar que no regala
   piezas a la vista más que el Medio 1 actual.
3. **Latencia y batería en móvil real**: nodos por jugada con un hilo; medir ms/jugada en un aparato
   modesto y ajustar nodos si se pasa del `think` del nivel (el tope de tiempo ya corta la búsqueda,
   pero entonces la fuerza variaría según el aparato, lo que el diseño actual evita).
4. **«Experto» sigue sin historial** en el motor (solo la guarda de `demo.gd`): pasarle las jugadas
   anteriores por UCI (`position fen … moves …`) queda como trabajo posterior, ya anotado en
   `docs/errores-rival.md`.
5. Decidir si el híbrido cuenta como «con Stockfish» a efectos de premium: hoy «Experto» va con el juego
   completo y Medio no; con el híbrido, Medio también usa Stockfish donde esté disponible. En Kids no se
   usa (como «Experto», que no se ofrece ahí). El campeonato reparte rivales por nivel: su equilibrio
   también cambia donde el híbrido sustituya al interno, y entra en la recalibración.
