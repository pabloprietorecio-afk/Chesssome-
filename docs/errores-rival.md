# Errores básicos del rival: qué pasaba y cómo se arregló (3 dic 2026)

Queja de Pablo (3 dic, partida contra «Medio 2»): el rival le regaló un peón (c4, con Axc4) y a la jugada siguiente
no salvó un caballo que estaba atacado por un peón (jugó f4). «Son errores demasiado básicos para un nivel
intermedio. […] este tema ya lo hemos tratado varias veces y se han ajustado niveles y sigue sin resolverse.» Y
después: «Habría que revisar todos los niveles.»

Las veces anteriores (14 nov, 17 nov, 1 dic) se cambiaron parámetros de los niveles. Esta vez se ha cambiado la
manera de equivocarse del rival y se ha añadido una forma de medir justo ese tipo de error, para que no vuelva.

## Qué pasaba

1. **Los niveles se hacían fáciles con ruido y azar.** Cada nivel era una profundidad de cálculo, un ruido sumado al
   valor de cada jugada y una probabilidad de jugar al azar, ajustados hasta cuadrar un Elo contra Stockfish
   (`docs/calibracion-rival.md`). Ese ruido no distingue un descuido de posición de dejarse una pieza: «Medio 1»
   llevaba ±110 centipeones (podía elegir a sabiendas una jugada hasta 2,2 peones peor) y «Medio 2», ±45.
2. **La protección del 1 dic tenía un hueco.** La jugada al azar de «Medio 1» y «Medio 2» se limitó a las que no
   perdían más de 250 centipeones: un caballo por un peón (210) pasaba. En la posición de f4, 8 de las 11 jugadas
   que pasaban ese filtro no retiraban el caballo (f4 entre ellas).
3. **El rival se cortaba por tiempo.** Cada nivel tenía un tope de segundos; si no acababa su profundidad, jugaba
   lo de la profundidad anterior. Los niveles se midieron en un servidor: en un móvil más lento (y con el tutor
   analizando a la vez) el mismo nivel calcula menos. Además el ruido ensanchaba la ventana de la búsqueda y la
   hacía mucho más cara. Medido en una partida de prueba: «Medio 2» gastaba de media 10.900 nodos por jugada (20.500
   la más pesada) con un tope de 1,5 s, y «Medio 3», 21.200 (38.400) con un tope de 2 s. El servidor de pruebas da
   unos 16.700 nodos por segundo: ahí «Medio 2» llegaba, y «Medio 3» ya se cortaba en sus jugadas más pesadas. En
   un aparato dos o tres veces más lento, ninguno de los dos acababa su profundidad casi nunca. Con la misma
   semilla, dos ejecuciones daban partidas distintas.
4. **Con profundidad impar el rival ve sacrificios que no existen.** Ejemplo medido: en
   `r2q1rk1/2ppnppp/1p1b1n2/pP2N3/N3b3/P2B4/1BPP1PPP/R2Q1RK1 w` «Difícil 1» valora Cxf7 en +35 a profundidad 3 y
   en −76 a profundidad 4 (Stockfish: pierde 3 peones). Si el tiempo lo cortaba en la 3, lo jugaba.
5. **La tabla de transposiciones confundía posiciones.** La clave era un resumen de 32 bits sin comprobar. Medido:
   una confusión usada en 60 jugadas de «Muy difícil».

La posición de la partida de Pablo, reconstruida de sus capturas (`godot/tests/test_bot_guard.gd`): con el código
anterior, «Medio 2» jugaba c4 en 48 de 300 intentos (16 %).

## Qué se ha cambiado (`godot/core/bot.gd`)

