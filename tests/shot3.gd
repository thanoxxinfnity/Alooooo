extends SceneTree
var out := "/tmp/claude-0/shots/"
func _snap(name: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png(out + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	main.get_node("Systems/APIClient").cfg["ragdoll"] = false
	for id in ["female_x_murasaki_eta", "female_x_mika_melatika", "female_x_rose", "female_x_wiz_konosuba", "female_x_gawr_gura"]:
		await mm.equip(id)
		await create_timer(2.0).timeout
		await _snap("m_" + id.substr(9))
		print("SHOT ", id, " h=", mm.current.get("height"))
	quit()
