class_name Edicion
extends RefCounted
## Edición de la app. La de PC para Steam (decisión de Pablo, 29 nov 2026: de pago, sin IA y sin anuncios) se
## exporta con la etiqueta «steam» (export_presets.cfg, «Windows Steam»). Con ella:
##   - todo lo de Premium que no gasta IA está incluido (el juego se compra entero en Steam);
##   - nada de IA en directo (profesor que redacta, preguntas libres, asistente): Steam pide declarar y vigilar la IA
##     que genera contenido mientras se juega, y las compras dentro del juego tendrían que ir por el monedero de
##     Steam. El tutor usa los textos comprobados de la app y Stockfish en el propio PC;
##   - sin anuncios ni compras (Steam no admite la publicidad como modelo de negocio).
## Para probarlo sin exportar: variable de entorno ACW_STEAM=1.


static func steam() -> bool:
	return OS.has_feature("steam") or OS.get_environment("ACW_STEAM") == "1"
