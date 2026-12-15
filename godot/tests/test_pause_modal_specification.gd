extends GutTest
## Especificação da Pausa em folha: seis itens de largura inteira, confirmações dentro da
## própria folha e os Ajustes abertos por cima.

const PauseModalScene := preload("res://scenes/PauseModal.tscn")

## Arquivos próprios para o que os interruptores e a tela de Cores gravam: sem a
## redireção a suíte sobrescreveria a configuração de quem joga na mesma máquina.
const CUES_TEST_PATH := "user://test_pause_cues.cfg"
const SAVE_TEST_PATH := "user://test_pause_save.json"

const RESTART_QUESTION := "Deseja recomeçar esta lembrança do primeiro passo?"
const LEAVE_QUESTION := "Deseja fechar esta página por enquanto? Os passos desta tentativa serão desfeitos."

var _screen: SubViewport
var _modal: Control
var _cues_before := true
var _scheme_before := ""
var _custom_before: Array[Color] = []
var _tts_before := false
var _effects_before := true

## Aqui e não no fim dos testes: falhando no meio, a redireção vazaria para a suíte.
## "Restaurar" zera também o esquema e as cores do jogador: voltam todos.
func after_each():
	AccessibleAnnouncer.set_tts_enabled(_tts_before)
	CueSettings.vision_effects_enabled = _effects_before
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CUES_TEST_PATH))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH
	for i in range(_custom_before.size()):
		ColorSchemeSettings.set_custom_color(i, _custom_before[i])
	ColorSchemeSettings.set_scheme(_scheme_before)
	ColorSchemeSettings.set_control_cues(_cues_before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_TEST_PATH))
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()

func before_each():
	_cues_before = ColorSchemeSettings.control_cues
	_scheme_before = ColorSchemeSettings.scheme_id
	_custom_before = ColorSchemeSettings.custom_colors()
	_tts_before = AccessibleAnnouncer.is_tts_enabled()
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false
	ColorSchemeSettings.config_path = CUES_TEST_PATH
	SaveManager.save_file_path = SAVE_TEST_PATH
	SaveManager.load_data()
	_modal = await _open()

func _open(subtitle := "", automatic := false) -> Control:
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)
	var modal: Control = PauseModalScene.instantiate()
	modal.subtitulo = subtitle
	modal.automatica = automatic
	_screen.add_child(modal)
	await wait_frames(3)
	return modal

func _buttons(modal: Control) -> Array:
	return [modal._resume_btn, modal._restart_btn, modal._cues_toggle,
		modal._talkback_toggle, modal._settings_btn, modal._menu_btn]

func _labels(modal: Control, text: String) -> Array:
	return modal.find_children("*", "Label", true, false).filter(
		func(l: Label): return l.text == text and l.is_visible_in_tree())

