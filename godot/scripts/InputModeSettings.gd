extends Node
## Autoload — modo de input ativo (joystick ou um dos 2 modos alternativos). Pura apresentação/roteamento.

signal mode_changed(mode: int)

enum Mode { JOYSTICK, PIANO, PITCH_SCROLL }

## Os nomes do controle na ordem do enum: no segmento da Prática e nos Ajustes (o curto, que
## cabe no botão) e como o leitor de tela os diz (o falado).
const NAMES: Array = ["Roda", "Piano", "Braço"]
const SPOKEN: Array = ["Roda de oito direções", "Piano", "Braço"]

var mode: int = Mode.JOYSTICK

func set_mode(m: int) -> void:
	m = clampi(m, Mode.JOYSTICK, Mode.PITCH_SCROLL)
	if m == mode:
		return
	mode = m
	mode_changed.emit(mode)
