extends SceneTree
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
	var h: Node3D = mm.current.root
	var base: float = h.rotation.y - deg_to_rad(mm.yaw_fix_for("female_x_rose"))
	for d in range(-180, 180, 30):
		h.rotation.y = base + deg_to_rad(d)
		await create_timer(0.5).timeout
		root.get_texture().get_image().save_png("/tmp/claude-0/shots/rg_%04d.png" % (d + 1000))
	quit()
