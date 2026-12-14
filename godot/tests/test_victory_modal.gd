extends GutTest
## Testes de validação da tela de vitória (VictoryModal).
## Valida o sistema de 3 estrelas categóricas (DEC-0005):
##   - Memória Resgatada
##   - Ouvido Fino
##   - Passo Firme
## Valida emissão de sinais, acessibilidade e navegabilidade por foco.

const VICTORY_MODAL_SCENE := preload("res://scenes/VictoryModal.tscn")

var _modal = null

func before_each():
	_modal = VICTORY_MODAL_SCENE.instantiate()
	add_child_autofree(_modal)

func test_modal_hierarchy_and_initial_nodes():
	assert_not_null(_modal._title_lbl, "Título deve existir")
	assert_not_null(_modal._song_lbl, "Label da música deve existir")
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
	assert_eq(_modal._stars_lbl.text, "★★★", "Estrelas devem exibir 3 de 3")
	assert_true(_modal._song_lbl.visible, "Obra musical deve ser exibida")
	assert_true(_modal._song_lbl.text.contains(lvl.song_title), "Nome da obra musical deve estar presente: %s" % lvl.song_title)
	
	# Verifica 3 cartões de selos
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3, "Devem existir 3 cartões de selos categóricos")
	
	# Cada cartão deve conter o indicador de conquistada
	for b in badges:
		var txt: String = _get_card_full_text(b)
		assert_true(txt.contains("✓ Conquistada"), "Selo deve estar conquistado: %s" % txt)
	
	assert_true(_modal._next_btn.visible, "Botão próximo deve estar visível quando há próximo nível")

func test_headline_does_not_try_to_agree_with_the_scene_name():
	for id in ["ch1_cancelamento", "ch2_sem_baba"]:
		var lvl = LevelCatalog.by_id(id)
		_modal.display_result(lvl, {"stars": 3})
		assert_eq(_modal._title_lbl.text, "Memória Afinada com Afeto!\n%s" % lvl.title)
		_modal.display_result(lvl, {"stars": 2})
		assert_eq(_modal._title_lbl.text, "Memória Guardada no Coração!\n%s" % lvl.title)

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
	
	assert_eq(_modal._stars_lbl.text, "★★☆", "Estrelas devem exibir 2 de 3")
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3)
	
	# Selo 1: Memória Resgatada -> Conquistada
	assert_true(_get_card_full_text(badges[0]).contains("✓ Conquistada"))
	# Selo 2: Ouvido Fino -> Conquistada
	assert_true(_get_card_full_text(badges[1]).contains("✓ Conquistada"))
	# Selo 3: Passo Firme -> Não conquistada com detalhe de tropeços
	var step_text: String = _get_card_full_text(badges[2])
	assert_true(step_text.contains("✗ 2 tropeço(s)"), "Passo Firme deve apontar 2 tropeços: %s" % step_text)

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
	
	assert_eq(_modal._stars_lbl.text, "★☆☆", "Estrelas devem exibir 1 de 3")
	var badges = _modal._badges_container.get_children()
	assert_eq(badges.size(), 3)
	
	# Selo 1: Memória Resgatada -> Conquistada
	assert_true(_get_card_full_text(badges[0]).contains("✓ Conquistada"))
	# Selo 2: Ouvido Fino -> Não conquistada
	var ear_text: String = _get_card_full_text(badges[1])
	assert_true(ear_text.contains("✗ 2 nota(s) desafinada(s)"), "Ouvido Fino deve acusar 2 desafinações: %s" % ear_text)
	# Selo 3: Passo Firme -> Não conquistada
	var step_text: String = _get_card_full_text(badges[2])
	assert_true(step_text.contains("✗ 3 tropeço(s)"), "Passo Firme deve acusar 3 tropeços: %s" % step_text)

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

func test_unhandled_input_cancel_emits_level_select():
	watch_signals(_modal)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	_modal._unhandled_input(ev)
	assert_signal_emitted(_modal, "level_select_requested")

## A vitória como o celular a mostra, com o botão de seguir e um tropeço no placar.
func _on_phone(height: int, level_id: String) -> Control:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, height)
	add_child_autofree(screen)
	var modal = VICTORY_MODAL_SCENE.instantiate()
	screen.add_child(modal)
	modal.display_result(LevelCatalog.by_id(level_id),
		{"stars": 2, "wall_bumps": 12, "elapsed_sec": 123.4, "has_next_level": true})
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

## A altura da rolagem é o que o conteúdo pede, até o que a tela deixa.
func _assert_scroll_fits(modal: Control, height: int, what: String) -> void:
	var scroll := _scroll_of(modal)
	var content: Control = scroll.get_child(0)
	var card: Control = modal.find_children("*", "PanelContainer", true, false)[0]
	var view := Rect2(0, 0, 720, height)
	assert_true(view.encloses(card.get_global_rect()), "%s: cartão fora da tela %s" % [what, card.get_global_rect()])
	if content.size.y > scroll.size.y + 0.5:
		assert_gte(card.size.y, height - 64.0, "%s: há tela sobrando e o conteúdo rola" % what)
	else:
		assert_almost_eq(scroll.size.y, content.size.y, 1.0, "%s: sem vazio embaixo do conteúdo" % what)

func _second_badge_is_whole(modal: Control) -> bool:
	var badge: Control = modal._badges_container.get_child(1)
	return _scroll_of(modal).get_global_rect().encloses(badge.get_global_rect())

func test_a_tall_screen_shows_the_second_badge_without_scrolling():
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		var modal := _on_phone(1600, level.id)
		await wait_frames(4)
		assert_true(_second_badge_is_whole(modal), "%s: 2º selo cortado" % level.id)
		_assert_scroll_fits(modal, 1600, level.id)

func test_the_scroll_height_follows_the_screen_size():
	var modal := _on_phone(1280, "ch1_tempo_partitura")
	var screen := modal.get_viewport() as SubViewport
	await wait_frames(4)
	for height in [1280, 1600, 2000, 1280]:
		screen.size = Vector2i(720, height)
		await wait_frames(4)
		_assert_scroll_fits(modal, height, "720x%d" % height)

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
		"painel da memória": modal._story_panel, "estatísticas": modal._stats_lbl }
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

func _get_card_full_text(panel: PanelContainer) -> String:
	var out: String = ""
	for child in panel.find_children("", "Label", true, false):
		if child is Label:
			out += child.text + " "
	return out
