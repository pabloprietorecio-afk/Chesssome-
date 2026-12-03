# Fuerza medida de los niveles del rival

Elo de Stockfish UCI_Elo (anclado a CCRL 40/4); no es Elo FIDE ni de Lichess. Desde el 30 nov la app ya no enseña
este número (se confundía con el Elo de las personas): se usa por dentro para el nivel de juego del jugador, para
elegir el rival de la espera online y para repartir los rivales de los campeonatos.

## Escalera del 3 dic 2026 (medida entera)

El 3 dic se cambió la manera de equivocarse del rival (`docs/errores-rival.md`): desde «Medio 1» ningún nivel regala
material a la vista y cada nivel acaba siempre su profundidad. Ese mismo día se volvió a medir la escalera entera
con el flujo de GitHub (ejecución 47069032520: 22 emparejamientos, 632 partidas, 945 minutos de Actions), y el
ajuste (`tools/calibrar/ajustar.py`) junta esas tandas con las que no se repitieron.

| Nivel | Índice | Elo | Margen (±) | Profundidad | Ruido | Al azar | Regala a la vista, como mucho | Antes de medir (provisional o de noviembre) |
|---|---|---|---|---|---|---|---|---|
| Muy fácil 1 | 5 | **106** | 101 | 1 | 300 | 0.57 | sin límite | 132 |
| Muy fácil 2 | 6 | **265** | 78 | 1 | 250 | 0.47 | sin límite | 276 |
| Muy fácil 3 | 0 | **382** | 81 | 1 | 200 | 0.35 | sin límite | 447 |
| Fácil 1 | 7 | **653** | 80 | 1 | 130 | 0.22 | sin límite | 672 |
| Fácil 2 | 8 | **889** | 84 | 2 | 100 | 0.18 | sin límite | 867 |
| Fácil 3 | 9 | **1073** | 94 | 2 | 75 | 0.1 | una torre (550) en un despiste | 1041 (antes del 3 dic, 1009) |
| Fácil 4 | 1 | **1193** | 62 | 2 | 60 | 0.06 | una pieza menor (350) en un despiste | 1241 (1164) |
| Medio 1 | 10 | **1306** | 66 | 1 | 30 | 0 | medio peón (50) | 1348 (1229) |
| Medio 2 | 11 | **1360** | 63 | 2 | 30 | 0 | medio peón (50) | 1417 (1442) |
| Medio 3 | 2 | **1552** | 66 | 3 | 20 | 0 | medio peón (50) | 1567 (1626) |
| Difícil 1 | 12 | **1725** | 78 | 4 | 12 | 0 | medio peón (50) | 1675 (1733) |
| Difícil 2 | 3 | **1786** | 82 | 4 a 6 (3 s) | 0 | 0 | medio peón (50) | 1828 |
| Muy difícil | 4 | **1892** | 91 | 4 a 12 (5 s) | 0 | 0 | medio peón (50) | 1920 |

- **La escalera sale ordenada**, y cada nivel gana a su vecino de abajo en las partidas directas. Los escalones más
  cortos son «Medio 1» → «Medio 2» (54 puntos; en directo, 19 a 13 para «Medio 2») y
  «Difícil 1» → «Difícil 2» (61 puntos; en directo, 17,5 a 6,5): los márgenes se solapan, pero el orden lo dan las
  partidas directas, que es lo que nota el jugador.
- **Ningún nivel se ha movido más de 65 puntos** respecto a lo que llevaba la app. Los Elo de los seis niveles
  cambiados dejan de ser provisionales.
- **En la app** (`Bot.LEVELS`): `elo` = el de esta tabla y `rd` = la mitad del margen. Todos los niveles guardan en
  `elo0`/`rd0` la fuerza que tenían antes del 3 dic, con la que cuentan las partidas guardadas hasta entonces; las
  nuevas llevan la del día (`rival_elo`). Volver a medir no mueve el nivel de juego ya ganado.
- **La escala no es transitiva.** «Medio 3» saca 16,5 de 24 a Stockfish 1320 y 13,5 de 24 a Stockfish 1600, pero
  solo 6 de 32 a «Difícil 1». Contra un rival que regala material al azar, como Stockfish limitado, no regalar nada
  pesa más que calcular; entre dos que no regalan, manda quién calcula más.
- **Lo que no dice esta medida:** es un servidor de GitHub y Stockfish 16; en un móvil lento «Difícil 2» y «Muy
  difícil» (los únicos que aún dependen del tiempo por encima de su profundidad 4) pueden jugar algo peor. Y sigue
  sin haber ninguna medida contra personas.
