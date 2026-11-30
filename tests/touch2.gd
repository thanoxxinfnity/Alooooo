extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	main.get_node("UI")._onboard.visible = false
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var vp := root.get_visible_rect().size
	for id in ["female_x_wiz_konosuba", "male_kuro", "female_x_gawr_gura"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		var seen := {}
		for yi in range(26, 96, 2):
			for xi in [40, 50, 60]:
				av._last_react = -10.0
				var r: Dictionary = av.poke_screen(cam, Vector2(vp.x * xi / 100.0, vp.y * yi / 100.0), Vector2.ZERO, 1.0, false)
				if not r.is_empty():
					seen[r.get("reaction", r.get("region", "?"))] = true
		print("T2 ", id, " reactions found: ", seen.keys())
	quit()
