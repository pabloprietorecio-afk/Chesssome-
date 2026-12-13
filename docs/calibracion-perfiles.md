# Calibración de perfiles híbridos Medio 2 a Muy difícil

12 de diciembre de 2026 · Godot 4.7 headless · Stockfish 18 en Linux (la app lleva Stockfish 19)

Los perfiles de producción de Medio 2 a Muy difícil no tenían calibración medida y jugaban
más fuertes que su Elo declarado (medición previa del mismo día: Medio 2 +112, Medio 3 +394,
Difícil 1 +177, Difícil 2 +104, Muy difícil +280 contra el rival interno del mismo nivel).
Esta rama ajusta solo los parámetros de `LocalEngine.PROFILES` —variantes, nodos, porcentaje
de exploración y pérdida máxima superficial— iterando medir → ajustar → medir, sin tocar el
diseño (MultiPV, exploración uniforme, filtros de material inmediato y repetición, historial
UCI, remate) ni el Elo de `Bot.LEVELS`. Medio 1 no cambia.

## Método

Réplica local fiel de `PROFILES` + `play_level()` sobre un puente MultiPV equivalente,
contra el rival interno del mismo nivel con historial. 18 aperturas, parejas con colores
invertidos, triple repetición y 50 jugadas como tablas, tope de 160 medias jugadas tras la
apertura. Intervalos Wilson del 95 %. La validación final usa semillas nuevas, no las de
las tandas de ajuste. Sin fallbacks del híbrido en ninguna partida contada.

Sesgos: Stockfish 18 aquí frente a 19 en la app (el híbrido real es algo más fuerte que lo
medido); el interno de Difícil 2 y Muy difícil profundiza por tiempo y corrió con dos
procesos en paralelo en una máquina de ~1,5 CPU, algo más débil que en un móvil, lo que
infla al híbrido en esos dos niveles. La réplica toma la principal de la profundidad
completa; producción usa el bestmove, que puede venir de una iteración incompleta.

## Perfiles antes y después

[variantes, nodos, % explorar, pérdida máxima cp]

| Nivel | Antes | Después |
|---|---|---|
| Medio 2 | [7, 1050, 43, 85] | **[10, 1200, 58, 120]** |
| Medio 3 | [6, 1000, 35, 65] | **[8, 1100, 50, 100]** |
| Difícil 1 | [5, 950, 26, 48] | **[6, 1000, 46, 88]** |
| Difícil 2 | [4, 900, 18, 32] | **[5, 950, 30, 55]** |
| Muy difícil | [3, 850, 10, 20] | **[4, 900, 28, 52]** |

## Validación final (semillas nuevas)

| Nivel | Partidas | Marcador | Elo estimado [IC95] | Declarado |
|---|---|---|---|---|
| Medio 2 | 48 | 24,5 (24G 1lím 23P) | 1424 [1327, 1521] | 1417 |
| Medio 3 | 24 | 13 (13G 11P) | 1664 [1528, 1800] | 1635 |
| Difícil 1 | 32 | 17 (15G 2T 2lím 13P) | 1831 [1712, 1949] | 1809 |
| Difícil 2 | 24 | 15 (14G 1T 1lím 8P) | 2014 [1874, 2154] | 1925 |
| Muy difícil | 24 | 12,5 (12G 1T 11P) | 1976 [1841, 2112] | 1962 |

Sumando las tandas de ajuste con el mismo perfil final: Medio 3, 34,5/72 → 1621
[1541, 1700]; Difícil 1, 33/64 → 1820 [1736, 1904]; Difícil 2, 28/48 → 1983 [1885, 2082].
Difícil 2 es el nivel que queda más por encima (+58 combinado), con el intervalo cubriendo
el declarado y el sesgo de contención a su favor en la medición.

Recorrido de ajuste: Medio 2 con [10, 1200, 62, 130] dio 1336 y con [10, 1200, 54, 112]
dio 1529; el perfil final interpola entre ambos. Difícil 1 con [6, 1000, 38, 72] dio 1909
y con [6, 1000, 46, 88] dio 1809 en la tanda de ajuste. Muy difícil con [4, 900, 26, 48]
dio 2035 y se debilitó un punto para la validación.

## Jugadas evidentes

Batería de jugadas únicas (60 posiciones, segunda jugada ≥2,5 peones peor, 6 repeticiones):
Medio 2 híbrido falla a la vista 15/330 (4,5 %) frente a 18/330 (5,5 %) del interno;
Medio 3 híbrido 14/330 (4,2 %) frente a 18/330 (5,5 %). Bajar la fuerza explorando más no
dispara los regalos a la vista: el filtro de material inmediato los sigue conteniendo.

## Antes de producción

Confirmar con Stockfish 19 (aquí 18), probar en móvil real latencia y batería con los
nodos nuevos (900–1200, parecidos a los de producción) y, si se quiere afinar Difícil 2,
una tanda sin contención de CPU. Los tests de la copia de `main` no se ejecutaron en esta
calibración; el cambio es solo de constantes en `PROFILES` y ningún test fija sus valores
(`test_stockfish_app.gd` lee el perfil del propio código).
