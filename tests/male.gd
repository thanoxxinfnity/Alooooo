extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	main.get_node("UI").visible = false
	var mm = main.get_node("Systems/ModelManager")
	for s in mm.get_slots():
		if s.gender != "male": continue
		await mm.equip(s.id)
		await create_timer(1.5).timeout
		print("MALE ", s.id, " | ", mm.rig_report().replace("\n", " | "))
		await _snap("male_" + s.id)
	quit()
