extends SceneTree
func _init() -> void:
	var bridge = load("res://core/ads_admob.gd").new()
	bridge.start(JSON.parse_string(FileAccess.get_file_as_string("res://data/ads.json")))
	assert(bridge._unit == "ca-app-pub-3940256099942544/1033173712")
	assert(bridge._slots.size() == 2)
	for slot in bridge._slots.values():
		assert(slot.unit == "ca-app-pub-3940256099942544/5224354917")
	bridge.prepare(true)
	assert(not bridge._loading)
	assert(not bridge.show())
	assert(not bridge.reward_ready("pregunta"))
	assert(not bridge.reward_ready("reto"))
	assert(not bridge._slots.rewarded.loading)
	assert(not bridge._slots.rewarded_tutor.loading)
	print("DEBUG IDs + consent OK")
	quit()
