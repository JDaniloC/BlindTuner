extends GutTest

const MainMenuScene := preload("res://scenes/MainMenu.tscn")
const SettingsScene := preload("res://scenes/SettingsScreen.tscn")
const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const PauseModalScene := preload("res://scenes/PauseModal.tscn")
const VictoryModalScene := preload("res://scenes/VictoryModal.tscn")

## Redefinir grava em disco: nunca no save de quem joga.
const RESET_SAVE_PATH := "user://test_menus_save.json"

var _level_before = null

## O nível escolhido aqui não pode sobrar para os testes seguintes: quem conclui
## uma sequência grava o progresso nele.
func before_each():
	_level_before = LevelManager.current_level

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	if SaveManager.save_file_path == RESET_SAVE_PATH:
		DirAccess.remove_absolute(RESET_SAVE_PATH)
		SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
		SaveManager.load_data()

## Ajustes abertos sobre um save de teste com três estrelas.
func _settings_with_progress(parent: Node = self) -> Node:
	SaveManager.save_file_path = RESET_SAVE_PATH
	SaveManager.load_data()
	SaveManager.record_level_completion(SaveManager.FIRST_LEVEL_ID, 3, 10.0, 0, 4)
	var settings = SettingsScene.instantiate()
	if parent == self:
		add_child_autofree(settings)
	else:
		parent.add_child(settings)
	return settings

func test_main_menu_instantiation():
	var menu = MainMenuScene.instantiate()
	add_child_autofree(menu)
	assert_not_null(menu)
	assert_not_null(menu._play_btn)
	assert_not_null(menu._select_btn)
	assert_not_null(menu._settings_btn)
	assert_null(menu.get("_colors_btn"), "as cores ficam só nos Ajustes")
	var texts := _texts(menu)
	for gone in ["Cores e Contrastes", "BlindTuner • Uma jornada de afeto e som"]:
		assert_does_not_have(texts, gone)

# --- A Capa ---

## Um save de teste vazio; o after_each devolve o de quem joga.
func _fresh_save() -> void:
	SaveManager.save_file_path = RESET_SAVE_PATH
	if FileAccess.file_exists(RESET_SAVE_PATH):
		DirAccess.remove_absolute(RESET_SAVE_PATH)
	SaveManager.load_data()

## Concluir uma cena da campanha libera a seguinte, como no jogo.
func _finish(level_id: String, stars := 2) -> void:
	SaveManager.record_level_completion(level_id, stars, 10.0, 0, 4)
	var campaign: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3).map(
		func(l): return l.id)
	var at := campaign.find(level_id)
	if at >= 0 and at + 1 < campaign.size():
		SaveManager.unlock_level(campaign[at + 1])

## A Capa num telefone de 720 de largura.
func _cover(height := 1280) -> Node:
	var phone := SubViewport.new()
	phone.size = Vector2i(720, height)
	add_child_autofree(phone)
	var menu = MainMenuScene.instantiate()
	phone.add_child(menu)
	return menu

func test_the_cover_offers_to_start_until_a_scene_is_done():
	_fresh_save()
	var menu = _cover()
	assert_eq(menu._play_btn.text, "Começar")
	assert_eq(menu._play_btn.get("apoio"), "1.1 O Tempo da Partitura")
	assert_eq(menu._stars_label.text, "Abra os ouvidos para o primeiro acorde")
	_finish("ch1_tempo_partitura", 3)
	menu._update_stars_display()
	await wait_frames(2)
	assert_eq(menu._play_btn.text, "Continuar")
	assert_eq(menu._play_btn.get("apoio"), "1.2 A Gaveta Trancada")
	assert_eq(menu._stars_label.text, "1 de 10 lembranças ·")
	assert_eq(menu._stars_count.text, "3 estrelas")
	assert_true(menu._star.is_visible_in_tree(), "a estrela é desenhada entre os dois")

func test_only_the_campaign_counts_on_the_cover():
	_fresh_save()
	var menu = _cover()
	_finish("arcade_suzuki_1_1", 3)
	menu._update_stars_display()
	assert_eq(menu._play_btn.text, "Começar", "um caderno não começa a história")
	assert_eq(menu._stars_label.text, "Abra os ouvidos para o primeiro acorde")
	assert_false(menu._stars_count.visible)
	assert_false(menu._star.visible)
	_finish("ch1_tempo_partitura", 1)
	menu._update_stars_display()
	assert_eq(menu._stars_label.text, "1 de 10 lembranças ·")
	assert_eq(menu._stars_count.text, "1 estrela", "só a estrela da campanha")

