extends Node
## Loads the game, attaches the "not yet" run-through (showcase_not_yet.gd) and keeps the game from
## pausing itself when the window loses focus, so it plays on while you watch.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("Game").add_child(load("res://tests/showcase_not_yet.gd").new())


func _process(_dt: float) -> void:
	get_tree().paused = false
	var ui: GameUI = get_node("Main/Game").ui if has_node("Main/Game") else null
	if ui and ui._menu.visible:                      # (Esc or losing focus opened the pause menu over it: keep playing)
		ui._menu.close()