- **«Experto»** no entra en este ajuste (juega Stockfish 19 cortado por nodos; medido aparte con Stockfish 18, ver
  `docs/errores-rival.md`): `elo` 2500, 2800 y 3000.

### Emparejamientos del ajuste (3 dic)

| A | B | Puntos de A | Partidas |
|---|---|---|---|
| Muy fácil 3 | Fácil 1 | 7.5 | 40 |
| Fácil 4 | Medio 1 | 11.0 | 32 |
| Fácil 4 | sf:1320 | 7.5 | 24 |
| Medio 3 | Medio 2 | 19.0 | 24 |
| Medio 3 | Difícil 1 | 6.0 | 32 |
| Medio 3 | sf:1320 | 16.5 | 24 |
| Medio 3 | sf:1600 | 13.5 | 24 |
| Difícil 2 | Muy difícil | 10.0 | 24 |
| Difícil 2 | sf:1320 | 23.5 | 24 |
| Difícil 2 | sf:1600 | 12.5 | 24 |
| Muy difícil | sf:1600 | 18.0 | 24 |
| Muy difícil | sf:2000 | 12.5 | 24 |
| Muy fácil 1 | Muy fácil 3 | 3.0 | 24 |
| Muy fácil 1 | Muy fácil 2 | 12.0 | 40 |
| Muy fácil 2 | Muy fácil 3 | 15.0 | 40 |
| Muy fácil 2 | Fácil 1 | 1.0 | 24 |
| Fácil 1 | Fácil 2 | 5.0 | 32 |
| Fácil 2 | Fácil 1 | 24.5 | 32 |
| Fácil 2 | Fácil 3 | 8.0 | 32 |
| Fácil 3 | Fácil 4 | 10.5 | 32 |
| Medio 1 | Fácil 4 | 17.0 | 24 |
| Medio 1 | Medio 2 | 13.0 | 32 |
| Medio 1 | sf:1320 | 11.0 | 24 |
| Medio 2 | Fácil 4 | 16.5 | 24 |
| Medio 2 | Medio 3 | 6.5 | 32 |
| Medio 2 | sf:1320 | 16.0 | 24 |
| Difícil 1 | Difícil 2 | 6.5 | 24 |
| Difícil 1 | sf:1320 | 21.5 | 24 |
| Difícil 1 | sf:1600 | 18.0 | 24 |

### Tandas del 3 dic en local (antes de la medida en GitHub)

Las que tienen el mismo emparejamiento y orden que una de GitHub quedaron sustituidas por ella; las demás siguen
en el ajuste.

| A | B | Puntos de A | Partidas |
|---|---|---|---|
| Fácil 2 | Fácil 3 | 4.0 | 24 |
| Fácil 3 | Fácil 4 | 5.5 | 24 |
| Fácil 4 | sf:1320 | 6.0 | 16 |
| Medio 1 | Fácil 4 | 17.0 | 24 |
| Medio 1 | Medio 2 | 7.0 | 24 |
| Medio 1 | sf:1320 | 10.0 | 16 |
| Medio 2 | Fácil 4 | 16.5 | 24 |
| Medio 2 | sf:1320 | 11.0 | 16 |
| Medio 3 | Medio 2 | 19.0 | 24 |
| Medio 3 | sf:1320 | 15.5 | 16 |
| Medio 3 | Difícil 1 | 4.0 | 24 |

Las tandas de noviembre de los niveles que han cambiado están en `tools/calibrar/pruebas/antes-3dic/`.

## Escalera del 17 nov 2026 (la de antes)

13 niveles en los cinco grupos de siempre (decisión de Pablo, 17 nov 2026: Muy fácil 1–3, Fácil 1–4, Medio 1–3,
Difícil 1–2 y Muy difícil; Medio 1 hacia 1200). Los cinco niveles de siempre no cambiaron de parámetros: son el
último escalón de su grupo. Su Elo sí se movió un poco con las partidas nuevas (más datos, mismo ajuste).

