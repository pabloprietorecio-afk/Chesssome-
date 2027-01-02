class_name AcwAnalytics
extends RefCounted
## Analítica opt-in, sin nombres, IDs de cuenta, movimientos ni preguntas al tutor.
## El complemento Android aplica el consentimiento y valida la lista de eventos.

static func _native() -> Object:
	if not OS.has_feature("android") or not Engine.has_singleton("EsperaOnline"):
		return null
	var service := Engine.get_singleton("EsperaOnline")
	return service if service.has_method("analyticsChoice") else null


static func available() -> bool:
	return _native() != null


static func choice() -> int:
	var service := _native()
	return int(service.call("analyticsChoice")) if service != null else -1


static func set_choice(enabled: bool) -> void:
	var service := _native()
	if service != null:
		service.call("analyticsSetChoice", enabled)


static func suspend(suspended: bool) -> void:
	var service := _native()
	if service != null:
		service.call("analyticsSuspend", suspended)


static func event(name: String, context := "") -> void:
	var service := _native()
	if service != null:
		service.call("analyticsEvent", name, context)
