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

## Um dedo que encosta em `from`, anda `motion` em passos e levanta, ou tem o toque cancelado
## pelo sistema (o gesto de voltar).
func _finger_drag(screen: Viewport, from: Vector2, motion: Vector2, canceled := false) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = from
	press.global_position = from
	screen.push_input(press)
	var at := from
	for i in 8 if motion != Vector2.ZERO else 0:
		at += motion / 8.0
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = at
		move.global_position = at
		move.relative = motion / 8.0
		screen.push_input(move)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.canceled = canceled
	release.position = at
	release.global_position = at
	screen.push_input(release)

## O volume fica no alto da lista: o dedo que começa no trilho e sobe está rolando. O valor, o
## que está gravado e o som ficam como estavam, e a lista anda.
func test_dragging_up_from_the_volume_scrolls_the_list_and_keeps_the_volume():
	var volume_before := db_to_linear(AudioServer.get_bus_volume_db(0))
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)  # sem toque o ScrollContainer ignora o arrasto
	AudioManager.set_master_volume(1.0)
	var settings = _settings_on_a_phone()
	SaveManager.set_preference("master_volume", 1.0)
	await wait_frames(4)
	var slider: HSlider = settings._master_slider
	var track := slider.get_global_rect()
	for x: float in [track.position.x + 30.0, track.get_center().x, track.end.x - 20.0]:
		settings._scroll.scroll_vertical = 0
		await wait_frames(2)
		var changes := []
		var note := func(value: float): changes.append(value)
		slider.value_changed.connect(note)
		_finger_drag(settings.get_viewport(), Vector2(x, track.get_center().y), Vector2(6, -240))
		slider.value_changed.disconnect(note)
		var what := "arrasto a partir de x=%d" % x
		assert_eq(changes, [], "%s: o valor não muda nem por um instante" % what)
		assert_eq(SaveManager.get_preference("master_volume"), 1.0, what)
		assert_gt(settings._scroll.scroll_vertical, 150, "%s: a lista rola" % what)
	AudioManager.set_master_volume(volume_before)
	Input.set_emulate_touch_from_mouse(emulating)

## De lado, ou num toque parado, o volume muda e fica gravado; um toque que o sistema cancela
## não muda nada.
func test_a_sideways_drag_or_a_still_tap_sets_the_volume():
	var volume_before := db_to_linear(AudioServer.get_bus_volume_db(0))
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)
	AudioManager.set_master_volume(1.0)
	var settings = _settings_on_a_phone()
	await wait_frames(4)
	var slider: HSlider = settings._master_slider
	var track := slider.get_global_rect()
	var middle := track.get_center()
	var screen: Viewport = settings.get_viewport()

	_finger_drag(screen, middle, Vector2.ZERO, true)
	assert_eq(slider.value, 1.0, "toque cancelado")
	_finger_drag(screen, middle, Vector2.ZERO)
	assert_almost_eq(slider.value, 0.5, 0.026, "toque parado no meio")
	assert_almost_eq(float(SaveManager.get_preference("master_volume")), slider.value, 0.001)
	assert_true(slider.has_focus(), "o trilho tocado fica com o foco")

	_finger_drag(screen, middle, Vector2(-track.size.x, -40))  # de lado, mesmo sem ir reto
	assert_eq(slider.value, 0.0, "arrastado até o começo")
	assert_eq(float(SaveManager.get_preference("master_volume")), 0.0)
	assert_eq(settings._scroll.scroll_vertical, 0, "a lista não sai do lugar")
	_finger_drag(screen, middle, Vector2(track.size.x, 0))
	assert_eq(slider.value, 1.0, "e até o fim")

	AudioManager.set_master_volume(volume_before)
	Input.set_emulate_touch_from_mouse(emulating)

## As falas pedem "Pressione A": o A do controle aciona o botão em foco, e o teclado continua
## acionando com Enter, Enter do teclado numérico e Espaço.
func test_the_controller_a_presses_the_focused_button():
	_fresh_save()
	var menu = _cover()
	await wait_frames(3)
	var button: Button = menu._sandbox_btn
	for connection: Dictionary in button.pressed.get_connections():
		button.pressed.disconnect(connection.callable)
	var presses := [0]
	button.pressed.connect(func(): presses[0] += 1)
	button.grab_focus()
	var events: Array[InputEvent] = []
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	events.append(pad)
	for code: Key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		events.append(key)
	for event: InputEvent in events:
		presses[0] = 0
		for down in [true, false]:
			var copy: InputEvent = event.duplicate()
			copy.set("pressed", down)
			menu.get_viewport().push_input(copy)
		assert_eq(presses[0], 1, event.as_text())

