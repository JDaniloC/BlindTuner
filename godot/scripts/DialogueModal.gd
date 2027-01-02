extends Control
## Falas de uma cena, uma por tela: os dois que conversam lado a lado, com quem fala em
## evidência, e o que diz. Toca-se em qualquer lugar (ou em "Continuar") para avançar;
## "Pular falas" dispensa todas. O texto mora em Roteiro.gd.

signal finished        ## a última fala foi dispensada, ou o jogador pulou
signal pause_requested ## a HUD fica coberta: a pausa vem daqui

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
## Um toque duplo, ou o toque que fechou a tela anterior, não pode levar uma fala.
const TAP_GUARD_MS := 450
const FADE_SEC := 0.22
const LETRAS_POR_SEGUNDO := 35.0
const Fala := preload("res://scripts/Fala.gd")
const Rosto := preload("res://scripts/Rosto.gd")
const Palco := preload("res://scripts/Palco.gd")

## Com o menu de pausa por cima, as falas não andam, nem o texto, nem a voz.
var paused: bool = false:
	set(value):
		paused = value
		if _voz != null:
			_voz.stream_paused = value

var _lines: Array = []
var _index: int = 0
var _shown_at_ms: int = 0
var _closing: bool = false
var _letras := 0.0
var _palco: Palco
var _rosto: Rosto  ## o busto de quem diz a fala em cena
var _voz: AudioStreamPlayer
var _panel: PanelContainer
var _speaker_lbl: Label
var _text_lbl: Label
var _count_lbl: Label
var _next_btn: Button
var _skip_btn: Button
var _pause_btn: Button

func setup(lines: Array) -> void:
	_lines = lines
	if _text_lbl != null:
		_show_line(0)

func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Escurece sem apagar a cena. Tudo que não é botão deixa o toque chegar à raiz.
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.08, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var screen := MarginContainer.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_theme_constant_override("margin_top", 48)
	add_child(screen)

	# Colado embaixo: os botões ficam no mesmo lugar, seja a fala curta ou longa.
	var anchor := VBoxContainer.new()
	anchor.alignment = BoxContainer.ALIGNMENT_END
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_theme_constant_override("separation", 0)
	screen.add_child(anchor)

	_palco = Palco.new()
	anchor.add_child(_palco)

	# Folha de borda a borda, até o pé da tela: é ela que esconde onde os retratos acabam.
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"Folha"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(s, 28)
	_panel.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)

	_speaker_lbl = _make_label(&"Apoio")
	_speaker_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_speaker_lbl)

	_voz = AudioStreamPlayer.new()
	add_child(_voz)

	_text_lbl = _make_label(&"Fala")
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Quebra as linhas pela fala inteira: a palavra não pula de linha enquanto é escrita.
	_text_lbl.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_text_lbl.custom_minimum_size = Vector2(0, 220)
	col.add_child(_text_lbl)

	_count_lbl = _make_label(&"Legenda")
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_count_lbl)

	_next_btn = _make_button("Continuar", 120, &"BotaoPrincipal")
	_next_btn.pressed.connect(func(): _try(advance))
	col.add_child(_next_btn)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)

	_skip_btn = _make_button("Pular falas", 96)
	_skip_btn.pressed.connect(func(): _try(skip))
	row.add_child(_skip_btn)

	_pause_btn = _make_button("Pausa", 96)
	_pause_btn.pressed.connect(func():
		if not _closing:
			pause_requested.emit()
	)
	row.add_child(_pause_btn)

	_next_btn.grab_focus()
	# Ligados só depois do foco inicial, para não falar por cima da primeira fala.
	for button in [_next_btn, _skip_btn, _pause_btn]:
		var spoken: String = button.text
		button.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", spoken + "."))

	_show_line(0)

