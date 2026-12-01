class_name HelpBar
extends VBoxContainer
## The bottom middle of the screen: it holds the tension gauge (GameUI adds it). Nothing is written
## here about what to do next: how each thing is done is on the last page of the case notes
## (ScrollPages, "The method"), and the controls are in the Esc menu (PauseMenu).

const WIDTH := 860.0


func _ready() -> void:
	UiKit.column(self, WIDTH)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH / 2.0               # (offsets from the bottom middle: `position` would count from the
	offset_right = WIDTH / 2.0               # top left, and put it off the screen)
	offset_top = -14.0
	offset_bottom = -14.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN   # it grows up from the bottom edge to fit
