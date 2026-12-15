class_name DeviceProfile
extends RefCounted
## Potencia del dispositivo, para adaptar los gráficos sin preguntar (reseña 14/12/2026: un Vivo 1904
## esperó un minuto en el arranque). Solo se clasifica Android: en PC y web se asume gama alta, porque
## ahí el 3D no ha dado problemas y un falso positivo empeoraría la experiencia sin motivo.
##
## Criterio (puntos; gama baja desde 2): RAM física ≤ 3,5 GB suma 2 (los gama baja de 2-3 GB son los
## que sufren con Godot y el vídeo de intro), ≤ 4,5 GB suma 1; ≤ 4 núcleos suma 1; GPU conocida débil
## suma 2 (PowerVR GE8xxx, Mali-T, Adreno 5xx/610/612, Mali-G52/G57 de gama de entrada). Es heurístico:
## Godot no expone el SoC ni la frecuencia, y el nombre de GPU puede venir vacío en algunos Android;
## por eso ningún dato suelto de 1 punto clasifica solo, y el usuario puede forzar el 3D tras el aviso.

const LOW_SCORE := 2
const WEAK_GPU := ["powervr ge8", "mali-t", "adreno (tm) 5", "adreno 5", "adreno (tm) 610",
	"adreno (tm) 612", "mali-g52", "mali-g57"]


## Clasificación pura, para poder probarla sin un móvil: devuelve {low, score, reasons}.
static func classify(os_name: String, cores: int, ram_mb: int, gpu: String) -> Dictionary:
	var score := 0
	var reasons: Array[String] = []
	if os_name != "Android":
		return {"low": false, "score": 0, "reasons": reasons}
	if ram_mb > 0 and ram_mb <= 3584:
		score += 2
		reasons.append("ram<=3.5GB")
	elif ram_mb > 0 and ram_mb <= 4608:
		score += 1
		reasons.append("ram<=4.5GB")
	if cores > 0 and cores <= 4:
		score += 1
		reasons.append("cores<=4")
	var g := gpu.to_lower()
	for weak: String in WEAK_GPU:
		if g.contains(weak):
			score += 2
			reasons.append("gpu:" + weak)
			break
	return {"low": score >= LOW_SCORE, "score": score, "reasons": reasons}


## Lo que este dispositivo dice de sí mismo. La RAM física sale de OS.get_memory_info() (en bytes);
## si la plataforma no la da, queda 0 y no suma ni resta.
static func detect() -> Dictionary:
	var ram_mb := 0
	var mem: Dictionary = OS.get_memory_info()
	if mem.has("physical"):
		ram_mb = int(int(mem["physical"]) / 1048576)
	var gpu := RenderingServer.get_video_adapter_name()
	var out := classify(OS.get_name(), OS.get_processor_count(), ram_mb, gpu)
	out["os"] = OS.get_name()
	out["model"] = OS.get_model_name()
	out["cores"] = OS.get_processor_count()
	out["ram_mb"] = ram_mb
	out["gpu"] = gpu
	return out