| Nivel | Índice | Elo | Margen (±) | Profundidad | Ruido | Al azar | Piensa (s) |
|---|---|---|---|---|---|---|---|
| Muy fácil 1 | 5 | 132 | 102 | 1 | 300 | 0.57 | 0.6 |
| Muy fácil 2 | 6 | 276 | 80 | 1 | 250 | 0.47 | 0.6 |
| Muy fácil 3 | 0 | 447 | 81 | 1 | 200 | 0.35 | 0.6 |
| Fácil 1 | 7 | 672 | 89 | 1 | 130 | 0.22 | 0.8 |
| Fácil 2 | 8 | 867 | 96 | 2 | 100 | 0.18 | 1.0 |
| Fácil 3 | 9 | 1009 | 82 | 2 | 75 | 0.1 | 1.0 |
| Fácil 4 | 1 | 1164 | 77 | 2 | 60 | 0.06 | 1.0 |
| Medio 1 | 10 | 1229 | 73 | 3 | 110 | 0.05 | 1.5 |
| Medio 2 | 11 | 1442 | 91 | 3 | 45 | 0.01 | 1.5 |
| Medio 3 | 2 | 1626 | 78 | 4 | 12 | 0.0 | 2.0 |
| Difícil 1 | 12 | 1733 | 84 | 4 | 0 | 0.0 | 2.5 |
| Difícil 2 | 3 | 1828 | 75 | 6 | 0 | 0.0 | 3.0 |
| Muy difícil | 4 | 1920 | 91 | 12 | 0 | 0.0 | 5.0 |

## Cómo se midió

- Partidas de cada nivel contra sus vecinos y, desde Medio 1, contra Stockfish con UCI_Elo 1320, 1600 y 2000
  (reloj de Stockfish 60 s + 0,6 s; el rival de la app con sus tiempos). Stockfish no baja de 1320: por debajo, la
  escala sale solo de las partidas entre niveles y es menos precisa.
- Ajuste por máxima verosimilitud de todas las tandas a la vez (tools/calibrar/ajustar.py sobre
  tools/calibrar/resultados). Margen = ±2 errores típicos; en la app, rd = la mitad.
- 15-16 nov: los cinco niveles de siempre (runs 43755392831 y 43763802148, Stockfish 16).
- 17 nov: los escalones nuevos, en tres rondas (runs 43981405753, 43992453813 y 43999764358; Stockfish 17.1 en los
  servidores de GitHub desde la segunda). Las dos primeras sirvieron para ajustar parámetros: lo que se descartó
  está en tools/calibrar/pruebas. Las tandas de las rondas 2 y 3 se reconstruyeron de la línea «HECHO» de cada
  registro.
- En un móvil, los niveles con tope de tiempo (sobre todo Difícil 2 y Muy difícil) pueden jugar algo peor que en
  el servidor.

## Tandas

| A | B | Puntos de A | Partidas |
|---|---|---|---|
| Muy fácil 3 | Fácil 4 | 0.0 | 24 |
| Muy fácil 3 | Fácil 1 | 9.0 | 40 |
| Fácil 4 | Medio 3 | 0.0 | 24 |
| Fácil 4 | sf:1320 | 5.0 | 16 |
| Medio 3 | Difícil 2 | 5.0 | 24 |
| Medio 3 | sf:1320 | 19.0 | 24 |
| Difícil 2 | Muy difícil | 9.5 | 24 |
| Difícil 2 | sf:1320 | 23.5 | 24 |
| Difícil 2 | sf:1600 | 17.0 | 24 |
| Muy difícil | sf:1600 | 15.0 | 24 |
| Muy difícil | sf:2000 | 16.0 | 24 |
| Muy fácil 1 | Muy fácil 3 | 3.0 | 24 |
| Muy fácil 1 | Muy fácil 2 | 12.0 | 40 |
| Muy fácil 2 | Muy fácil 3 | 11.5 | 40 |
| Muy fácil 2 | Fácil 1 | 1.0 | 24 |
| Fácil 2 | Fácil 1 | 24.5 | 32 |
| Fácil 2 | Fácil 3 | 9.5 | 32 |
| Fácil 3 | Fácil 4 | 9.0 | 32 |
| Fácil 3 | Medio 1 | 5.0 | 24 |
| Medio 1 | Fácil 4 | 18.5 | 32 |
| Medio 1 | Medio 2 | 5.0 | 24 |
| Medio 1 | sf:1320 | 9.5 | 24 |
| Medio 2 | Medio 3 | 4.0 | 24 |
| Medio 2 | sf:1320 | 18.0 | 24 |
| Difícil 1 | Medio 3 | 16.5 | 24 |
| Difícil 1 | Difícil 2 | 8.0 | 24 |
| Difícil 1 | sf:1600 | 16.5 | 24 |