func test_settings_screen_instantiation():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	assert_not_null(settings._master_slider)
	assert_not_null(settings._cues_toggle)
	assert_eq(settings._mode_seg.botoes.map(func(b): return b.text), ["Roda", "Piano", "Braço"])
	assert_eq(settings._close_btn.theme_type_variation, &"BotaoVoltar")
	assert_eq(settings.find_children("*", "OptionButton", true, false), [], "o controle virou segmentos")
	var texts := _texts(settings)
	for shown in ["Ajustes", "Som", "Ver", "Tocar", "Sobre", "Créditos", "Progresso", "Controle"]:
		assert_has(texts, shown)
	assert_does_not_have(texts, "Salvar e Voltar")

## Os Ajustes no tamanho do celular.
func _settings_on_a_phone(height := 1280) -> Node:
	var phone := SubViewport.new()
	phone.size = Vector2i(720, height)
	add_child_autofree(phone)
	return _settings_with_progress(phone)

func test_the_settings_follow_the_drawing():
	var settings = _settings_on_a_phone()
	await wait_frames(4)
	assert_eq(settings._close_btn.get_global_rect(), Rect2(48, 16, 108, 108))
	for node: Control in [settings._volume.get_parent().get_parent(), settings._narrator_toggle,
			settings._cues_toggle, settings._colors_btn, settings._vision_toggle,
			settings._vibration_toggle, settings._credits_btn, settings._reset_btn]:
		var rect := node.get_global_rect()
		assert_eq([rect.position.x, rect.size.x], [48.0, 624.0], str(node.name))
	assert_gte(settings._volume.get_parent().get_parent().size.y, 120.0, "cartão do volume")
	assert_gte(settings._colors_btn.size.y, 120.0)
	assert_eq(settings._reset_btn.size.y, 96.0)
	assert_eq(settings._credits_btn.size.y, 96.0)
	assert_true(settings._credits_btn.seta, "o que abre outra tela tem seta")
	for botao: Button in settings._mode_seg.botoes:
		assert_gte(botao.size.y, 96.0, botao.text)
	for toggle: Button in [settings._narrator_toggle, settings._cues_toggle,
			settings._vision_toggle, settings._vibration_toggle]:
		assert_eq(toggle.size.y, 120.0, toggle.rotulo)

func test_the_settings_open_with_the_focus_on_the_first_control_and_say_the_title():
	var settings = _settings_on_a_phone()
	await wait_frames(3)
	assert_true(settings._master_slider.has_focus())
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Ajustes. Volume geral")

## O cartão das cores mostra a paleta ativa: o nome e as sete notas sem sustenido.
func test_the_colors_card_shows_the_active_palette():
	var scheme := ColorSchemeSettings.scheme_id
	ColorSchemeSettings.config_path = "user://test_menus_cues.cfg"
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	ColorSchemeSettings.set_scheme(ColorSchemes.SCHEME_IDS[1])
	assert_has(_texts(settings._colors_btn), "Cores das notas")
	assert_has(_texts(settings._colors_btn), ColorSchemes.display_name(ColorSchemes.SCHEME_IDS[1]))
	var swatches: Array = settings._colors_btn.amostras
	assert_eq(swatches.size(), 7)
	for i in 7:
		var note: String = ["Dó", "Ré", "Mi", "Fá", "Sol", "Lá", "Si"][i]
		var key: String = NoteMapping.NOTES.keys().filter(
			func(k): return NoteMapping.label_for(k) == note)[0]
		assert_eq(swatches[i].color, NoteMapping.color_for(key), note)
	ColorSchemeSettings.set_scheme(ColorSchemes.SCHEME_IDS[0])
	assert_has(_texts(settings._colors_btn), ColorSchemes.display_name(ColorSchemes.SCHEME_IDS[0]))
	ColorSchemeSettings.set_scheme(scheme)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ColorSchemeSettings.config_path))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

func test_the_segmented_control_sets_the_input_mode_and_speaks():
	var mode := InputModeSettings.mode
	var settings = _settings_on_a_phone()
	await wait_frames(4)
	settings._mode_seg.botoes[0].grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Roda de oito direções, 1 de 3, selecionado.")
	settings._scroll.ensure_control_visible(settings._mode_seg)
	await wait_frames(2)
	_tap_at(settings.get_viewport(), settings._mode_seg.botoes[1].get_global_rect().get_center())
	assert_eq(InputModeSettings.mode, InputModeSettings.Mode.PIANO)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Piano, 2 de 3, selecionado.")
	InputModeSettings.set_mode(mode)