- **La mirada corta.** Antes de elegir, el rival mira lo que vería un jugador atento: su jugada, la mejor respuesta
  y las capturas que siguen. Lo que una jugada deja peor que la mejor con esa mirada es lo que regala «a la vista».
  - `blunder`: lo máximo que puede regalar a la vista una jugada normal. Desde «Medio 1», 50 centipeones (medio
    peón): nada de piezas a tiro, piezas atacadas sin retirar ni capturas gratis sin hacer.
  - `guard`: lo mismo para los despistes (la jugada al azar). «Fácil 4», 350 (una pieza menor como mucho);
    «Fácil 3», 550 (una torre). De «Fácil 2» para abajo, sin tope: son niveles para quien empieza.
  - El ruido solo desordena las jugadas que pasan el filtro.
  - Un sacrificio (regala a la vista, pero la búsqueda entera ve que gana) se juega solo si mejora a todas las
    jugadas tranquilas en 80 centipeones o más (`SACRIFICE`).
- **«Medio» ya no juega al azar.** Lo que hace a un escalón más fácil que otro es cuánto calcula.
- **Cada nivel acaba siempre su profundidad** (`sure`): en un móvil lento tarda más, pero no juega peor. Tope de
  seguridad de 8 s; con reloj, como mucho la cuarta parte de lo que le queda. Con el reloj apurado manda el reloj,
  como antes. «Difícil 2» y «Muy difícil» profundizan lo que les da su tiempo, pero nunca menos que «Difícil 1».
- **Búsqueda más barata.** La ventana de cada jugada se rebaja en su propio ruido, no en el doble del máximo: misma
  elección con menos nodos. Los despistes con tope se eligen probando jugadas al azar hasta dar con una que pase
  el filtro, en vez de valorarlas todas. Media de nodos por jugada en una partida de prueba: «Fácil 4», de 3.900 a
  1.300; «Medio 2», de 10.900 a 900; «Medio 3», de 21.200 a 6.300 (estos dos, además, calculan una jugada menos).
- **Clave de 64 bits** en la tabla de transposiciones.
- `Bot.last`: lo que pasó en la última decisión (profundidad acabada, despiste, corte, sacrificio, nodos, ms).
- **El nivel de juego del jugador no se mueve al volver a medir un nivel**: cada partida guarda la fuerza que tenía
  el rival ese día (`rival_elo`), y las partidas de antes cuentan por la medida de entonces (`elo0`).
- El límite de la demo web («hasta Medio 1») va por el puesto en la escalera (`Bot.rank`), no por el Elo.

## Cómo se comprueba

- `godot/tests/test_bot_guard.gd` (en la CI): las dos posiciones de la partida de Pablo y cuatro de manual, con 40
  semillas por nivel; topes de los despistes; profundidad acabada con el tiempo al mínimo; misma semilla, misma
  partida; el sacrificio que gana se sigue jugando.
- **Auditoría** (`godot/tests/auditar_rival.gd`): cada nivel juega partidas enteras y de cada jugada se mide la
  pérdida a la vista con un árbitro exacto.
- **Juez externo** (`tools/calibrar/errores_sf.py`): Stockfish a toda fuerza mide lo que pierde de verdad cada
  jugada. Un **error básico** es una jugada que regala a la vista (80 o más) y que además pierde de verdad (80 o
  más): no cuentan los sacrificios buenos ni los peones envenenados que un nivel fuerte hace bien en no comerse.

```
G=~/godot-dl/Godot_v4.7.2-stable_linux.x86_64
$G --headless --path godot -s tests/auditar_rival.gd -- --nivel 11 --partidas 6 --salida audit-11.json
python3 tools/calibrar/errores_sf.py --stockfish /ruta/stockfish --detalle 5 audit-*.json
```

## Resultados

Partidas enteras de cada nivel contra sí mismo (4 a 6 por nivel; 2 o 3 en los más lentos), cada jugada medida por
el árbitro de la app y por Stockfish 18 a profundidad 12. **Error básico:** regala a la vista y además pierde de
verdad. Porcentaje de las jugadas del nivel; entre paréntesis, jugadas auditadas.