func test_with_every_scene_done_the_cover_points_to_the_diary():
	_fresh_save()
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		_finish(level.id, 3)
	var menu = _cover()
	assert_eq(menu._play_btn.text, "Continuar")
	assert_eq(menu._play_btn.get("apoio"), "Diário de memórias")
	assert_eq(menu._stars_label.text, "10 de 10 lembranças ·")
	assert_eq(menu._stars_count.text, "30 estrelas")

## Os quatro botões do desenho, presos embaixo; o cabeçalho preso em cima; o rádio no
## meio do vão que sobra num telefone comprido.
func test_the_cover_follows_the_drawing_on_short_and_tall_phones():
	_fresh_save()
	for height in [1280, 1600]:
		var menu = _cover(height)
		await wait_frames(3)
		var extra: float = height - 1280
		var buttons: Array = [menu._play_btn, menu._select_btn, menu._sandbox_btn, menu._settings_btn]
		assert_eq(buttons.map(func(b): return b.text),
			["Começar", "Diário de memórias", "Prática livre", "Ajustes"])
		var places := [Rect2(48, 656, 624, 120), Rect2(48, 792, 624, 96),
			Rect2(48, 904, 624, 96), Rect2(48, 1016, 624, 96)]
		for i in 4:
			assert_eq(buttons[i].get_global_rect(),
				Rect2(places[i].position + Vector2(0, extra), places[i].size),
				"%d: %s" % [height, buttons[i].text])
		var title: Label = menu.find_children("*", "Label", true, false).filter(
			func(l: Label): return l.text == "BlindTuner")[0]
		assert_eq(title.get_global_rect().position.y, 128.0, "%d: título preso em cima" % height)
		assert_eq(menu._radio.get_global_rect(), Rect2(264, 330 + extra / 2.0, 192, 192),
			"%d: rádio no meio do vão" % height)
		assert_eq(menu._stars_label.get_parent().get_global_rect().position.y, 540 + extra / 2.0)

func test_the_cover_opens_with_the_focus_on_continue_and_says_so():
	_fresh_save()
	var menu = _cover()
	await wait_frames(3)
	assert_true(menu._play_btn.has_focus())
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Menu. Começar: O Tempo da Partitura. 4 opções.")
	menu._select_btn.grab_focus()
	assert_string_ends_with(AccessibleAnnouncer._last_announced_text, "Botão 2 de 4.")
	menu._sandbox_btn.grab_focus()
	assert_string_ends_with(AccessibleAnnouncer._last_announced_text, "Botão 3 de 4.")
	menu._settings_btn.grab_focus()
	assert_string_ends_with(AccessibleAnnouncer._last_announced_text, "Botão 4 de 4.")
	menu._play_btn.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Começar: O Tempo da Partitura. Botão 1 de 4.")

func test_settings_screen_instantiation():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	assert_not_null(settings)
	assert_not_null(settings._master_slider)
	assert_not_null(settings._cues_toggle)
	assert_not_null(settings._mode_opt)

func test_after_resetting_the_progress_the_menu_starts_at_the_first_scene():
	var settings = _settings_with_progress()
	LevelManager.select_level("ch3_rumo_estacao")
	settings._reset_btn.pressed.emit()
	settings._reset_btn.pressed.emit()
	assert_eq(LevelManager.get_current_level().id, SaveManager.FIRST_LEVEL_ID)

func test_one_tap_on_reset_erases_nothing_and_asks_for_another():
	var settings = _settings_with_progress()
	var calm: Color = settings._reset_btn.get_theme_stylebox("normal").bg_color
	settings._reset_btn.pressed.emit()
	assert_eq(SaveManager.get_total_stars(), 3, "um toque só não apaga")
	assert_eq(settings._reset_btn.text, "Toque de novo para apagar")
	assert_ne(settings._reset_btn.get_theme_stylebox("normal").bg_color, calm,
		"armado, o botão inteiro muda de cor, não só o texto")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Toque de novo")

func test_the_second_tap_erases_and_says_so():
	var settings = _settings_with_progress()
	settings._reset_btn.pressed.emit()
	settings._reset_btn.pressed.emit()
	assert_eq(SaveManager.get_total_stars(), 0)
	assert_eq(settings._reset_btn.text, "Progresso Redefinido!")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Progresso redefinido.")
	assert_eq(settings._reset_btn.theme_type_variation, &"BotaoPerigo", "desarmado")

