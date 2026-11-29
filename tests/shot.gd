extends SceneTree
var out := "/tmp/claude-0/shots/"
func _initialize() -> void:
	call_deferred("_run")
func _snap(name: String) -> void:
	await create_timer(0.6).timeout
	var img := root.get_texture().get_image()
	img.save_png(out + name + ".png")
	print("SHOT ", name, " ", img.get_size())
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	var mm = main.get_node("Systems/ModelManager")
	await mm.equip("female_x_murasaki_eta")
	await create_timer(2.0).timeout
	ui.close_drawers()
	await _snap("1_home")
	ui._quick.visible = true
	await _snap("2_quick")
	ui._quick.visible = false
	ui.open_settings(0)
	await _snap("3_settings_ai")
	ui.open_settings(1)
	await _snap("4_settings_voice")
	ui.open_settings(2)
	await _snap("5_settings_avatar")
	ui.open_settings(3)
	await _snap("6_settings_outfit")
	ui.close_drawers()
	ui.open_history(0)
	await _snap("7_history")
	quit()
