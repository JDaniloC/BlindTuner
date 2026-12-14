extends Button
## "Ouvir de novo": repete a nota pedida sem contar erro. Fica embaixo, na coluna direita,
## ao alcance do polegar. O Playground liga `pressed` à repetição e o esmaece junto com os
## controles fora da vez.

const SpeakerGlyph := preload("res://scripts/SpeakerGlyph.gd")
const GLYPH_SIDE := 38.0
const GLYPH_GAP := 12.0
## Quanto o desenho desce no toque, como as palavras (o SINK do tema).
const PRESSED_SINK := 4.0

## O dedo que está no botão, ou -1.
var _finger := -1

func _ready() -> void:
	text = "Ouvir de novo"
	set_night(false)
	focus_entered.connect(func():
		# Toque e mouse dão foco escondido. Falar ali cobriria a nota que o próprio
		# toque pediu: a descrição é para quem chega de teclado ou controle.
		if has_focus(true):
			AccessibleAnnouncer.announce("focus", "Ouvir a nota novamente sem penalidade de tropeço. Botão.")
	)

## Um Button só reage ao mouse, e só o primeiro dedo na tela vira mouse: com o polegar na
## roda, o segundo dedo não ouviria nada. Aqui vale o toque de qualquer dedo, e o mouse
## emulado a partir dele é descartado para não tocar duas vezes. Mouse de verdade, teclado
## e controle seguem pelo Button.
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

## Atos II e III: escurece junto com o resto do HUD.
func set_night(night: bool) -> void:
	theme_type_variation = &"BotaoOuvirNoturno" if night else &"BotaoOuvir"

## O alto-falante, antes das palavras: a margem esquerda do tema guarda o lugar dele, e o
## par fica no meio do botão.
func glyph_rect() -> Rect2:
	var words := get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		get_theme_font_size("font_size")).x
	var left := floorf((size.x - GLYPH_SIDE - GLYPH_GAP - words) * 0.5)
	var sink := PRESSED_SINK if get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED] else 0.0
	return Rect2(left, (size.y - GLYPH_SIDE) * 0.5 + sink, GLYPH_SIDE, GLYPH_SIDE)

func _draw() -> void:
	SpeakerGlyph.draw(self, glyph_rect(), get_theme_color("font_color"))
