extends GutTest

const ScreenScene := preload("res://scenes/ColorSchemeScreen.tscn")
const CD := preload("res://scripts/ColorDistance.gd")

## A tela salva em disco a cada troca de esquema. Redireciona o autoload para um
## arquivo de teste: antes daqui a suíte gravava e apagava o color_scheme.cfg
## REAL, destruindo a paleta de quem joga na mesma máquina.
const TEST_PATH := "user://test_color_screen.cfg"

func before_each():
	ColorSchemeSettings.config_path = TEST_PATH
	ColorSchemeSettings.reset_to_defaults()

func after_each():
	ColorSchemeSettings.reset_to_defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

func _make():
	var s = ScreenScene.instantiate()
	add_child_autofree(s)
	return s

func test_lists_all_twelve_notes():
	var s = _make()
	assert_eq(s._rows.size(), 12)

func test_swatches_are_large_enough_for_low_vision():
	var s = _make()
	for row in s._rows:
		assert_gte(row.swatch.custom_minimum_size.x, 44.0, "swatch menor que o alvo mínimo de toque")
		assert_gte(row.swatch.custom_minimum_size.y, 44.0)

func test_each_row_shows_the_note_label():
	var s = _make()
	var keys = NoteMapping.NOTES.keys()
	for i in range(12):
		assert_eq(s._rows[i].label.text, NoteMapping.label_for(keys[i]))

func test_scheme_selector_lists_all_schemes_plus_custom():
	var s = _make()
	var names: Array = ColorSchemes.SCHEME_IDS.map(ColorSchemes.display_name)
	names.append("Personalizado")
	assert_eq(s._scheme_seg.botoes.map(func(b): return b.text), names,
		"3 esquemas fixos + personalizado")
	assert_eq(s._scheme_seg.selecionado, ColorSchemes.SCHEME_IDS.find("pedagogico"))
	assert_eq(s.find_children("*", "OptionButton", true, false), [], "a lista virou segmentos")

func test_choosing_a_scheme_updates_the_swatches():
	var s = _make()
	s._on_scheme_selected(ColorSchemes.SCHEME_IDS.find("alto_contraste"))
	assert_eq(s._rows[0].swatch.color, Color("#0D4A74"))

func test_swatches_follow_the_default_scheme_on_open():
	var s = _make()
	assert_eq(s._rows[0].swatch.color, Color("#9C000A"), "abre mostrando o esquema ativo")

## Nas paletas prontas não há o que editar: o botão some, em vez de ficar apagado.
func test_edit_only_shows_in_the_custom_palette():
	var s = _make()
	for row in s._rows:
		assert_false(row.button.visible, "paleta pronta não é editável")
	s._on_scheme_selected(ColorSchemes.SCHEME_IDS.size())  # Personalizado
	for row in s._rows:
		assert_true(row.button.visible, "personalizada é editável")
		assert_false(row.button.disabled)
	s._on_scheme_selected(0)
	assert_false(s._rows[0].button.visible)

func test_reset_asks_for_confirmation_before_wiping():
	# O botão apagava as 12 cores personalizadas na hora, gravando em disco. Agora só abre a
	# folha de confirmação.
	var s = _make()
	ColorSchemeSettings.set_scheme("alto_contraste")
	assert_null(s._confirm_panel, "nada de folha antes de pedir")
	s._on_reset_pressed()
	assert_not_null(s._confirm_panel, "deveria pedir confirmação")
	assert_eq([s._confirm_yes.text, s._confirm_no.text], ["Restaurar", "Cancelar"])
	assert_true(s._confirm_no.has_focus(), "o foco começa no Cancelar")
	assert_eq(ColorSchemeSettings.scheme_id, "alto_contraste", "nada muda antes de confirmar")

func test_reset_confirmed_restores_defaults():
	var s = _make()
	ColorSchemeSettings.set_scheme("alto_contraste")
	s._on_reset_pressed()
	s._on_reset_confirmed()
	assert_eq(ColorSchemeSettings.scheme_id, "pedagogico")
	assert_eq(s._scheme_seg.selecionado, ColorSchemes.SCHEME_IDS.find("pedagogico"))
	assert_null(s._confirm_panel)