func test_the_reset_confirmation_expires_by_itself():
	var settings = _settings_with_progress()
	var timer: Timer = settings.get("_reset_timer")
	assert_not_null(timer, "a confirmação tem prazo")
	if timer == null:
		return
	assert_between(timer.wait_time, 4.0, 10.0, "alguns segundos")
	timer.wait_time = 0.1  # encurta a espera do teste
	settings._reset_btn.pressed.emit()
	await wait_seconds(0.3)
	assert_eq(settings._reset_btn.text, "Redefinir Progresso")
	assert_eq(settings._reset_btn.theme_type_variation, &"BotaoPerigo", "desarmado")
	settings._reset_btn.pressed.emit()
	assert_eq(SaveManager.get_total_stars(), 3, "voltou a pedir confirmação")

func test_leaving_the_settings_disarms_the_reset():
	var settings = _settings_with_progress()
	for leave: Button in [settings._close_btn, settings._colors_btn]:
		settings._reset_btn.pressed.emit()
		leave.pressed.emit()
		assert_eq(settings._reset_btn.text, "Redefinir Progresso", leave.text)
		assert_eq(settings._reset_btn.theme_type_variation, &"BotaoPerigo", leave.text)
	settings._reset_btn.pressed.emit()
	assert_eq(SaveManager.get_total_stars(), 3, "voltou a pedir confirmação")

func test_the_confirmation_text_fits_and_stays_under_the_finger():
	var phone := SubViewport.new()
	phone.size = Vector2i(720, 1280)
	add_child_autofree(phone)
	var settings = _settings_with_progress(phone)
	await wait_frames(2)
	var tapped: Vector2 = settings._reset_btn.get_global_rect().get_center()
	settings._reset_btn.pressed.emit()
	await wait_frames(2)
	assert_eq(settings._reset_btn.text, "Toque de novo para apagar")
	var screen := Rect2(Vector2.ZERO, Vector2(phone.size))
	for button: Button in [settings._reset_btn, settings._close_btn]:
		assert_true(screen.encloses(button.get_global_rect()),
			"%s fora da tela: %s" % [button.text, button.get_global_rect()])
	assert_true(settings._reset_btn.get_global_rect().has_point(tapped),
		"o segundo toque, no mesmo lugar, tem de cair no mesmo botão")

func test_the_joystick_option_says_the_eight_directions_it_has():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	assert_eq(settings._mode_opt.get_item_text(InputModeSettings.Mode.JOYSTICK), "Joystick (8 direções)")

func test_level_select_screen_instantiation():
	var diary = LevelSelectScene.instantiate()
	add_child_autofree(diary)
	assert_eq(diary._abas.botoes.map(func(b): return b.text), ["Capítulos", "Cadernos"])
	assert_eq(diary._abas.selecionado, 0, "abre em Capítulos")
	assert_eq(diary._back_btn.theme_type_variation, &"BotaoVoltar")
	assert_gt(diary._cards_container.get_child_count(), 0)
	assert_eq(diary.find_children("*", "OptionButton", true, false), [], "o seletor virou abas")
	var texts := _texts(diary)
	assert_has(texts, "Diário de memórias")
	for gone in ["Escolha uma recordação para afinar e praticar", "Voltar ao Menu Principal"]:
		assert_does_not_have(texts, gone)

## Todos os textos de uma subárvore, fora os de nós já descartados.
func _texts(node: Node) -> Array:
	var found: Array = []
	if node.is_queued_for_deletion():
		return found
	if node is Label or node is Button:
		found.append(node.text)
	for child in node.get_children():
		found.append_array(_texts(child))
	return found

## O Diário no tamanho do celular, sobre o save de teste.
func _diary_on_a_phone(height := 1280) -> Node:
	var phone := SubViewport.new()
	phone.size = Vector2i(720, height)
	add_child_autofree(phone)
	var diary = LevelSelectScene.instantiate()
	phone.add_child(diary)
	return diary

func _open_tab(diary, index: int) -> void:
	_tap_at(diary.get_viewport(), diary._abas.botoes[index].get_global_rect().get_center())
	await wait_frames(4)