func test_in_a_match_the_settings_hide_the_control_and_the_progress():
	var settings = SettingsScene.instantiate()
	settings.em_partida = true
	add_child_autofree(settings)
	assert_false(settings._reset_btn.is_visible_in_tree())
	assert_false(settings._mode_seg.is_visible_in_tree())
	for shown: Control in [settings._vibration_toggle, settings._colors_btn, settings._master_slider,
			settings._credits_btn]:
		assert_true(shown.is_visible_in_tree())
	var visible_texts := settings.find_children("*", "Label", true, false).filter(
		func(l: Label): return l.is_visible_in_tree()).map(func(l): return l.text)
	assert_does_not_have(visible_texts, "Progresso")
	assert_does_not_have(visible_texts, "Controle")

## A folha entra em 0,2 s: só depois as medidas dela valem.
func _open_the_sheet(settings) -> void:
	settings._reset_btn.pressed.emit()
	await wait_seconds(0.3)

func test_after_resetting_the_progress_the_menu_starts_at_the_first_scene():
	var settings = _settings_with_progress()
	LevelManager.select_level("ch3_rumo_estacao")
	await _open_the_sheet(settings)
	settings._confirm_btn.pressed.emit()
	assert_eq(LevelManager.get_current_level().id, SaveManager.FIRST_LEVEL_ID)

func test_the_reset_button_opens_a_sheet_and_erases_nothing_by_itself():
	var settings = _settings_on_a_phone()
	await wait_frames(3)
	await _open_the_sheet(settings)
	assert_eq(SaveManager.get_total_stars(), 3)
	assert_not_null(settings._sheet)
	var texts := _texts(settings._sheet)
	assert_true(texts.any(func(t: String): return t.contains("Não dá para desfazer")), str(texts))
	assert_true(settings._cancel_btn.has_focus(), "o foco começa no Cancelar")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Não dá para desfazer")
	assert_eq(settings._cancel_btn.size, Vector2(624, 120))
	assert_eq(settings._cancel_btn.theme_type_variation, &"BotaoPrincipal")
	assert_eq(settings._confirm_btn.size, Vector2(624, 96))
	assert_eq(settings._confirm_btn.theme_type_variation, &"BotaoPerigo")
	var screen := Rect2(0, 0, 720, 1280)
	for button: Button in [settings._cancel_btn, settings._confirm_btn]:
		assert_true(screen.encloses(button.get_global_rect()), button.text)
	assert_gt(settings._confirm_btn.get_global_rect().position.y,
		settings._cancel_btn.get_global_rect().end.y - 1.0, "Cancelar em cima")

func test_cancelling_the_sheet_erases_nothing():
	var settings = _settings_with_progress()
	await _open_the_sheet(settings)
	settings._cancel_btn.pressed.emit()
	await wait_frames(2)
	assert_null(settings._sheet)
	assert_eq(SaveManager.get_total_stars(), 3)
	assert_true(settings._reset_btn.has_focus())

func test_confirming_the_sheet_erases_and_says_so():
	var settings = _settings_with_progress()
	await _open_the_sheet(settings)
	settings._confirm_btn.pressed.emit()
	await wait_frames(2)
	assert_null(settings._sheet)
	assert_eq(SaveManager.get_total_stars(), 0)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Progresso apagado.")
	assert_true(settings._reset_btn.has_focus())

## O segundo toque de um toque duplo não apaga.
func test_a_tap_inside_the_guard_erases_nothing():
	var settings = _settings_on_a_phone()
	await wait_frames(3)
	settings._scroll.ensure_control_visible(settings._reset_btn)
	await wait_frames(2)
	_tap_at(settings.get_viewport(), settings._reset_btn.get_global_rect().get_center())
	assert_not_null(settings._sheet, "o toque abre a folha")
	# A folha já no lugar (entra em 0,2 s) e a guarda ainda de pé (0,45 s).
	await wait_seconds(0.25)
	var at: Vector2 = settings._confirm_btn.get_global_rect().get_center()
	assert_true(Rect2(0, 0, 720, 1280).has_point(at), "o botão está na tela: %s" % at)
	_tap_at(settings.get_viewport(), at)
	assert_eq(SaveManager.get_total_stars(), 3, "o toque dentro da guarda não passa")
	assert_not_null(settings._sheet)
	await wait_seconds(0.6)
	_tap_at(settings.get_viewport(), at)
	assert_eq(SaveManager.get_total_stars(), 0, "depois da guarda, apaga")

