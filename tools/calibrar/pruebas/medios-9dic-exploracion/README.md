# Selección exploratoria de parámetros (no calibración final)

48 partidas locales, dos candidatos de Medio 1 (ruido90 o150) y Medio 2 con ruido0. Se conservan profundidad, libro, azar0 y filtros blunder50/material_guard120. Cada apertura se juega con ambos colores. Semillas y configuraciones completas están en los JSON.

Resultados (puntos de Medio1):

- m1n150-vs-11: 4.5/12.
- m1n150-vs-sf_1320: 2.0/12.
- m1n90-vs-11: 2.0/12.
- m1n90-vs-sf_1320: 9.5/12.

Se selecciona ruido90 como el cambio menor que separó ambos candidatos en el enfrentamiento directo (2/12 para Medio1; 10/12 para Medio2). El resultado de selección NO es validación independiente.

Los anclajes locales de Stockfish se ejecutaron con varios procesos compartiendo CPU y no se usan para fijar Elo ni para la validación final: el reloj del motor externo y la carga del equipo impiden asumir condiciones equivalentes a un runner independiente. Tampoco se juntan estas partidas con la calibración final. Se lanzan120 partidas nuevas en runners separados, con semillas nuevas, los vecinos y Stockfish17.1.
