extends Control
## Falas de uma cena, uma por tela: quem fala e o quê. Toca-se em qualquer lugar (ou em
## "Continuar") para avançar; "Pular falas" dispensa todas. O texto mora em Roteiro.gd.

signal finished        ## a última fala foi dispensada, ou o jogador pulou
signal pause_requested ## a HUD fica coberta: a pausa vem daqui

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
## Um toque duplo, ou o toque que fechou a tela anterior, não pode levar uma fala.
const TAP_GUARD_MS := 450
const FADE_SEC := 0.22

## Com o menu de pausa por cima, as falas não andam.
var paused: bool = false

var _lines: Array = []
var _index: int = 0
var _shown_at_ms: int = 0
var _closing: bool = false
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
	for s in ["margin_left", "margin_right"]:
		screen.add_theme_constant_override(s, 32)
	for s in ["margin_top", "margin_bottom"]:
		screen.add_theme_constant_override(s, 48)
	add_child(screen)

	# Colado embaixo: os botões ficam no mesmo lugar, seja a fala curta ou longa.
	var anchor := VBoxContainer.new()
	anchor.alignment = BoxContainer.ALIGNMENT_END
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(anchor)

	_panel = PanelContainer.new()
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

	_speaker_lbl = _make_label(32, Color(0.10, 0.25, 0.38))
	col.add_child(_speaker_lbl)

	_text_lbl = _make_label(38, Color(0.14, 0.11, 0.08))
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.custom_minimum_size = Vector2(0, 220)
	col.add_child(_text_lbl)

	_count_lbl = _make_label(24, Color(0.28, 0.23, 0.18))
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_count_lbl)

	_next_btn = _make_button("Continuar", 120, 36)
	_next_btn.pressed.connect(func(): _try(advance))
	col.add_child(_next_btn)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)

	_skip_btn = _make_button("Pular falas", 96, 28)
	_skip_btn.pressed.connect(func(): _try(skip))
	row.add_child(_skip_btn)

	_pause_btn = _make_button("Pausa", 96, 28)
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

func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _make_button(text: String, height: float, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", font_size)
	return button

func _show_line(index: int) -> void:
	if index < 0 or index >= _lines.size():
		return
	_index = index
	var line: Dictionary = _lines[index]
	_speaker_lbl.text = str(line.get("quem", ""))
	_text_lbl.text = str(line.get("texto", ""))
	_count_lbl.text = "%d de %d" % [index + 1, _lines.size()] if _lines.size() > 1 else ""
	repeat()

## Narra a fala em cena, com o nome de quem fala: o jogador pode não enxergar.
## Também rearma a guarda de toque: na volta da pausa, o toque repetido não leva a fala.
func repeat() -> void:
	_shown_at_ms = Time.get_ticks_msec()
	var speech := "%s: %s" % [_speaker_lbl.text, _text_lbl.text]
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
	action.call()

func _close() -> void:
	_closing = true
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
		_try(advance)

## Vale ao levantar o dedo: o toque que o sistema cancela (gesto de voltar) não leva a fala.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_released() and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_try(advance)
