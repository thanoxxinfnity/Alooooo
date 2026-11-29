extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	ui.close_drawers()
	ui._onboard.visible = false
	ui._quick.visible = true
	await _snap("v1_quick")
	ui._quick.visible = false
	ui.open_characters()
	await _snap("v2_chars")
	ui._char_filter = "male"
	ui._refresh_chars()
	await _snap("v3_male")
	ui.close_drawers()
	ui.open_settings(2)
	await _snap("v4_char_tab")
	quit()
