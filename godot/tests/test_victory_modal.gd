extends GutTest
## Testes de validação da tela de vitória (VictoryModal).
## Valida o sistema de 3 estrelas categóricas (DEC-0005):
##   - Memória Resgatada
##   - Ouvido Fino
##   - Passo Firme
## Valida emissão de sinais, acessibilidade e navegabilidade por foco.

const VICTORY_MODAL_SCENE := preload("res://scenes/VictoryModal.tscn")
const TextoPeca := preload("res://scripts/TextoPeca.gd")

const WINE := Color("#8e1b2c")
const INK := Color("#1a120c")

var _modal = null
var _effects_before: bool

func before_each():
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false
	_modal = VICTORY_MODAL_SCENE.instantiate()
	add_child_autofree(_modal)

func after_each():
	CueSettings.vision_effects_enabled = _effects_before

func test_modal_hierarchy_and_initial_nodes():
	assert_not_null(_modal._title_lbl, "Título deve existir")
	assert_not_null(_modal._scene_lbl, "Nome da cena deve existir")
	assert_not_null(_modal._song_lbl, "Label da música deve existir")
	assert_not_null(_modal._composer_lbl, "Label do compositor deve existir")
	assert_not_null(_modal._stars_lbl, "Label de estrelas deve existir")
	assert_not_null(_modal._badges_container, "Contêiner de badges deve existir")
	assert_not_null(_modal._story_panel, "Painel de poesia deve existir")
	assert_not_null(_modal._story_lbl, "Label da história deve existir")
	assert_not_null(_modal._stats_lbl, "Label de estatísticas deve existir")
	assert_not_null(_modal._next_btn, "Botão próximo deve existir")
	assert_not_null(_modal._retry_btn, "Botão repetir deve existir")
	assert_not_null(_modal._menu_btn, "Botão diário deve existir")

func test_display_result_three_stars_all_conquered():
	var lvl = LevelCatalog.by_id("ch1_tempo_partitura")
	assert_not_null(lvl)
	
	var summary := {
		"level_id": "ch1_tempo_partitura",
		"stars": 3,
		"is_new_high_score": true,
		"elapsed_sec": 14.5,
		"trips": 0,
		"wall_bumps": 0,
		"pitch_misses": 0,
		"first_try_hits": lvl.total_steps(),
		"has_next_level": true,
		"next_level_id": "ch1_gaveta_trancada"
	}
	
	_modal.display_result(lvl, summary)
	
	assert_true(_modal._title_lbl.text.contains("Afinada com Afeto"), "Título deve celebrar 3 estrelas afinadas")
	_assert_stars(3)
	assert_true(_modal._song_lbl.visible, "Obra musical deve ser exibida")
	assert_eq(_modal._song_lbl.text, TextoPeca.sem_quebra(lvl.song_title))
	assert_eq(_modal._composer_lbl.text, lvl.composer)
	
	# Verifica 3 cartões de selos
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3, "Devem existir 3 cartões de selos categóricos")
	
	# Cada cartão deve conter o indicador de conquistada
	for b in badges:
		var txt: String = _get_card_full_text(b)
		assert_true(txt.contains("Conquistada"), "Selo deve estar conquistado: %s" % txt)
		assert_false(txt.contains("Não desta vez"), txt)
	
	assert_true(_modal._next_btn.visible, "Botão próximo deve estar visível quando há próximo nível")

func test_headline_does_not_try_to_agree_with_the_scene_name():
	for id in ["ch1_cancelamento", "ch2_sem_baba"]:
		var lvl = LevelCatalog.by_id(id)
		_modal.display_result(lvl, {"stars": 3})
		assert_eq(_modal._title_lbl.text, "Memória Afinada com Afeto!")
		assert_eq(_modal._scene_lbl.text, lvl.numbered_title())
		_modal.display_result(lvl, {"stars": 2})
		assert_eq(_modal._title_lbl.text, "Memória Guardada no Coração!")
		assert_eq(_modal._scene_lbl.text, lvl.numbered_title())

