class_name Edicion
extends RefCounted
## Edición de la app según la exportación: la de Google Play (por defecto), la de Steam (PC, de pago, sin IA ni
## anuncios) y la demo web (navegador, gratis y recortada, con enlaces a la app completa).


static func steam() -> bool:
	return OS.has_feature("steam") or OS.get_environment("ACW_STEAM") == "1"


## Demo del portal (achessway.com/demo/): etiqueta «demo» del preset «Web Demo», o ACW_DEMO=1 para probarla.
static func demo() -> bool:
	return OS.has_feature("demo") or OS.get_environment("ACW_DEMO") == "1"


## Sin servidor ni compras: Steam y la demo.
static func offline() -> bool:
	return steam() or demo()
