extends Control
## O que o HUD da partida tem além da pílula: a Pausa redonda, a faixa de escolhas da
## Prática Livre e o painel de resultado. O que se lê durante a vez mora na pílula
## (NotePanel); "Cores" e as pistas nos controles moram na Pausa.
##
## A faixa da Prática são três linhas de 96, sem cartão por trás (cada peça já tem contorno e
## papel): o instrumento, Caminho e Pista, e o controle (Roda, Piano, Braço) com o Começar. Nas
## telas baixas (16:9) são duas: o instrumento vira um botão antes do Caminho (ver HudLayout). O
## controle vale na hora, sem escolher caminho nem apertar Começar: `control_chosen` diz ao jogo.
## A linha do instrumento pede a folha da escolha (`instrument_requested`).

signal start_requested(preset_id: String, cue_level: int, input_mode: int)
signal control_chosen(mode: int)
signal restart_requested
signal pause_requested
signal instrument_requested

const LinhaDeInstrumento := preload("res://scripts/LinhaDeInstrumento.gd")
const Instrumentos := preload("res://scripts/Instrumentos.gd")
const TouchButton := preload("res://scripts/TouchButton.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const Segmentado := preload("res://scripts/Segmentado.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")
const HudLayout := preload("res://scripts/HudLayout.gd")
const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
## Lugares de quando ninguém diz outro; o Playground escreve os do HudLayout. A faixa começa a 16 da
## base da linha de cima (a Pausa, que passa da pílula): ROW_END + PRACTICE_GAP, 142.
const PAUSE_RECT := Rect2(HudLayout.MARGIN, HudLayout.MARGIN, HudLayout.PAUSE_SIDE, HudLayout.PAUSE_SIDE)
const PRACTICE_RECT := Rect2(HudLayout.MARGIN, HudLayout.ROW_END + HudLayout.PRACTICE_GAP, 688.0,
	HudLayout.PRACTICE_HEIGHT)
## Alvo de toque das peças da faixa, o vão entre as linhas e entre as peças de cada linha.
const STRIP_TARGET := 96.0
const STRIP_ROW_GAP := 8
const STRIP_GAP := 16
## As duas barras da Pausa, a partir do canto do botão, e o quanto descem no toque. 6x18 com vão de
## 6 no eixo do disco (55), terminando 6 px acima da tinta da palavra: a tinta mais perto da borda
## curva é a das barras, e a folga de 14 px até ela é o pedido do dono (ver build_ui_theme.gd).
const PAUSE_BARS: Array[Rect2] = [Rect2(46, 19, 6, 18), Rect2(58, 19, 6, 18)]
const PRESSED_SINK := 4.0

var _top_panel: VBoxContainer
var _linha: LinhaDeInstrumento
var _row1: HBoxContainer
var _row2: HBoxContainer
var _preset_opt: OptionButton
var _cue_opt: OptionButton
var _mode_seg: Segmentado
var _start_btn: BotaoLinha
var _pause_btn: Button
var _stats_panel: PanelContainer
var _stats_label: Label
var _again_btn: Button
## As peças de baixo da faixa: a seta para baixo delas vai ao Repetir quando o painel está aberto.
var _bottom_pieces: Array[Control] = []

func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_top_panel = VBoxContainer.new()
	_top_panel.add_theme_constant_override("separation", STRIP_ROW_GAP)
	add_child(_top_panel)
	_linha = LinhaDeInstrumento.new(STRIP_TARGET)
	_linha.pressed.connect(func(): instrument_requested.emit())
	_top_panel.add_child(_linha)
	atualizar_instrumento()
	_row1 = _strip_row()
	_row2 = _strip_row()

	# Caminho e Pista dividem a linha 1 na razão de 1 para 2.
	_preset_opt = _strip_option(1.0)
	for p in SequencePresets.ALL:
		_preset_opt.add_item(p.label)
	_row1.add_child(_preset_opt)
	_cue_opt = _strip_option(2.0)
	for lvl in ["Pista 0 (tudo)", "Pista 1 (freq+cor)", "Pista 2 (só cor)", "Pista 3 (só som)"]:
		_cue_opt.add_item(lvl)
	_row1.add_child(_cue_opt)

	# O controle nasce marcado com o que está valendo e vale na hora; o Começar só começa. A faixa é
	# escura: o segmento de tinta dos Ajustes (Segmento) sumiria nela, então vale a variação Aba,
	# em que o ligado é o papel claro e os outros mostram o contorno.
	_mode_seg = Segmentado.new(Modes.NAMES, 0, &"Aba")
	_mode_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_seg.selecionar(InputModeSettings.mode)
	_mode_seg.escolhido.connect(_on_control_chosen)
	for i in _mode_seg.botoes.size():
		_mode_seg.botoes[i].focus_entered.connect(_on_segment_focused.bind(i))
	InputModeSettings.mode_changed.connect(_on_mode_changed_elsewhere)
	_row2.add_child(_mode_seg)

	# O principal de tinta some no escuro da faixa: a variação noturna lhe dá o contorno de papel.
	_start_btn = BotaoLinha.new("Começar", STRIP_TARGET, &"BotaoPrincipalNoturno")
	_start_btn.icone = &"play"
	_start_btn.centralizado = true
	_start_btn.pressed.connect(_on_start_pressed)
	_start_btn.focus_entered.connect(func():
		# Toque e mouse dão foco escondido: a descrição é para quem chega de teclado ou controle.
		if _start_btn.has_focus(true):
			AccessibleAnnouncer.announce("focus", "Começar a sequência. Botão.")
	)
	_row2.add_child(_start_btn)

	_pause_btn = TouchButton.new()
	_pause_btn.theme_type_variation = &"BotaoPausa"
	_pause_btn.text = "Pausa"
	_pause_btn.pressed.connect(func(): pause_requested.emit())
	_pause_btn.draw.connect(_draw_pause_bars)
	add_child(_pause_btn)

	var stats_center := CenterContainer.new()
	stats_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	stats_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stats_center)

	_stats_panel = PanelContainer.new()
	_stats_panel.visible = false
	stats_center.add_child(_stats_panel)
	var col := VBoxContainer.new()
	_stats_panel.add_child(col)
	_stats_label = Label.new()
	col.add_child(_stats_label)
	_again_btn = Button.new()
	_again_btn.text = "Repetir"
	_again_btn.pressed.connect(_on_restart_pressed)
	col.add_child(_again_btn)

	place(PAUSE_RECT, PRACTICE_RECT)
	_wire_strip_focus()

