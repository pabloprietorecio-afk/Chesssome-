# Transición de Fácil 3 a Medio 1

12 de diciembre de 2026 · Godot 4.7.2 · Stockfish 19 en Linux

Fácil 3 usa el motor interno a profundidad 2. Su ruido baja de 75 a 55 y su probabilidad de despiste pasa del 10 % al 3,5 %. Conserva el límite de 550 centipeones durante los despistes. Medio 1 pide a Stockfish hasta 15 variantes y 1500 nodos. En el primer movimiento de cada color considera hasta cinco variantes. Al explorar alternativas permite una diferencia material inmediata de 115 centipeones si la principal no gana material, y mantiene 50 si lo gana. Se mantienen los filtros de repetición y el remate.

## Método

Se alternaron colores por apertura, con el historial reversible y los perfiles del juego. Cada partida usa semillas distintas y un hilo de Stockfish. El límite es de 160 medias jugadas después de la apertura. Los resultados de la tabla son del nivel superior. El fichero [transicion-12dic.json](../tools/calibrar/pruebas/transicion-12dic.json) contiene las jugadas UCI, el color del superior y el resultado de cada partida. Los identificadores son locales a cada tanda. La búsqueda de remate depende del tiempo y puede variar entre dispositivos.

| Tanda | Perfil de Medio 1 | Resultado |
|---|---|---|
| initial | Original, 8 variantes y 1100 nodos | 12 victorias |
| trial | 13 variantes y 1350 nodos, Fácil 3 con 5 % de despistes y filtro de 125 cp | 11 victorias y 1 tabla |
| finaltrial + valid | 17 variantes y 1800 nodos, Fácil 3 con 3,5 % de despistes | 12 victorias y 12 derrotas |
| mid + midval | 15 variantes y 1500 nodos | 15 victorias y 9 derrotas |
| capture | Perfil elegido con protección de ganancias y salida acotada | 14 victorias y 10 derrotas |
| hold | Seis aperturas reservadas con los dos colores | 11 victorias y 1 derrota |
| repeatval | Mismas aperturas de validación con otras semillas | 9 victorias y 3 derrotas |
| neighborlo | Fácil 3 frente a Fácil 2 | 6 victorias |
| neighborhi | Medio 2 frente a Medio 1 | 6 victorias |

El resultado del perfil elegido fue 34 de 48 (70,8 %). En las 12 partidas con las aperturas y semillas originales pasó de 12 a 6 victorias. En las seis aperturas reservadas obtuvo 20 de 24, por lo que la diferencia depende de la apertura y la semilla. Las muestras con niveles vecinos solo comprueban el orden y sugieren revisar esos dos saltos por separado. Se conservan las puntuaciones históricas, ya que las partidas relativas entre niveles no permiten asignar Elo absolutos. Se reprodujeron las 132 partidas guardadas para comprobar legalidad y resultados. La única tabla fue por triple repetición en un candidato descartado.

## Repetir las tandas con el perfil elegido

Desde la raíz, con ACW_STOCKFISH apuntando al ejecutable de Stockfish 19, ejecutar una pareja por proceso para reproducir el arranque en frío de cada apertura.

```bash
for i in {0..17} {30..35}; do
  godot --headless --path godot -s tests/calibrar_transicion.gd -- 10 9 "$i" 1
done
for i in {12..14}; do
  godot --headless --path godot -s tests/calibrar_transicion.gd -- 9 8 "$i" 1
  godot --headless --path godot -s tests/calibrar_transicion.gd -- 11 10 "$i" 1
done
```
