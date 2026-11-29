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
	main.get_node("UI").visible = false
	var mm = main.get_node("Systems/ModelManager")
	await mm.equip("female_x_rose")
	await create_timer(1.5).timeout
	var base: float = mm.current.root.rotation.y
	for d in [-60, -90, 60, 120]:
		mm.current.root.rotation.y = base + deg_to_rad(d)
		await _snap("rz_%d" % d)
	quit()