func test_go_back_closes_the_sheet_before_the_settings():
	var settings = _settings_with_progress()
	watch_signals(settings)
	await _open_the_sheet(settings)
	settings.handle_go_back()
	await wait_frames(2)
	assert_null(settings._sheet)
	assert_signal_not_emitted(settings, "closed")
	assert_eq(SaveManager.get_total_stars(), 3)
	settings.handle_go_back()
	assert_signal_emitted(settings, "closed")

func test_the_vibration_switch_is_saved():
	var settings = _settings_with_progress()
	assert_true(settings._vibration_toggle.button_pressed, "ligada de fábrica")
	assert_eq(settings._vibration_toggle.rotulo, "Vibração")
	settings._vibration_toggle.button_pressed = false
	assert_false(SaveManager.get_preference("vibration", true))
	assert_eq(AccessibleAnnouncer._last_announced_text, "Vibração, desligada.")
	var again = SettingsScene.instantiate()
	add_child_autofree(again)
	assert_false(again._vibration_toggle.button_pressed)

func test_vibration_only_happens_with_the_switch_on():
	_fresh_save()
	var Vibracao = load("res://scripts/Vibracao.gd")
	assert_true(Vibracao.vibrar(15))
	SaveManager.set_preference("vibration", false)
	assert_false(Vibracao.vibrar(15))
	# Os dois lugares que vibram passam por ele.
	for path in ["res://scripts/DirectionJoystick.gd", "res://scripts/Playground.gd"]:
		var source := FileAccess.get_file_as_string(path)
		assert_false(source.contains("Input.vibrate_handheld"), path)
		assert_true(source.contains("Vibracao.vibrar("), path)

func test_level_select_screen_instantiation():
	var diary = LevelSelectScene.instantiate()
	add_child_autofree(diary)
	assert_eq(diary._abas.botoes.map(func(b): return b.text), ["Capítulos", "Cadernos", "Em teste"])
	assert_eq(diary._abas.selecionado, 0, "abre em Capítulos")
	assert_eq(diary._back_btn.theme_type_variation, &"BotaoVoltar")
	assert_gt(diary._cards_container.get_child_count(), 0)
	assert_eq(diary.find_children("*", "OptionButton", true, false), [], "o seletor virou abas")
	var texts := _texts(diary)
	assert_has(texts, "Diário de memórias")
	for gone in ["Escolha uma recordação para afinar e praticar", "Voltar ao Menu Principal"]:
		assert_does_not_have(texts, gone)

# --- Créditos ----------------------------------------------------------------

func _credits_on_a_phone(height := 1280) -> Node:
	var phone := SubViewport.new()
	phone.size = Vector2i(720, height)
	add_child_autofree(phone)
	var credits = load("res://scenes/CreditsScreen.tscn").instantiate()
	phone.add_child(credits)
	return credits

func test_the_credits_open_from_the_settings_and_go_back_to_them():
	var settings = _settings_on_a_phone()
	await wait_frames(3)
	settings._scroll.ensure_control_visible(settings._credits_btn)
	await wait_frames(2)
	_tap_at(settings.get_viewport(), settings._credits_btn.get_global_rect().get_center())
	var credits = settings._sub_modal
	assert_not_null(credits)
	if credits == null:
		return
	await wait_frames(4)
	assert_eq(credits.get_script().resource_path, "res://scripts/CreditsScreen.gd")
	assert_has(_texts(credits), "Créditos")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Créditos.")
	assert_eq(credits._close_btn.theme_type_variation, &"BotaoVoltar")
	assert_eq(credits._close_btn.get_global_rect(), Rect2(48, 16, 108, 108))
	assert_true(credits._close_btn.has_focus())
	_tap_at(settings.get_viewport(), credits._close_btn.get_global_rect().get_center())
	await wait_frames(2)
	assert_null(settings._sub_modal)
	assert_true(settings._credits_btn.has_focus(), "o foco volta ao botão")

## Tudo o que as licenças pedem, fiel ao NOTICE.md (que não vai no pacote do jogo).
func test_the_credits_name_the_authors_licences_and_changes():
	var credits = _credits_on_a_phone()
	await wait_frames(3)
	var all := "\n".join(_texts(credits))
	for shown in ["Complete UI Essential Pack", "Crusenho Agus Hennihuno", "CC BY 4.0",
			"sem modificação de pixel", "Material Symbols", "Google", "Apache 2.0", "cor branca",
			"96"]:
		assert_string_contains(all, shown)
	var urls := RegEx.create_from_string("https?://[^\\s`)]+")
	var notice := FileAccess.get_file_as_string("res://assets/ui/NOTICE.md")
	var found := urls.search_all(notice)
	assert_gte(found.size(), 4, "pré-condição: os endereços do NOTICE.md")
	for url in found:
		assert_string_contains(all, url.get_string())