func test_reset_cancelled_keeps_everything():
	var s = _make()
	ColorSchemeSettings.set_scheme("alto_contraste")
	s._on_reset_pressed()
	s._on_reset_cancelled()
	assert_null(s._confirm_panel)
	assert_eq(ColorSchemeSettings.scheme_id, "alto_contraste", "cancelar não pode restaurar")

func test_peeking_at_custom_in_the_dropdown_does_not_freeze_the_palette():
	# Caminho pela UI, que é onde o beco sem saída aparecia: a tela grava em disco
	# a cada troca, então espiar "Personalizado" gravava 12 cores semeadas e a
	# única saída passava a ser "Restaurar tudo ao padrão".
	var s = _make()
	var custom_idx: int = ColorSchemes.SCHEME_IDS.size()
	s._on_scheme_selected(custom_idx)                                    # espiou
	s._on_scheme_selected(ColorSchemes.SCHEME_IDS.find("alto_contraste"))
	s._on_scheme_selected(custom_idx)
	assert_eq(s._rows[0].swatch.color, Color("#0D4A74"),
		"o editor tem que partir do Alto Contraste, o esquema que estava na tela")

func test_sync_selector_matches_the_active_scheme():
	var s = _make()
	ColorSchemeSettings.set_scheme("alto_contraste")
	assert_eq(s._scheme_seg.selecionado, ColorSchemes.SCHEME_IDS.find("alto_contraste"))
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	assert_eq(s._scheme_seg.selecionado, ColorSchemes.SCHEME_IDS.size(),
		"personalizado é o último segmento")

func test_swatch_has_dark_border_so_light_colors_stay_visible():
	# O Si do Pedagógico (#FFADFB) e o Lá# do Alto Contraste (#A5EEFE) somem
	# contra fundo claro sem moldura.
	var s = _make()
	var moldura = s._rows[0].swatch.get_parent()
	assert_true(moldura is PanelContainer, "o swatch precisa estar dentro da moldura")
	var estilo = moldura.get_theme_stylebox("panel")
	assert_eq(estilo.bg_color, s.SWATCH_BORDER)

func test_opening_the_editor_closes_a_pending_reset_confirmation():
	# A confirmação ficava aberta por trás do modal e reaparecia quando o jogador
	# confirmasse a cor, com o botão "Restaurar" à mostra -- que se lê como
	# confirmação da cor recém escolhida, e apaga as 12 personalizadas.
	var s = _make()
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	s._on_reset_pressed()
	assert_not_null(s._confirm_panel, "pré-condição: a confirmação está aberta")
	s._on_edit_pressed(1)
	assert_null(s._confirm_panel, "abrir o editor tem que fechar a confirmação")
	s._modal._set_pending(Color("#123456"))
	s._modal._on_confirm_pressed()
	assert_null(s._confirm_panel, "confirmar a cor não pode devolver o botão Restaurar para a tela")

func test_editing_a_color_updates_the_row_swatch():
	# Caminho de integração completo: Editar -> modal abre -> confirma -> o
	# swatch da lista reflete a cor nova.
	var s = _make()
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	s._on_edit_pressed(0)
	assert_true(s._modal.visible, "o modal deveria ter aberto")
	s._modal._set_pending(Color("#123456"))
	s._modal._on_confirm_pressed()
	assert_eq(s._rows[0].swatch.color, Color("#123456"))

func test_close_emits_signal():
	var s = ScreenScene.instantiate()
	add_child(s)
	watch_signals(s)
	s._on_close_pressed()
	assert_signal_emitted(s, "closed")

# --- Layout na tela de projeto (720x1280) -------------------------------------
# Mesma rede de segurança de test_playground_input_layout.gd: a janela raiz em
# headless não tem o tamanho de projeto, então medir contra ela daria folga
# demais e deixaria passar transbordo. Foi assim que dois Critical do Plano A
# escaparam da suíte.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

var _screen_vp: SubViewport

func _design_size() -> Vector2i:
	var w: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var h: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	return Vector2i(w, h)

