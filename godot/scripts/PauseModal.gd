extends Control
## Modal de pausa suspenso sobre a gameplay.
## Permite pausar o Conductor, reiniciar a fase ou retornar ao menu,
## com focus trap, navegação por gamepad/teclado, contraste e retorno sonoro acessível.

signal resume_requested
signal restart_requested
signal level_select_requested

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const COLOR_SCREEN_SCENE := preload("res://scenes/ColorSchemeScreen.tscn")

var _menu_col: VBoxContainer
var _resume_btn: Button
var _restart_btn: Button
var _menu_btn: Button
var _colors_btn: Button
var _cues_toggle: Button
var _talkback_toggle: Button
var _sub_modal: Control = null
var _previous_focus: Control = null
var _confirm_dialog: VBoxContainer = null
## Pausa depois da cena concluída (falas de fechamento): sair não desfaz nada.
var progress_saved: bool = false

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Fundo semitransparente escurecido para isolar o modal da cena
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.07, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(672, 500)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(s, 16)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)
	_menu_col = col

	var title := Label.new()
	title.text = "Um Instante de Silêncio"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"TituloFolha"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)

	# 1. Continuar
	_resume_btn = Button.new()
	_resume_btn.theme_type_variation = &"BotaoPrincipal"
	_resume_btn.custom_minimum_size = Vector2(0, 50)
	_resume_btn.text = "Retomar os Passos"
	_resume_btn.pressed.connect(_on_resume_pressed)
	_resume_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Retomar os passos. Volta à melodia e à caminhada. Botão 1 de 6.")
	)
	col.add_child(_resume_btn)

	# 2. Reiniciar
	_restart_btn = Button.new()
	_restart_btn.custom_minimum_size = Vector2(0, 50)
	_restart_btn.text = "Recomeçar a Memória"
	_restart_btn.pressed.connect(_on_restart_pressed)
	_restart_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Recomeçar a memória do primeiro passo. Pede confirmação. Botão 2 de 6.")
	)
	col.add_child(_restart_btn)

	# 3. Pistas nos Controles (Toggle com texto, glifo e som dinâmicos)
	_cues_toggle = Button.new()
	_cues_toggle.theme_type_variation = &"Chave"
	_cues_toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cues_toggle.custom_minimum_size = Vector2(0, 50)
	_cues_toggle.toggle_mode = true
	_cues_toggle.button_pressed = ColorSchemeSettings.shows_control_cues()
	_update_cues_toggle_text()
	_cues_toggle.toggled.connect(_on_cues_toggled)
	_cues_toggle.focus_entered.connect(func():
		var estado := "Ligadas" if _cues_toggle.button_pressed else "Desligadas"
		AccessibleAnnouncer.announce("focus", "Pistas nos Controles: %s. Pressione A ou Espaço para alterar. Botão 3 de 6." % estado)
	)
	col.add_child(_cues_toggle)

	# 4. Voz do Narrador / Talkback (Opcional)
	_talkback_toggle = Button.new()
	_talkback_toggle.theme_type_variation = &"Chave"
	_talkback_toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talkback_toggle.custom_minimum_size = Vector2(0, 50)
	_talkback_toggle.toggle_mode = true
	_talkback_toggle.button_pressed = AccessibleAnnouncer.is_tts_enabled()
	_update_talkback_toggle_text()
	_talkback_toggle.toggled.connect(_on_talkback_toggled)
	_talkback_toggle.focus_entered.connect(func():
		var estado := "Ligada" if _talkback_toggle.button_pressed else "Desligada"
		AccessibleAnnouncer.announce("focus", "Voz do Narrador: %s. Pressione A ou Espaço para alterar. Botão 4 de 6." % estado)
	)
	col.add_child(_talkback_toggle)

	# 5. Cores das Notas
	_colors_btn = Button.new()
	_colors_btn.custom_minimum_size = Vector2(0, 50)
	_colors_btn.text = "Cores e Contrastes..."
	_colors_btn.pressed.connect(_on_colors_pressed)
	_colors_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Cores e Contrastes. Abre tela de personalização da paleta. Botão 5 de 6.")
	)
	col.add_child(_colors_btn)

	# 6. Diário de Memórias
	_menu_btn = Button.new()
	_menu_btn.custom_minimum_size = Vector2(0, 50)
	_menu_btn.text = "Guardar Diário e Sair"
	_menu_btn.pressed.connect(_on_menu_pressed)
	_menu_btn.focus_entered.connect(func():
		var efeito := "Esta memória já está guardada." if progress_saved else "O progresso desta tentativa será desfeito."
		AccessibleAnnouncer.announce("focus", "Guardar Diário e Sair. %s Botão 6 de 6." % efeito)
	)
	col.add_child(_menu_btn)

	_setup_focus_trap()
	call_deferred("_focus_initial")

