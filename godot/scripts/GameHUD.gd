extends Control
## O que o HUD da partida tem além da pílula: a Pausa redonda, a faixa de escolhas da
## Prática Livre e o painel de resultado. O que se lê durante a vez mora na pílula
## (NotePanel); "Cores" e as pistas nos controles moram na Pausa.

signal start_requested(preset_id: String, cue_level: int, input_mode: int)
signal restart_requested
signal pause_requested

const TouchButton := preload("res://scripts/TouchButton.gd")
const HudLayout := preload("res://scripts/HudLayout.gd")
const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const PLAY_ICON := preload("res://assets/ui/flat/UI_Flat_ButtonPlay01a.png")
## Lugares de quando ninguém diz outro; o Playground escreve os do HudLayout.
const PAUSE_RECT := Rect2(HudLayout.MARGIN, HudLayout.MARGIN, HudLayout.PAUSE_SIDE, HudLayout.PAUSE_SIDE)
const PRACTICE_RECT := Rect2(16, 128, 688, 112)
## As duas barras da Pausa, a partir do canto do botão, e o quanto descem no toque. 6x18 com vão de
## 6 no eixo do disco (55), terminando 6 px acima da tinta da palavra: a tinta mais perto da borda
## curva é a das barras, e a folga de 14 px até ela é o pedido do dono (ver build_ui_theme.gd).
const PAUSE_BARS: Array[Rect2] = [Rect2(46, 19, 6, 18), Rect2(58, 19, 6, 18)]
const PRESSED_SINK := 4.0

var _top_panel: PanelContainer
var _row1: HBoxContainer
var _preset_opt: OptionButton
var _cue_opt: OptionButton
var _mode_opt: OptionButton
var _start_btn: Button
var _pause_btn: Button
var _stats_panel: PanelContainer
var _stats_label: Label

func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_top_panel = PanelContainer.new()
	add_child(_top_panel)
	_row1 = HBoxContainer.new()
	_row1.alignment = BoxContainer.ALIGNMENT_CENTER
	_row1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row1.add_theme_constant_override("separation", 8)
	_top_panel.add_child(_row1)

	_preset_opt = OptionButton.new()
	_preset_opt.theme_type_variation = &"OpcaoPartida"
	for p in SequencePresets.ALL:
		_preset_opt.add_item(p.label)
	_row1.add_child(_preset_opt)

	_cue_opt = OptionButton.new()
	_cue_opt.theme_type_variation = &"OpcaoPartida"
	for lvl in ["Pista 0 (tudo)", "Pista 1 (freq+cor)", "Pista 2 (só cor)", "Pista 3 (só som)"]:
		_cue_opt.add_item(lvl)
	_row1.add_child(_cue_opt)

	_mode_opt = OptionButton.new()
	_mode_opt.theme_type_variation = &"OpcaoPartida"
	for m in ["Joystick", "Piano Virtual", "Scroll de Afinação"]:
		_mode_opt.add_item(m)
	_row1.add_child(_mode_opt)

	_start_btn = Button.new()
	_start_btn.theme_type_variation = &"BotaoPartida"
	_start_btn.text = "Começar"
	_start_btn.icon = PLAY_ICON
	_start_btn.pressed.connect(_on_start_pressed)
	_row1.add_child(_start_btn)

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
	var again := Button.new()
	again.text = "Repetir"
	again.pressed.connect(_on_restart_pressed)
	col.add_child(again)

	place(PAUSE_RECT, PRACTICE_RECT)

## Onde ficam a Pausa e a faixa da Prática (retângulos do HudLayout).
func place(pause: Rect2, practice_bar: Rect2) -> void:
	_pause_btn.position = pause.position
	_pause_btn.size = pause.size
	_top_panel.position = practice_bar.position
	_top_panel.size = practice_bar.size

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

func _on_start_pressed() -> void:
	if _preset_opt.selected < 0 or _preset_opt.selected >= SequencePresets.ALL.size():
		return
	var pid: String = SequencePresets.ALL[_preset_opt.selected].id
	start_requested.emit(pid, _cue_opt.selected, _mode_opt.selected)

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

func hide_stats() -> void:
	_stats_panel.visible = false

func set_campaign_mode() -> void:
	_top_panel.visible = false

func set_sandbox_mode() -> void:
	_top_panel.visible = true