func test_color_screen_rows_fit_the_design_width():
	# A versão anterior deste teste media o retângulo da PRÓPRIA tela, que é
	# ancorada em FULL_RECT -- ou seja, sempre exatamente igual ao viewport, e a
	# asserção não tinha como falhar. O que pode transbordar de verdade é o
	# CONTEÚDO: uma linha (moldura + swatch + rótulo + botão) mais larga que 720.
	_screen_vp = SubViewport.new()
	_screen_vp.size = _design_size()
	add_child_autofree(_screen_vp)
	var s = ScreenScene.instantiate()
	_screen_vp.add_child(s)
	await wait_frames(2)
	# A comparação é contra a largura REAL da linha, não contra os 720px da tela:
	# as linhas vivem dentro de um MarginContainer (16 de cada lado) dentro de um
	# PanelContainer cuja moldura come outros 16, logo o orçamento é 656px. Uma
	# linha de 680px cabia nos 720 do viewport e mesmo assim estourava o
	# container, acendendo a barra de rolagem horizontal.
	var visivel := _screen_vp.get_visible_rect()
	for i in range(s._rows.size()):
		var linha: Control = s._rows[i].button.get_parent()
		var r := linha.get_global_rect()
		assert_lt(r.size.x, visivel.size.x,
			"a linha não pode ocupar a tela inteira -- as margens do painel existem")
		assert_lte(linha.get_combined_minimum_size().x, r.size.x,
			"a linha da nota %d precisa de %.0fpx e só tem %.0f" % [
				i, linha.get_combined_minimum_size().x, r.size.x])
		assert_lte(r.end.x, visivel.end.x,
			"a linha da nota %d passa da borda direita (%s > %s)" % [i, r.end.x, visivel.end.x])
		assert_gte(r.position.x, visivel.position.x,
			"a linha da nota %d começa antes da borda esquerda" % i)

func test_opening_from_playground_adds_exactly_one_screen():
	# Na partida, as cores moram em Pausa -> Ajustes e cores: só um teste que instancia a
	# cena de jogo de verdade prova que o caminho existe.
	#
	# O toque vai nos BOTÕES, não nos handlers: chamando o handler direto, o teste
	# passaria com a ligação do sinal apagada -- o jogador apertaria e nada abriria.
	_screen_vp = SubViewport.new()
	_screen_vp.size = _design_size()
	add_child_autofree(_screen_vp)
	var p = PlaygroundScene.instantiate()
	_screen_vp.add_child(p)
	await wait_frames(2)
	p._hud._pause_btn.pressed.emit()
	await wait_frames(2)
	p._pause_modal._settings_btn.pressed.emit()
	p._pause_modal._settings_btn.pressed.emit()  # segunda vez não pode abrir outra
	await wait_frames(2)
	var ajustes: Array = p._pause_modal.get_children().filter(func(child: Node):
		return child.get_script() != null \
			and child.get_script().resource_path.ends_with("SettingsScreen.gd"))
	assert_eq(ajustes.size(), 1, "deveria haver exatamente uma tela de Ajustes aberta")
	if ajustes.is_empty():
		return
	ajustes[0]._colors_btn.pressed.emit()
	ajustes[0]._colors_btn.pressed.emit()
	await wait_frames(2)
	var cores: Array = ajustes[0].get_children().filter(func(child: Node):
		return child.get_script() != null \
			and child.get_script().resource_path.ends_with("ColorSchemeScreen.gd"))
	assert_eq(cores.size(), 1, "e exatamente uma tela de cores dentro dela")

func test_action_buttons_stay_on_screen_with_all_twelve_rows():
	# A lista de 12 linhas fica num ScrollContainer justamente pra não empurrar
	# "Restaurar" e "Fechar" pra fora em 1280px de altura. Se alguém trocar o
	# ScrollContainer por um VBox solto, é aqui que quebra.
	_screen_vp = SubViewport.new()
	_screen_vp.size = _design_size()
	add_child_autofree(_screen_vp)
	var s = ScreenScene.instantiate()
	_screen_vp.add_child(s)
	await wait_frames(2)
	var visivel := _screen_vp.get_visible_rect()
	assert_true(visivel.encloses(s._reset_btn.get_global_rect()),
		"botão de restaurar fora da tela: %s" % s._reset_btn.get_global_rect())
	assert_true(visivel.encloses(s._close_btn.get_global_rect()),
		"botão de fechar fora da tela: %s" % s._close_btn.get_global_rect())

# --- O desenho: paleta em segmentos, linhas em cartões, rodapé fixo -------------

func _phone(height := 1280) -> Node:
	_screen_vp = SubViewport.new()
	_screen_vp.size = Vector2i(720, height)
	add_child_autofree(_screen_vp)
	var s = ScreenScene.instantiate()
	_screen_vp.add_child(s)
	return s