func _setup_focus_trap() -> void:
	# F2: Configura focus trap fechando o loop de navegação vertical
	_resume_btn.focus_neighbor_top = _menu_btn.get_path()
	_resume_btn.focus_neighbor_bottom = _restart_btn.get_path()

	_restart_btn.focus_neighbor_top = _resume_btn.get_path()
	_restart_btn.focus_neighbor_bottom = _cues_toggle.get_path()

	_cues_toggle.focus_neighbor_top = _restart_btn.get_path()
	_cues_toggle.focus_neighbor_bottom = _talkback_toggle.get_path()

	_talkback_toggle.focus_neighbor_top = _cues_toggle.get_path()
	_talkback_toggle.focus_neighbor_bottom = _colors_btn.get_path()

	_colors_btn.focus_neighbor_top = _talkback_toggle.get_path()
	_colors_btn.focus_neighbor_bottom = _menu_btn.get_path()

	_menu_btn.focus_neighbor_top = _colors_btn.get_path()
	_menu_btn.focus_neighbor_bottom = _resume_btn.get_path()

func _focus_initial() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	if _resume_btn != null and is_instance_valid(_resume_btn):
		_resume_btn.grab_focus()
	AccessibleAnnouncer.announce("pause", "Um instante de silêncio. Jogo pausado. Foco em Retomar os Passos.")

func _update_cues_toggle_text() -> void:
	var on := _cues_toggle.button_pressed
	_cues_toggle.text = "Pistas nos Controles: %s [%s]" % [
		"Ligadas" if on else "Desligadas",
		"✓" if on else "✕"
	]

func _on_cues_toggled(enabled: bool) -> void:
	ColorSchemeSettings.set_control_cues(enabled)
	ColorSchemeSettings.save_to_disk()
	_update_cues_toggle_text()
	var earcon := "toggle_on" if enabled else "toggle_off"
	var estado := "Ligadas" if enabled else "Desligadas"
	AccessibleAnnouncer.announce(earcon, "Pistas nos controles: %s" % estado)

func _update_talkback_toggle_text() -> void:
	var on := _talkback_toggle.button_pressed
	_talkback_toggle.text = "Voz do Narrador: %s [%s]" % [
		"Ligada" if on else "Desligada",
		"✓" if on else "✕"
	]

func _on_talkback_toggled(enabled: bool) -> void:
	AccessibleAnnouncer.set_tts_enabled(enabled)
	_update_talkback_toggle_text()
	var earcon := "toggle_on" if enabled else "toggle_off"
	var estado := "Ligada" if enabled else "Desligada"
	AccessibleAnnouncer.announce(earcon, "Voz do narrador: %s" % estado)

func _unhandled_input(event: InputEvent) -> void:
	# F3: Atalho para fechar pausa (Esc, P, Joypad Start, ui_cancel)
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		handle_go_back()

## Voltar um passo: confirmação, depois o sub-painel, depois o jogo.
func handle_go_back() -> void:
	if _confirm_dialog != null and is_instance_valid(_confirm_dialog):
		_close_confirm_dialog()
	elif _sub_modal != null and is_instance_valid(_sub_modal):
		_close_sub_modal()
	else:
		_on_resume_pressed()

func _on_resume_pressed() -> void:
	_restore_previous_focus()
	resume_requested.emit()

