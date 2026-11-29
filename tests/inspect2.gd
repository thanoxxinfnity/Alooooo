extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	var mm: Node = main.get_node("Systems/ModelManager")
	for s in mm.get_slots():
		if not s.available: continue
		await mm.equip(s.id)
		await create_timer(0.5).timeout
		print("##### ", s.id)
		for m in mm.current.meshes:
			var mi: MeshInstance3D = m
			if mi.mesh == null: continue
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				print("   ", mi.name, " [", si, "] mat=", mat.resource_name if mat else "-")
	quit()