| Nivel | Antes: un peón o más | Antes: una pieza o más | Después: un peón o más | Después: una pieza o más |
|---|---|---|---|---|
| Muy fácil 1 | 47,1 % (278) | 29,5 % | 44,5 % (321) | 24,9 % |
| Muy fácil 2 | 36,5 % (318) | 18,6 % | 33,2 % (256) | 17,6 % |
| Muy fácil 3 | 37,2 % (296) | 15,9 % | 33,5 % (263) | 16,0 % |
| Fácil 1 | 16,4 % (250) | 7,6 % | 16,8 % (250) | 7,2 % |
| Fácil 2 | 11,1 % (369) | 4,1 % | 12,0 % (292) | 4,1 % |
| Fácil 3 | 7,4 % (325) | 4,9 % | 3,9 % (1.073) | 1,6 % |
| Fácil 4 | 3,4 % (412) | 1,2 % | 1,8 % (1.097) | 0,8 % |
| **Medio 1** | **4,8 %** (333) | 0,3 % | **0** (522) | 0 |
| **Medio 2** | **1,1 %** (276) | 0 | **0** (544) | 0 |
| **Medio 3** | 0,5 % (402) | 0 | **0** (594) | 0 |
| Difícil 1 | 1,2 % (167)* | 1,2 % | 0 (275) | 0 |
| Difícil 2 | 1,4 % (219)* | 0,9 % | 0,4 % (276) | 0 |
| Muy difícil | 1,4 % (289)* | 0,7 % | 2,3 % (220) | 0 |

\* Antes, con el tiempo recortado a 1 s por jugada (para que la auditoría no tardara horas): equivale a un aparato
varias veces más lento que el servidor, que es donde el corte por tiempo hacía daño.

Cómo leerla:
- De «Muy fácil 1» a «Fácil 2» no se ha tocado nada: las dos columnas son el mismo nivel medido dos veces (la
  diferencia es el azar de las partidas). Son niveles para quien empieza y regalan mucho, a propósito.
- «Fácil 3» y «Fácil 4» siguen regalando (son «Fácil»), pero la mitad que antes, y «Fácil 4» ya no deja a tiro
  una torre o una dama (antes, en el 1,1 % de sus jugadas; ahora, ninguna en 1.169). Sus dos filas de «después»
  suman dos auditorías (12 partidas cada nivel).
- «Medio 1» regalaba a la vista más que «Fácil 4» (4,8 % frente a 3,4 %): unas dos veces por partida de 40 jugadas.
- «Medio» sigue equivocándose, pero de otra manera: Stockfish ve que pierden un peón o más en una de cada tres o
  cuatro jugadas (Medio 1, 33 %; Medio 2, 31 %; Medio 3, 24 %), en errores que no se ven en una jugada.
- Las 5 de «Muy difícil» salen de una sola partida (los niveles sin ruido repiten partida con la misma apertura;
  `auditar_rival.gd` ya da a cada partida una apertura distinta): un cambio de torre por caballo mal calculado (la
  misma posición las dos veces), que la búsqueda entera creía la menos mala, y otras tres de alrededor de un peón.
  No son descuidos de una jugada, sino el límite de cálculo de este rival.

La partida de Pablo: en la posición de c4, con el código nuevo ningún nivel desde «Medio 1» la juega (0 de 40 por
nivel), ni f4 en la siguiente (`test_bot_guard.gd`).

## El nivel «Experto»

Pablo (3 dic): «Ya dudo de que el nivel experto lo sea de verdad. Y no sé cómo comprobarlo.» Tenía razón en dudar:
los escalones 1 y 2 regalaban jugadas evidentes. Decisión de Pablo el mismo día: «Rehazlo como propones».

### Qué era y qué fallaba