func test_display_result_two_stars_with_bumps():
	var lvl = LevelCatalog.by_id("ch1_tempo_partitura")
	assert_not_null(lvl)
	
	# Jogador acertou todas as notas de primeira (Ouvido Fino), mas esbarrou 2 vezes (sem Passo Firme)
	var summary := {
		"level_id": "ch1_tempo_partitura",
		"stars": 2,
		"is_new_high_score": false,
		"elapsed_sec": 22.0,
		"trips": 2,
		"wall_bumps": 2,
		"pitch_misses": 0,
		"first_try_hits": lvl.total_steps(),
		"has_next_level": true,
		"next_level_id": "ch1_gaveta_trancada"
	}
	
	_modal.display_result(lvl, summary)
	
	_assert_stars(2)
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3)
	
	# Selo 1: Memória Resgatada -> Conquistada
	_assert_row(badges[0], true)
	# Selo 2: Ouvido Fino -> Conquistada
	_assert_row(badges[1], true)
	# Selo 3: Passo Firme -> Não conquistada com detalhe de tropeços
	_assert_row(badges[2], false, "2 tropeço(s)")

func test_display_result_one_star_only_completion():
	var lvl = LevelCatalog.by_id("ch1_tempo_partitura")
	assert_not_null(lvl)
	
	# Jogador completou, mas desafinou notas e esbarrou na parede
	var summary := {
		"level_id": "ch1_tempo_partitura",
		"stars": 1,
		"is_new_high_score": false,
		"elapsed_sec": 30.0,
		"trips": 3,
		"wall_bumps": 3,
		"pitch_misses": 2,
		"first_try_hits": 1,
		"has_next_level": true,
		"next_level_id": "ch1_gaveta_trancada"
	}
	
	_modal.display_result(lvl, summary)
	
	_assert_stars(1)
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3)
	
	# Selo 1: Memória Resgatada -> Conquistada
	_assert_row(badges[0], true)
	# Selo 2: Ouvido Fino -> Não conquistada
	_assert_row(badges[1], false, "2 nota(s) desafinada(s)")
	# Selo 3: Passo Firme -> Não conquistada
	_assert_row(badges[2], false, "3 tropeço(s)")

func test_finale_level_has_no_next_button():
	var lvl = LevelCatalog.by_id("ch3_porta_vagao")
	assert_not_null(lvl)
	
	var summary := {
		"level_id": "ch3_porta_vagao",
		"stars": 3,
		"elapsed_sec": 45.0,
		"trips": 0,
		"wall_bumps": 0,
		"pitch_misses": 0,
		"first_try_hits": lvl.total_steps(),
		"has_next_level": false,
		"next_level_id": ""
	}
	
	_modal.display_result(lvl, summary)
	
	assert_false(_modal._next_btn.visible, "Botão de próximo deve ficar oculto no encerramento da campanha")

func test_buttons_emit_signals():
	watch_signals(_modal)
	
	_modal._next_btn.pressed.emit()
	assert_signal_emitted(_modal, "next_level_requested")
	
	_modal._retry_btn.pressed.emit()
	assert_signal_emitted(_modal, "restart_requested")
	
	_modal._menu_btn.pressed.emit()
	assert_signal_emitted(_modal, "level_select_requested")

func test_the_screen_has_no_emoji_and_uses_the_sentence_case_labels():
	_modal.display_result(LevelCatalog.by_id("ch1_cancelamento"),
		{"stars": 2, "wall_bumps": 3, "elapsed_sec": 48.0, "has_next_level": true})
	assert_eq([_modal._next_btn.text, _modal._retry_btn.text, _modal._menu_btn.text],
		["Próxima lembrança", "Tocar de novo", "Diário"])
	var texts := ""
	for node: Node in _modal.find_children("*", "Control", true, false):
		if (node is Label or node is Button) and not node.is_queued_for_deletion():
			texts += node.text + " "
	for i in texts.length():
		var code := texts.unicode_at(i)
		assert_false((code >= 0x2190 and code < 0x2C00) or code >= 0x1F000,
			"símbolo no lugar de desenho: %s" % texts.substr(maxi(0, i - 20), 40))

func test_the_numbers_and_the_closing_line():
	var lvl = LevelCatalog.by_id("ch1_cancelamento")
	_modal.display_result(lvl, {"stars": 2, "first_try_hits": 12, "wall_bumps": 3, "elapsed_sec": 47.6})
	assert_eq(_modal._stats_lbl.text, "Afinação de 1ª: 12 de %d · Tempo: 48s" % lvl.total_steps())
	assert_eq(_modal._story_lbl.text, "“%s”" % lvl.story_outro)