## O foco direcional da faixa. O automático do motor erra nas duas linhas de baixo: do Braço a seta da
## direita ia para a Pista (e não para o Começar), do Começar a da esquerda ia para a Pista, e do
## Curto e da Pista as setas laterais caíam no Piano. Aqui cada seta vai para a peça que está ao
## lado e, nas pontas, o foco fica onde está: a faixa não o deixa sair sem querer. A única saída é
## de propósito: a linha do instrumento, para cima, vai para a Pausa (logo acima dela, e a Pausa já
## volta para ela para baixo). Ela desce para o Curto, e o Curto e a Pista sobem para ela. A Pista,
## para baixo, vai para o Começar (embaixo da maior parte dela); Roda e
## Piano sobem para o Curto, e o Braço e o Começar, para a Pista. O Tab segue a ordem da árvore.
##
## Com o painel de resultado aberto o Repetir entra no desenho (`_point_bottom_pieces_at`): as quatro
## peças de baixo descem até ele, e ele volta para o Braço. Sem isso o foco não o alcançava pelas
## setas, e o direcional de um controle de jogo não tem Tab.
##
## Na faixa compacta o instrumento é a primeira peça da linha do Caminho: a saída para a Pausa segue
## sendo só dele, e a Roda sobe para ele. O Curto, empurrado para a direita, fica em cima do Piano.
func _wire_strip_focus() -> void:
	var wheel: Control = _mode_seg.botoes[Modes.Mode.JOYSTICK]
	var piano: Control = _mode_seg.botoes[Modes.Mode.PIANO]
	var arm: Control = _mode_seg.botoes[Modes.Mode.PITCH_SCROLL]
	# Cada linha: a peça e para onde vão a esquerda, a direita, cima e baixo.
	var rows: Array = [
		[_linha, _linha, _linha, _pause_btn, _preset_opt],
		[_preset_opt, _preset_opt, _cue_opt, _linha, wheel],
		[_cue_opt, _preset_opt, _cue_opt, _linha, _start_btn],
		[wheel, wheel, piano, _preset_opt, wheel],
		[piano, wheel, arm, _preset_opt, piano],
		[arm, piano, _start_btn, _cue_opt, arm],
		[_start_btn, arm, _start_btn, _cue_opt, _start_btn],
	]
	if _linha.compacta:
		rows[0] = [_linha, _linha, _preset_opt, _pause_btn, wheel]
		rows[1] = [_preset_opt, _linha, _cue_opt, _preset_opt, piano]
		rows[2] = [_cue_opt, _preset_opt, _cue_opt, _cue_opt, _start_btn]
		rows[3] = [wheel, wheel, piano, _linha, wheel]
	for row in rows:
		var piece: Control = row[0]
		piece.focus_neighbor_left = piece.get_path_to(row[1])
		piece.focus_neighbor_right = piece.get_path_to(row[2])
		piece.focus_neighbor_top = piece.get_path_to(row[3])
		piece.focus_neighbor_bottom = piece.get_path_to(row[4])
	_bottom_pieces = [wheel, piano, arm, _start_btn]
	_again_btn.focus_neighbor_top = _again_btn.get_path_to(arm)

## Para onde vai a seta para baixo das peças de baixo da faixa: o Repetir (painel aberto) ou, sem
## ele, elas mesmas (o foco fica onde está).
func _point_bottom_pieces_at(target: Control = null) -> void:
	for piece in _bottom_pieces:
		piece.focus_neighbor_bottom = piece.get_path_to(target if target != null else piece)

## Uma linha da faixa: peças de 96 separadas por 16.
func _strip_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", STRIP_GAP)
	_top_panel.add_child(row)
	return row