func _on_restart_pressed() -> void:
	_show_confirmation(
		"Deseja recomeçar esta lembrança do primeiro passo?",
		func():
			_restore_previous_focus()
			restart_requested.emit(),
		"Continuar Ouvindo",
		"Recomeçar"
	)

func _on_menu_pressed() -> void:
	var aviso := "Deseja fechar esta página por enquanto? Os passos desta tentativa serão desfeitos."
	if progress_saved:
		aviso = "Esta memória já está guardada. Deseja fechar a página?"
	_show_confirmation(
		aviso,
		func():
			_restore_previous_focus()
			level_select_requested.emit(),
		"Ficar na Memória",
		"Fechar Página"
	)

## A pergunta toma o lugar do menu, dentro do mesmo painel.
func _show_confirmation(message: String, on_confirm: Callable, cancel_text: String = "Cancelar", confirm_text: String = "Confirmar") -> void:
	_drop_confirmation()

	_confirm_dialog = VBoxContainer.new()
	_confirm_dialog.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_dialog.add_theme_constant_override("separation", 14)
	# Do tamanho do menu que sai, para o painel não pular.
	_confirm_dialog.custom_minimum_size = _menu_col.get_combined_minimum_size()
	_menu_col.hide()
	_menu_col.add_sibling(_confirm_dialog)

	var lbl := Label.new()
	lbl.text = message
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_dialog.add_child(lbl)

	var cancel_btn := Button.new()
	cancel_btn.name = "CancelBtn"
	cancel_btn.custom_minimum_size = Vector2(0, 50)
	cancel_btn.text = cancel_text
	cancel_btn.pressed.connect(_close_confirm_dialog)
	_confirm_dialog.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.name = "ConfirmBtn"
	confirm_btn.custom_minimum_size = Vector2(0, 50)
	confirm_btn.text = confirm_text
	confirm_btn.pressed.connect(func():
		_drop_confirmation()
		on_confirm.call()
	)
	_confirm_dialog.add_child(confirm_btn)

	# Foco preso: cima, baixo e Tab trocam de resposta; os lados não saem do lugar.
	for pair: Array in [[cancel_btn, confirm_btn], [confirm_btn, cancel_btn]]:
		var from: Button = pair[0]
		var other: NodePath = pair[1].get_path()
		from.focus_neighbor_top = other
		from.focus_neighbor_bottom = other
		from.focus_next = other
		from.focus_previous = other
		from.focus_neighbor_left = from.get_path()
		from.focus_neighbor_right = from.get_path()

	# Foco padrão no Cancelar por segurança
	cancel_btn.call_deferred("grab_focus")
	AccessibleAnnouncer.announce("focus", "%s Foco em %s." % [message, cancel_text])

func _close_confirm_dialog() -> void:
	_drop_confirmation()
	if _resume_btn != null and is_instance_valid(_resume_btn):
		_resume_btn.grab_focus()
	AccessibleAnnouncer.announce("cancel", "Cancelado. De volta ao menu de pausa.")

## Devolve o menu sem falar nada: quem confirmou não cancelou.
func _drop_confirmation() -> void:
	if _confirm_dialog != null and is_instance_valid(_confirm_dialog):
		_confirm_dialog.hide()
		_confirm_dialog.queue_free()
	_confirm_dialog = null
	_menu_col.show()

func _on_colors_pressed() -> void:
	if _sub_modal != null:
		return
	var modal = COLOR_SCREEN_SCENE.instantiate()
	_sub_modal = modal
	add_child(modal)
	AccessibleAnnouncer.announce("confirm", "Tela de cores das notas aberta.")
	modal.closed.connect(_close_sub_modal)

func _close_sub_modal() -> void:
	if _sub_modal != null and is_instance_valid(_sub_modal):
		_sub_modal.queue_free()
		_sub_modal = null
	# F9: Restaura o foco para o botão de origem ao fechar
	if _colors_btn != null and is_instance_valid(_colors_btn):
		_colors_btn.grab_focus()
	AccessibleAnnouncer.announce("cancel", "Cores das notas fechado. Foco em Cores das Notas.")

func _restore_previous_focus() -> void:
	if _previous_focus != null and is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
