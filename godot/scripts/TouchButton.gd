extends Button
## Botão da partida que responde a qualquer dedo.
##
## Um Button só reage ao mouse, e só o primeiro dedo na tela vira mouse: com o polegar na
## roda, o segundo dedo não acionaria nada. Aqui vale o toque de qualquer dedo, e o mouse
## emulado a partir dele é descartado para não tocar duas vezes. Mouse de verdade, teclado
## e controle seguem pelo Button.

## O dedo que está no botão, ou -1.
var _finger := -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
	elif event is InputEventScreenTouch:
		accept_event()
		if event.pressed:
			_finger = event.index
			_hold(true)
		elif event.index == _finger:
			_finger = -1
			_hold(false)
			if not disabled and not event.is_canceled() and _is_over(event.position):
				pressed.emit()
	elif event is InputEventScreenDrag and event.index == _finger:
		_hold(_is_over(event.position))

## Onde soltar ainda conta. Quem tem alvo maior que o retângulo sobrescreve.
func _is_over(at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(at)

## A cara de apertado: por código, só um botão de alternância se aperta.
func _hold(down: bool) -> void:
	if down:
		toggle_mode = true
		set_pressed_no_signal(true)
	else:
		set_pressed_no_signal(false)
		toggle_mode = false
