extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var mm = main.get_node("Systems/ModelManager")
	var brain = main.get_node("Systems/BrainManager")
	for s in mm.get_slots():
		if not s.available: continue
		await mm.equip(s.id)
		await create_timer(0.4).timeout
		print("OUTFIT ", s.id, " removable=", mm.llm_outfit_names())
	await mm.equip("female_x_rose")
	await create_timer(0.5).timeout
	for msg in ["shoes hata do", "ye joota utaar do", "shoes pehen lo", "jacket hata do", "kaisi ho aaj"]:
		var note: String = brain._local_outfit(msg)
		var hidden := []
		for p in mm.outfit_parts():
			if p.hidden: hidden.append(p.label)
		print("OUTFIT cmd '", msg, "' -> ", note if note != "" else "(not an outfit command)", " | hidden now: ", hidden)
	quit()