func _tap_on(control: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		control.get_viewport().push_input(event)

func test_the_screen_follows_the_settings_pattern():
	for height in [1280, 1600]:
		var s = _phone(height)
		await wait_frames(4)
		assert_eq(s._close_btn.theme_type_variation, &"BotaoVoltar")
		assert_eq(s._close_btn.get_global_rect(), Rect2(48, 16, 108, 108))
		assert_eq(s._scheme_seg.botoes.map(func(b): return b.get_global_rect()),
			[Rect2(48, 140, 304, 96), Rect2(368, 140, 304, 96),
			Rect2(48, 252, 304, 96), Rect2(368, 252, 304, 96)], "segmentos 2x2")
		assert_eq(s._reset_btn.get_global_rect(), Rect2(48, height - 120, 624, 96), "fixo embaixo")
		var line: Control = s._rows[0].button.get_parent()
		assert_eq([line.get_global_rect().position.x, line.size.x, line.size.y], [48.0, 624.0, 96.0])
		assert_lte(s._scroll.get_global_rect().end.y, float(height - 128), "o rodapé fica fora da rolagem")
		assert_false(s._scroll.is_ancestor_of(s._reset_btn))

func test_the_screen_opens_on_the_chosen_palette_and_says_so():
	var s = _phone()
	await wait_frames(3)
	assert_true(s._scheme_seg.botoes[1].has_focus())
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Cores das notas. Paleta Pedagógico, selecionada.")

func test_tapping_a_segment_changes_the_palette():
	var s = _phone()
	await wait_frames(3)
	_tap_on(s._scheme_seg.botoes[2])
	assert_eq(ColorSchemeSettings.scheme_id, "alto_contraste")
	assert_eq(s._rows[0].swatch.color, Color("#0D4A74"))
	assert_eq(AccessibleAnnouncer._last_announced_text, "Paleta Alto Contraste, selecionada.")

func test_custom_rows_keep_their_height_with_the_edit_button():
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var s = _phone()
	await wait_frames(4)
	for i in 12:
		var button: Button = s._rows[i].button
		var line: Control = button.get_parent()
		assert_eq(line.size, Vector2(624, 96), "linha %d" % i)
		assert_gte(button.size.x, 96.0)
		assert_eq(button.size.y, 96.0)
		assert_eq(button.accessibility_name, "Editar a cor de %s" % s._rows[i].label.text)

func test_the_reset_sheet_has_cancel_first_and_a_guard():
	ColorSchemeSettings.set_scheme("alto_contraste")
	var s = _phone()
	await wait_frames(3)
	_tap_on(s._reset_btn)
	await wait_seconds(0.25)
	assert_eq(s._confirm_no.size, Vector2(624, 120))
	assert_eq(s._confirm_no.theme_type_variation, &"BotaoPrincipal")
	assert_eq(s._confirm_yes.size, Vector2(624, 96))
	assert_eq(s._confirm_yes.theme_type_variation, &"BotaoPerigo")
	_tap_on(s._confirm_yes)
	assert_eq(ColorSchemeSettings.scheme_id, "alto_contraste", "o toque dentro da guarda não passa")
	await wait_seconds(0.4)
	_tap_on(s._confirm_yes)
	assert_eq(ColorSchemeSettings.scheme_id, "pedagogico")

func test_go_back_closes_the_editor_then_the_sheet_then_the_screen():
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var s = _phone()
	watch_signals(s)
	await wait_frames(3)
	s._on_edit_pressed(0)
	s.handle_go_back()
	assert_false(s._modal.visible)
	s._on_reset_pressed()
	s.handle_go_back()
	assert_null(s._confirm_panel)
	assert_signal_not_emitted(s, "closed")
	s.handle_go_back()
	assert_signal_emitted(s, "closed")

func test_the_focus_returns_to_the_row_after_editing():
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var s = _phone()
	await wait_frames(3)
	s._on_edit_pressed(3)
	await wait_frames(2)
	assert_true(s._modal.is_ancestor_of(s.get_viewport().gui_get_focus_owner()), "o foco entra no editor")
	s._modal._on_cancel_pressed()
	await wait_frames(2)
	assert_true(s._rows[3].button.has_focus())
