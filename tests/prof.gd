extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _t(label: String, c: Callable, n: int = 300) -> void:
	var t0 := Time.get_ticks_usec()
	for i in n:
		c.call()
	print("PROF ", label, " ", snappedf((Time.get_ticks_usec() - t0) / 1000.0 / n, 0.001), " ms/call")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	for id in ["female_x_rose", "female_x_murasaki_eta"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		print("PROF == ", id, " spring bones=", av.springs.bones.size())
		_t("springs.step", func(): av.springs.step(0.016))
		_t("_compose_offsets", func(): av._compose_offsets())
		_t("_apply_pose_all", func(): av._apply_pose_all())
		_t("_update_look", func(): av._update_look(0.016))
		_t("_update_face", func(): av._update_face(0.016))
		_t("_update_secondary", func(): av._update_secondary(0.016))
		_t("_update_flinch", func(): av._update_flinch(0.016))
	quit()
