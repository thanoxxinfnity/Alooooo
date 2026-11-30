extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	main.get_node("UI")._onboard.visible = false
	main.get_node("UI").visible = false
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var vp := root.get_visible_rect().size
	await mm.equip("female_x_wiz_konosuba")
	await create_timer(1.8).timeout
	var want := ["headpat", "cheek", "chest", "belly", "hand", "thigh", "foot"]
	var found := {}
	for yi in range(26, 96, 1):
		for xi in [38, 44, 50, 56, 62]:
			av._last_react = -10.0
			var pos := Vector2(vp.x * xi / 100.0, vp.y * yi / 100.0)
			var h: Dictionary = av._pick(cam, pos)
			if h.is_empty(): continue
			var r: String = av._classify(h)
			if r in want and not found.has(r):
				found[r] = pos
	for r in want:
		if not found.has(r): continue
		av._last_react = -10.0
		av._fl = {}
		av._fl_tgt = {}
		await create_timer(1.2).timeout
		av.poke_screen(cam, found[r], Vector2.ZERO, 1.0, false)
		await create_timer(0.32).timeout
		root.get_texture().get_image().save_png("/tmp/claude-0/shots/rs_%s.png" % r)
		print("RS ", r, " at ", found[r])
	quit()
