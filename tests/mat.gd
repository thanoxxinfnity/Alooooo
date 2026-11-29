extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	for id in ["female_x_rose"]:
		await mm.equip(id)
		await create_timer(0.5).timeout
		print("## ", id)
		for m in mm.current.meshes:
			var mi: MeshInstance3D = m
			for si in mi.mesh.get_surface_count():
				var mat = mi.get_active_material(si)
				if mat is BaseMaterial3D:
					var b: BaseMaterial3D = mat
					print("  ", mi.name, "[", si, "] ", b.resource_name, " tex=", b.albedo_texture.resource_path if b.albedo_texture else "NONE", " color=", b.albedo_color, " shading=", b.shading_mode, " transp=", b.transparency, " emis=", b.emission_enabled, " metal=", b.metallic, " rough=", b.roughness, " spec=", b.metallic_specular, " vcol=", b.vertex_color_use_as_albedo, " uv1=", b.uv1_scale, " rim=", b.rim_enabled, " cc=", b.clearcoat_enabled, " bl=", b.blend_mode, " cull=", b.cull_mode)
				else:
					print("  ", mi.name, "[", si, "] ", mat)
	quit()