## Toda peça e todo compositor da campanha e dos cadernos, uma vez cada.
func test_the_credits_list_every_piece_once():
	var TextoPeca = load("res://scripts/TextoPeca.gd")
	var credits = _credits_on_a_phone()
	await wait_frames(3)
	var cards: Array = credits._pecas.map(func(card): return _texts(card))
	var pairs: Array = []
	for lvl in LevelCatalog.ALL:
		var pair := [TextoPeca.sem_quebra(lvl.song_title), TextoPeca.sem_quebra(lvl.composer)]
		if not pair in pairs:
			pairs.append(pair)
	assert_eq(cards, pairs, "um cartão por peça, na ordem do catálogo")
	assert_gt(pairs.size(), 30)
	assert_lt(pairs.size(), LevelCatalog.ALL.size(), "pré-condição: há peça repetida no catálogo")

func test_the_credits_cards_fit_the_column():
	for height in [1280, 1600]:
		var credits = _credits_on_a_phone(height)
		await wait_frames(4)
		for card: Control in credits._scroll.conteudo.get_children():
			var rect := card.get_global_rect()
			assert_eq([rect.position.x, rect.size.x], [48.0, 624.0], str(card.name))
		assert_eq(credits._scroll.get_global_rect().end.y, float(height))

## Sem toque: as setas passam de cartão em cartão, a lista acompanha e cada um é lido.
func test_the_credits_can_be_read_with_the_arrows():
	var credits = _credits_on_a_phone()
	await wait_frames(4)
	var vp: Viewport = credits.get_viewport()
	for i in 6:
		var event := InputEventAction.new()
		event.action = &"ui_down"
		event.pressed = true
		vp.push_input(event)
		await wait_frames(2)
	var focused := vp.gui_get_focus_owner()
	assert_true(credits._scroll.conteudo.is_ancestor_of(focused), "o foco está num cartão")
	if not credits._scroll.conteudo.is_ancestor_of(focused):
		return
	assert_gt(credits._scroll.scroll_vertical, 0, "a lista acompanhou")
	assert_true(credits._scroll.get_global_rect().encloses(focused.get_global_rect()))
	assert_eq(AccessibleAnnouncer._last_announced_text, ". ".join(_texts(focused)) + ".")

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
	var card: Button = diary.cartao_de(level_id)
	assert_not_null(card, "%s está na lista" % level_id)
	return card

func _assert_in_view(diary, card: Control, when: String) -> void:
	assert_true(diary._scroll.get_global_rect().encloses(card.get_global_rect()),
		"%s: cartão %s fora da lista %s" % [when, card.get_global_rect(),
			diary._scroll.get_global_rect()])

func _tagged(diary) -> Array:
	return _cards(diary).filter(func(c): return c.get("etiqueta") != null and c.etiqueta.visible)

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
			# As partes de uma música ficam recuadas, encostadas à direita.
			var coluna := [96.0, 576.0] if card.size_flags_horizontal == Control.SIZE_SHRINK_END \
				else [48.0, 624.0]
			assert_eq([card.get_global_rect().position.x, card.size.x], coluna, tab)
	assert_eq(diary._scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED,
		"o dedo não arrasta a lista para os lados")

func test_the_diary_follows_the_drawing():
	_fresh_save()
	for height in [1280, 1600]:
		var diary = _diary_on_a_phone(height)
		await wait_frames(4)
		assert_eq(diary._back_btn.get_global_rect(), Rect2(48, 16, 108, 108))
		var title: Label = diary.find_children("*", "Label", true, false).filter(
			func(l: Label): return l.text == "Diário de memórias")[0]
		assert_eq(title.get_global_rect(), Rect2(172, 16, 532, 108))
		assert_eq(title.get_theme_font_size("font_size"), 48, "o mais comprido cai para 48")
		assert_eq(title.get_line_count(), 1, "e continua em uma linha")
		assert_eq(diary._abas.botoes.map(func(b): return b.get_global_rect()),
			[Rect2(48, 140, 198, 96), Rect2(262, 140, 197, 96), Rect2(475, 140, 197, 96)])
		assert_eq(diary._cards_container.get_global_rect().position, Vector2(48, 252),
			"16 abaixo das abas")
		assert_eq(diary._scroll.get_global_rect().end.y, float(height), "a lista vai até embaixo")

