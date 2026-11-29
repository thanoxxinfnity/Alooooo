extends SceneTree
var out := "/tmp/claude-0/shots/"
func _snap(name: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png(out + name + ".png")
	print("SHOT ", name)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var ui = main.get_node("UI")
	var mm = main.get_node("Systems/ModelManager")
	var api = main.get_node("Systems/APIClient")
	var av = main.get_node("Systems/PhysicsAvatarController")
	ui.close_drawers()
	for id in ["female_x_murasaki_eta", "female_x_wiz_konosuba", "female_x_gawr_gura"]:
		for rag in [false, true]:
			api.cfg["ragdoll"] = rag
			await mm.equip(id)
			await create_timer(2.0).timeout
			await _snap("%s_rag%s" % [id.substr(9), str(rag)])
	quit()