## Regra nova: a fala resume a cena e termina dizendo a ação em foco, sem falar em teclas.
func test_the_opening_speech_sums_up_and_names_the_action_in_focus():
	var lvl = LevelCatalog.by_id("ch1_cancelamento")
	for has_next: bool in [true, false]:
		_modal.display_result(lvl, {"stars": 3, "has_next_level": has_next})
		await wait_frames(3)
		var speech: String = AccessibleAnnouncer._last_announced_text
		assert_string_starts_with(speech, "Vitória! Memória Afinada com Afeto!")
		assert_string_contains(speech, lvl.numbered_title())
		assert_string_contains(speech, lvl.story_outro)
		assert_string_ends_with(speech, "Foco em %s." % ("Próxima lembrança" if has_next else "Tocar de novo"))
		assert_false(speech.contains("Pressione"), speech)

func test_the_controller_b_goes_back_to_the_diary():
	watch_signals(_modal)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_B
	event.pressed = true
	_modal._unhandled_input(event)
	assert_signal_emitted(_modal, "level_select_requested")

func test_the_stars_only_bounce_with_the_effects_on():
	var lvl = LevelCatalog.by_id("ch1_cancelamento")
	_modal.display_result(lvl, {"stars": 3})
	await wait_seconds(0.1)
	assert_eq(_modal._stars_box.scale, Vector2.ONE, "com os efeitos desligados nada cresce")
	CueSettings.vision_effects_enabled = true
	_modal.display_result(lvl, {"stars": 3})
	await wait_seconds(0.1)
	assert_gt(_modal._stars_box.scale.x, 1.0, "com os efeitos ligados as estrelas saltam")

## Folha de página: começa em y=48, vai até embaixo, e o rodapé fica fixo com as ações.
func test_the_sheet_and_its_fixed_footer():
	for height in [1280, 1600]:
		for has_next: bool in [true, false]:
			var modal := _on_phone(height, "ch1_cancelamento", has_next)
			await wait_frames(4)
			var what := "720x%d, %s" % [height, "com próxima" if has_next else "última cena"]
			assert_eq(modal._sheet.get_global_rect(), Rect2(0, 48, 720, height - 48), what)
			var top: float = height - (280.0 if has_next else 144.0)
			assert_eq(modal._footer.get_global_rect(), Rect2(0, top, 720, height - top), what)
			var row := top + (160.0 if has_next else 24.0)
			if has_next:
				assert_eq(modal._next_btn.get_global_rect(), Rect2(48, top + 24, 624, 120), what)
			assert_eq(modal._retry_btn.get_global_rect(), Rect2(48, row, 304, 96), what)
			assert_eq(modal._menu_btn.get_global_rect(), Rect2(368, row, 304, 96), what)
			var scroll := _scroll_of(modal)
			assert_almost_eq(scroll.get_global_rect().end.y, top, 0.5, "%s: a rolagem vai até o rodapé" % what)
			assert_eq(modal._content.get_global_rect().position.x, 48.0, what)
			assert_eq(modal._content.size.x, 624.0, what)

## A frase que fecha a cena vale sem rolar: com a voz desligada de fábrica, é lendo que ela
## chega. Vem antes dos critérios, que continuam rolando por baixo.
func test_the_closing_line_is_in_view_without_scrolling():
	var levels: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)
	levels.append(LevelCatalog.by_id("arcade_suzuki_1_1"))  # a frase mais comprida
	for level in levels:
		for stars: int in [1, 3]:
			var screen := SubViewport.new()
			screen.size = Vector2i(720, 1280)
			add_child_autofree(screen)
			var modal = VICTORY_MODAL_SCENE.instantiate()
			screen.add_child(modal)
			modal.display_result(level, {"stars": stars, "has_next_level": true,
				"first_try_hits": level.total_steps() if stars == 3 else 1,
				"pitch_misses": 0 if stars == 3 else 2, "wall_bumps": 0 if stars == 3 else 12,
				"elapsed_sec": 48.0})
			await wait_frames(4)
			var what := "%s com %d estrela(s)" % [level.id, stars]
			var line: Rect2 = modal._story_lbl.get_global_rect()
			assert_eq(_scroll_of(modal).scroll_vertical, 0, what)
			assert_gte(line.position.y, _scroll_of(modal).get_global_rect().position.y, what)
			assert_lte(line.end.y, modal._fade.get_global_rect().position.y,
				"%s: a frase fica sob o esmaecido" % what)
			assert_lt(modal._story_panel.get_index(), modal._badges_container.get_index(), what)
			screen.queue_free()

