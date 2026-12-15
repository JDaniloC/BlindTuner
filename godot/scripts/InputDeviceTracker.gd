extends Node
## Autoload — lembra se o último input veio do toque. No aparelho o clique é emulado:
## o hover fica preso no botão depois que o dedo sai, e o foco dado por código desenha
## o anel para quem não tem teclado nem controle.

## Quanto o analógico precisa andar para contar como controle.
const STICK_DEADZONE := 0.5

var last_was_touch := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	last_was_touch = DisplayServer.is_touchscreen_available()
	get_viewport().gui_focus_changed.connect(_on_focus_changed)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		last_was_touch = true
	elif event is InputEventMouse:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			last_was_touch = false
		elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			# Só depois que o botão tiver recebido a soltura.
			_drop_hover.call_deferred()
	elif event is InputEventKey:
		# O voltar do Android chega como tecla, mas quem o usa está no toque.
		if event.keycode != KEY_BACK:
			last_was_touch = false
	elif event is InputEventJoypadButton:
		last_was_touch = false
	elif event is InputEventJoypadMotion and absf(event.axis_value) > STICK_DEADZONE:
		last_was_touch = false

## Um movimento fora da tela: nenhum controle fica sob o ponteiro.
func _drop_hover() -> void:
	var away := InputEventMouseMotion.new()
	away.device = InputEvent.DEVICE_ID_EMULATION
	away.position = Vector2(-10000, -10000)
	away.global_position = away.position
	get_viewport().push_input(away, true)

## O toque direto já dá foco sem anel; o dado por código (tela ou folha que abre) não.
## Com o narrador ligado o anel fica: mostra o que está sendo lido.
func _on_focus_changed(control: Control) -> void:
	if last_was_touch and not AccessibleAnnouncer.is_tts_enabled():
		_hide_focus_ring.call_deferred(control)

func _hide_focus_ring(control) -> void:
	if is_instance_valid(control) and control.has_focus(true):
		control.grab_focus(true)
