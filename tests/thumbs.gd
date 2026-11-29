extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	for s in mm.get_slots():
		if not s.available: continue
		await mm.equip(s.id)
		await create_timer(4.0).timeout
		print("THUMB ", s.id, " has=", mm.has_thumb(s))
	quit()
