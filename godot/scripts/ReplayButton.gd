extends "res://scripts/TouchButton.gd"
## "Ouvir de novo": repete a nota pedida sem contar erro. Fica embaixo, na coluna direita,
## ao alcance do polegar. O Playground liga `pressed` à repetição e o esmaece junto com os
## controles fora da vez.

const SpeakerGlyph := preload("res://scripts/SpeakerGlyph.gd")
const GLYPH_SIDE := 38.0
const GLYPH_GAP := 12.0
## Quanto o desenho desce no toque, como as palavras (o SINK do tema).
const PRESSED_SINK := 4.0

func _ready() -> void:
	text = "Ouvir de novo"
	set_night(false)
	focus_entered.connect(func():
		# Toque e mouse dão foco escondido. Falar ali cobriria a nota que o próprio
		# toque pediu: a descrição é para quem chega de teclado ou controle.
		if has_focus(true):
			AccessibleAnnouncer.announce("focus", "Ouvir a nota novamente sem penalidade de tropeço. Botão.")
	)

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
