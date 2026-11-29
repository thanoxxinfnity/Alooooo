extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var ui = main.get_node("UI")
	var brain = main.get_node("Systems/BrainManager")
	var mm = main.get_node("Systems/ModelManager")
	print("UITEST model=", mm.current.get("id"))
	for t in 5:
		ui.open_settings(t)
		await create_timer(0.3).timeout
	ui.open_history(0)
	await create_timer(0.3).timeout
	print("UITEST outfit parts=", mm.outfit_parts().size(), " llm=", mm.llm_outfit_names())
	for r in ["face", "chest", "left forearm", "stomach"]:
		print("UITEST touch ", r, " -> ", brain.local_touch_emotion(r, 1.0))
	brain.on_touch("face", 1.0)
	await create_timer(0.5).timeout
	print("UITEST api configured=", main.get_node("Systems/APIClient").is_configured())
	var r: Dictionary = await main.get_node("Systems/APIClient").chat([{"role":"user","content":"hi"}])
	print("UITEST chat unconfigured -> ", r)
	print("UITEST DONE")
	quit()