## O que está no fim do conteúdo esmaece e, rolando até o fim, sai de baixo do esmaecido.
func test_the_end_of_the_content_fades_without_hiding_the_last_line():
	var modal := _on_phone(1280, "ch1_cancelamento")
	await wait_frames(4)
	var scroll := _scroll_of(modal)
	var fade: Control = modal._fade
	assert_eq(fade.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(fade.size.y, 56.0)
	assert_almost_eq(fade.get_global_rect().end.y, scroll.get_global_rect().end.y, 0.5)
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await wait_frames(2)
	assert_lte(modal._stats_lbl.get_global_rect().end.y, fade.get_global_rect().position.y + 0.5)

## Teclado e controle andam só entre as ações: a HUD que ficou atrás não recebe o foco.
func test_the_arrows_stay_among_the_actions():
	for has_next: bool in [true, false]:
		var modal := _on_phone(1280, "ch1_cancelamento", has_next)
		var screen := modal.get_viewport()
		await wait_frames(4)
		var actions: Array = [modal._retry_btn, modal._menu_btn]
		if has_next:
			actions.append(modal._next_btn)
		for key: Key in [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_TAB]:
			for i in 4:
				_press(screen, key)
				assert_true(screen.gui_get_focus_owner() in actions, "foco fora das ações")

func test_unhandled_input_cancel_emits_level_select():
	watch_signals(_modal)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	_modal._unhandled_input(ev)
	assert_signal_emitted(_modal, "level_select_requested")

## A vitória como o celular a mostra, com o botão de seguir e um tropeço no placar.
func _on_phone(height: int, level_id: String, has_next := true) -> Control:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, height)
	add_child_autofree(screen)
	var modal = VICTORY_MODAL_SCENE.instantiate()
	screen.add_child(modal)
	modal.display_result(LevelCatalog.by_id(level_id),
		{"stars": 2, "wall_bumps": 12, "elapsed_sec": 123.4, "has_next_level": has_next})
	return modal