## Seletor de lista de 96, com o popup embutido e a letra de 32; `ratio` reparte a linha.
func _strip_option(ratio: float) -> OptionButton:
	var option := OptionButton.new()
	option.theme_type_variation = &"OpcaoPratica"
	option.custom_minimum_size.y = STRIP_TARGET
	option.fit_to_longest_item = true
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.size_flags_stretch_ratio = ratio
	return option

## Onde ficam a Pausa e a faixa da Prática (retângulos do HudLayout), e o vão entre as linhas
## dela, que encolhe onde o braço não caberia. `compacta` (telas baixas): a linha do instrumento vira
## um botão na linha do Caminho.
func place(pause: Rect2, practice_bar: Rect2, vao := HudLayout.PRACTICE_VAO, compacta := false) -> void:
	_pause_btn.position = pause.position
	_pause_btn.size = pause.size
	_compactar(compacta)
	_top_panel.add_theme_constant_override("separation", int(vao))
	_top_panel.position = practice_bar.position
	_top_panel.size = practice_bar.size

func _compactar(compacta: bool) -> void:
	if compacta == _linha.compacta:
		return
	_linha.compacta = compacta
	_linha.reparent(_row1 if compacta else _top_panel, false)
	_linha.get_parent().move_child(_linha, 0)
	_wire_strip_focus()
	if _stats_panel.visible:  # o caminho das setas até o Repetir
		_point_bottom_pieces_at(_again_btn)

## A linha diz o que soa na Prática: a escolha de quem joga, ou o piano.
func atualizar_instrumento() -> void:
	_linha.mostrar(Instrumentos.para(null))

## Fechada a folha, o foco volta à linha que a abriu.
func focar_instrumento() -> void:
	_linha.grab_focus()

## Atos II e III: a Pausa escurece junto com a visão do Arthur. A faixa da Prática Livre
## fica de fora: nenhuma cena dela tem cone ou apagão.
func set_night(night: bool) -> void:
	_pause_btn.theme_type_variation = &"BotaoPausaNoturno" if night else &"BotaoPausa"

## As barras são desenho, não texto: a fonte do motor não traz o sinal de pausa.
func _draw_pause_bars() -> void:
	var color := _pause_btn.get_theme_color("glyph_color")
	for bar in _pause_bar_rects():
		_pause_btn.draw_rect(bar, color)

## As barras onde estão agora, a partir do canto do botão: com o dedo em cima elas afundam o
## mesmo que a palavra, e o desenho inteiro desce junto.
func _pause_bar_rects() -> Array[Rect2]:
	var mode := _pause_btn.get_draw_mode()
	var sink := PRESSED_SINK if mode in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED] else 0.0
	var out: Array[Rect2] = []
	for bar in PAUSE_BARS:
		out.append(Rect2(bar.position + Vector2(0.0, sink), bar.size))
	return out

## Começar leva o controle que está na tela: ele já vale desde que foi tocado.
func _on_start_pressed() -> void:
	if _preset_opt.selected < 0 or _preset_opt.selected >= SequencePresets.ALL.size():
		return
	var pid: String = SequencePresets.ALL[_preset_opt.selected].id
	start_requested.emit(pid, _cue_opt.selected, _mode_seg.selecionado)

## Tocar num segmento troca o controle na hora (o Playground o aplica) e fala a troca.
func _on_control_chosen(index: int) -> void:
	control_chosen.emit(index)
	_say_control(index, "confirm")

## Os Ajustes (ou outra tela) mudaram o controle: a faixa acompanha, sem avisar de volta.
func _on_mode_changed_elsewhere(mode: int) -> void:
	_mode_seg.selecionar(mode)

func _on_segment_focused(index: int) -> void:
	if _mode_seg.botoes[index].has_focus(true):
		_say_control(index, "focus")

## "Piano, 2 de 3, selecionado.", como nos Ajustes.
func _say_control(index: int, sound: String) -> void:
	AccessibleAnnouncer.announce(sound, "%s, %d de %d%s." % [Modes.SPOKEN[index], index + 1,
		Modes.NAMES.size(), ", selecionado" if _mode_seg.selecionado == index else ""])

func _on_restart_pressed() -> void:
	restart_requested.emit()

func show_stats(stats: Dictionary) -> void:
	if stats.has("pitch_misses") and stats.has("wall_bumps") and (stats.pitch_misses > 0 or stats.wall_bumps > 0):
		_stats_label.text = "Acertos de 1ª: %d\nErros: %d (Tom: %d | Parede: %d)\nTempo: %.1f s" % [
			stats.first_try_hits, stats.total_trips, stats.pitch_misses, stats.wall_bumps, stats.elapsed_sec]
	else:
		_stats_label.text = "Acertos de 1ª: %d\nErros: %d\nTempo: %.1f s" % [
			stats.first_try_hits, stats.total_trips, stats.elapsed_sec]
	_stats_panel.visible = true
	_point_bottom_pieces_at(_again_btn)

func hide_stats() -> void:
	_stats_panel.visible = false
	_point_bottom_pieces_at()

func set_campaign_mode() -> void:
	_top_panel.visible = false

func set_sandbox_mode() -> void:
	_top_panel.visible = true