Los escalones 1, 2 y 3 eran Stockfish 19 con `UCI_LimitStrength` y `UCI_Elo` 2100, 2400 y 2700; el 4, Stockfish
sin límite. Según la propia documentación de Stockfish, ese modo lo hace jugar peor «eligiendo adrede jugadas
subóptimas»: saca al menos cuatro candidatas, les suma un empujón al azar (mayor cuanto más bajo el nivel) y elige
en la profundidad 1 + nivel. Con su fórmula (`src/search.h`, etiqueta `sf_19`), 2100 es nivel 4,6 (elige en
profundidad 5), 2400 es 6,1 (profundidad 7) y 2700 es 8,9 (profundidad 9).

Medido el 3 dic con Stockfish 18 (mismo mecanismo; un hilo; la memoria del motor vacía en cada posición) sobre 60
posiciones de partidas del rival en las que una sola jugada es buena (la segunda es 2,5 peones peor o más,
confirmado a profundidad 20): 55 «a la vista» (Stockfish la encuentra calculando una o dos jugadas: comerse una
pieza, retirar la atacada, recapturar) y 5 «de calcular» (hacen falta de tres a cinco).

| | Falla una jugada única a la vista | Falla una de calcular |
|---|---|---|
| Experto 1 de antes (UCI_Elo 2100) | 40 a 51 de 330 (12–15 %) | 10 a 13 de 30 |
| Experto 2 de antes (UCI_Elo 2400) | 13 a 16 de 330 (4–5 %) | 7 a 13 de 30 |
| Experto 3 de antes (UCI_Elo 2700) | 0 a 2 de 330 (0–0,6 %) | 0 a 1 de 30 |
| **Experto 1 ahora** (600 nodos) | **0 de 440** | 18 de 40 |
| **Experto 2 ahora** (2.000 nodos) | **0 de 440** | 0 de 40 |
| **Experto 3 ahora** (6.000 nodos) | **0 de 440** | 0 de 40 |

Los de antes tienen azar y bailan de una medida a otra (las cifras son de cuatro); los de ahora salen siempre igual.
Se repite con `python3 -I tools/calibrar/experto/unicas.py /ruta/a/stockfish` (las 60 posiciones van en
`unicas.json`). La primera versión de este documento daba 7,5 %, 3,3 % y 0 para los de antes: estaba medida
repitiendo posiciones sin vaciar la memoria del motor, que le ayudaba. La de esta tabla es la buena, y es peor.

### Qué es ahora

- **Experto 1, 2 y 3: Stockfish a toda fuerza con el cálculo cortado** en 600, 2.000 y 6.000 posiciones («nodos»)
  por jugada, con un vaivén del 80 al 125 % para que no repita partida (`"sf_nodes"` en `Bot.LEVELS`,
  `LocalEngine.play_nodes`). No elige nada peor adrede: juega siempre lo mejor que ve, y se equivoca solo por no
  ver más lejos. La fuerza ya no depende de lo rápido que sea el móvil (los nodos son los mismos en todos).
- **Experto 4: Stockfish sin límite** (2 s por jugada), como antes. No cuenta para el nivel de juego.
- **Un solo hilo y la memoria vacía** antes de cada jugada cortada. Con más de un hilo Stockfish solo vigila la
  cuenta de nodos en el hilo principal y los demás se pasan (medido: límite 200, con 2 hilos hasta 6.000 nodos; con
  4 hilos, 2.000 de mediana y hasta 12.000); y con la memoria llena aprovecharía el análisis que el tutor acaba de
  hacer de esa misma posición. En los dos casos jugaría mucho más fuerte de lo medido y distinto en cada móvil.
- **Con la partida ya ganada, remata** (`LocalEngine.play_cut`): ver «El remate», más abajo.
- **La primera jugada, variada** (`Bot.SF_FIRST`): cortado, Stockfish abriría casi siempre igual. Con blancas elige
  entre e4, d4, c4 y Cf3; ante esas cuatro, entre las defensas de siempre (a 1.e4: e5, c5, e6, c6…). Todas quedan a
  menos de 0,2 peones de la mejor para Stockfish 18 a profundidad 20. Desde la segunda jugada decide Stockfish.