func _tap_at(screen: Viewport, at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.position = at
		event.global_position = at
		screen.push_input(event)

## Os cartões em cartaz, abertos e fechados, na ordem da lista.
func _cards(diary) -> Array:
	return diary._cards_container.get_children().filter(func(c): return c is Button)

func _card(diary, level_id: String) -> Button:
	var ids: Array = []
	for chapter in diary.CAPITULOS_DA_ABA[diary._abas.selecionado]:
		ids.append_array(LevelCatalog.by_chapter(chapter).map(func(l): return l.id))
	var at := ids.find(level_id)
	assert_gte(at, 0, "%s está na aba" % level_id)
	return _cards(diary)[at]

func _assert_in_view(diary, card: Control, when: String) -> void:
	assert_true(diary._scroll.get_global_rect().encloses(card.get_global_rect()),
		"%s: cartão %s fora da lista %s" % [when, card.get_global_rect(),
			diary._scroll.get_global_rect()])

func _tagged(diary) -> Array:
	return _cards(diary).filter(func(c): return c.get("etiqueta") != null)

func test_no_tab_of_the_diary_scrolls_sideways():
	_fresh_save()
	var diary = _diary_on_a_phone()
	for i in 2:
		await _open_tab(diary, i)
		var tab: String = diary._abas.botoes[i].text
		assert_lte(diary._cards_container.get_combined_minimum_size().x, 624.0,
			"%s: os cartões cabem na coluna" % tab)
		assert_false(diary._scroll.get_h_scroll_bar().visible, "%s: sem barra lateral" % tab)
		for card: Button in _cards(diary):
			assert_eq([card.get_global_rect().position.x, card.size.x], [48.0, 624.0], tab)
	assert_eq(diary._scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED,
		"o dedo não arrasta a lista para os lados")

func test_the_diary_follows_the_drawing():
	_fresh_save()
	for height in [1280, 1600]:
		var diary = _diary_on_a_phone(height)
		await wait_frames(4)
		assert_eq(diary._back_btn.get_global_rect(), Rect2(16, 16, 96, 96))
		var title: Label = diary.find_children("*", "Label", true, false).filter(
			func(l: Label): return l.text == "Diário de memórias")[0]
		assert_eq(title.get_global_rect(), Rect2(128, 16, 576, 96))
		assert_eq(diary._abas.botoes.map(func(b): return b.get_global_rect()),
			[Rect2(48, 136, 304, 96), Rect2(368, 136, 304, 96)])
		assert_eq(diary._cards_container.get_global_rect().position, Vector2(48, 248),
			"16 abaixo das abas")
		assert_eq(diary._scroll.get_global_rect().end.y, float(height), "a lista vai até embaixo")

func test_the_diary_opens_showing_the_first_memory():
	_fresh_save()
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	var first: Button = _card(diary, "ch1_tempo_partitura")
	assert_eq(diary._first_focusable, first)
	assert_true(first.has_focus())
	assert_eq(diary._scroll.scroll_vertical, 0, "o primeiro já está à vista")
	_assert_in_view(diary, first, "ao abrir")
	assert_eq(_tagged(diary), [first], "só o próximo leva a etiqueta")
	assert_eq(first.etiqueta.find_children("*", "Label", true, false)[0].text, "PRÓXIMA")
	assert_eq(first.theme_type_variation, &"CartaoProximo")
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Diário de memórias. Próxima lembrança: 1.1 O Tempo da Partitura. 10 lembranças.")

func test_the_diary_opens_rolled_to_the_next_memory():
	_fresh_save()
	var campaign: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)
	for level in campaign.slice(0, 7):
		_finish(level.id, 2)
	var next = campaign[7]
	var diary = _diary_on_a_phone()
	await wait_frames(6)
	var card: Button = _card(diary, next.id)
	assert_eq(diary._first_focusable, card)
	assert_true(card.has_focus())
	assert_gt(diary._scroll.scroll_vertical, 0, "rolou até ele")
	_assert_in_view(diary, card, "ao abrir")
	assert_eq(_tagged(diary), [card])
	assert_string_contains(AccessibleAnnouncer._last_announced_text,
		"Próxima lembrança: %d.%d %s." % [next.chapter, next.level_number, next.title])

