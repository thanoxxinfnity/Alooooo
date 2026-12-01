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
	for q in ["high", "medium", "low"]:
		main.get_node("Systems/APIClient").cfg["quality"] = q
		main.apply_quality(q)
		for id in ["female_x_rose", "female_x_murasaki_eta", "male_kuro"]:
			await mm.equip(id)
			await create_timer(1.0).timeout
			var sum := 0.0
			var n := 0
			var t := 0.0
			while t < 2.0:
				await process_frame
				sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				n += 1
				t += 1.0 / 60.0
			print("PERF ", q, " ", id, " script_process_ms=", snappedf(sum / maxf(n, 1), 0.01), " objects=", int(Performance.get_monitor(Performance.OBJECT_COUNT)), " mem_MB=", snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1), " physics_bodies=", int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
	quit()