## Dedo que encosta em `from` e arrasta por `motion`.
func _drag(screen: Viewport, from: Vector2, motion: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from
	press.global_position = from
	screen.push_input(press)
	var at := from
	for i in 4:
		at += motion / 4.0
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = at
		move.global_position = at
		move.relative = motion / 4.0
		screen.push_input(move)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	release.position = at
	release.global_position = at
	screen.push_input(release)

func test_the_action_buttons_are_always_on_screen_and_outside_the_scroll():
	for height in [1280, 1600]:
		for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
			var modal := _on_phone(height, lvl.id)
			await wait_frames(2)
			var view := (modal.get_viewport() as SubViewport).get_visible_rect()
			var scrolls: Array = modal.find_children("*", "ScrollContainer", true, false)
			for button: Button in [modal._next_btn, modal._retry_btn, modal._menu_btn]:
				var where := "%s em 720x%d, %s" % [button.text, height, lvl.id]
				assert_true(view.encloses(button.get_global_rect()), "fora da tela: " + where)
				for scroll: ScrollContainer in scrolls:
					assert_false(scroll.is_ancestor_of(button), "dentro da área que rola: " + where)

func _scroll_of(modal: Control) -> ScrollContainer:
	return modal.find_children("*", "ScrollContainer", true, false)[0]

func _second_badge_is_whole(modal: Control) -> bool:
	var badge: Control = modal._badges_container.get_child(1)
	return _scroll_of(modal).get_global_rect().encloses(badge.get_global_rect())

func test_a_tall_screen_shows_the_second_badge_without_scrolling():
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		var modal := _on_phone(1600, level.id)
		await wait_frames(4)
		assert_true(_second_badge_is_whole(modal), "%s: 2º selo cortado" % level.id)

## Regra nova no lugar da "rolagem do tamanho do conteúdo": a folha é sempre a página inteira
## e a rolagem acompanha a tela.
func test_the_scroll_height_follows_the_screen_size():
	var modal := _on_phone(1280, "ch1_tempo_partitura")
	var screen := modal.get_viewport() as SubViewport
	await wait_frames(4)
	for height in [1280, 1600, 2000, 1280]:
		screen.size = Vector2i(720, height)
		await wait_frames(4)
		assert_almost_eq(_scroll_of(modal).get_global_rect().end.y, height - 280.0, 0.5, "720x%d" % height)
		assert_eq(modal._sheet.get_global_rect().end.y, float(height), "720x%d" % height)

func _press(screen: Viewport, code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		screen.push_input(key)

func _push_stick(screen: Viewport, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_RIGHT_Y
	motion.axis_value = value
	screen.push_input(motion)

func test_keyboard_and_controller_can_read_what_is_below():
	var modal := _on_phone(1280, "ch1_tempo_partitura")
	var screen := modal.get_viewport()
	await wait_frames(4)
	var scroll := _scroll_of(modal)
	assert_gt(scroll.get_v_scroll_bar().max_value, scroll.size.y, "há o que rolar")
	assert_true(modal._next_btn.has_focus(), "pré-condição: foco no botão principal")
	var bottom := int(scroll.get_v_scroll_bar().max_value - scroll.size.y)
	_press(screen, KEY_PAGEDOWN)
	_press(screen, KEY_PAGEDOWN)
	assert_eq(scroll.scroll_vertical, bottom, "PageDown chega ao fim")
	_press(screen, KEY_PAGEUP)
	_press(screen, KEY_PAGEUP)
	assert_eq(scroll.scroll_vertical, 0, "PageUp volta ao começo")
	_push_stick(screen, 0.1)
	await wait_frames(5)
	assert_eq(scroll.scroll_vertical, 0, "folga do analógico parado")
	_push_stick(screen, 1.0)
	await wait_seconds(0.2)
	assert_gt(scroll.scroll_vertical, 0, "o analógico direito desce")
	_push_stick(screen, -1.0)
	await wait_seconds(0.5)
	assert_eq(scroll.scroll_vertical, 0, "e sobe")
	_push_stick(screen, 0.0)
	assert_true(modal._next_btn.has_focus(), "rolar não mexe no foco")
	_press(screen, KEY_DOWN)
	assert_true(modal._retry_btn.has_focus(), "a navegação entre os botões continua")

func test_a_finger_drag_anywhere_above_the_buttons_scrolls_the_content():
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)  # sem toque o ScrollContainer ignora o arrasto
	var modal := _on_phone(1280, "ch1_tempo_partitura")
	await wait_frames(2)
	var screen := modal.get_viewport()
	var scroll: ScrollContainer = modal.find_children("*", "ScrollContainer", true, false)[0]
	assert_gt(scroll.get_v_scroll_bar().max_value, scroll.size.y, "há o que rolar")
	var targets := { "título": modal._title_lbl, "retrato": modal._portrait,
		"cena": modal._scene_lbl, "painel da memória": modal._story_panel,
		"estatísticas": modal._stats_lbl }
	var cards: Array = modal._badges_container.get_children()
	for i in cards.size():
		targets["cartão %d" % (i + 1)] = cards[i]
	for name in targets:
		var target: Control = targets[name]
		await wait_frames(2)  # o arrasto anterior já reposicionou o conteúdo
		scroll.ensure_control_visible(target)
		await wait_frames(2)
		var finger: Vector2 = target.get_global_rect().get_center()
		assert_true(scroll.get_global_rect().has_point(finger), "o dedo não está sobre %s" % name)
		var before := scroll.scroll_vertical
		_drag(screen, finger, Vector2(0, -60 if before == 0 else 60))
		assert_ne(scroll.scroll_vertical, before, "o arrasto sobre %s não rola" % name)
	Input.set_emulate_touch_from_mouse(emulating)

func _assert_stars(earned: int) -> void:
	assert_eq(_modal._stars_lbl.text, "%d de 3" % earned)
	var glyphs: Array = _modal._star_icons.map(func(icon): return icon.glifo)
	var wanted: Array = range(3).map(func(i): return &"estrela" if i < earned else &"estrela_vazia")
	assert_eq(glyphs, wanted)

## A linha do critério: o estado por extenso, na tinta certa, e o porquê de ter falhado.
func _assert_row(row: PanelContainer, earned: bool, detail := "") -> void:
	var labels: Array = row.find_children("", "Label", true, false)
	var wanted := "Conquistada" if earned else "Não desta vez"
	var state: Array = labels.filter(func(l): return l.text == wanted)
	assert_eq(state.size(), 1, "%s: falta \"%s\"" % [_get_card_full_text(row), wanted])
	if state.size() == 1:
		assert_eq(state[0].get_theme_color("font_color"), INK if earned else WINE)
	if detail != "":
		assert_string_contains(_get_card_full_text(row), detail)
	var icon: Control = row.find_children("", "Control", true, false).filter(
		func(c): return "glifo" in c)[0]
	assert_eq(icon.glifo, &"estrela" if earned else &"estrela_vazia")

func _get_card_full_text(panel: PanelContainer) -> String:
	var out: String = ""
	for child in panel.find_children("", "Label", true, false):
		if child is Label:
			out += child.text + " "
	return out