func test_switching_to_the_notebooks_keeps_the_focus_on_the_tab_and_shows_the_next_memory():
	_fresh_save()
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	diary._abas.botoes[1].grab_focus()
	await _open_tab(diary, 1)
	assert_eq(diary._abas.selecionado, 1)
	assert_true(diary._abas.botoes[1].has_focus(), "o foco fica na aba")
	var first: Button = _card(diary, "arcade_suzuki_1_1")
	assert_eq(_tagged(diary), [first])
	_assert_in_view(diary, first, "Cadernos")
	var total: int = LevelCatalog.ALL.filter(func(l): return l.chapter > 100).size()
	assert_eq(_cards(diary).size(), total)
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Cadernos. Próxima lembrança: S1.1 %s. %d lembranças." % [
			LevelCatalog.by_id("arcade_suzuki_1_1").title, total])
	await _open_tab(diary, 0)
	assert_eq(_cards(diary).size(), 10, "e volta aos capítulos")

func test_the_notebooks_show_display_names_and_never_map_ids():
	_fresh_save()
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
		SaveManager.unlock_level(level.id)
	var diary = _diary_on_a_phone()
	await wait_frames(2)
	await _open_tab(diary, 1)
	var texts := _texts(diary._cards_container)
	for text: String in texts:
		assert_false(text.contains("Arcade"), "nome interno no cartão: %s" % text)
	var headers := texts.filter(func(t: String): return t.begins_with("Suzuki "))
	assert_eq(headers, ["Suzuki 1: Primeiros Passos", "Suzuki 2: A Casa em Movimento",
		"Suzuki 3: Destreza e Encontros", "Suzuki 4: O Concerto e a Memória",
		"Suzuki 5: Danças e Romarias", "Suzuki 6: Ecos e Catedrais"])
	var Texto = load("res://scripts/TextoPeca.gd")
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
		var card = _card(diary, level.id)
		assert_eq(card.titulo_lbl.text, level.title, level.id)
		assert_eq(card.peca_lbl.text, Texto.sem_quebra(level.song_title), level.id)
		assert_eq(card.notas_lbl.text, "%d notas" % level.notes.size(), level.id)
		assert_eq(card.numero_lbl.text, "S%d.%d" % [level.chapter - 100, level.level_number])

## Nenhum cartão pode cortar o que mostra: o selo, o título, a peça e a linha das estrelas
## ficam dentro dele, em todas as lembranças.
func test_every_card_of_the_diary_holds_what_it_shows():
	_fresh_save()
	for level in LevelCatalog.ALL:
		SaveManager.unlock_level(level.id)
	var diary = _diary_on_a_phone()
	for i in 2:
		await wait_frames(2)
		await _open_tab(diary, i)
		for card: Button in _cards(diary):
			var rect := card.get_global_rect()
			assert_gte(rect.size.y, 168.0, card.accessibility_name)
			for part: Control in [card.selo, card.titulo_lbl, card.peca_lbl, card.notas_lbl]:
				assert_true(rect.encloses(part.get_global_rect()), "%s: %s fora de %s" % [
					card.accessibility_name, part.get_global_rect(), rect])
			assert_lte(card.peca_lbl.get_line_count(), 2, card.accessibility_name)
			assert_lte(card.numero_lbl.get_combined_minimum_size().x, 82.0,
				"%s: o número cabe no selo" % card.accessibility_name)

func test_a_closed_card_says_what_is_missing_and_opens_nothing():
	_fresh_save()
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	var card: Button = _card(diary, "ch2_sem_baba")
	assert_eq(card.text, "2.1 · Afine 1.3 para abrir")
	assert_eq(card.theme_type_variation, &"CartaoFechado")
	assert_eq(card.size, Vector2(624, 96))
	assert_eq(card.focus_mode, Control.FOCUS_ALL)
	assert_eq(card.accessibility_name, "Memória 2.1 bloqueada. Afine 1.3 para abrir.")
	card.grab_focus()
	await wait_frames(3)
	assert_eq(AccessibleAnnouncer._last_announced_text, card.accessibility_name)
	AccessibleAnnouncer.speak("")
	watch_signals(SceneManager)
	_tap_at(diary.get_viewport(), card.get_global_rect().get_center())
	assert_signal_not_emitted(SceneManager, "transition_started")
	assert_eq(AccessibleAnnouncer._last_announced_text, card.accessibility_name)

func test_a_memory_still_to_come_says_so():
	var diary = _diary_on_a_phone()
	await wait_frames(2)
	var card: Button = diary._cartao_em_breve({"num": "4.1", "title": "A Volta"})
	assert_eq(card.text, "4.1 · Em breve")
	assert_eq(card.theme_type_variation, &"CartaoFechado")
	assert_eq(card.accessibility_name, "Memória 4.1, em breve.")

