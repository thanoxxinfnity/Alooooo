extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _walk(n: Node, ind: String, h: Node3D) -> void:
	if n is MeshInstance3D:
		var m: MeshInstance3D = n
		var bb: AABB = (h.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		var tris := 0
		if m.mesh:
			for s in m.mesh.get_surface_count():
				var a := m.mesh.surface_get_arrays(s)
				var idx = a[Mesh.ARRAY_INDEX]
				tris += (idx.size() / 3) if idx != null else 0
		print(ind, "MESH ", m.name, " tris=", tris, " surf=", m.mesh.get_surface_count() if m.mesh else 0, " aabb=", bb.position, bb.size, " skin=", m.skin != null)
	for c in n.get_children():
		_walk(c, ind + " ", h)
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.0).timeout
	var mm: Node = main.get_node("Systems/ModelManager")
	for s in mm.get_slots():
		if not s.available: continue
		await mm.equip(s.id)
		await create_timer(1.0).timeout
		print("##### ", s.id, " height=", mm.current.height)
		_walk(mm.current.root, "  ", mm.current.root)
	quit()