## O título dos menus é de uma linha e só encolhe quando não cabe: dos quatro, só o do Diário
## (540 px a 56) passa dos 532 da caixa, e cai para 48. Os outros ficam em 56 (o da moldura é o
## mesmo de cada tela: a moldura monta o título de qualquer tela).
func test_the_menu_titles_are_one_line_and_only_the_longest_drops_to_48():
	var Moldura := preload("res://scripts/MolduraEscura.gd")
	var telas := {
		"Ajustes": [preload("res://scripts/SettingsScreen.gd").TITULO, 56],
		"Créditos": [preload("res://scripts/CreditsScreen.gd").TITULO, 56],
		"Cores das notas": [preload("res://scripts/ColorSchemeScreen.gd").TITULO, 56],
		"Diário": [preload("res://scripts/LevelSelectScreen.gd").TITULO, 48],
	}
	for nome: String in telas:
		var titulo: String = telas[nome][0]
		var phone := SubViewport.new()
		phone.size = Vector2i(720, 1280)
		add_child_autofree(phone)
		var tela := Control.new()
		tela.set_anchors_preset(Control.PRESET_FULL_RECT)
		phone.add_child(tela)
		var moldura = Moldura.montar(tela, titulo)
		await wait_frames(2)
		var label: Label = moldura.titulo_lbl
		assert_eq(label.text, titulo, nome)
		assert_eq(label.get_theme_font_size("font_size"), telas[nome][1], "%s: o corpo" % nome)
		assert_eq(label.get_line_count(), 1, "%s: uma linha só" % nome)
		assert_eq(label.get_global_rect(), Rect2(172, 16, 532, 108), "%s: a caixa" % nome)
		var largura := label.get_theme_font("font").get_string_size(
			titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		assert_lte(largura, label.size.x, "%s: cabe na caixa" % nome)
	# Um título que nem a 48 cabe fica em uma linha e em 48: não quebra em duas.
	var longo := SubViewport.new()
	longo.size = Vector2i(720, 1280)
	add_child_autofree(longo)
	var tela_longa := Control.new()
	tela_longa.set_anchors_preset(Control.PRESET_FULL_RECT)
	longo.add_child(tela_longa)
	var moldura_longa = Moldura.montar(tela_longa, "Diário de memórias de um velho afinador")
	await wait_frames(2)
	assert_eq(moldura_longa.titulo_lbl.get_line_count(), 1, "nunca duas linhas")
	assert_eq(moldura_longa.titulo_lbl.get_theme_font_size("font_size"), 48)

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

## Quadros de DESENHO (process_frame): é a unidade em que o Diário espera para rolar. O
## `wait_frames` do GUT conta passos de física, e depois de um quadro lento o motor roda vários
## deles de uma vez antes do quadro de desenho seguinte: o teste voltaria antes da rolagem.
func _process_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

## A rolagem até a próxima espera 2 quadros de desenho; o ScrollContainer só reposiciona os
## cartões na fila ao fim do 2º, então o 3º já os vê no lugar, e o 4º é a folga.
func _wait_for_the_roll() -> void:
	await _process_frames(4)

## Sete cenas feitas: a próxima, a oitava, fica bem abaixo da primeira página. `stall_msec` é um
## quadro lento logo depois de abrir.
func _diary_on_the_eighth_memory(stall_msec := 0) -> Node:
	_fresh_save()
	var campaign: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)
	for level in campaign.slice(0, 7):
		_finish(level.id, 2)
	var diary = _diary_on_a_phone()
	if stall_msec > 0:
		OS.delay_msec(stall_msec)
	return diary

func _assert_rolled_to_the_eighth(diary: Node) -> void:
	var next = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)[7]
	var card: Button = _card(diary, next.id)
	assert_eq(diary._first_focusable, card)
	assert_true(card.has_focus())
	assert_gt(diary._scroll.scroll_vertical, 0, "rolou até ele")
	_assert_in_view(diary, card, "ao abrir")
	assert_eq(_tagged(diary), [card])
	assert_string_contains(AccessibleAnnouncer._last_announced_text,
		"Próxima lembrança: %d.%d %s." % [next.chapter, next.level_number, next.title])

func test_the_diary_opens_rolled_to_the_next_memory():
	var diary := _diary_on_the_eighth_memory()
	await _wait_for_the_roll()
	_assert_rolled_to_the_eighth(diary)