func _make_label(variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	return label

func _make_button(text: String, height: float, variation: StringName = &"") -> Button:
	var button := Button.new()
	button.theme_type_variation = variation
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button

func _show_line(index: int) -> void:
	if index < 0 or index >= _lines.size():
		return
	_index = index
	var line: Dictionary = _lines[index]
	_speaker_lbl.text = str(line.get("quem", ""))
	_text_lbl.text = str(line.get("texto", ""))
	_count_lbl.text = "%d de %d" % [index + 1, _lines.size()] if _lines.size() > 1 else ""
	_rosto = _palco.encenar(_lines, index)
	_speaker_lbl.horizontal_alignment = _palco.alinhamento()
	_letras = 0.0
	_text_lbl.visible_characters = 0
	if not CueSettings.vision_effects_enabled:
		completar()
	var gravacao := Fala.caminho_da_voz(line)
	_voz.stream = load(gravacao) if ResourceLoader.exists(gravacao) else null
	if _voz.stream != null:
		_voz.play()
	if line.get("som", "") == "relogio":
		AudioManager.play_clock_sfx()
	repeat()

func escrevendo() -> bool:
	return _text_lbl.visible_characters >= 0 and _text_lbl.visible_characters < _text_lbl.text.length()

func completar() -> void:
	_text_lbl.visible_characters = -1

func _process(delta: float) -> void:
	if paused or not escrevendo():
		return
	_letras += delta * LETRAS_POR_SEGUNDO
	_text_lbl.visible_characters = mini(int(_letras), _text_lbl.text.length())

## Narra a fala em cena, com o nome de quem fala: o jogador pode não enxergar.
## Também rearma a guarda de toque: na volta da pausa, o toque repetido não leva a fala.
func repeat() -> void:
	_shown_at_ms = Time.get_ticks_msec()
	# Com a fala gravada, o leitor de tela calaria a dublagem.
	if _voz.stream != null:
		return
	var speech := _text_lbl.text if _speaker_lbl.text == "" \
			else "%s: %s" % [_speaker_lbl.text, _text_lbl.text]
	if _index == 0:
		speech += " Toque na tela para continuar."
	AccessibleAnnouncer.announce("focus", speech)

func advance() -> void:
	if _closing:
		return
	if _index + 1 < _lines.size():
		_show_line(_index + 1)
	else:
		_close()

func skip() -> void:
	if not _closing:
		_close()

## Recomeçar a memória durante as falas volta à primeira.
func restart() -> void:
	paused = false
	_show_line(0)

func _try(action: Callable) -> void:
	if _closing or paused or Time.get_ticks_msec() - _shown_at_ms < TAP_GUARD_MS:
		return
	# O primeiro toque termina de escrever; só o seguinte leva a fala.
	if action == advance and escrevendo():
		completar()
		_shown_at_ms = Time.get_ticks_msec()
		return
	action.call()

func _close() -> void:
	_closing = true
	_voz.stop()
	AccessibleAnnouncer.stop_speech()  # a narração não pode cair em cima da melodia
	finished.emit()
	# Quem ouve `finished` abre a próxima tela. Esta fica por cima, sumindo, para o
	# toque repetido não apertar um botão que o jogador ainda nem viu.
	move_to_front()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, FADE_SEC)
	tw.tween_interval(TAP_GUARD_MS / 1000.0 - FADE_SEC)
	tw.tween_callback(queue_free)

func _input(event: InputEvent) -> void:
	# O mesmo para teclado e controle enquanto some.
	if _closing and (event.is_action("ui_accept") or event.is_action("ui_select")):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	# Esc e P não são consumidos: sobem até o Playground, que abre a pausa.
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		get_viewport().set_input_as_handled()
		# O botão em foco age sozinho, ao soltar. Agir também aqui, no aperto, faria a tecla segurada valer duas vezes.
		if not get_viewport().gui_get_focus_owner() in [_next_btn, _skip_btn, _pause_btn]:
			_try(advance)

## Vale ao levantar o dedo: o toque que o sistema cancela (gesto de voltar) não leva a fala.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_released() and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_try(advance)
