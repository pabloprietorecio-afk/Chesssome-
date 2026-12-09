# Fuerza medida de los niveles del rival

Elo de Stockfish UCI_Elo (anclado a CCRL 40/4); no es Elo FIDE ni de Lichess. Desde el 30 nov la app ya no enseña
este número (se confundía con el Elo de las personas): se usa por dentro para el nivel de juego del jugador, para
elegir el rival de la espera online y para repartir los rivales de los campeonatos.

## Catálogo del 9 dic 2026: 12 niveles propios

Se unen **Fácil 4 y Medio 1** bajo el nombre Medio 1. Se conservan tres Muy fácil, tres Fácil, tres Medio, dos
Difícil y un Muy difícil, además de los cuatro Experto de Stockfish, que no cambian de parámetros.

La auditoría inicial de las aperturas y protecciones nuevas dejó Medio 1 y Medio 2 en 1416 y 1376: no había una
progresión fiable. El ajuste de ruido 90/0 separó esos medios, pero Fácil 4 y Medio 1 quedaron en 1257 y 1250
(12,5–11,5 en directo). El ajuste intermedio 60/0 volvió a dejarlos prácticamente iguales: 1247 y 1244, con
empate 12–12. Estas muestras no demuestran equivalencia universal, pero dos intentos independientes no dieron
una diferencia útil que justificara conservar ambos escalones.

Se mantiene Medio 1 con ruido 60, `blunder:50`, `material_guard:120` y sin jugadas al azar; Medio 2 usa ruido 0
con las mismas protecciones. La nueva frontera Fácil 3 → Medio 1 se comprobó después con 24 partidas nuevas:
**Medio 1 obtuvo 20 puntos de 24**. Ante Medio 2 obtuvo 5,5 de 24, y Medio 2 obtuvo 4,5 de 24 ante Medio 3.

### Medida final

[Informe completo y partidas](../tools/calibrar/pruebas/auditoria-9dic-final/README.md), ejecución
[48206357451](https://github.com/pabloprietorecio-afk/Chesssome-/actions/runs/48206357451): **50 tandas, 20
emparejamientos y 408 partidas reales**. Se midieron 13 perfiles; el ID 1 retirado permanece como referencia
independiente en el ajuste, con Elo 1233 ±108. Sus partidas no se convierten en partidas del ID 10.

| Nivel activo | ID estable | Elo interno | Margen (±) | RD aplicado |
|---|---:|---:|---:|---:|
| Muy fácil 1 | 5 | **35** | 403 | 201.7 |
| Muy fácil 2 | 6 | **150** | 376 | 187.9 |
| Muy fácil 3 | 0 | **250** | 347 | 173.4 |
| Fácil 1 | 7 | **538** | 290 | 145.2 |
| Fácil 2 | 8 | **801** | 227 | 113.6 |
| Fácil 3 | 9 | **1042** | 146 | 73.2 |
| Medio 1 | 10 | **1252** | 98 | 48.9 |
| Medio 2 | 11 | **1417** | 101 | 50.7 |
| Medio 3 | 2 | **1635** | 111 | 55.5 |
| Difícil 1 | 12 | **1809** | 134 | 66.8 |
| Difícil 2 | 3 | **1925** | 136 | 67.9 |
| Muy difícil | 4 | **1962** | 153 | 76.5 |

Las diferencias de las tres fronteras revisadas son: Fácil 3 → Medio 1, **210 ±126**; Medio 1 → Medio 2,
**165 ±113**; Medio 2 → Medio 3, **218 ±121**. Sus intervalos quedan por encima de cero bajo el modelo. Todos
los valores centrales del catálogo activo están ordenados; las diferencias entre los dos primeros Muy fácil,
entre Muy fácil 2/3 y entre los niveles superiores más próximos siguen sin resolverse con estas muestras.
No se ordenaron ni desplazaron los Elo a mano.

### Datos, método y límites

- 264 partidas originales sin los IDs 10/11, 48 de Medio 2 con ruido 0, 72 de Medio 1 con ruido 60 y las 24
  partidas nuevas de Fácil 3 contra Medio 1. Los ensayos locales y las partidas del candidato descartado de
  Medio 1 con ruido 90 no entran en el ajuste. Los archivos originales se conservan con sus huellas y procedencia.
- Godot 4.7.2 y Stockfish 17.1; anclajes UCI_Elo 1320, 1600 y 2000, reloj de Stockfish 60 s + 0,6 s y colores
  alternados sobre 12 aperturas. Se mantiene el límite de **160 medias jugadas después de la apertura**, no
  160 jugadas completas. Hubo 39 tablas por ese límite (9,56 %); pueden sesgar la estimación.
- El estimador usa una tabla virtual por pareja, no una por archivo, y la inversa de la matriz de información
  completa. La versión anterior utilizaba una aproximación diagonal que subestimaba la incertidumbre propagada
  entre niveles. Por eso los márgenes de los perfiles alejados de Stockfish son ahora mucho mayores.
- `elo` es la estimación redondeada al entero y `rd` el error típico redondeado a una décima. Los márgenes son
  ±2 errores típicos condicionados al modelo, no una garantía de cobertura ni una medida contra personas.
  No incluyen toda la incertidumbre de aperturas, anclajes ni dispositivos. Las cifras bajas extrapoladas
  por debajo de 1320 deben interpretarse con especial cautela.
- El arnés conserva los parámetros no sobrescritos de un candidato, valida ambos oponentes y aborta si aparece
  una jugada ilegal o un fallo de Stockfish. Los totales y motivos de final son coherentes en las 408 partidas.
  Esa comprobación no reconstruye todas las secuencias legales; las repeticiones antiguas no tienen registro de
  jugadas suficiente para reconstruirlas.

### Compatibilidad del catálogo

Los 17 slots físicos de `Bot.LEVELS` no se reordenan ni se borran. Las nuevas elecciones normales de Fácil 4
(ID 1) se resuelven a Medio 1 (ID 10); el historial conserva ID, nombre y `rival_elo`/`rival_rd` de su día.
`elo0` y `rd0`, anteriores al 3 dic, siguen congelados. La prueba de historial cubre los 13 IDs propios,
partidas anteriores y posteriores a las instantáneas y un historial mixto de 78 partidas.

El selector, la espera online y el límite de la demo usan el catálogo activo. Las preferencias guardadas se
normalizan sin sobrescribir una elección explícita de Medio; el campeonato conserva los candidatos del rango
histórico antes de convertir el ID retirado a su sustituto. Los cursos normales usan el alias; las variantes
como guerra de peones mantienen su configuración original, porque esta calibración solo mide ajedrez normal.

### Recalibraciones posteriores

El flujo manual `calibrar-bot.yml` mide por defecto los **12 niveles activos en 17 emparejamientos y 336 partidas
nuevas**, incluida la frontera 9 → 10. No mezcla resultados históricos; exige todos los perfiles y conexión con
los anclajes, y solo ajusta cuando terminan correctamente todas las tandas. Una matriz personalizada puede
cambiar el tamaño de muestra, pero debe conservar esa cobertura y superar la validación. Los candidatos se
archivan aparte. Cada ejecución y reintento identifica su cohorte; el informe se conserva como artefacto, y la
publicación de una versión preliminar de calibración se limita a `main`. El flujo experimental no se integra.

## Escalera histórica del 3 dic 2026

Los valores y márgenes siguientes documentan lo que llevaba la app ese día. Se conservan para interpretar
las partidas antiguas; los márgenes se calcularon con el método anterior y no sustituyen la incertidumbre actual.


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
