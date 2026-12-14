extends GutTest
## Teste de especificação e conformidade técnica do PauseModal.tscn conforme handoff.

const PauseModalScene := preload("res://scenes/PauseModal.tscn")
const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")

## Arquivo próprio para quem mexe no interruptor de pistas: a tela de Cores grava em disco,
## e sem a redireção a suíte sobrescreveria a configuração de quem joga na mesma máquina.
const CUES_TEST_PATH := "user://test_pause_cues.cfg"

var _screen: SubViewport
var _modal: Control
var _cues_before := true
var _scheme_before := ""
var _custom_before: Array[Color] = []

## Aqui e não no fim dos testes: falhando no meio, a redireção vazaria para a suíte.
## "Restaurar" zera também o esquema e as cores do jogador: voltam todos.
func after_each():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CUES_TEST_PATH))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH
	for i in range(_custom_before.size()):
		ColorSchemeSettings.set_custom_color(i, _custom_before[i])
	ColorSchemeSettings.set_scheme(_scheme_before)
	ColorSchemeSettings.set_control_cues(_cues_before)

func before_each():
	_cues_before = ColorSchemeSettings.control_cues
	_scheme_before = ColorSchemeSettings.scheme_id
	_custom_before = ColorSchemeSettings.custom_colors()
	ColorSchemeSettings.config_path = CUES_TEST_PATH
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)
	_modal = PauseModalScene.instantiate()
	_screen.add_child(_modal)
	await wait_frames(2)

## -------------------------------------------------------------------------
## Cenário 1: Hierarquia de Nós e Estrutura da Cena
## -------------------------------------------------------------------------
func test_modal_hierarchy_and_node_types():
	assert_eq(_modal.process_mode, Node.PROCESS_MODE_ALWAYS, "O modal deve processar mesmo com a cena pausada")
	assert_eq(_modal.mouse_filter, Control.MOUSE_FILTER_STOP, "O modal deve absorver todos os cliques do mouse")
	
	# Verifica existência dos 6 botões canônicos
	assert_not_null(_modal._resume_btn, "Botão Retomar os Passos deve existir")
	assert_not_null(_modal._restart_btn, "Botão Recomeçar a Memória deve existir")
	assert_not_null(_modal._cues_toggle, "Toggle Pistas nos Controles deve existir")
	assert_not_null(_modal._talkback_toggle, "Toggle Voz do Narrador deve existir")
	assert_not_null(_modal._colors_btn, "Botão Cores e Contrastes deve existir")
	assert_not_null(_modal._menu_btn, "Botão Guardar Diário e Sair deve existir")

## -------------------------------------------------------------------------
## Cenário 2: Focus Trap Circular e Foco Inicial
## -------------------------------------------------------------------------
func test_focus_trap_completes_full_cycle():
	assert_true(_modal._resume_btn.has_focus(), "O foco inicial deve ser em Retomar os Passos")
	
	# Topo fecha no Menu
	assert_eq(_modal._resume_btn.focus_neighbor_top, _modal._menu_btn.get_path(),
		"O topo do botão Retomar deve apontar para o botão Sair")
	
	# Base fecha no Retomar
	assert_eq(_modal._menu_btn.focus_neighbor_bottom, _modal._resume_btn.get_path(),
		"A base do botão Sair deve apontar para o botão Retomar")
	
	# Encadeamento vertical ordenado
	assert_eq(_modal._resume_btn.focus_neighbor_bottom, _modal._restart_btn.get_path())
	assert_eq(_modal._restart_btn.focus_neighbor_bottom, _modal._cues_toggle.get_path())
	assert_eq(_modal._cues_toggle.focus_neighbor_bottom, _modal._talkback_toggle.get_path())
	assert_eq(_modal._talkback_toggle.focus_neighbor_bottom, _modal._colors_btn.get_path())
	assert_eq(_modal._colors_btn.focus_neighbor_bottom, _modal._menu_btn.get_path())

## -------------------------------------------------------------------------
## Cenário 3: Confirmação Não-Destrutiva com Foco de Segurança
## -------------------------------------------------------------------------
func test_destructive_actions_require_confirmation_with_safe_focus():
	# 1. Teste no Recomeçar
	_modal._on_restart_pressed()
	await wait_frames(2)
	assert_not_null(_modal._confirm_dialog, "Diálogo de confirmação deve ser aberto ao pedir restart")
	
	var cancel_btn: Button = _modal._confirm_dialog.find_child("CancelBtn", true, false)
	assert_not_null(cancel_btn, "Botão cancelar deve existir no diálogo")
	assert_true(cancel_btn.has_focus(), "O foco de segurança DEVE estar no botão Cancelar/Continuar")
	
	# Cancela e verifica retorno
	_modal._close_confirm_dialog()
	await wait_frames(2)
	assert_null(_modal._confirm_dialog, "Diálogo deve ser liberado após cancelar")
	assert_true(_modal._resume_btn.has_focus(), "Foco deve retornar para o botão Retomar")