func _finger(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	_screen.push_input(event)

func _tap(control: Control) -> void:
	_finger(control.get_global_rect().get_center(), true)
	_finger(control.get_global_rect().get_center(), false)

func _action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_screen.push_input(event)

func _joy_b() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_B
	event.pressed = true
	_screen.push_input(event)

func _settings_screens() -> Array:
	return _modal.get_children().filter(func(n: Node):
		return n.get_script() != null and n.get_script().resource_path.ends_with("SettingsScreen.gd") \
			and not n.is_queued_for_deletion())

## -------------------------------------------------------------------------
## Cenário 1: a folha e os seis itens
## -------------------------------------------------------------------------
func test_modal_hierarchy_and_node_types():
	assert_eq(_modal.process_mode, Node.PROCESS_MODE_ALWAYS, "O modal deve processar mesmo com a cena pausada")
	assert_eq(_modal.mouse_filter, Control.MOUSE_FILTER_STOP, "O modal deve absorver todos os cliques do mouse")
	assert_almost_eq(_modal._folha.veu.color.a, 0.85, 0.001, "véu de 0,85")
	assert_eq(_modal._folha.vao, 16)
	var panel: PanelContainer = _modal._folha.painel
	assert_eq(panel.get_global_rect().end.y, 1280.0, "a folha encosta embaixo")

	var top := 0.0
	for button: Button in _buttons(_modal):
		assert_not_null(button)
		assert_true(panel.is_ancestor_of(button))
		var rect := button.get_global_rect()
		assert_eq([rect.position.x, rect.size.x], [48.0, 624.0], "largura inteira: %s" % button.name)
		assert_gt(rect.position.y, top, "na ordem de cima para baixo: %s" % button.name)
		top = rect.end.y

	assert_eq(_modal._resume_btn.text, "Voltar a tocar")
	assert_eq(_modal._restart_btn.text, "Recomeçar")
	assert_eq(_modal._cues_toggle.rotulo_lbl.text, "Pistas nos controles")
	assert_eq(_modal._talkback_toggle.rotulo_lbl.text, "Voz do narrador")
	assert_eq(_modal._settings_btn.text, "Ajustes e cores")
	assert_eq(_modal._menu_btn.text, "Sair para o diário")

	assert_eq(_modal._resume_btn.theme_type_variation, &"BotaoPrincipal")
	assert_eq(_modal._resume_btn.icone, &"play")
	assert_true(_modal._resume_btn.centralizado)
	assert_eq(_modal._restart_btn.theme_type_variation, &"BotaoPerigo")
	assert_eq(_modal._restart_btn.icone, &"recomecar")
	assert_false(_modal._restart_btn.centralizado)
	assert_true(_modal._settings_btn.seta)
	assert_eq(_modal._menu_btn.theme_type_variation, &"BotaoPerigo")
	assert_eq(_modal._menu_btn.icone, &"sair")
	assert_eq(_modal._resume_btn.size.y, 120.0)
	for button: Button in [_modal._restart_btn, _modal._settings_btn, _modal._menu_btn]:
		assert_eq(button.size.y, 96.0, button.text)
	for toggle: Button in [_modal._cues_toggle, _modal._talkback_toggle]:
		assert_eq(toggle.size.y, 120.0, toggle.rotulo_lbl.text)

func test_the_title_and_the_subtitle_from_the_match():
	var title := _labels(_modal, "Um instante de silêncio")
	assert_eq(title.size(), 1)
	assert_eq((title[0] as Label).theme_type_variation, &"TituloFolha")
	assert_false(_modal._subtitulo_lbl.visible, "sem partida não há subtítulo")

	var modal := await _open("1.3 O Cancelamento · nota 5 de 14")
	var subtitle: Label = modal._subtitulo_lbl
	assert_true(subtitle.is_visible_in_tree())
	assert_eq(subtitle.text, "1.3 O Cancelamento · nota 5 de 14")
	assert_eq(subtitle.get_theme_font_size("font_size"), 32)
	assert_eq(subtitle.get_theme_color("font_color"), Color("#4e3d30"), "tinta 2")
	var above: Label = _labels(modal, "Um instante de silêncio")[0]
	assert_eq(subtitle.get_global_rect().position.y, above.get_global_rect().end.y + 4.0,
		"colado no título")

func test_only_the_automatic_pause_shows_why_it_paused():
	assert_false(_modal._aviso.visible, "pausa pedida pelo jogador não explica nada")
	assert_true(AccessibleAnnouncer._last_announced_text.begins_with("Um instante de silêncio."),
		AccessibleAnnouncer._last_announced_text)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Voltar a tocar")

	var modal := await _open("3.1 Rumo à Estação", true)
	assert_true(modal._aviso.is_visible_in_tree())
	assert_eq(_labels(modal, "Pausado: o jogo saiu da tela.").size(), 1)
	var icons: Array = modal._aviso.find_children("*", "Control", true, false).filter(
		func(n: Control): return n.get_script() == load("res://scripts/UiIcon.gd"))
	assert_eq(icons.size(), 1)
	assert_eq([icons[0].glifo, icons[0].size], [&"tela", Vector2(36, 36)])
	assert_eq(modal._aviso.theme_type_variation, &"FaixaAviso")
	assert_lt(modal._aviso.get_global_rect().end.y, modal._resume_btn.get_global_rect().position.y)
	assert_true(AccessibleAnnouncer._last_announced_text.begins_with("Pausado"),
		"a fala começa pelo motivo: %s" % AccessibleAnnouncer._last_announced_text)

## -------------------------------------------------------------------------
## Cenário 2: Focus Trap Circular e Foco Inicial
## -------------------------------------------------------------------------
func test_focus_trap_completes_full_cycle():
	assert_true(_modal._resume_btn.has_focus(), "O foco inicial deve ser em Voltar a tocar")
	var order := _buttons(_modal)
	for i in order.size():
		assert_eq(order[i].focus_neighbor_bottom, order[(i + 1) % 6].get_path(), "baixo de %d" % i)
		assert_eq(order[i].focus_neighbor_top, order[(i + 5) % 6].get_path(), "cima de %d" % i)
	for i in order.size():
		_action(&"ui_down")
		assert_eq(_screen.gui_get_focus_owner(), order[(i + 1) % 6], "seta %d" % i)

func test_each_item_says_its_name_and_its_place():
	ColorSchemeSettings.set_control_cues(false)
	AccessibleAnnouncer.set_tts_enabled(true)
	_modal._talkback_toggle.set_pressed_no_signal(true)
	var expected := ["Voltar a tocar.", "Recomeçar a memória do primeiro passo.",
		"Pistas nos controles, desligada.", "Voz do narrador, ligada.", "Ajustes e cores.",
		"Sair para o diário."]
	var order := _buttons(_modal)
	order[5].grab_focus()
	for i in order.size():
		order[i].grab_focus()
		var said := AccessibleAnnouncer._last_announced_text
		assert_true(said.begins_with(expected[i]), "%d: %s" % [i, said])
		assert_true(said.ends_with("Botão %d de 6." % (i + 1)), "%d: %s" % [i, said])

func test_the_switches_say_the_new_state_when_flipped():
	ColorSchemeSettings.set_control_cues(true)
	await wait_frames(1)
	_tap(_modal._cues_toggle)
	assert_false(ColorSchemeSettings.shows_control_cues())
	assert_eq(_modal._cues_toggle.estado_lbl.text, "Desligadas")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Pistas nos controles, desligada.")
	assert_true(FileAccess.file_exists(CUES_TEST_PATH), "o toque grava a preferência")
	var before := AccessibleAnnouncer.is_tts_enabled()
	_tap(_modal._talkback_toggle)
	assert_eq(AccessibleAnnouncer.is_tts_enabled(), not before)
	assert_eq(_modal._talkback_toggle.estado_lbl.text, "Desligada" if before else "Ligada")
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Voz do narrador, %s." % ("desligada" if before else "ligada"))

## -------------------------------------------------------------------------
## Cenário 3: Confirmação Não-Destrutiva com Foco de Segurança
## -------------------------------------------------------------------------
func test_destructive_actions_require_confirmation_with_safe_focus():
	_modal._restart_btn.pressed.emit()
	await wait_frames(2)
	assert_not_null(_modal._confirm_dialog, "Diálogo de confirmação deve ser aberto ao pedir restart")

	var cancel_btn: Button = _modal._confirm_dialog.find_child("CancelBtn", true, false)
	assert_not_null(cancel_btn, "Botão cancelar deve existir no diálogo")
	assert_true(cancel_btn.has_focus(), "O foco de segurança DEVE estar no botão de continuar")

	_modal._close_confirm_dialog()
	await wait_frames(2)
	assert_null(_modal._confirm_dialog, "Diálogo deve ser liberado após cancelar")
	assert_true(_modal._resume_btn.has_focus(), "Foco deve retornar para o botão Voltar a tocar")

## A confirmação troca o conteúdo da própria folha: nada de caixa solta no canto.
func test_confirmation_replaces_the_menu_inside_the_same_sheet():
	var panel: PanelContainer = _modal._folha.painel
	var panel_rect := panel.get_global_rect()
	for case: Array in [[_modal._restart_btn, RESTART_QUESTION, "Recomeçar"],
			[_modal._menu_btn, LEAVE_QUESTION, "Sair"]]:
		(case[0] as Button).pressed.emit()
		await wait_frames(3)
		var confirm: Control = _modal._confirm_dialog
		assert_true(panel.is_ancestor_of(confirm), "a confirmação fica dentro da folha")
		assert_false(_modal._resume_btn.is_visible_in_tree(), "o menu dá lugar à pergunta")
		assert_eq(panel.get_global_rect(), panel_rect, "a folha não encolhe nem pula")
		assert_eq(_labels(confirm, case[1]).size(), 1, case[1])

		var cancel: Button = confirm.find_child("CancelBtn", true, false)
		var accept: Button = confirm.find_child("ConfirmBtn", true, false)
		assert_eq([cancel.text, accept.text], ["Continuar tocando", case[2]])
		assert_eq(cancel.theme_type_variation, &"BotaoPrincipal")
		assert_eq(accept.theme_type_variation, &"BotaoPerigo")
		assert_eq(cancel.size, Vector2(624, 120))
		assert_eq(accept.size, Vector2(624, 96))
		for button: Button in [cancel, accept]:
			assert_true(panel_rect.encloses(button.get_global_rect()), "fora da folha: " + button.text)
			assert_almost_eq(button.get_global_rect().get_center().x, 360.0, 1.0, "no meio: " + button.text)
			assert_gte(button.size.y, 96.0, button.text)
			# Foco preso: seta ou Tab, de qualquer lado, só alcança os dois botões.
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				assert_has([cancel, accept], button.find_valid_focus_neighbor(side),
					"%s, lado %d" % [button.text, side])
			assert_has([cancel, accept], button.find_next_valid_focus(), "Tab em " + button.text)
			assert_has([cancel, accept], button.find_prev_valid_focus(), "Shift+Tab em " + button.text)
		_action(&"ui_down")
		assert_eq(_screen.gui_get_focus_owner(), accept, "a seta leva à outra resposta")

		_modal.handle_go_back()
		await wait_frames(2)
		assert_null(_modal._confirm_dialog)
		assert_true(_modal._resume_btn.is_visible_in_tree(), "o menu volta")
		assert_true(_modal._resume_btn.has_focus())
		assert_eq(panel.get_global_rect(), panel_rect)

## Sair e recomeçar apagam a tentativa: o segundo toque de um toque duplo não confirma.
func test_a_double_tap_does_not_confirm():
	watch_signals(_modal)
	_tap(_modal._restart_btn)
	await wait_frames(3)
	var accept: Button = _modal._confirm_dialog.find_child("ConfirmBtn", true, false)
	_tap(accept)
	assert_signal_not_emitted(_modal, "restart_requested")
	await wait_seconds(0.55)
	_tap(accept)
	assert_signal_emitted(_modal, "restart_requested")

func test_confirming_does_not_announce_a_cancel():
	watch_signals(_modal)
	_modal._restart_btn.pressed.emit()
	_modal._confirm_dialog.find_child("ConfirmBtn", true, false).pressed.emit()
	assert_signal_emitted(_modal, "restart_requested")
	assert_false(AccessibleAnnouncer._last_announced_text.contains("Cancelado"),
		AccessibleAnnouncer._last_announced_text)

## -------------------------------------------------------------------------
## Cenário 4: os Ajustes por cima da folha
## -------------------------------------------------------------------------
func test_settings_open_once_over_the_sheet_and_give_the_focus_back():
	_modal._settings_btn.pressed.emit()
	_modal._settings_btn.pressed.emit()
	await wait_frames(3)
	assert_eq(_settings_screens().size(), 1, "uma só tela de Ajustes")
	var settings: Control = _modal._sub_modal
	assert_false(_modal._folha.visible, "a folha sai de baixo dos Ajustes")
	assert_false(settings._reset_btn.is_visible_in_tree(),
		"apagar o progresso no meio da partida trocaria a cena em andamento")
	var focused := _screen.gui_get_focus_owner()
	assert_true(focused != null and settings.is_ancestor_of(focused), "o foco entra nos Ajustes: %s" % focused)
	for i in 8:
		_action(&"ui_down")
		focused = _screen.gui_get_focus_owner()
		assert_true(focused != null and settings.is_ancestor_of(focused), "seta %d: %s" % [i, focused])

	settings._close_btn.pressed.emit()
	await wait_frames(2)
	assert_null(_modal._sub_modal, "os Ajustes saem ao fechar")
	assert_eq(_settings_screens().size(), 0)
	assert_true(_modal._folha.visible)
	assert_true(_modal._settings_btn.has_focus(), "o foco volta ao botão que abriu")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Ajustes e cores")

## O que os Ajustes mudam aparece nas chaves da Pausa quando ela volta.
func test_the_switches_follow_the_settings_when_they_close():
	ColorSchemeSettings.set_control_cues(true)
	AccessibleAnnouncer.set_tts_enabled(false)
	_modal._talkback_toggle.set_pressed_no_signal(false)
	_modal._settings_btn.pressed.emit()
	await wait_frames(2)
	AccessibleAnnouncer.set_tts_enabled(true)
	ColorSchemeSettings.set_control_cues(false)
	watch_signals(_modal._talkback_toggle)
	_modal._sub_modal._close_btn.pressed.emit()
	await wait_frames(2)
	assert_true(_modal._talkback_toggle.button_pressed)
	assert_eq(_modal._talkback_toggle.estado_lbl.text, "Ligada")
	assert_false(_modal._cues_toggle.button_pressed)
	assert_eq(_modal._cues_toggle.estado_lbl.text, "Desligadas")
	assert_signal_not_emitted(_modal._talkback_toggle, "toggled", "refletir não é tocar na chave")

## "Restaurar", na tela de Cores, religa as pistas: parada em "Desligada", o toque
## seguinte na chave seria um toque morto.
func test_the_cues_switch_follows_restore_on_the_color_screen():
	ColorSchemeSettings.set_control_cues(false)
	await wait_frames(1)
	assert_false(_modal._cues_toggle.button_pressed)
	assert_eq(_modal._cues_toggle.estado_lbl.text, "Desligadas")

	_modal._settings_btn.pressed.emit()
	await wait_frames(2)
	var settings: Control = _modal._sub_modal
	settings._colors_btn.pressed.emit()
	await wait_frames(2)
	settings._sub_modal._on_reset_confirmed()
	settings._sub_modal._on_close_pressed()
	settings._close_btn.pressed.emit()
	await wait_frames(2)

	assert_true(ColorSchemeSettings.shows_control_cues(), "pré-condição: restaurar religa")
	assert_true(_modal._cues_toggle.button_pressed)
	assert_eq(_modal._cues_toggle.estado_lbl.text, "Ligadas")

## Refletir não é o jogador tocando na chave: não grava a configuração dele.
func test_reflecting_an_external_change_does_not_write_to_disk():
	ColorSchemeSettings.set_control_cues(false)
	ColorSchemeSettings.set_control_cues(true)
	assert_true(_modal._cues_toggle.button_pressed, "pré-condição: a chave acompanhou")
	assert_false(FileAccess.file_exists(CUES_TEST_PATH))

## Esc e o B do controle andam um passo de cada vez, como o Voltar do Android.
func test_esc_and_b_go_back_one_step_at_a_time():
	for back: Callable in [_action.bind(&"ui_cancel"), _joy_b]:
		var modal := await _open()
		watch_signals(modal)
		modal._settings_btn.pressed.emit()
		await wait_frames(2)
		var settings: Control = modal._sub_modal
		settings._colors_btn.pressed.emit()
		await wait_frames(2)
		var colors: Control = settings._sub_modal
		colors._on_edit_pressed(0)
		await wait_frames(1)
		back.call()
		await wait_frames(1)
		assert_false(colors._modal.visible, "fecha a edição da cor")
		assert_false(colors.is_queued_for_deletion())
		back.call()
		await wait_frames(1)
		assert_null(settings._sub_modal, "fecha as cores")
		assert_eq(modal._sub_modal, settings)
		back.call()
		await wait_frames(1)
		assert_null(modal._sub_modal, "fecha os Ajustes")
		assert_signal_not_emitted(modal, "resume_requested")
		modal._menu_btn.pressed.emit()
		await wait_frames(1)
		back.call()
		await wait_frames(1)
		assert_null(modal._confirm_dialog, "fecha a pergunta")
		assert_signal_not_emitted(modal, "resume_requested")
		back.call()
		assert_signal_emit_count(modal, "resume_requested", 1, "volta ao jogo")

## -------------------------------------------------------------------------
## Cenário 5: Tamanho do Alvo de Toque e Acessibilidade (Touch Target Size)
## -------------------------------------------------------------------------
func test_buttons_satisfy_touch_target_minimums():
	for btn: Button in _buttons(_modal):
		# A altura que o botão tem na tela, não a que foi pedida: vale a do tema.
		assert_gte(btn.size.y, 96.0, "Botão %s com %.1f px de altura" % [btn.name, btn.size.y])