### El remate

Al medir contra «Muy difícil» salió un defecto serio del cálculo cortado: **no sabe ganar lo que ya tiene ganado**.
Con pocos nodos y la memoria vacía en cada jugada, Stockfish no llega a ver el mate y todas las jugadas le parecen
igual de buenas, así que da vueltas. Con rey y torre contra rey, o con rey y dama contra rey, acababa en tablas por
las 50 jugadas con 600, con 2.000 y con 6.000 nodos; contra «Muy difícil» dejó sin ganar en 80 jugadas una posición
con torre, caballo y dos peones contra el rey solo. Un «experto» que no da mate con torre y rey no es un experto.

Arreglo: en cuanto la jugada cortada ya ve la partida ganada, «Experto» deja de cortarse y **remata a toda fuerza**
(0,3 s por jugada, sin vaciar la memoria), y sigue así mientras la ventaja dure. «Ganada» es (`LocalEngine.finishes`):
400 centipeones o más para Stockfish (una pieza de ventaja, más o menos; dos peones son unos 275) o un mate a la
vista; y en los finales de cinco piezas o menos, 150 (Stockfish valora bajo finales ganados como alfil y caballo
contra rey). No hace más difícil ganarle: cuando va igualado o perdiendo sigue cortado; solo deja de regalar las
tablas cuando ya ha ganado. Si se deshace una jugada, vuelve a empezar cortado.

Contra la mejor defensa (Stockfish entero), con 600 nodos (`tools/calibrar/experto/remate.py`; con 2.000 y 6.000
sale lo mismo, en `remate-3dic.txt`):

| Posición | Sin remate | Con remate |
|---|---|---|
| Rey y torre contra rey | sin ganar en 50 jugadas | mate en 14 |
| Rey y dama contra rey | sin ganar en 50 | mate en 9 |
| Dos alfiles contra rey | sin ganar en 50 | mate en 15 |
| Alfil y caballo contra rey | sin ganar en 50 | mate en 25 |
| Dama contra torre | sin ganar en 50 | mate en 22 |
| Torre y peón contra torre (Lucena) | sin ganar en 73 | mate en 23 |
| Rey y peón contra rey (ganado) | sin ganar en 74 | mate en 11 |
| Torre, caballo y dos peones contra rey | sin ganar en 100 | mate en 7 |
| Una pieza de más desde la apertura | pierde (contra Stockfish entero) | mate en 26 |

(Las jugadas bailan un poco de una medida a otra, porque el remate y la defensa van por tiempo.)

### Cuánto juegan (medido el 3 dic, Stockfish 18, un hilo)

Partidas contra el modo UCI_Elo del propio Stockfish (50 por emparejamiento, 20 aperturas, colores alternos;
`tools/calibrar/experto/partidas_sf.py`, resultados en `resultados-3dic.txt`), ya con el remate:

| Nodos | Contra | Puntos | Diferencia | Sale |
|---|---|---|---|---|
| **600** | UCI_Elo 2400 | 30,5 de 50 | +78 | 2478 |
| **600** | UCI_Elo 2700 | 15,5 de 50 | −139 | 2561 |
| **2.000** | UCI_Elo 2700 | 33,5 de 50 | +123 | 2823 |
| **2.000** | UCI_Elo 3000 | 9,5 de 50 | −252 | 2748 |
| **6.000** | UCI_Elo 3000 | 23,5 de 50 | −21 | 2979 |
| **6.000** | UCI_Elo 3190 (el máximo) | 16,5 de 50 | −123 | 3067 |

Entre ellos: 2.000 contra 600, 46,5 de 50; 6.000 contra 2.000, 42,5 de 50. Sin el remate salía casi lo mismo (600:
2470 y 2518; 2.000: 2749 y 2818; 6.000: 3028 y 3059): contra otro Stockfish las partidas se deciden antes de los
finales. Donde el remate se nota es contra «Muy difícil», que aguanta hasta el final.