## A confirmação troca o conteúdo do próprio painel: nada de caixa solta no canto.
func test_confirmation_replaces_the_menu_inside_the_same_panel():
	var panel: PanelContainer = _modal.find_children("*", "PanelContainer", true, false)[0]
	var panel_rect := panel.get_global_rect()
	for ask: Callable in [_modal._on_restart_pressed, _modal._on_menu_pressed]:
		ask.call()
		await wait_frames(2)
		var confirm: Control = _modal._confirm_dialog
		assert_true(panel.is_ancestor_of(confirm), "a confirmação fica dentro do painel da pausa")
		assert_false(_modal._resume_btn.is_visible_in_tree(), "o menu dá lugar à pergunta")
		assert_eq(panel.get_global_rect(), panel_rect, "o painel não pula nem muda de tamanho")

		var cancel: Button = confirm.find_child("CancelBtn", true, false)
		var accept: Button = confirm.find_child("ConfirmBtn", true, false)
		for button: Button in [cancel, accept]:
			assert_true(panel_rect.encloses(button.get_global_rect()), "fora do painel: " + button.text)
			assert_almost_eq(button.get_global_rect().get_center().x, 360.0, 1.0, "no meio: " + button.text)
			assert_gte(button.size.y, 96.0, button.text)
			# Foco preso: seta ou Tab, de qualquer lado, só alcança os dois botões.
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				assert_has([cancel, accept], button.find_valid_focus_neighbor(side),
					"%s, lado %d" % [button.text, side])
			assert_has([cancel, accept], button.find_next_valid_focus(), "Tab em " + button.text)
			assert_has([cancel, accept], button.find_prev_valid_focus(), "Shift+Tab em " + button.text)
		assert_eq(cancel.find_valid_focus_neighbor(SIDE_BOTTOM), accept, "a seta leva à outra resposta")

		_modal.handle_go_back()
		await wait_frames(2)
		assert_null(_modal._confirm_dialog)
		assert_true(_modal._resume_btn.is_visible_in_tree(), "o menu volta")
		assert_true(_modal._resume_btn.has_focus())
		assert_eq(panel.get_global_rect(), panel_rect)

func test_confirming_does_not_announce_a_cancel():
	watch_signals(_modal)
	_modal._on_restart_pressed()
	_modal._confirm_dialog.find_child("ConfirmBtn", true, false).pressed.emit()
	assert_signal_emitted(_modal, "restart_requested")
	assert_false(AccessibleAnnouncer._last_announced_text.contains("Cancelado"),
		AccessibleAnnouncer._last_announced_text)

## -------------------------------------------------------------------------
## Cenário 4: Submodal de Cores Restaura o Foco de Origem
## -------------------------------------------------------------------------
func test_submodal_colors_preserves_focus_origin():
	_modal._on_colors_pressed()
	await wait_frames(2)
	assert_not_null(_modal._sub_modal, "Submodal de cores deve ser montado")
	
	_modal._close_sub_modal()
	await wait_frames(2)
	assert_null(_modal._sub_modal, "Submodal de cores deve ser destruído ao fechar")
	assert_true(_modal._colors_btn.has_focus(), "O foco DEVE retornar ao botão Cores e Contrastes")

## -------------------------------------------------------------------------
## A chave de pistas diz a preferência, mude ela onde mudar
## -------------------------------------------------------------------------
## "Restaurar", na tela de Cores aberta por cima da Pausa, religa as pistas: parada em
## "Desligadas", o toque seguinte na chave seria um toque morto.
func test_the_cues_switch_follows_restore_on_the_color_screen():
	ColorSchemeSettings.set_control_cues(false)
	assert_false(_modal._cues_toggle.button_pressed)
	assert_string_contains(_modal._cues_toggle.text, "Desligadas")

	_modal._on_colors_pressed()
	await wait_frames(2)
	_modal._sub_modal._on_reset_confirmed()
	_modal._close_sub_modal()

	assert_true(ColorSchemeSettings.shows_control_cues(), "pré-condição: restaurar religa")
	assert_true(_modal._cues_toggle.button_pressed)
	assert_eq(_modal._cues_toggle.text, "Pistas nos Controles: Ligadas [✓]")

## Refletir não é o jogador tocando na chave: não grava a configuração dele.
func test_reflecting_an_external_change_does_not_write_to_disk():
	ColorSchemeSettings.set_control_cues(false)
	ColorSchemeSettings.set_control_cues(true)
	assert_true(_modal._cues_toggle.button_pressed, "pré-condição: a chave acompanhou")
	assert_false(FileAccess.file_exists(CUES_TEST_PATH))

## -------------------------------------------------------------------------
## Cenário 5: Tamanho do Alvo de Toque e Acessibilidade (Touch Target Size)
## -------------------------------------------------------------------------
func test_buttons_satisfy_touch_target_minimums():
	var buttons = [
		_modal._resume_btn, _modal._restart_btn, _modal._cues_toggle,
		_modal._talkback_toggle, _modal._colors_btn, _modal._menu_btn
	]
	await wait_frames(2)
	for btn in buttons:
		# A altura que o botão tem na tela, não a que foi pedida: vale a do tema.
		assert_gte(btn.size.y, 96.0, "Botão %s com %.1f px de altura" % [btn.text, btn.size.y])
