extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	main.get_node("Systems/APIClient").cfg["ragdoll"] = false
	var got := []
	av.touched.connect(func(region: String, strength: float, pos: Vector3) -> void: got.append(region))
	for id in ["female_x_gawr_gura", "female_x_mika_melatika", "female_x_wiz_konosuba", "female_x_murasaki_eta"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		got.clear()
		var vp := root.get_visible_rect().size
		var hits := []
		for y in [0.30, 0.38, 0.45, 0.55, 0.65]:
			var r: Dictionary = av.poke_screen(cam, Vector2(vp.x * 0.5, vp.y * y), Vector2.ZERO, 1.2)
			hits.append(r.get("region", "-"))
		print("TOUCH ", id, " ragdoll=", av.ragdoll_running, " hits=", hits)
	quit()