## Um quadro lento logo depois de abrir (aparelho fraco ou ocupado): o motor recupera o atraso
## com vários passos de física antes do quadro de desenho seguinte. O jogo só espera quadros de
## desenho, então rola do mesmo jeito; quem conta passos de física olha cedo demais.
func test_the_diary_opens_rolled_even_after_a_slow_frame():
	var diary := _diary_on_the_eighth_memory(120)
	await _wait_for_the_roll()
	_assert_rolled_to_the_eighth(diary)

## O combinado da tela: dois quadros de desenho para rolar, mais um para os cartões chegarem ao
## lugar. Se a rolagem passar a esperar mais, o Diário abre no alto por mais tempo.
func test_the_roll_to_the_next_memory_takes_no_more_than_three_process_frames():
	var diary := _diary_on_the_eighth_memory()
	await _process_frames(3)
	_assert_rolled_to_the_eighth(diary)

func test_switching_to_the_notebooks_keeps_the_focus_on_the_tab_and_shows_the_next_memory():
	_fresh_save()
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	diary._abas.botoes[1].grab_focus()
	await _open_tab(diary, 1)
	assert_eq(diary._abas.selecionado, 1)
	assert_true(diary._abas.botoes[1].has_focus(), "o foco fica na aba")
	var first: Button = _card(diary, "arcade_suzuki_1_1_1")
	assert_eq(_tagged(diary), [first])
	_assert_in_view(diary, first, "Cadernos")
	# 31 músicas em partes, as duas partes da aberta e as 12 lembranças dos volumes 4 a 6.
	assert_eq(_cards(diary).size(), 31 + 2 + 12)
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Cadernos. Próxima lembrança: S1.1 %s. 43 músicas." %
			LevelCatalog.by_id("arcade_suzuki_1_1_1").title)
	await _open_tab(diary, 0)
	assert_eq(_cards(diary).size(), 10, "e volta aos capítulos")

## Quem sai de uma lembrança dos cadernos volta aos cadernos, no cartão dela. Vale uma vez: da
## próxima, e para quem vem da Capa, o Diário abre nos capítulos.
func test_coming_back_from_a_notebook_reopens_the_notebooks_on_it():
	_fresh_save()
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
		SaveManager.unlock_level(level.id)
	SceneManager.set("level_left", "arcade_suzuki_4_3")
	var diary = _diary_on_a_phone()
	# A rolagem até o cartão espera dois quadros de desenho, e `wait_frames` conta os de física.
	for i in 4:
		await get_tree().process_frame
	assert_eq(diary._abas.selecionado, 1, "Cadernos")
	var card := _card(diary, "arcade_suzuki_4_3")
	assert_eq(diary._first_focusable, card)
	assert_true(card.has_focus())
	_assert_in_view(diary, card, "na volta")
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text,
		"Diário de memórias, Cadernos. ")
	var again = _diary_on_a_phone()
	await wait_frames(2)
	assert_eq(again._abas.selecionado, 0, "a volta não se repete")

func test_coming_back_from_a_story_scene_stays_on_the_chapters():
	_fresh_save()
	SceneManager.set("level_left", "ch1_tempo_partitura")
	_finish("ch1_tempo_partitura", 2)
	var diary = _diary_on_a_phone()
	await wait_frames(4)
	assert_eq(diary._abas.selecionado, 0)
	assert_eq(diary._first_focusable, _card(diary, "ch1_gaveta_trancada"), "na próxima a afinar")

## Da partida para o Diário (vitória, Sair da Pausa ou o Voltar do Bilhete).
func test_leaving_a_notebook_scene_for_the_diary_remembers_where_from():
	_fresh_save()
	LevelManager.is_sandbox = false
	LevelManager.select_level("arcade_suzuki_1_1_1")
	var scene = load("res://scenes/Playground.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	SceneManager._is_transitioning = false
	SceneManager.go_to_level_select()
	await wait_for_signal(SceneManager.transition_finished, 3.0)
	var diary: Node = get_tree().current_scene
	assert_eq(diary.scene_file_path, SceneManager.LEVEL_SELECT_SCENE)
	assert_eq(diary._abas.selecionado, 1)
	get_tree().unload_current_scene()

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
	var vistas := 0
	# Uma música por vez: a linha dela e os cartões das partes.
	for peca: String in diary._linhas:
		if diary._aberta != peca:
			diary._alternar(peca)
		var partes: Array = LevelCatalog.ALL.filter(func(l): return l.piece_id == peca)
		var linha: Button = diary._linhas[peca]
		assert_eq(linha.titulo_lbl.text, partes[0].piece_title, peca)
		assert_eq(linha.peca_lbl.text, Texto.sem_quebra(partes[0].song_title), peca)
		assert_eq(linha.numero_lbl.text, partes[0].number_label(), peca)
		assert_eq(linha.notas_lbl.text, "%d partes · 0 afinadas" % partes.size(), peca)
		for level in partes:
			var card = _card(diary, level.id)
			assert_eq(card.titulo_lbl.text, "Parte %d de %d" % [level.part, partes.size()], level.id)
			assert_eq(card.notas_lbl.text, "%d notas" % level.notes.size(), level.id)
			assert_eq(card.numero_lbl.text, partes[0].number_label(), level.id)
			vistas += 1
		assert_false(_texts(diary._cards_container).any(func(s): return s.contains("Arcade")), peca)
	assert_eq(vistas, 258)
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100 and l.parts == 0):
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
			_assert_holds(card)
	# As partes da música com mais partes, até a de dois algarismos.
	diary._alternar("2_12")
	await wait_frames(3)
	for level in LevelCatalog.ALL.filter(func(l): return l.piece_id == "2_12"):
		_assert_holds(_card(diary, level.id))

