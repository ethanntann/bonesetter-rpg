class_name FpsCounter
extends Label
## A debug readout of the frame rate, top right: F3 shows and hides it. Frames per second, the time
## one frame takes, and whether V-Sync (which caps it at the screen's refresh rate) is on.

const TOGGLE := KEY_F3


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN   # longer text grows leftward, staying on screen
	offset_right = -12.0
	offset_left = -12.0
	offset_top = 92.0
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	add_theme_constant_override("shadow_offset_y", 1)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == TOGGLE:
		visible = not visible


func _process(_dt: float) -> void:
	if not visible:
		return
	var fps := Engine.get_frames_per_second()
	text = "%d fps  ·  %.1f ms  ·  V-Sync %s (%d Hz screen)" % [fps, 1000.0 / maxf(fps, 1.0), "on" if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else "off", int(DisplayServer.screen_get_refresh_rate())]
