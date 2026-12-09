# Fuerza medida de los niveles del rival

Elo de Stockfish UCI_Elo (anclado a CCRL 40/4); no es Elo FIDE ni de Lichess.

Margen: ±2 errores típicos, usando la covarianza completa entre los niveles.
Aproximación local condicional al modelo; no incluye incertidumbre del anclaje, dependencia de aperturas ni sesgo por límite de jugadas.

| Nivel | Elo | Margen (±) |
|---|---:|---:|
| Muy fácil 1 | 35 | 403 |
| Muy fácil 2 | 150 | 376 |
| Muy fácil 3 | 250 | 347 |
| Fácil 1 | 538 | 290 |
| Fácil 2 | 801 | 227 |
| Fácil 3 | 1042 | 146 |
| Medio 1 | 1252 | 98 |
| Medio 2 | 1417 | 101 |
| Medio 3 | 1635 | 111 |
| Difícil 1 | 1809 | 134 |
| Difícil 2 | 1925 | 136 |
| Muy difícil | 1962 | 153 |

## Perfiles de referencia retirados del catálogo

Sus partidas conservan su ID y participan en el ajuste; no son escalones ofrecidos ni se atribuyen a su sustituto.

| Perfil histórico | ID | Elo | Margen (±) |
|---|---:|---:|---:|
| Fácil 4 | 1 | 1233 | 108 |

## Diferencias entre vecinos

Los intervalos de diferencias usan también la covarianza; no se deducen del solapamiento de los intervalos individuales.

| Inferior → Superior | Diferencia Elo | Margen (±) | Ascenso resuelto por el modelo |
|---|---:|---:|---|
| Muy fácil 1 → Muy fácil 2 | 115.2 | 146.7 | No |
| Muy fácil 2 → Muy fácil 3 | 100.0 | 144.8 | No |
| Muy fácil 3 → Fácil 1 | 288.1 | 189.5 | Sí |
| Fácil 1 → Fácil 2 | 263.4 | 180.9 | Sí |
| Fácil 2 → Fácil 3 | 240.8 | 173.7 | Sí |
| Fácil 3 → Medio 1 | 209.9 | 126.0 | Sí |
| Medio 1 → Medio 2 | 165.2 | 112.8 | Sí |
| Medio 2 → Medio 3 | 217.8 | 121.1 | Sí |
| Medio 3 → Difícil 1 | 174.0 | 147.1 | Sí |
| Difícil 1 → Difícil 2 | 115.6 | 150.5 | No |
| Difícil 2 → Muy difícil | 37.6 | 153.0 | No |

## Datos utilizados

50 tandas y 408 partidas reales; las tablas virtuales no se incluyen en ese total.
408 resultados coherentes con el motivo de final registrado; 0 partidas sin detalle y 0 con motivo de final sin comprobar.
Coherencia de cantidades, puntuaciones y motivos de final declarados; no reconstruye la secuencia legal de jugadas.
39 tablas impuestas por el límite de medias jugadas (9.56 %). Son resultados truncados y pueden sesgar la fuerza medida.

14 tandas no registran toda la procedencia del motor y del arnés; el detalle está en el JSON.

No se registró la configuración efectiva en alguna tanda de los niveles: 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12.

Justificación explícita para combinar procedencias: Se conserva íntegra la cohorte de 384 partidas validada en eee365737c9b6694bd59a093a191eeb4bf774840: 264 del motor original 434eedc sin los IDs 10 y 11, 48 de 62b962 con Medio 2 de ruido 0 y 72 de eee365 con Medio 1 de ruido 60. Sin cambiar ningún parámetro del motor, se añaden 24 partidas independientes entre Fácil 3 (ID 9) y Medio 1 (ID 10), nueva frontera del catálogo de 12 niveles al retirar Fácil 4. El ID 1 sigue medido como perfil histórico; no se renombra ni se atribuyen sus partidas al ID 10. Se conservan las reglas, aperturas, límite de 160 medias jugadas y Stockfish 17.1.

## Emparejamientos

| A | B | Puntos de A | Partidas |
|---|---|---:|---:|
| Muy fácil 3 | Muy fácil 2 | 15.5 | 24 |
| Muy fácil 3 | Fácil 1 | 3.5 | 24 |
| Fácil 4 | Medio 1 | 12.0 | 24 |
| Fácil 4 | Fácil 3 | 17.0 | 24 |
| Fácil 4 | sf:1320 | 9.5 | 24 |
| Medio 3 | Medio 2 | 19.5 | 24 |
| Medio 3 | Difícil 1 | 1.0 | 12 |
| Medio 3 | sf:1600 | 12.5 | 20 |
| Difícil 2 | Difícil 1 | 8.5 | 12 |
| Difícil 2 | Muy difícil | 5.0 | 12 |
| Difícil 2 | sf:2000 | 4.5 | 12 |
| Muy difícil | sf:2000 | 5.0 | 12 |
| Muy fácil 1 | Muy fácil 2 | 8.0 | 24 |
| Fácil 1 | Fácil 2 | 4.0 | 24 |
| Fácil 2 | Fácil 3 | 4.5 | 24 |
| Fácil 3 | Medio 1 | 4.0 | 24 |
| Medio 1 | Medio 2 | 5.5 | 24 |
| Medio 1 | sf:1320 | 10.0 | 24 |
| Medio 2 | sf:1320 | 15.0 | 24 |
| Difícil 1 | sf:1600 | 11.0 | 16 |