Contra «Muy difícil», el rival más fuerte de la app (con sus 5 s por jugada, en el servidor de pruebas;
`tests/calibrar.gd --a 4 --b sfn:N`; las partidas de más de 80 jugadas cuentan como tablas):

| Nodos | Puntos de Stockfish | |
|---|---|---|
| 200, sin remate | 2 de 5 (0 ganadas, 4 tablas, 1 perdida) | Descartado como «Experto 1» |
| 600, sin remate | 7,5 de 10 (6 ganadas, 3 tablas, 1 perdida) | En otra tanda, unas «tablas» eran un final ganado sin rematar (torre, caballo y dos peones contra rey); con 2.000 nodos pasó lo mismo |
| **600, con remate** | **10 de 10** (las diez por mate, entre las jugadas 24 y 67) | `muy-dificil-sfn600-remate.json` |

Por eso «Experto 1» son 600 nodos y no 200, aunque 200 ya no fallaba ninguna jugada a la vista: contra el modo
UCI_Elo salía 2200, pero «Muy difícil» (que en sus 5 s revisa todas las jugadas hasta 4–6 de profundidad, sin
descartar ninguna a ojo) le aguantaba.

**El Elo de «Experto» en la app**: `"elo"` 2500, 2800 y 3000 (`rd` 100), lo que sale contra el modo UCI_Elo, que es
la escala del resto de la escalera. Cuenta para el nivel de juego del jugador y no se enseña. Hasta el 3 dic a
mediodía eran 2200, 2500 y 2800, fijados antes del remate, y se quedaban cortos. `"sf_elo"` (2200, 2500, 2800) ya
no es su fuerza: es solo la etiqueta con la que `Campeonato.level_for` reparte a los rivales del hotel (Viktor juega
con «Experto 3»; Mariana, Arjun, Sophie y Daisuke, con «Experto 2»; Isabel y Lin, con «Experto 1»), y no se ha
tocado para no cambiar ese reparto. Ninguna de estas cifras es Elo FIDE: es la escala de Stockfish (anclada a CCRL
40/4).

### Cómo se comprueba

- `tests/test_stockfish_app.gd` (en la CI, con un Stockfish simulado): cada escalón pide sus nodos, el 4 va sin
  límite, la primera jugada sale del libro sin preguntar al motor, cuándo remata y cuándo vuelve al cálculo cortado,
  y el pie de Opciones.
- `tests/test_pc.gd` (en el flujo de PC, con el Stockfish 16 de Ubuntu): una jugada cortada no se pasa de sus nodos
  y con la partida ganada remata.
- `tests/test_stockfish_real.gd` (a mano, con un Stockfish de verdad: `ACW_STOCKFISH=/ruta/stockfish`): no falla
  jugadas evidentes, no se pasa de sus nodos con el análisis a dos hilos, juega lo mismo tras un análisis que con el
  motor recién abierto, el análisis sigue a toda fuerza y los tres escalones dan mate con torre, con dama y con alfil
  y caballo contra la mejor defensa. Quitando el paso a un hilo, falla (comprobado).
- `android_motor/pruebas/probar.sh /ruta/stockfish`: lo mismo ejecutando de verdad el complemento de Android
  (`MotorStockfish.java`) en un PC. Es lo más cerca del móvil que se puede llegar sin móvil.
- **En el móvil** (lo único que no se puede comprobar desde aquí): al pie de Opciones,
  `Stockfish: OK (d21) · 34/34 · n=612` = responde, llega a profundidad 21 en 0,3 s, ha contestado 34 de las 34
  jugadas de «Experto» de la sesión y en la última jugada cortada calculó 612 posiciones (cerca de las de su
  escalón). `n=max` = su última jugada fue de remate. `Stockfish: ✗` = no responde; si `n` sale muy por encima de
  los nodos del escalón, el corte no funciona en ese aparato.

