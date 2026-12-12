# Prototipo híbrido Stockfish + rival interno (desde «Medio 1»)

Rama `mejora-de-muse`, 12 dic 2026. Prototipo calibrado contra el rival interno del mismo nivel
(ver «Calibración»): Medio 1 con 96 partidas de validación, el resto con medidas más gruesas.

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

## Parámetros calibrados (12 dic 2026)

| Nivel | Nodos | MultiPV | Pérdida media | Pérdida máxima | Antes (media/máx) |
|---|---|---|---|---|---|
| Medio 1 | 12.000 | 10 | 160 cp | 260 cp | 90/200 |
| Medio 2 | 20.000 | 10 | 85 cp | 180 cp | 60/150 |
| Medio 3 | 30.000 | 8 | 80 cp | 160 cp | 40/110 |
| Difícil 1 | 50.000 | 8 | 70 cp | 140 cp | 25/80 |
| Difícil 2 | 80.000 | 6 | 65 cp | 130 cp | 15/55 |
| Muy difícil | 120.000 | 6 | 100 cp | 170 cp | 8/35 |

La pérdida es frente a la mejor candidata de esa búsqueda corta, no frente a la verdad de Stockfish a
fondo. La pérdida media nominal no es la elegida: las candidatas se agrupan y los filtros anti-regalo
recortan, así que la pérdida elegida real fue de unos 45 cp/jugada en Medio 1 y 16–33 en el resto.
«Muy difícil» rompe la monotonía a propósito: el interno solo gana +37 Elo sobre Difícil 2 y el
híbrido busca con 120.000 nodos; con pérdida 55 ganaba 10/12 y con 30, 10,5/12.

## Calibración (12 dic 2026, Stockfish 18 en la VM; la app lleva el 19)

Método: híbrido contra interno del mismo nivel con el arnés de `tests/calibrar.gd` (opción
`--hibrido '{...}'` para probar parámetros sin tocar `PARAMS`), 12 aperturas del repertorio, colores
alternos, historial pasado a ambos rivales (triple repetición y 50 jugadas, tablas), tope de 160
medias jugadas tras la apertura. Cuatro procesos en paralelo en una VM de ~1,5 CPU: el interno de
Difícil 2 y Muy difícil, que profundiza por tiempo, juega ahí algo más débil que en un móvil, así que
esos dos marcadores sesgan al alza la fuerza del híbrido. Stockfish 18 en vez del 19 de la app añade
un sesgo pequeño en sentido contrario. Elo estimado = objetivo del nivel + diferencia del marcador,
con intervalo del 95 % por la varianza de los resultados; no hay precisión más fina que esa.

| Nivel | Objetivo | Partidas (final) | Marcador | Elo estimado |
|---|---|---|---|---|
| Medio 1 | 1252 | 96 | 47/96 | 1245 ±68 |
| Medio 2 | 1417 | 24 | 13,5/24 | 1461 ±140 |
| Medio 3 | 1635 | 24 | 12,5/24 | 1649 ±139 |
| Difícil 1 | 1809 | 24 | 14/24 | 1867 ±131 |
| Difícil 2 | 1925 | 12 | 7,5/12 | 2014 ±202 (sesgo al alza) |
| Muy difícil | 1962 | 12 | 8/12 | 2082 ±196 (sesgo al alza) |

Recorrido: Medio 1 con los parámetros iniciales ganaba 34,5/48 (+163); con pérdida 220/300 caía a
15,5/48 (−129); con 160/260 hizo 25,5/48 y 21,5/48 con semillas nuevas. Medio 2 con 130/220 perdía
6/24 (−191) y con 85/180 quedó en +44. Difícil 2 con 45/100 ganó 12/12 y con 75/145 perdió 3/12:
la respuesta a la pérdida es empinada y 12 partidas dan intervalos de ±200, así que Difícil 2 y
Muy difícil quedan como estimación gruesa, no como calibración fina. El Elo guardado en
`Bot.LEVELS` no se ha tocado: los intervalos cubren el objetivo en todos los niveles.

Batería de jugadas únicas evidentes (`tools/calibrar/experto/unicas.json`, 60 posiciones, segunda
jugada ≥2,5 peones peor; `tests/unicas_hibrido.gd`, 6 repeticiones): Medio 1 híbrido falla a la vista
25 de 330 (7,6 %) frente a 29 de 330 (8,8 %) del interno; de calcular, 15 de 30 frente a 16 de 30.
No regala piezas a la vista más que el actual, así que el máximo de 260 cp se queda.

Latencia en la VM (un proceso, posición de medio juego): unos 30–110 ms/jugada en Medio 1 y hasta
~370 ms en Muy difícil; en las tandas en paralelo los tiempos se multiplicaban por la contención y no
valen como medida. En móvil real sigue sin medir.

## Cómo probarlo

- Tests: `godot --headless --path godot -s tests/test_hybrid.gd` (selección de candidata,
  anti-repetición ganando/perdiendo, mate en una, filtro material, fallback sin candidatas) y los de
  siempre: `tests/test_bot.gd`, `tests/test_stockfish_app.gd`.
- En la app: partida contra «Medio 1» en un aparato con Stockfish (APK con Gradle o PC con el binario).
  Sin Stockfish debe jugar exactamente como antes, salvo que ya no regala la triple repetición.
- La posición del fallo (dama y rey contra rey ganando de sobra, con una jugada que repetiría por
  tercera vez) está en `tests/test_hybrid.gd` para el híbrido y para el rival interno.


## Qué falta antes de darlo por bueno

1. **Afinar Difícil 2 y Muy difícil** con más partidas y sin contención de CPU (o en las tandas de
   GitHub del protocolo de `docs/calibracion-rival.md`), y confirmar Medio 2 a Difícil 1 con
   semillas nuevas. Si la fuerza final difiere del objetivo de forma clara y sostenida, habrá que
   proponer el nuevo Elo de `Bot.LEVELS` (afecta al Glicko del jugador y al campeonato), no cambiarlo
   en silencio.
2. **Latencia y batería en móvil real**: nodos por jugada con un hilo; medir ms/jugada en un aparato
   modesto y ajustar nodos si se pasa del `think` del nivel (el tope de tiempo ya corta la búsqueda,
   pero entonces la fuerza variaría según el aparato, lo que el diseño actual evita). Java sigue sin
   compilar ni probar en móvil.
3. **«Experto» sigue sin historial** en el motor (solo la guarda de `demo.gd`): pasarle las jugadas
   anteriores por UCI (`position fen … moves …`) queda como trabajo posterior, ya anotado en
   `docs/errores-rival.md`.
4. Decidir si el híbrido cuenta como «con Stockfish» a efectos de premium: hoy «Experto» va con el juego
   completo y Medio no; con el híbrido, Medio también usa Stockfish donde esté disponible. En Kids no se
   usa (como «Experto», que no se ofrece ahí). El campeonato reparte rivales por nivel: su equilibrio
   también cambia donde el híbrido sustituya al interno.
