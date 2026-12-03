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

Pablo (3 dic): «Ya dudo de que el nivel experto lo sea de verdad. Y no sé cómo comprobarlo.»

- **Qué es.** Los escalones 1, 2 y 3 son Stockfish 19 con `UCI_LimitStrength` y `UCI_Elo` 2100, 2400 y 2700; el 4,
  Stockfish sin límite. Según la propia documentación de Stockfish, ese modo lo hace jugar peor «eligiendo
  adrede jugadas subóptimas»: saca al menos cuatro candidatas y les suma un empujón al azar, mayor cuanto más
  bajo el nivel, y elige en la profundidad 1 + nivel. Con su fórmula (`src/search.h`, etiqueta `sf_19`), 2100 es
  nivel 4,6 (elige en profundidad 5), 2400 es 6,1 (profundidad 7) y 2700 es 8,9 (profundidad 9).
- **Medido** (3 dic, Stockfish 18, mismo mecanismo; 60 posiciones de partidas del rival en las que una sola jugada
  es buena: la segunda es 2,5 peones peor o más, confirmado a profundidad 20; con los tiempos de la app):

  | | Falla la única jugada buena |
  |---|---|
  | Experto 1 (2100, 1,5 s) | 9 de 120 (7,5 %) |
  | Experto 2 (2400, 1,5 s) | 4 de 120 (3,3 %) |
  | Experto 3 (2700, 2 s) | 0 de 120 |
  | Experto 4 (sin límite, 2 s) | 0 de 60 |
  | Sin límite, cortado en 3.000 nodos | 0 de 60 |
  | Sin límite, cortado en 300 nodos | 3 de 60 (5 %) |

  Es decir: «Experto 1» y «Experto 2» sí cometen errores gruesos a propósito (no comerse una pieza, no retirar la
  atacada), cosa que no hace un jugador experto. «Experto 3» no falló ninguna de estas, aunque por diseño sigue
  eligiendo a veces jugadas algo peores. «Experto 4» es Stockfish entero.
- **Lo que no se puede comprobar desde aquí:** que en un móvil concreto Stockfish arranque y conteste. Si falla, la
  app pone a jugar al rival propio sin avisar. Desde el 3 dic se ve al pie de Opciones:
  `Stockfish: OK (d21) · 34/34` = responde, llega a profundidad 21 en 0,3 s y ha contestado 34 de las 34 jugadas de
  «Experto» de la sesión; `Stockfish: ✗` = no responde.
- **Propuesta (sin hacer, a decidir por Pablo):** que «Experto» no use el modo de errores adrede, sino Stockfish a
  toda fuerza con el cálculo limitado (nodos), que no regala nada y se equivoca solo por no ver lo bastante lejos.
  Hay que medir qué límites dan cuatro escalones bien separados y tocar el complemento de Android
  (`android_motor/MotorStockfish.java`), que solo se puede probar en un móvil.

## Pendiente

1. **Volver a medir la escalera entera** con el flujo de GitHub (con el repositorio público no gasta minutos). El
   Elo de los seis niveles cambiados es provisional (`docs/calibracion-rival.md`). Tandas:
   `[{"a":5,"b":"6","n":40},{"a":6,"b":"0","n":40},{"a":0,"b":"7","n":40},{"a":7,"b":"8","n":32},{"a":8,"b":"9","n":32},{"a":9,"b":"1","n":32},{"a":1,"b":"10","n":32},{"a":10,"b":"11","n":32},{"a":11,"b":"2","n":32},{"a":2,"b":"12","n":32},{"a":12,"b":"3","n":24},{"a":3,"b":"4","n":24},{"a":1,"b":"sf:1320","n":24},{"a":10,"b":"sf:1320","n":24},{"a":11,"b":"sf:1320","n":24},{"a":2,"b":"sf:1320","n":24},{"a":2,"b":"sf:1600","n":24},{"a":12,"b":"sf:1320","n":24},{"a":12,"b":"sf:1600","n":24},{"a":3,"b":"sf:1600","n":24},{"a":4,"b":"sf:1600","n":24},{"a":4,"b":"sf:2000","n":24}]`
2. **«Experto»**: la propuesta de arriba.
3. **Las aperturas del rival.** No es un error de material, pero se ve raro: su evaluación valora 1.e4 igual que
   1.f4 y peor que 1.a4 (en la posición inicial, a profundidad 2: Cc3 y Cf3, 0; Ca3 y Ch3, −16; a4 y h4, −31;
   e4, d4 y f4, −37), y el ruido de los niveles bajos y medios hace el resto. En la partida de Pablo, «Medio 2»
   llevaba a4, h4 y los caballos en g3 y g5 en la jugada 9. Arreglo posible: un libro de aperturas pequeño y
   comprobado, y enseñar a la evaluación a valorar el centro. Cambia la fuerza de todos los niveles: mejor hacerlo
   junto con la medida del punto 1.
4. **Ramas `web` y `pc`**: el arreglo está en `main`; hay que llevarlo a las dos.
5. **En el móvil no se ha probado nada**: todo lo de arriba se ha medido en un servidor.
