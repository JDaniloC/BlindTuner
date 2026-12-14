extends Control
## Tela unificada de Configurações e Acessibilidade do BlindTuner.
## Oferece controle de volumes, pistas visuais, modo de input e reset de progresso.

signal closed

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FocusRing := preload("res://scripts/FocusRing.gd")
const COLOR_SCREEN_SCENE := preload("res://scenes/ColorSchemeScreen.tscn")
const RESET_LABEL := "Redefinir Progresso"
const RESET_CONFIRM_LABEL := "Toque de novo para apagar"
## Prazo do segundo toque; passado isso, o botão volta a pedir os dois.
const RESET_CONFIRM_SEC := 8.0

var _master_slider: HSlider
var _reset_timer: Timer  # rodando = o próximo toque em Redefinir apaga
var _sfx_slider: HSlider
var _cues_toggle: Button
var _mode_opt: OptionButton
var _reset_btn: Button
var _close_btn: Button
var _colors_btn: Button
var _sub_modal: Control = null

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := PanelContainer.new()
	bg.theme_type_variation = &"Tela"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	bg.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var title := Label.new()
	title.text = "Ajustes"
	title.theme_type_variation = &"Titulo"
	col.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Rótulos compridos quebram a linha; a lista não anda para os lados.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A folga do anel sai pelos lados da coluna: a lista alinha com o título e o rodapé.
	var bleed := MarginContainer.new()
	bleed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right"]:
		bleed.add_theme_constant_override(side, -FocusRing.OUTSET)
	col.add_child(bleed)
	bleed.add_child(scroll)

	# O anel de foco é desenhado 8 px por fora do controle, e a rolagem corta o que passa.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		room.add_theme_constant_override(side, FocusRing.OUTSET)
	scroll.add_child(room)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	room.add_child(content)

	# --- Seção Áudio ---
	var vol_box := VBoxContainer.new()
	vol_box.add_theme_constant_override("separation", 8)
	content.add_child(vol_box)

	var vol_label := Label.new()
	vol_label.text = "Volume Geral:"
	vol_box.add_child(vol_label)

	_master_slider = HSlider.new()
	_master_slider.min_value = 0.0
	_master_slider.max_value = 1.0
	_master_slider.custom_minimum_size = Vector2(0, 96)
	_master_slider.step = 0.05
	_master_slider.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	_master_slider.value_changed.connect(_on_master_volume_changed)
	vol_box.add_child(_master_slider)

	# --- Seção Visual & Acessibilidade ---
	_build_section_header(content, "Acessibilidade Visual")

	_cues_toggle = _switch()
	_cues_toggle.button_pressed = ColorSchemeSettings.shows_control_cues()
	_update_switch_text(_cues_toggle, "Pistas nos controles", "Ligadas", "Desligadas")
	_cues_toggle.toggled.connect(_on_cues_toggled)
	content.add_child(_cues_toggle)

	_colors_btn = Button.new()
	_colors_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_colors_btn.text = "Paleta de Cores das Notas..."
	_colors_btn.pressed.connect(_on_colors_pressed)
	content.add_child(_colors_btn)

	var vision_toggle := _switch()
	vision_toggle.button_pressed = CueSettings.vision_effects_enabled
	var vision_text := func(): _update_switch_text(
		vision_toggle, "Efeitos de Transição", "Ligados", "Desligados")
	vision_text.call()
	vision_toggle.toggled.connect(_on_vision_effects_toggled)
	vision_toggle.toggled.connect(vision_text.unbind(1))
	content.add_child(vision_toggle)

	var talkback_toggle := _switch()
	talkback_toggle.button_pressed = AccessibleAnnouncer.is_tts_enabled()
	_update_talkback_button_text(talkback_toggle)
	talkback_toggle.toggled.connect(func(pressed: bool):
		AccessibleAnnouncer.set_tts_enabled(pressed)
		_update_talkback_button_text(talkback_toggle)
		var earcon := "toggle_on" if pressed else "toggle_off"
		var estado := "Ligada" if pressed else "Desligada"
		AccessibleAnnouncer.announce(earcon, "Voz do narrador: %s" % estado)
	)
	content.add_child(talkback_toggle)

	# --- Seção Controles ---
	_build_section_header(content, "Modo de Entrada Padrão")

	_mode_opt = OptionButton.new()
	_mode_opt.fit_to_longest_item = false
	_mode_opt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for m in ["Joystick (8 direções)", "Piano Virtual", "Scroll de Afinação"]:
		_mode_opt.add_item(m)
	_mode_opt.selected = InputModeSettings.mode
	_mode_opt.item_selected.connect(_on_mode_selected)
	content.add_child(_mode_opt)

	# --- Botões de Ação Inferiores ---
	# Um sobre o outro: o pedido de confirmação é comprido, e lado a lado ele
	# empurrava o "Salvar e Voltar" para fora da tela.
	var footer_box := VBoxContainer.new()
	footer_box.add_theme_constant_override("separation", 16)
	col.add_child(footer_box)

	_reset_btn = Button.new()
	_reset_btn.theme_type_variation = &"BotaoPerigo"
	_reset_btn.text = RESET_LABEL
	_reset_btn.pressed.connect(_on_reset_pressed)
	footer_box.add_child(_reset_btn)

	_reset_timer = Timer.new()
	_reset_timer.one_shot = true
	_reset_timer.wait_time = RESET_CONFIRM_SEC
	_reset_timer.timeout.connect(_disarm_reset)
	add_child(_reset_timer)

	_close_btn = Button.new()
	_close_btn.theme_type_variation = &"BotaoPrincipal"
	_close_btn.text = "Salvar e Voltar"
	_close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_btn.pressed.connect(func():
		_disarm_reset()
		closed.emit()
	)
	footer_box.add_child(_close_btn)

