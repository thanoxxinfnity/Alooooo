extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	for id in ["female_x_rose", "female_x_murasaki_eta", "female_x_mika_melatika"]:
		await mm.equip(id)
		await create_timer(0.3).timeout
		var h: Node3D = mm.current.root
		var sk: Skeleton3D = mm.current.skeleton
		var bm: Dictionary = mm.current.bone_map
		var inv := h.global_transform.affine_inverse()
		var skx: Transform3D = inv * sk.global_transform
		var l: Vector3 = skx * sk.get_bone_global_rest(bm["LeftUpperArm"]).origin
		var r: Vector3 = skx * sk.get_bone_global_rest(bm["RightUpperArm"]).origin
		# face direction from the eye bones / head mesh? print left/right in AVATAR space
		var gl: Vector3 = sk.global_transform * sk.get_bone_global_rest(bm["LeftUpperArm"]).origin
		var gr: Vector3 = sk.global_transform * sk.get_bone_global_rest(bm["RightUpperArm"]).origin
		print("ORI ", id, " rot_y=", rad_to_deg(h.rotation.y), " L(holder)=", l, " R(holder)=", r, " L(world)=", gl, " R(world)=", gr)
	quit()
