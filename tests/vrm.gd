extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	var id: String = await mm.import_file("/tmp/claude-0/test_hibana.vrm", "female_new")
	await create_timer(1.0).timeout
	print("VRM imported id=", id, " equipped=", mm.current.get("id"))
	quit()