## O mesmo que "Salvar e Voltar".
func handle_go_back() -> void:
	closed.emit()

func _build_section_header(parent: Control, header_text: String) -> void:
	var lbl := Label.new()
	lbl.text = "— %s —" % header_text
	lbl.theme_type_variation = &"Apoio"
	parent.add_child(lbl)

## Chave: invertida quando ligada, com o estado escrito no rótulo.
func _switch() -> Button:
	var btn := Button.new()
	btn.theme_type_variation = &"Chave"
	btn.toggle_mode = true
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return btn

func _update_switch_text(btn: Button, label: String, on_word: String, off_word: String) -> void:
	var on := btn.button_pressed
	btn.text = "%s: %s [%s]" % [label, on_word if on else off_word, "✓" if on else "✕"]

func _on_master_volume_changed(val: float) -> void:
	AudioManager.set_master_volume(val)
	SaveManager.set_preference("master_volume", val)

func _on_vision_effects_toggled(enabled: bool) -> void:
	CueSettings.set_vision_effects_enabled(enabled)
	SaveManager.set_preference("vision_effects", enabled)

func _on_cues_toggled(enabled: bool) -> void:
	ColorSchemeSettings.set_control_cues(enabled)
	ColorSchemeSettings.save_to_disk()
	_update_switch_text(_cues_toggle, "Pistas nos controles", "Ligadas", "Desligadas")

func _update_talkback_button_text(btn: Button) -> void:
	_update_switch_text(btn, "Voz do Narrador", "Ligada", "Desligada")

func _on_colors_pressed() -> void:
	if _sub_modal != null:
		return
	_disarm_reset()
	var modal = COLOR_SCREEN_SCENE.instantiate()
	_sub_modal = modal
	add_child(modal)
	modal.closed.connect(func():
		_sub_modal.queue_free()
		_sub_modal = null
	)

func _on_mode_selected(idx: int) -> void:
	InputModeSettings.set_mode(idx)

## Apagar pede dois toques no mesmo botão: o primeiro só arma.
func _on_reset_pressed() -> void:
	if _reset_timer.is_stopped():
		_reset_btn.text = RESET_CONFIRM_LABEL
		_reset_btn.theme_type_variation = &"BotaoPerigoArmado"
		_reset_timer.start()
		AccessibleAnnouncer.announce("boundary", "Toque de novo para apagar todo o progresso.")
		return
	_reset_timer.stop()
	SaveManager.reset_progress()
	# A cena em que o jogador estava pode ter voltado a ficar trancada.
	LevelManager.current_level = LevelCatalog.get_first_level()
	_reset_btn.theme_type_variation = &"BotaoPerigo"
	_reset_btn.text = "Progresso Redefinido!"
	AccessibleAnnouncer.announce("confirm", "Progresso redefinido.")

func _disarm_reset() -> void:
	_reset_timer.stop()
	_reset_btn.theme_type_variation = &"BotaoPerigo"
	_reset_btn.text = RESET_LABEL
