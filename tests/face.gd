extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	await mm.equip("female_x_rose")
	await create_timer(0.5).timeout
	var h: Node3D = mm.current.root
	var inv := h.global_transform.affine_inverse()
	var sk: Skeleton3D = mm.current.skeleton
	var bm: Dictionary = mm.current.bone_map
	var head: Vector3 = inv * (sk.global_transform * sk.get_bone_global_pose(bm["Head"]).origin)
	for m in mm.current.meshes:
		var mi: MeshInstance3D = m
		for si in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(si)
			var n: String = mat.resource_name.to_lower() if mat else ""
			if n.contains("mouth") or n.contains("irisl") or n.contains("eyeiris") or n.contains("brow"):
				var v: PackedVector3Array = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				var c := Vector3.ZERO
				var xf: Transform3D = inv * mi.global_transform
				for p in v: c += xf * p
				c /= float(v.size())
				print("FACE ", n.substr(0, 28), " centroid-head=", c - head)
	print("FACE rot_y deg=", rad_to_deg(h.rotation.y))
	quit()
