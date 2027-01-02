extends GutTest
## Testes de regressão de acessibilidade não visual e baixa visão:
## Diário de Memórias (LevelSelectScreen), Menu de Pausa (PauseModal) e AccessibleAnnouncer.

const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const PauseModalScene := preload("res://scenes/PauseModal.tscn")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

## Os interruptores do menu de pausa gravam em disco: nunca nos arquivos de quem joga.
const TEST_SAVE_PATH := "user://test_accessibility_save.json"
const TEST_COLORS_PATH := "user://test_accessibility_color_scheme.cfg"

var _screen: SubViewport
var _cues_before: bool
var _max_fps_before: int

func before_each() -> void:
	_max_fps_before = Engine.max_fps
	SaveManager.save_file_path = TEST_SAVE_PATH
	SaveManager.load_data()
	ColorSchemeSettings.config_path = TEST_COLORS_PATH
	_cues_before = ColorSchemeSettings.shows_control_cues()
	var w: int = ProjectSettings.get_setting("display/window/size/viewport_width", 720)
	var h: int = ProjectSettings.get_setting("display/window/size/viewport_height", 1280)
	_screen = SubViewport.new()
	_screen.size = Vector2i(w, h)
	add_child_autofree(_screen)

func after_each() -> void:
	Engine.max_fps = _max_fps_before
	Input.emulate_touch_from_mouse = false
	ColorSchemeSettings.set_control_cues(_cues_before)
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH
	for path in [TEST_SAVE_PATH, TEST_COLORS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()

func test_accessible_announcer_bus_and_earcons():
	var bus_idx := AudioServer.get_bus_index("UI")
	assert_ne(bus_idx, -1, "O bus de áudio 'UI' dedicado deve existir para isolar retorno da gameplay")
	
	# Verifica geração e cache de earcons
	for earcon in ["focus", "boundary", "locked", "confirm", "cancel", "toggle_on", "toggle_off", "pause", "countdown_tick", "countdown_go", "error"]:
		AccessibleAnnouncer.play_earcon(earcon)
		assert_true(AccessibleAnnouncer._earcon_cache.has(earcon), "Earcon '%s' deve ser gerado e cacheado" % earcon)
	
	# Verifica anúncio sem falhas
	AccessibleAnnouncer.announce("focus", "Teste acessível de anúncio")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Teste acessível de anúncio")

func test_level_select_scroll_follow_focus_enabled():
	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	await wait_frames(2)
	
	assert_not_null(screen._scroll, "ScrollContainer de cards deve existir")
	assert_true(screen._scroll.follow_focus, "ScrollContainer deve ter follow_focus=true para guiar usuários de baixa visão e teclado")

func test_level_select_initial_focus():
	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	await wait_frames(2)
	
	assert_not_null(screen._first_focusable, "LevelSelectScreen deve identificar primeiro elemento focável")
	assert_true(screen._first_focusable.has_focus(), "O primeiro card desbloqueado deve receber o foco inicial automaticamente")

func test_level_select_accessible_card_buttons():
	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	await wait_frames(2)
	
	var buttons := _card_buttons(screen)
	assert_gt(buttons.size(), 0, "Devem existir botões de fase no container")
	for btn: Button in buttons:
		var spoken: String = btn.accessibility_name
		assert_true(spoken.begins_with("Reviver Memória ") or spoken.begins_with("Memória "),
			"Cartão deve ter nome acessível que identifica a memória: %s" % spoken)
		assert_eq(btn.focus_mode, Control.FOCUS_ALL, "Todos os cards (inclusive bloqueados) devem ser focáveis para leitura de tela")

## Diário na tela do jogo (720x1280), onde a lista já rola, tratada como tela de toque
## (é o que faz o ScrollContainer rolar com o dedo; o aparelho de teste não tem toque).
func _diary_on_a_touch_screen() -> Control:
	Input.emulate_touch_from_mouse = true
	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	await wait_frames(3)
	var bar: VScrollBar = screen._scroll.get_v_scroll_bar()
	assert_gt(bar.max_value, bar.page, "a lista precisa ter o que rolar")
	# Abrir a cena trocaria de tela no meio do teste.
	for connection in screen._first_focusable.pressed.get_connections():
		screen._first_focusable.pressed.disconnect(connection.callable)
	return screen

## Um dedo que encosta em `from`, desliza até `to` e levanta.
func _swipe(from: Vector2, to: Vector2) -> void:
	_screen.push_input(_finger(from, true))
	var steps := 8
	for i in range(1, steps + 1):
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = from.lerp(to, float(i) / steps)
		motion.global_position = motion.position
		motion.relative = (to - from) / steps
		_screen.push_input(motion)
	_screen.push_input(_finger(to, false))

func _finger(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	return event

func test_dragging_over_a_card_scrolls_the_diary_and_opens_nothing():
	var screen: Control = await _diary_on_a_touch_screen()
	var button: Button = screen._first_focusable
	var banner: Control = screen._cards_container.get_child(0)
	watch_signals(button)
	# Calculados já com a lista no topo: o foco inicial pode tê-la movido.
	var starts := {
		"no botão do cartão": func(): return button.get_global_rect().get_center(),
		"no selo do cartão": func(): return button.selo.get_global_rect().get_center(),
		"na frase do capítulo": func(): return banner.get_global_rect().get_center(),
	}
	for where: String in starts:
		screen._scroll.scroll_vertical = 0
		await wait_frames(2)
		var from: Vector2 = starts[where].call()
		assert_true(screen._scroll.get_global_rect().has_point(from), "%s está à vista" % where)
		_swipe(from, from + Vector2(0, -200))
		assert_gt(screen._scroll.scroll_vertical, 100, "arrastar %s" % where)
	assert_signal_not_emitted(button, "pressed", "arrastar não abre a cena")

func test_a_tap_with_a_trembling_finger_still_opens_the_card():
	var screen: Control = await _diary_on_a_touch_screen()
	var button: Button = screen._first_focusable
	watch_signals(button)
	var at: Vector2 = button.get_global_rect().get_center()
	var before: int = screen._scroll.scroll_vertical
	_swipe(at, at + Vector2(5, -12))
	assert_signal_emitted(button, "pressed")
	assert_eq(screen._scroll.scroll_vertical, before, "tocar não mexe a lista")

## Arrasto rápido, um passo a cada quadro de desenho (é neles que o ScrollContainer
## mede a velocidade do dedo): ao levantar o dedo, a lista segue no embalo. Devolve o diário de um caderno longo, já em movimento.
func _diary_gliding_after_a_flick() -> Control:
	# Sem tela os quadros saem em menos de 1 ms, a velocidade do dedo fica enorme e a
	# lista chega ao fim antes de se olhar para ela: roda no ritmo de um aparelho.
	Engine.max_fps = 60
	var screen: Control = await _diary_on_a_touch_screen()
	screen._mostrar_aba(1)
	await wait_frames(3)
	for button: Button in _card_buttons(screen):
		for connection in button.pressed.get_connections():
			button.pressed.disconnect(connection.callable)
	screen._scroll.scroll_vertical = 0
	var at: Vector2 = screen._scroll.get_global_rect().get_center()
	await get_tree().process_frame
	_screen.push_input(_finger(at, true))
	for i in 4:
		at.y -= 40
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = at
		motion.global_position = at
		motion.relative = Vector2(0, -40)
		_screen.push_input(motion)
		await get_tree().process_frame
	_screen.push_input(_finger(at, false))
	var released_at: int = screen._scroll.scroll_vertical
	await _process_frames(4)
	assert_gt(screen._scroll.scroll_vertical, released_at, "a lista segue no embalo")
	# Os cartões são mais altos que a lista: espera o embalo trazer um botão à vista.
	for i in 60:
		if _button_in_view(screen) != null:
			break
		await _physics_frames(1)
	assert_true(screen._scroll.movendo, "a lista segue no embalo")
	return screen

func _physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _process_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _card_buttons(screen: Control) -> Array:
	return screen._cards_container.find_children("*", "Button", true, false)

func _button_in_view(screen: Control) -> Button:
	var view: Rect2 = screen._scroll.get_global_rect()
	for button: Button in _card_buttons(screen):
		if view.encloses(button.get_global_rect()):
			return button
	return null

func _tap(button: Button) -> void:
	var at: Vector2 = button.get_global_rect().get_center()
	_screen.push_input(_finger(at, true))
	_screen.push_input(_finger(at, false))

func test_the_tap_that_stops_the_gliding_diary_opens_nothing():
	var screen: Control = await _diary_gliding_after_a_flick()
	var button := _button_in_view(screen)
	assert_not_null(button, "há um botão sob o dedo")
	_screen.gui_release_focus()
	await _assert_the_tap_only_stops(screen, button)

## Quem arrasta começando num cartão deixa o foco nele. Aí o toque não muda o foco, e
## a engine avisa o botão antes de parar a lista (no outro caso, a ordem é a inversa).
func test_the_stopping_tap_on_the_focused_card_opens_nothing():
	var screen: Control = await _diary_gliding_after_a_flick()
	var button := _button_in_view(screen)
	assert_not_null(button, "há um botão sob o dedo")
	screen._scroll.follow_focus = false  # focar sem parar a lista
	button.grab_focus()
	screen._scroll.follow_focus = true
	await _assert_the_tap_only_stops(screen, button)

func _assert_the_tap_only_stops(screen: Control, button: Button) -> void:
	watch_signals(button)
	_tap(button)
	assert_signal_not_emitted(button, "pressed", "parar a lista não abre a cena")
	var stopped_at: int = screen._scroll.scroll_vertical
	await _process_frames(4)
	assert_eq(screen._scroll.scroll_vertical, stopped_at, "o toque parou a lista")
	_tap(button)
	assert_signal_emit_count(button, "pressed", 1, "com a lista parada, o toque abre")

func test_after_the_diary_stops_by_itself_the_first_tap_opens():
	var screen: Control = await _diary_gliding_after_a_flick()
	# A folga é para um caderno longo, onde o embalo não esbarra no fim e dura o que a
	# velocidade do dedo mandar.
	var give_up := Time.get_ticks_msec() + 15000
	while screen._scroll.movendo and Time.get_ticks_msec() < give_up:
		await get_tree().process_frame
	assert_false(screen._scroll.movendo, "o embalo acaba")
	await _physics_frames(2)  # o toque que parou a lista e o que abre não são o mesmo quadro
	var button := _button_in_view(screen)
	if button == null:  # parou entre dois botões: rola até o próximo
		var view: Rect2 = screen._scroll.get_global_rect()
		for below: Button in _card_buttons(screen):
			if below.get_global_rect().end.y > view.end.y:
				screen._scroll.ensure_control_visible(below)
				break
		await wait_frames(2)
		button = _button_in_view(screen)
	assert_not_null(button, "há um botão à vista")
	watch_signals(button)
	_tap(button)
	assert_signal_emitted(button, "pressed")

func test_pause_modal_initial_focus_and_focus_trap():
	var modal: Control = PauseModalScene.instantiate()
	_screen.add_child(modal)
	await wait_frames(2)

	assert_true(modal._resume_btn.has_focus(), "Voltar a tocar recebe o foco inicial")

	# Focus trap circular: primeiro aponta pro último, último pro primeiro
	assert_eq(modal._resume_btn.focus_neighbor_top, modal._menu_btn.get_path(),
		"O topo de Voltar a tocar deve fechar o ciclo no botão Sair para o diário")
	assert_eq(modal._menu_btn.focus_neighbor_bottom, modal._resume_btn.get_path(),
		"A base do botão Sair deve fechar o ciclo no botão Voltar a tocar")
	assert_eq(modal._resume_btn.focus_neighbor_bottom, modal._restart_btn.get_path(),
		"Navegação vertical deve ser encadeada")
	assert_eq(modal._cues_toggle.focus_neighbor_bottom, modal._talkback_toggle.get_path(),
		"Abaixo de pistas deve vir o toggle de narrador/talkback")
	assert_eq(modal._talkback_toggle.focus_neighbor_bottom, modal._settings_btn.get_path(),
		"Abaixo de talkback vêm os Ajustes")

## O estado da chave vem escrito, concordando com o nome e sem marca de certo ou errado.
func _assert_says_its_state(toggle: Button) -> void:
	var fim: String = {"Pistas nos controles": "as", "Efeitos de transição": "os"}.get(toggle.rotulo, "a")
	assert_eq(toggle.estado_lbl.text, ("Ligad" if toggle.button_pressed else "Desligad") + fim)
	for label: Label in toggle.find_children("*", "Label", true, false):
		assert_false(label.text.contains("✓") or label.text.contains("✕"), label.text)

func test_pause_modal_cues_toggle_exposes_state():
	var modal: Control = PauseModalScene.instantiate()
	_screen.add_child(modal)
	await wait_frames(2)

	_assert_says_its_state(modal._cues_toggle)
	var before: String = modal._cues_toggle.estado_lbl.text
	modal._cues_toggle.button_pressed = not modal._cues_toggle.button_pressed
	assert_ne(modal._cues_toggle.estado_lbl.text, before, "a palavra acompanha")
	_assert_says_its_state(modal._cues_toggle)

func test_pause_modal_talkback_toggle_optional():
	var modal: Control = PauseModalScene.instantiate()
	_screen.add_child(modal)
	await wait_frames(2)

	assert_not_null(modal._talkback_toggle, "Botão de alternar voz do narrador/talkback deve existir no menu de pausa")
	var initial: bool = modal._talkback_toggle.button_pressed

	# Alterna para o estado inverso
	modal._talkback_toggle.button_pressed = not initial
	assert_eq(AccessibleAnnouncer.is_tts_enabled(), not initial, "AccessibleAnnouncer deve refletir a alternância do talkback")
	_assert_says_its_state(modal._talkback_toggle)

	# Restaura
	modal._talkback_toggle.button_pressed = initial

func test_pause_modal_submodal_restores_focus():
	var modal: Control = PauseModalScene.instantiate()
	_screen.add_child(modal)
	await wait_frames(2)

	modal._on_settings_pressed()
	await wait_frames(2)
	assert_not_null(modal._sub_modal, "Os Ajustes devem ser instanciados")

	# Fecha submodal
	modal._close_sub_modal()
	await wait_frames(2)
	assert_null(modal._sub_modal, "Os Ajustes devem ser liberados")
	assert_true(modal._settings_btn.has_focus(), "Foco deve voltar para o botão Ajustes e cores")

## O subtítulo diz onde a pausa pegou: a cena e, depois da primeira nota pedida, a nota.
func test_the_pause_says_where_the_match_stopped():
	var level_before = LevelManager.current_level
	var sandbox_before := LevelManager.is_sandbox
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch1_tempo_partitura")
	var lvl = LevelManager.get_current_level()
	var scene := "1.1 %s" % lvl.title
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	await wait_frames(2)

	var ask := func() -> String:
		p._on_pause_requested()
		var said: String = p._pause_modal._subtitulo_lbl.text
		assert_true(p._pause_modal._subtitulo_lbl.visible)
		p._on_resume_from_pause()
		return said
	assert_eq(ask.call(), scene, "no bilhete ainda não há nota")

	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		assert_eq(ask.call(), scene, "nas falas não há nota")
		p._story_intro_modal.dialogue.skip()
	var c = p._conductor
	assert_eq(c.phase, c.Phase.PREVIEW)
	c._advance()
	assert_eq(ask.call(), scene, "ouvindo, antes da primeira nota")
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	var total: int = c._preset.notes.size()
	assert_eq(ask.call(), "%s · nota 1 de %d" % [scene, total])
	p._on_note_triggered(c._preset.notes[0])
	assert_eq(ask.call(), "%s · nota 2 de %d" % [scene, total])

	for note in c._preset.notes.slice(1):
		p._on_note_triggered(note)
	while c.phase == c.Phase.REPLAY:
		c._advance()
	if p._dialogue_modal != null:
		assert_eq(ask.call(), scene, "nas falas de depois não há nota")

	LevelManager.current_level = level_before
	LevelManager.is_sandbox = sandbox_before
	CueSettings.set_level(0)

func test_the_pause_of_free_practice_says_so():
	var sandbox_before := LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	await wait_frames(2)
	p._on_pause_requested()
	assert_eq(p._pause_modal._subtitulo_lbl.text, "Prática livre")
	p._on_resume_from_pause()
	LevelManager.is_sandbox = sandbox_before

## Num save novo, só a primeira cena está aberta: as outras dizem o que falta.
func test_the_cards_of_the_scenes_not_reached_say_what_is_missing():
	var orig_path: String = SaveManager.save_file_path
	var orig_data: Dictionary = SaveManager._data.duplicate(true)
	SaveManager._data = SaveManager.get_default_data()

	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	screen._mostrar_aba(screen.ABA_DA_PRIMEIRA_VERSAO)
	await wait_frames(2)

	var buttons := _card_buttons(screen)
	assert_eq(buttons.size(), 10, "os três capítulos numa lista só")
	assert_true(buttons[0].accessibility_name.begins_with("Reviver Memória 1.1"))
	for btn: Button in buttons.slice(1):
		assert_string_contains(btn.accessibility_name, "bloqueada. Afine ")
		assert_string_contains(btn.text, "para abrir")

	SaveManager.save_file_path = orig_path
	SaveManager._data = orig_data

## Teclado e controle: sem o dedo, o que não vier para a tela com o foco não se lê.
func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_screen.push_input(event)

func _card_of(screen: Control, button: Button) -> Control:
	var node: Node = button
	while node.get_parent() != screen._cards_container:
		node = node.get_parent()
	return node

func _diary_of_the_first_notebook() -> Control:
	var screen: Control = LevelSelectScene.instantiate()
	_screen.add_child(screen)
	await wait_frames(2)
	screen._mostrar_aba(1)
	await wait_frames(2)
	screen._focus_initial_element()
	await wait_frames(2)
	return screen

func test_moving_down_by_keyboard_brings_the_whole_card_into_view():
	var screen: Control = await _diary_of_the_first_notebook()
	var buttons := _card_buttons(screen).filter(func(b: Button): return not b.is_queued_for_deletion())
	assert_eq(screen._scroll.scroll_vertical, 0, "o caderno abre no alto")
	# O foco começa na parte da próxima lembrança, abaixo da linha da música.
	var comeco := buttons.find(_screen.gui_get_focus_owner())
	assert_eq(comeco, 1)
	for i in range(comeco + 1, buttons.size()):
		_key(KEY_DOWN)
		await wait_frames(2)
		var button: Button = buttons[i]
		assert_true(button.has_focus(), "seta para baixo vai ao cartão %d" % i)
		var view: Rect2 = screen._scroll.get_global_rect()
		var card: Rect2 = _card_of(screen, button).get_global_rect()
		if card.size.y <= view.size.y:
			assert_true(view.grow(1.0).encloses(card), "cartão %d inteiro: %s em %s" % [i, card, view])
		else:
			assert_almost_eq(card.position.y, view.position.y + 8.0, 1.0,
				"cartão %d alto demais: começa no topo, com a folga do anel de foco" % i)

func test_page_keys_and_the_right_stick_scroll_the_diary_keeping_the_focus():
	var screen: Control = await _diary_of_the_first_notebook()
	var focused := _screen.gui_get_focus_owner()
	_key(KEY_PAGEDOWN)
	await wait_frames(1)
	var paged: int = screen._scroll.scroll_vertical
	assert_gt(paged, 0, "PageDown rola")
	_key(KEY_PAGEUP)
	await wait_frames(1)
	assert_lt(screen._scroll.scroll_vertical, paged, "PageUp volta")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_Y
	stick.axis_value = 1.0
	var before: int = screen._scroll.scroll_vertical
	_screen.push_input(stick)
	await wait_seconds(0.2)
	assert_gt(screen._scroll.scroll_vertical, before, "o analógico direito rola")
	stick.axis_value = 0.0
	_screen.push_input(stick)
	assert_eq(_screen.gui_get_focus_owner(), focused, "o foco não sai do botão")
