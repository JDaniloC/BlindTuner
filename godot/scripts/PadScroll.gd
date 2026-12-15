extends Node
## Filho de um ScrollContainer: PageUp/PageDown e o analógico direito rolam a lista sem
## tirar o foco dos botões. Sem toque, é assim que se lê o que ficou fora da tela.

# Analógico direito: quanto precisa sair do centro e a velocidade no fundo, em px/s.
const STICK_DEADZONE := 0.3
const STICK_SPEED := 1200.0

@onready var _scroll := get_parent() as ScrollContainer
var _stick := 0.0

func _unhandled_input(event: InputEvent) -> void:
	if not _scroll.is_visible_in_tree():
		return
	var page := 0
	if event.is_action_pressed("ui_page_down", true):
		page = 1
	elif event.is_action_pressed("ui_page_up", true):
		page = -1
	if page != 0:
		get_viewport().set_input_as_handled()
		_scroll.scroll_vertical += page * int(_scroll.size.y * 0.8)

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_Y:
		_stick = event.axis_value if absf(event.axis_value) > STICK_DEADZONE else 0.0

func _process(delta: float) -> void:
	if _stick != 0.0 and _scroll.is_visible_in_tree():
		_scroll.scroll_vertical += roundi(_stick * STICK_SPEED * delta)
