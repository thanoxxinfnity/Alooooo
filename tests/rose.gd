extends SceneTree
var out := "/tmp/claude-0/shots/"
func _snap(name: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png(out + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	main.get_node("Systems/APIClient").cfg["ragdoll"] = false
	await mm.equip("female_x_rose")
	await create_timer(1.5).timeout
	var h: Node3D = mm.current.root
	print("ROSE rot=", rad_to_deg(h.rotation.y), " scale=", h.scale, " pos=", h.position)
	await _snap("rose_auto")
	h.rotation.y = 0.0
	await _snap("rose_zero")
	h.rotation.y = PI
	await _snap("rose_pi")
	quit()
