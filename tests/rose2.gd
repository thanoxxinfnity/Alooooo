extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _mats(mm) -> Array:
	var out := []
	for m in mm.current.meshes:
		var mi: MeshInstance3D = m
		for si in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(si)
			if mat is BaseMaterial3D: out.append(mat)
	return out
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").visible = false
	var mm = main.get_node("Systems/ModelManager")
	await mm.equip("female_x_rose")
	await create_timer(1.5).timeout
	await _snap("r0")
	for b in _mats(mm): (b as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	await _snap("r1_notransp")
	for b in _mats(mm):
		(b as BaseMaterial3D).specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		(b as BaseMaterial3D).albedo_color = Color(0.7, 0.7, 0.7)
	await _snap("r2_dim")
	for b in _mats(mm): (b as BaseMaterial3D).normal_enabled = false; (b as BaseMaterial3D).rim_enabled = false
	for m in mm.current.meshes:
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _snap("r3_noshadow")
	quit()
