extends Button
## "Ouvir de novo": repete a nota pedida sem contar erro. Fica embaixo, ao alcance do
## polegar, fora da pílula. O Playground liga `pressed` à repetição.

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