### Lo que queda sin saber

- Todo está medido con Stockfish 18 en un servidor; en el móvil va Stockfish 19 (otra red neuronal): la fuerza con
  los mismos nodos puede variar algo. Nada se ha probado en un móvil.
- «Experto 1» todavía falla jugadas únicas que piden calcular de tres a cinco jugadas (18 de 40): es lo que lo hace
  ganable. No regala nada a la vista.
- Contra personas no hay ninguna medida: un programa que calcula poco pero valora muy bien se le puede hacer más
  duro o más blando a una persona que lo que dicen estas partidas entre programas.

## Revisión del 9 dic: aperturas, cortes de tiempo y niveles

La revisión incorpora un repertorio de 14 líneas clásicas, comprobadas por posición y legalidad, y preferencias
moderadas de desarrollo al salir del libro. Los niveles Muy fácil usan como máximo la primera jugada; Fácil,
las tres primeras; los niveles propios desde Medio, las cinco primeras. Si la persona se desvía, el motor vuelve
a decidir. El repertorio no se usa en Stockfish, las pistas exactas ni las variantes de peones y War Chess.

Medio 1 y Medio 2 añaden `material_guard:120`: la compensación posicional no basta para justificar una pérdida
material inmediata. Se conserva `blunder:50` y ninguna jugada al azar. Si el reloj interrumpe el filtro, se revisa
el material amenazado para elegir una salida; antes ese corte podía volver a habilitar jugadas sin comprobar.
La búsqueda de capturas también propaga la interrupción. Estas protecciones reducen los errores comprobados;
no son una garantía de corrección táctica ante cualquier posición o corte de tiempo.

La calibración detectó que las dos primeras profundidades de Medio quedaban demasiado próximas: ambas usan
el mismo filtro táctico con mirada de dos medias jugadas y capturas. Se separan con ruido 60 en Medio 1 y 0 en
Medio 2, aplicado solo a candidatas que superan las protecciones. La comprobación de Medio 1 con ruido 60 pasó
las seis posiciones de referencia con 40 semillas cada una; la pérdida máxima de mirada corta fue de 30 cp,
y de 16 cp en las dos posiciones originales de Pablo. Ninguna repetición eligió los movimientos problemáticos.

Fácil 4 y el nuevo Medio 1 siguieron prácticamente empatados tras dos ajustes independientes. Se retira Fácil 4
del selector y sus nuevas elecciones normales pasan a Medio 1: quedan 12 niveles propios. El ID 1, su nombre y
sus valoraciones históricas se conservan; la guerra de peones del curso puede seguir usando ese perfil original.
Los cuatro niveles Experto mantienen sus parámetros. La medida y las partidas originales están documentadas en
[calibracion-rival.md](calibracion-rival.md).

## Límites y trabajo posterior

1. **«Experto»** sigue pendiente de una medición con Stockfish 19, la versión del móvil. Las mediciones propias
   del 9 dic usaron Stockfish 17.1 como rival de referencia y no recalibran Experto. También queda pasar al motor
   las jugadas anteriores, además de la posición, para que pueda reconocer las repeticiones.
2. **Las cifras son de partidas entre programas.** No hay una medición contra personas. Los niveles superiores
   que profundizan por tiempo pueden variar con el dispositivo; los intervalos publicados no recogen toda esa
   variación ni el sesgo de las tablas impuestas por el límite de medias jugadas.
3. **No se ha probado en un teléfono real.** Las comprobaciones automáticas y las exportaciones verifican el
   código y los paquetes; la experiencia en el móvil sigue necesitando esa comprobación.
4. **Los flujos de web y PC parten de `main`.** Cualquier trabajo propio que aún quede en ramas separadas debe
   incorporarse por separado; esta revisión no lo sustituye.
