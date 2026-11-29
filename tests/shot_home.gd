extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.6).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	await _snap("h1_onboard")
	var ui = main.get_node("UI")
	ui._onboard.visible = false
	ui._recording = true
	ui._mic_btn.text = "Stop"
	ui._mic_btn.theme_type_variation = "DangerButton"
	ui._refresh_state()
	await _snap("h2_listening")
	quit()