func test_a_tap_on_an_open_card_starts_its_scene():
	_fresh_save()
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	watch_signals(SceneManager)
	SceneManager._is_transitioning = false
	_tap_at(diary.get_viewport(), diary._first_focusable.get_global_rect().get_center())
	assert_signal_emit_count(SceneManager, "transition_started", 1)
	assert_eq(LevelManager.get_current_level().id, "ch1_tempo_partitura")
	if SceneManager._is_transitioning:
		await wait_for_signal(SceneManager.transition_finished, 3.0)
	get_tree().unload_current_scene()

func test_escape_the_b_button_and_the_round_button_leave_the_diary():
	_fresh_save()
	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	pad.pressed = true
	var diary = _diary_on_a_phone()
	await wait_frames(3)
	for leave: Callable in [func(): diary.get_viewport().push_input(escape),
			func(): diary.get_viewport().push_input(pad),
			func(): _tap_at(diary.get_viewport(), diary._back_btn.get_global_rect().get_center())]:
		watch_signals(SceneManager)
		SceneManager._is_transitioning = false
		var before: int = get_signal_emit_count(SceneManager, "transition_started")
		leave.call()
		assert_eq(get_signal_emit_count(SceneManager, "transition_started"), before + 1)
		assert_eq(get_signal_parameters(SceneManager, "transition_started")[0],
			SceneManager.MAIN_MENU_SCENE)
		if SceneManager._is_transitioning:
			await wait_for_signal(SceneManager.transition_finished, 3.0)
		get_tree().unload_current_scene()

## O fundo de uma tela inteira é chapado até a borda: com contorno e canto arredondado, o
## cinza do motor aparecia nos quatro cantos. A Capa é de papel; o Diário é escuro.
func test_full_screen_backgrounds_are_flat():
	var dark := ["LevelSelectScreen"]
	for path in ["MainMenu", "SettingsScreen", "LevelSelectScreen", "ColorSchemeScreen"]:
		var screen = load("res://scenes/%s.tscn" % path).instantiate()
		add_child_autofree(screen)
		var found := 0
		for child in screen.get_children():
			if child is PanelContainer and child.anchor_right == 1.0 and child.anchor_bottom == 1.0:
				var sb := child.get_theme_stylebox("panel") as StyleBoxFlat
				assert_eq(sb.corner_radius_top_left, 0, "%s: sem canto arredondado" % path)
				assert_eq(sb.border_width_left, 0, "%s: sem contorno" % path)
				assert_eq(sb.bg_color, Color("#1b1821") if path in dark else Color("#f5efe4"), path)
				found += 1
		assert_eq(found, 1, "%s: um fundo de tela" % path)

## Ligado é o negativo do desligado em toda chave, não um papel mais escuro. Nos Ajustes o
## botão inteiro inverte; na Pausa o cartão fica em papel e quem inverte é o trilho.
func test_every_switch_inverts_when_on():
	# As chaves gravam ao mudar: nunca no save nem nas cores de quem joga.
	SaveManager.save_file_path = RESET_SAVE_PATH  # after_each devolve
	SaveManager.load_data()
	ColorSchemeSettings.config_path = "user://test_menus_cues.cfg"
	var pause = load("res://scenes/PauseModal.tscn").instantiate()
	add_child_autofree(pause)
	await wait_frames(2)
	for toggle: Button in [pause._cues_toggle, pause._talkback_toggle]:
		var shown := {}
		for on in [toggle.button_pressed, not toggle.button_pressed, toggle.button_pressed]:
			toggle.button_pressed = on
			await wait_frames(1)
			var track := toggle.trilho.get_theme_stylebox("panel") as StyleBoxFlat
			if on:
				assert_lt(track.bg_color.get_luminance(), 0.2, "%s: ligada, trilho em tinta" % toggle.name)
			else:
				assert_gt(track.bg_color.get_luminance(), 0.8, "%s: desligada, trilho em papel" % toggle.name)
			assert_eq(toggle.estado_lbl.text, "Ligada" if on else "Desligada", "o estado vem escrito")
			shown[on] = toggle.estado_lbl.text
		assert_eq(shown.size(), 2)
	for path in ["SettingsScreen"]:
		var screen = load("res://scenes/%s.tscn" % path).instantiate()
		add_child_autofree(screen)
		var switches: Array = screen.find_children("*", "Button", true, false).filter(
			func(b: Button): return b.toggle_mode and not b is OptionButton)
		assert_gte(switches.size(), 2, "%s: chaves" % path)
		for b: Button in switches:
			var off := b.get_theme_stylebox("normal") as StyleBoxFlat
			var on := b.get_theme_stylebox("pressed") as StyleBoxFlat
			assert_lt(on.bg_color.get_luminance(), 0.2, "%s/%s: ligada em tinta" % [path, b.text])
			assert_gt(off.bg_color.get_luminance(), 0.8, "%s/%s: desligada em papel" % [path, b.text])
			# Além da cor, o estado vem escrito, e muda junto.
			var before := b.text
			assert_true(before.contains("Ligad") or before.contains("Desligad"),
				"%s: \"%s\" não diz se está ligada" % [path, before])
			b.button_pressed = not b.button_pressed
			assert_ne(b.text, before, "%s: \"%s\" não acompanha o estado" % [path, before])
			b.button_pressed = not b.button_pressed
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ColorSchemeSettings.config_path))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

