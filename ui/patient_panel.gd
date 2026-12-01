class_name PatientPanel
extends VBoxContainer
## Top left: the to-do list, the parts of the patient's body with something stuck, crossed off as
## they come free. (Who they are, what they said and how each is stuck is on your case notes: CaseScroll.)

const WIDTH := 360.0

var _todo: RichTextLabel


func _ready() -> void:
	UiKit.column(self, WIDTH)
	position = Vector2(18, 14)
	UiKit.label(self, 20, UiKit.GOLD, UiKit.SERIF).text = "To-do list"
	_todo = UiKit.rich(self, 16, WIDTH + 20.0)
	_todo.add_theme_font_override("normal_font", UiKit.cjk())


func set_todo(bbcode: String) -> void:
	_todo.text = bbcode


## the to-do list as it reads (BBCode)
func todo_text() -> String:
	return _todo.text