func _assert_holds(card: Button) -> void:
	var rect := card.get_global_rect()
	assert_gte(rect.size.y, 168.0, card.accessibility_name)
	for part: Control in [card.selo, card.titulo_lbl, card.peca_lbl, card.notas_lbl]:
		if part.is_visible_in_tree():  # o cartão de uma parte não repete o nome da peça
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
## cinza do motor aparecia nos quatro cantos. A Capa é de papel; o Diário, os Ajustes, as
## Cores e os Créditos são escuros.
func test_full_screen_backgrounds_are_flat():
	var dark := ["LevelSelectScreen", "SettingsScreen", "ColorSchemeScreen", "CreditsScreen"]
	for path in ["MainMenu"] + dark:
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

## Ligado é o negativo do desligado em toda chave, não um papel mais escuro: o cartão fica em
## papel e quem inverte é o trilho, com a palavra do estado. Na Pausa e nos Ajustes.
func test_every_switch_inverts_when_on():
	# As chaves gravam ao mudar: nunca no save nem nas cores de quem joga.
	SaveManager.save_file_path = RESET_SAVE_PATH  # after_each devolve
	SaveManager.load_data()
	ColorSchemeSettings.config_path = "user://test_menus_cues.cfg"
	var effects := CueSettings.vision_effects_enabled
	var narrator := AccessibleAnnouncer.is_tts_enabled()
	var pause = load("res://scenes/PauseModal.tscn").instantiate()
	add_child_autofree(pause)
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	await wait_frames(2)
	for toggle: Button in [pause._cues_toggle, pause._talkback_toggle, settings._narrator_toggle,
			settings._cues_toggle, settings._vision_toggle, settings._vibration_toggle]:
		var shown := {}
		for on in [toggle.button_pressed, not toggle.button_pressed, toggle.button_pressed]:
			toggle.button_pressed = on
			await wait_frames(1)
			var track := toggle.trilho.get_theme_stylebox("panel") as StyleBoxFlat
			if on:
				assert_lt(track.bg_color.get_luminance(), 0.2, "%s: ligada, trilho em tinta" % toggle.rotulo)
			else:
				assert_gt(track.bg_color.get_luminance(), 0.8, "%s: desligada, trilho em papel" % toggle.rotulo)
			# A palavra concorda com o nome: "Pistas nos controles: Ligadas".
			var fim: String = {"Pistas nos controles": "as", "Efeitos de transição": "os"}.get(toggle.rotulo, "a")
			assert_eq(toggle.estado_lbl.text, ("Ligad" if on else "Desligad") + fim, "o estado vem escrito")
			shown[on] = toggle.estado_lbl.text
		assert_eq(shown.size(), 2)
	CueSettings.set_vision_effects_enabled(effects)
	AccessibleAnnouncer.set_tts_enabled(narrator)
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
	# Nas Cores só há o que focar na lista com a paleta personalizada.
	var scheme := ColorSchemeSettings.scheme_id
	ColorSchemeSettings.config_path = "user://test_menus_cues.cfg"
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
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
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme(scheme)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ColorSchemeSettings.config_path))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

## A folga do anel não pode entortar o alinhamento: lista, título e rodapé na mesma margem. Os
## Ajustes não têm mais rodapé: a coluna deles é a de 624 a partir de 48 (teste do desenho).
func test_the_scrolling_lists_stay_aligned_with_the_title_and_footer():
	for path in ["ColorSchemeScreen"]:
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
	assert_eq(victory._badges_container.get_child_count(), 3)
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