func test_the_colour_editor_with_its_warning_fits_the_screen():
	var phone := SubViewport.new()
	phone.size = Vector2i(720, 1280)
	add_child_autofree(phone)
	var screen = load("res://scenes/ColorSchemeScreen.tscn").instantiate()
	phone.add_child(screen)
	await wait_frames(2)
	screen._modal.open_for(0)
	screen._modal._warning_label.text = "Essa cor está parecida com a de Ré#"
	screen._modal._warning.visible = true
	await wait_frames(3)
	for node: Control in screen._modal.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or not (node is Button or node is Slider or node is Label):
			continue
		var r := node.get_global_rect()
		assert_true(r.position.x >= 0.0 and r.end.x <= 720.0 and r.end.y <= 1280.0,
			"%s \"%s\" passa da tela: %s" % [node.get_class(), node.get("text"), r])

func test_the_settings_do_not_scroll_sideways():
	var phone := SubViewport.new()
	phone.size = Vector2i(720, 1280)
	add_child_autofree(phone)
	var settings = SettingsScene.instantiate()
	phone.add_child(settings)
	await wait_frames(3)
	var scroll: ScrollContainer = settings.find_children("*", "ScrollContainer", true, false)[0]
	assert_false(scroll.get_h_scroll_bar().visible, "sem barra lateral")
	var screen := Rect2(0, 0, 720, 1280)
	for node: Control in settings.find_children("*", "Control", true, false):
		if not (node is Button or node is Slider or node is Label):
			continue
		var r := node.get_global_rect()
		assert_true(r.position.x >= screen.position.x and r.end.x <= screen.end.x,
			"%s \"%s\" passa da tela: %s" % [node.get_class(), node.get("text"), r])

## O anel é desenhado por fora do botão, e a rolagem corta o que passa dela.
func test_the_focus_ring_has_room_inside_the_scrolling_lists():
	var theme: Theme = load("res://assets/ui/blindtuner_theme.tres")
	var outset := 0.0
	for layer in theme.get_stylebox("focus", "Button").ring_layers():
		outset += layer.px
	assert_eq(outset, float(load("res://scripts/FocusRing.gd").OUTSET))
	for path in ["SettingsScreen", "ColorSchemeScreen"]:
		var phone := SubViewport.new()
		phone.size = Vector2i(720, 1280)
		add_child_autofree(phone)
		var screen = load("res://scenes/%s.tscn" % path).instantiate()
		phone.add_child(screen)
		await wait_frames(3)
		var measured := 0
		for scroll: ScrollContainer in screen.find_children("*", "ScrollContainer", true, false):
			if scroll.get_child_count() == 0:  # a lista interna de um OptionButton fechado
				continue
			var view := scroll.get_global_rect()
			var content: Control = scroll.get_child(0)
			var whole := content.get_global_rect()
			for control: Control in content.find_children("*", "Control", true, false):
				if control.focus_mode != Control.FOCUS_ALL or not control.is_visible_in_tree():
					continue
				var ring := control.get_global_rect().grow(outset)
				var what := "%s, %s %s" % [path, control.get_class(), control.get("text")]
				assert_true(ring.position.x >= view.position.x and ring.end.x <= view.end.x,
					"%s: anel %s cortado pelos lados em %s" % [what, ring, view])
				assert_true(ring.position.y >= whole.position.y and ring.end.y <= whole.end.y,
					"%s: anel %s cortado no começo ou no fim da lista %s" % [what, ring, whole])
				measured += 1
		assert_gte(measured, 5, "%s: controles na lista" % path)

