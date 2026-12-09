# Calibración final del 9 dic 2026

**12 niveles propios activos; 13 perfiles conservados en el ajuste, 50 tandas y 408 partidas.** Fácil 4 (ID 1) queda como referencia histórica. No se renombra su evidencia ni se incorpora a la de Medio 1 (ID 10).

El informe y los JSON se copian sin modificar del artefacto `16237987637` de la ejecución [48206357451](https://github.com/pabloprietorecio-afk/Chesssome-/actions/runs/48206357451), commit `6724ad0cc62670fc0460d217ff89d4388bc6fd80`. `manifest.json` identifica la procedencia y el SHA256 de cada archivo de partidas. El código y los flujos experimentales siguen en sus commits; no se incorporan como flujos de producción.

| Procedencia | Tandas | Partidas retenidas | Condición |
|---|---:|---:|---|
| Auditoría original, run 48183815505 | 14 | 264 | Ninguna contiene Medio 1 o Medio 2 |
| Primera validación, run 48202982740 | 12 | 48 | Medio 2 con ruido 0, sin Medio 1 de ruido 90 |
| Segunda validación, run 48204963923 | 18 | 72 | Toda la evidencia final de Medio 1 con ruido 60 ante Fácil 4, Medio 2 y SF1320 |
| Nueva frontera, run 48206357451 | 6 | 24 | Fácil 3 contra Medio 1, con parámetros sin modificar |

No se incluyen los ensayos exploratorios locales. Las 14 tandas antiguas carecen de parte de los metadatos incorporados al nuevo arnés: sus parámetros se acreditan con el commit y el artefacto originales. Se contrastaron sus finales de partida con las reglas de Godot. Las nuevas tandas registran configuraciones efectivas, aperturas, semillas, versiones y huellas del código.

## Reproducir el ajuste

Desde esta carpeta:

```bash
python3 ../../ajustar.py resultados/res-*.json \
  --exigir-detalle \
  --niveles-activos 5,6,0,7,8,9,10,11,2,12,3,4 \
  --permitir-procedencias-mixtas "$(python3 -c 'import json; print(json.load(open("calibracion.json"))["validacion"]["motivo_mezcla_procedencias"])')" \
  --salida recalculada.json --md recalculada.md
```

El ajuste usa máxima verosimilitud regularizada con una tabla virtual por pareja, la covarianza completa y diferencias entre vecinos con su covarianza. El catálogo activo solo decide la presentación: no cambia ninguna estimación ni atribuye partidas a otro ID.

Los márgenes son ±2 errores típicos condicionados al modelo. No prueban Elo humano ni incluyen toda la dependencia entre aperturas, la incertidumbre del anclaje o el sesgo de las 39 tablas por el límite de 160 medias jugadas (9,56 %). Hay 12 aperturas y colores alternados. La separación entre los extremos más próximos sigue siendo incierta.

El comportamiento de juego medido se conserva al integrar: los únicos parámetros elegidos son ruido 60/0 en Medio 1/2; el resto de diferencias de producción son catálogo, compatibilidad y metadatos Elo/RD. El constructor del motor mantiene los IDs históricos.
