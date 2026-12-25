extends Node
## Autoload — modo de input ativo (joystick ou um dos 2 modos alternativos). Pura apresentação/roteamento.

signal mode_changed(mode: int)

enum Mode { JOYSTICK, PIANO, PITCH_SCROLL }

## Os nomes do controle na ordem do enum: no segmento da Prática e nos Ajustes (o curto, que
## cabe no botão) e como o leitor de tela os diz (o falado).
const NAMES: Array = ["Roda", "Piano", "Braço"]
const SPOKEN: Array = ["Roda de oito direções", "Piano", "Braço"]

## A chave do controle escolhido, nas preferências do save.
const PREFERENCIA := "preferred_input_mode"

var mode: int = Mode.JOYSTICK
## Controles sugeridos por uma cena e recusados nesta sessão: não se pergunta de novo.
var recusados: Array[int] = []

func _ready() -> void:
	mode = preferido()

## O controle que o jogador escolheu: cada cena começa nele.
func preferido() -> int:
	var gravado = SaveManager.get_preference(PREFERENCIA, Mode.JOYSTICK)
	if (gravado is int or gravado is float) and int(gravado) >= Mode.JOYSTICK \
			and int(gravado) <= Mode.PITCH_SCROLL:
		return int(gravado)
	return Mode.JOYSTICK

## A escolha do jogador (nos Ajustes e na Prática): vale já e fica gravada.
func escolher(m: int) -> void:
	set_mode(m)
	SaveManager.set_preference(PREFERENCIA, mode)

## Troca o controle sem gravar: é o de uma cena só.
func set_mode(m: int) -> void:
	m = clampi(m, Mode.JOYSTICK, Mode.PITCH_SCROLL)
	if m == mode:
		return
	mode = m
	mode_changed.emit(mode)