## A folga do anel não pode entortar o alinhamento: lista, título e rodapé na mesma margem.
func test_the_scrolling_lists_stay_aligned_with_the_title_and_footer():
	for path in ["SettingsScreen", "ColorSchemeScreen"]:
		var phone := SubViewport.new()
		phone.size = Vector2i(720, 1280)
		add_child_autofree(phone)
		var screen = load("res://scenes/%s.tscn" % path).instantiate()
		phone.add_child(screen)
		await wait_frames(3)
		for scroll: ScrollContainer in screen.find_children("*", "ScrollContainer", true, false):
			if scroll.get_child_count() == 0:
				continue
			var list: Control = scroll.get_child(0).get_child(0)
			var reset: Control = screen._reset_btn
			assert_almost_eq(list.get_global_rect().position.x, reset.get_global_rect().position.x, 1.0,
				"%s: a lista começa onde o rodapé começa" % path)
			assert_almost_eq(list.get_global_rect().end.x, reset.get_global_rect().end.x, 1.0,
				"%s: e termina onde ele termina" % path)

func test_pause_modal_instantiation():
	var pause = PauseModalScene.instantiate()
	add_child_autofree(pause)
	assert_not_null(pause)
	assert_not_null(pause._resume_btn)
	assert_not_null(pause._restart_btn)

func test_victory_modal_display_result():
	var victory = VictoryModalScene.instantiate()
	add_child_autofree(victory)
	assert_not_null(victory)
	
	var lvl = LevelCatalog.get_first_level()
	var summary := {
		"stars": 3,
		"elapsed_sec": 14.2,
		"trips": 0,
		"first_try_hits": 6,
		"has_next_level": true
	}
	victory.display_result(lvl, summary)
	assert_eq(victory._stars_lbl.text, "3 de 3")
	assert_true(victory._next_btn.visible)

func test_game_hud_pause_button_emits():
	var HudScene := preload("res://scenes/GameHUD.tscn")
	var h = HudScene.instantiate()
	add_child_autofree(h)
	assert_not_null(h._pause_btn)
	watch_signals(h)
	h._pause_btn.pressed.emit()
	assert_signal_emitted(h, "pause_requested")

func test_playground_pause_and_victory_modals():
	var PgScene := preload("res://scenes/Playground.tscn")
	var pg = PgScene.instantiate()
	add_child_autofree(pg)
	
	# Testa pausa
	pg._on_pause_requested()
	assert_not_null(pg._pause_modal)
	assert_true(pg._pause_modal.is_inside_tree())
	pg._on_resume_from_pause()
	assert_null(pg._pause_modal)
	
	# Testa modal de vitória
	var lvl = LevelCatalog.get_first_level()
	pg._show_victory_modal(lvl, {"stars": 3, "has_next_level": false})
	assert_not_null(pg._victory_modal)
	assert_true(pg._victory_modal.is_inside_tree())

func test_game_hud_campaign_and_sandbox_modes():
	var HudScene := preload("res://scenes/GameHUD.tscn")
	var h = HudScene.instantiate()
	add_child_autofree(h)
	
	h.set_campaign_mode()
	assert_false(h._top_panel.visible)
	assert_true(h._pause_btn.visible)
	
	h.set_sandbox_mode()
	assert_true(h._top_panel.visible)
	assert_true(h._pause_btn.visible)

func test_playground_auto_starts_in_campaign_mode():
	var PgScene := preload("res://scenes/Playground.tscn")
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch1_gaveta_trancada")
	
	var pg = PgScene.instantiate()
	add_child_autofree(pg)
	
	assert_false(pg._hud._top_panel.visible)
	assert_not_null(pg._story_intro_modal, "Modal narrativo deve ser exibido antes de iniciar a fase")
	pg._story_intro_modal._on_start_pressed()
	# Havendo falas antes (Roteiro.gd), a cena começa depois delas.
	if pg._story_intro_modal != null:
		pg._story_intro_modal.dialogue.skip()
	assert_eq(pg._conductor.phase, pg._conductor.Phase.PREVIEW)
	assert_eq(pg._current_map_id, "quarto_lullaby")
	# O título entra na pílula quando a cena começa.
	assert_true(pg._note_panel._title_box.visible)
	assert_eq(pg._note_panel._title_memory.text, "Memória 1.2")
	assert_eq(pg._note_panel._title_name.text, LevelCatalog.by_id("ch1_gaveta_trancada").title)
