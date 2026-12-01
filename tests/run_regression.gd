extends Node
## Loads the game and attaches the regression test to its Game (Treatment) node. With the
## environment variable BONESETTER_ODD_MODEL set, the patient's model is first made much too big,
## turned and moved off the table, and given a rig with fewer bones (no crown, knuckles or toes, a
## one-bone spine), to prove the game fits, places and measures a model it wasn't built on.


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)   # (the game opens fullscreen; a test run stays in a window...)
	DisplayServer.window_set_size(Vector2i(1152, 648))
	Sfx.set_muted(true)                                                # (...and quiet)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	if OS.has_environment("BONESETTER_ODD_MODEL"):   # run the whole suite as if on a very different character model
		var patient := main.get_node("Patient") as Patient
		var odd := BodyRig.new()                     # no crown, knuckle or toe bones, and a spine of one bone instead of three
		for role: String in ["HeadTop", "LeftFingers", "RightFingers", "LeftToes", "RightToes", "Chest", "UpperChest"]:
			odd.names[role] = "(none)"
		patient.rig = odd
		(patient.get_node("Model") as Node3D).scale *= 1.6       # much too big: it has to be fitted to size
		patient.transform = Transform3D(Basis(Vector3.UP, 1.1), Vector3(0.3, 0.6, 0.4)) * patient.transform   # standing somewhere else, turned: the marker has to place it
		print("ODD MODEL: 1.6 times too big, turned and moved, with no bone for ", ", ".join(odd.names.keys()))
	add_child(main)
	main.get_node("Game").add_child(load("res://tests/regression_test.gd").new())
