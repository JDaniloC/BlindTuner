extends GutTest

# O gesto de voltar do Android: um gesto, um efeito, sempre na tela de cima.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const MainMenuScene := preload("res://scenes/MainMenu.tscn")

const TEST_SAVE_PATH := "user://test_back_gesture_save.json"
const HOUSE := "ch1_tempo_partitura"
const LINES := [
	{ "quem": "Arthur", "texto": "Primeira." },
	{ "quem": "Helena", "texto": "Segunda." },
]

var _level_before = null
var _lines_before: Array = []
var _quit_before = null
var _quits := 0

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	var lvl = LevelCatalog.by_id(HOUSE)
	_lines_before = [lvl.dialogue_before, lvl.dialogue_after]
	lvl.dialogue_before = LINES.duplicate(true)
	lvl.dialogue_after = []
	# Sair de verdade encerraria a suíte: no teste, só se conta.
	_quits = 0
	_quit_before = SceneManager.get("quit_app")
	SceneManager.set("quit_app", func(): _quits += 1)
	SceneManager.set("_back_repeat_ms", -1000)
	SceneManager._is_transitioning = false

func after_each():
	var lvl = LevelCatalog.by_id(HOUSE)
	lvl.dialogue_before = _lines_before[0]
	lvl.dialogue_after = _lines_before[1]
	SceneManager.set("quit_app", _quit_before)
	SceneManager._is_transitioning = false
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## Como o Android entrega o gesto: a tecla de voltar e o pedido de voltar.
func _gesture() -> void:
	_back_key(true)
	_request_back(get_tree().root)
	_back_key(false)

func _back_key(pressed: bool, repeated := false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_BACK
	key.physical_keycode = KEY_BACK
	key.pressed = pressed
	key.echo = repeated
	get_tree().root.push_input(key)

## Como a engine propaga o pedido (Window::_propagate_window_notification): a toda a
## árvore, menos subjanelas, inclusive a nós criados no meio do caminho.
func _request_back(node: Node) -> void:
	node.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	var i := 0
	while i < node.get_child_count(true):
		var child := node.get_child(i, true)
		if not child is Window:
			_request_back(child)
		i += 1

func _screen(scene: PackedScene) -> Node:
	var node = scene.instantiate()
	add_child_autofree(node)
	return node

func _campaign() -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(HOUSE)
	return _screen(PlaygroundScene)

## Ouve a prévia, responde certo e assiste à repetição até o fim.
func _play_scene(p) -> void:
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for note in c._preset.notes:
		p._on_note_triggered(note)
	while c.phase == c.Phase.REPLAY:
		c._advance()

## Espera a troca de cena terminar e descarta a cena que ela abriu.
func _finish_transition() -> void:
	if SceneManager._is_transitioning:
		await wait_for_signal(SceneManager.transition_finished, 3.0)
	get_tree().unload_current_scene()

func test_the_engine_no_longer_quits_on_its_own():
	assert_false(get_tree().quit_on_go_back)

# --------------------------------------------------------------------------
# No jogo e na pausa
# --------------------------------------------------------------------------

## O que P e o Start do controle fazem: abrem a pausa, com o bilhete na tela ou não.
func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_tree().root.push_input(event)

## Para onde a última troca de cena pediu para ir, já descartada a cena que ela abriu.
func _destination() -> Variant:
	var last: Variant = get_signal_parameters(SceneManager, "transition_started")
	await _finish_transition()
	return null if last == null else last[0]

## Tira a partida da árvore, senão ela também ouviria os toques seguintes. Espera um quadro:
## liberar e criar outra no mesmo quadro faz a engine pular a nova na entrega da entrada.
func _discard(p: Node) -> void:
	p.queue_free()
	await wait_frames(2)

func test_on_the_card_it_goes_back_to_where_the_scene_was_opened_from():
	var origin_before: Variant = SceneManager.get("level_origin")
	watch_signals(SceneManager)
	for origin in [SceneManager.MAIN_MENU_SCENE, SceneManager.LEVEL_SELECT_SCENE]:
		SceneManager.set("level_origin", origin)
		var p = _campaign()
		_gesture()
		assert_null(p._pause_modal, "no bilhete não há o que pausar")
		assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "o gesto não começa a cena")
		assert_eq(await _destination(), origin)
		await _discard(p)
	SceneManager.set("level_origin", origin_before)

func test_escape_and_b_on_the_card_go_back_and_p_still_pauses():
	watch_signals(SceneManager)
	var count := 0
	for back: Callable in [func(): _key(KEY_ESCAPE), _pad_b]:
		var p = _campaign()
		back.call()
		count += 1
		assert_signal_emit_count(SceneManager, "transition_started", count, "volta à origem")
		assert_null(p._pause_modal, "o Esc não abre a pausa no lugar")
		assert_null(p._story_intro_modal.dialogue)
		assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
		await _finish_transition()
		await _discard(p)
	var p = _campaign()
	_press("pause")
	assert_not_null(p._pause_modal, "P e Start pausam")
	_pad_b()
	assert_null(p._pause_modal, "na pausa o B volta um passo, para a cena")
	assert_signal_emit_count(SceneManager, "transition_started", count,
		"e não tira do jogo")
	await wait_frames(1)  # a pausa fechada sai da árvore
	_press("pause")
	_gesture()
	assert_null(p._pause_modal, "e o Voltar fecha a pausa antes de sair")
	assert_signal_emit_count(SceneManager, "transition_started", count)

## O bilhete ainda esmaece por um instante depois de começar: ali o Voltar já pausa.
func test_right_after_starting_it_pauses_instead_of_leaving():
	var effects_before := CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = true
	LevelCatalog.by_id(HOUSE).dialogue_before = []  # sem falas, a melodia começa já
	watch_signals(SceneManager)
	for back: Callable in [_gesture, func(): _key(KEY_ESCAPE), _pad_b]:
		var p = _campaign()
		p._story_intro_modal._on_start_pressed()
		assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
		back.call()
		assert_signal_emit_count(SceneManager, "transition_started", 0, "a cena já começou")
		if back != _pad_b:  # o B só é Voltar no bilhete e nos menus
			assert_not_null(p._pause_modal, "pausa a melodia")
		await _discard(p)
	CueSettings.vision_effects_enabled = effects_before

func test_in_the_lines_and_in_the_melody_it_pauses_and_then_resumes():
	var p = _campaign()
	var c = p._conductor
	p._story_intro_modal._on_start_pressed()
	var dialogue = p._story_intro_modal.dialogue
	_gesture()
	assert_not_null(p._pause_modal, "falas: abre a pausa")
	assert_true(dialogue.paused)
	_gesture()
	assert_null(p._pause_modal)
	assert_false(dialogue.paused)
	assert_eq(dialogue._index, 0, "o gesto não leva a fala")

	dialogue.skip()
	assert_eq(c.phase, c.Phase.PREVIEW)
	_gesture()
	assert_not_null(p._pause_modal, "melodia: abre a pausa")
	assert_true(c._timer.paused)
	_gesture()
	assert_null(p._pause_modal)
	assert_eq(_quits, 0)

func test_free_practice_also_pauses():
	var p = _screen(PlaygroundScene)
	_gesture()
	assert_not_null(p._pause_modal)
	assert_eq(_quits, 0)

func test_in_the_pause_it_closes_one_panel_at_a_time():
	var p = _campaign()
	_press("pause")
	var pause = p._pause_modal
	assert_not_null(pause)
	if pause == null:
		return
	pause._menu_btn.pressed.emit()
	_gesture()
	assert_null(pause._confirm_dialog, "fecha a confirmação")
	assert_eq(p._pause_modal, pause)

	pause._settings_btn.pressed.emit()
	var settings = pause._sub_modal
	settings._colors_btn.pressed.emit()
	var colors = settings._sub_modal
	colors._on_edit_pressed(0)
	_gesture()
	assert_false(colors._modal.visible, "fecha a edição da cor")
	assert_eq(settings._sub_modal, colors)
	colors._on_reset_pressed()
	_gesture()
	assert_null(colors._confirm_panel, "fecha a confirmação das cores")
	assert_eq(settings._sub_modal, colors)
	_gesture()
	assert_null(settings._sub_modal, "fecha as cores")
	assert_eq(pause._sub_modal, settings)
	_gesture()
	assert_null(pause._sub_modal, "fecha os Ajustes")
	assert_eq(p._pause_modal, pause)
	_gesture()
	assert_null(p._pause_modal, "volta ao jogo")

## Na Prática Livre as cores também saem da Pausa (o HUD não tem mais o botão "Cores"):
## um gesto fecha as cores, outro os Ajustes, e o jogo continua pausado.
func test_the_colors_of_free_practice_close_before_the_pause():
	LevelManager.is_sandbox = true
	var p = _screen(PlaygroundScene)
	p._hud._pause_btn.pressed.emit()
	var pause = p._pause_modal
	pause._settings_btn.pressed.emit()
	var settings = pause._sub_modal
	settings._colors_btn.pressed.emit()
	var colors = settings._sub_modal
	_gesture()
	assert_true(colors.is_queued_for_deletion())
	assert_eq(pause._sub_modal, settings)
	_gesture()
	assert_true(settings.is_queued_for_deletion())
	assert_eq(p._pause_modal, pause)
	_gesture()
	assert_null(p._pause_modal)

func test_holding_the_back_key_counts_once():
	var p = _screen(PlaygroundScene)
	_back_key(true)
	_request_back(get_tree().root)
	_back_key(true, true)  # a engine repete o pedido a cada repetição da tecla
	_request_back(get_tree().root)
	_back_key(false)
	assert_not_null(p._pause_modal)

# --------------------------------------------------------------------------
# O gesto pela borda: antes de pedir para voltar, o Android entrega o toque e o cancela
# --------------------------------------------------------------------------

## A campanha na janela de verdade, acima da interface do GUT: o toque passa pelo caminho real.
func _campaign_on_top() -> Node:
	var p = _campaign()
	p.get_node("UI").layer = 200
	return p

## Um dedo na tela, pelo caminho do aparelho: a engine emula o clique a partir do toque.
func _touch(at: Vector2, pressed: bool, canceled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = get_tree().root.get_final_transform() * at
	touch.pressed = pressed
	touch.canceled = canceled
	Input.parse_input_event(touch)
	Input.flush_buffered_events()

func _tap(at: Vector2) -> void:
	_touch(at, true)
	_keep_pitch_stream()
	_touch(at, false)

## O sistema toma o dedo para si: o app recebe o toque cancelado.
func _taken_touch(at: Vector2) -> void:
	_touch(at, true)
	_keep_pitch_stream()
	_touch(at, false, true)

## O playback do tom contínuo aponta para o gerador sem o segurar (engine 4.6.2): se o gerador
## é liberado antes de a thread de áudio o soltar, a suíte trava. O teste o segura até acabar.
var _held_streams: Array[AudioStream] = []

func _keep_pitch_stream() -> void:
	if AudioManager._pitch_player != null:
		_held_streams.append(AudioManager._pitch_player.stream)

func _left_edge() -> Vector2:
	return Vector2(6, get_tree().root.get_visible_rect().size.y * 0.5)

func test_the_edge_gesture_does_not_dismiss_the_card_nor_take_a_line():
	var p = _campaign_on_top()
	var c = p._conductor
	await wait_frames(2)
	p._story_intro_modal._shown_at_ms -= 1000  # já passou a guarda do toque que o abriu
	watch_signals(SceneManager)
	_taken_touch(_left_edge())
	_gesture()
	assert_signal_emit_count(SceneManager, "transition_started", 1, "bilhete: volta à origem")
	assert_null(p._pause_modal)
	assert_null(p._story_intro_modal.dialogue, "o gesto não dispensa o bilhete")
	assert_eq(c.phase, c.Phase.IDLE, "nem começa a cena")
	if p._story_intro_modal.dialogue != null:
		return
	await _finish_transition()
	_tap(_left_edge())
	var dialogue = p._story_intro_modal.dialogue
	assert_not_null(dialogue, "um toque de verdade continua dispensando o bilhete")
	if dialogue == null:
		return
	await wait_frames(2)
	for line in LINES.size():
		dialogue._shown_at_ms -= 1000  # a fala já aceita toque
		_taken_touch(_left_edge())
		_gesture()
		assert_not_null(p._pause_modal, "falas: abre a pausa")
		assert_eq(dialogue._index, line, "o gesto não leva a fala")
		assert_eq(c.phase, c.Phase.IDLE, "o gesto não começa a melodia")
		if dialogue._index != line or c.phase != c.Phase.IDLE:
			return
		_gesture()
		await wait_frames(2)
		dialogue.completar()
		dialogue._shown_at_ms -= 1000
		_tap(_left_edge())
	assert_eq(c.phase, c.Phase.PREVIEW, "os toques de verdade levam as falas até a melodia")

func test_a_canceled_touch_does_not_press_the_buttons_of_the_lines():
	var p = _campaign_on_top()
	p._story_intro_modal._on_start_pressed()
	var dialogue = p._story_intro_modal.dialogue
	await wait_frames(2)
	for button: Button in [dialogue._next_btn, dialogue._skip_btn, dialogue._pause_btn]:
		dialogue._shown_at_ms -= 1000
		watch_signals(button)
		_taken_touch(button.get_global_rect().get_center())
		assert_signal_not_emitted(button, "pressed", "%s: cancelado não aperta" % button.text)
		assert_false(button.button_pressed)
	assert_eq(dialogue._index, 0)
	assert_null(p._pause_modal)
	dialogue.completar()
	dialogue._shown_at_ms -= 1000
	_tap(dialogue._next_btn.get_global_rect().get_center())
	assert_eq(dialogue._index, 1, "o botão continua respondendo a um toque de verdade")

func test_a_canceled_touch_plays_no_note_on_any_control():
	var p = _campaign_on_top()
	p._story_intro_modal._on_start_pressed()
	p._story_intro_modal.dialogue.skip()
	await wait_seconds(0.6)  # as falas, sumindo, ainda seguram o toque por 0,45 s
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	var modes := InputModeSettings.Mode
	var controls := [
		[modes.JOYSTICK, p._joystick, func(): return p._joystick.get_global_rect().get_center() + Vector2(0, -90)],
		[modes.JOYSTICK, p._special_actions, func(): return p._special_actions._buttons[0].get_global_rect().get_center()],
		[modes.PIANO, p._piano_input, func(): return p._piano_input._buttons[0].get_global_rect().get_center()],
		[modes.PITCH_SCROLL, p._pitch_scroll_input, func(): return p._pitch_scroll_input.get_global_rect().get_center()],
	]
	for entry in controls:
		InputModeSettings.set_mode(entry[0])
		p._apply_input_mode()
		await wait_frames(2)
		var control: Control = entry[1]
		watch_signals(control)
		_taken_touch(entry[2].call())
		assert_signal_not_emitted(control, "note_triggered", "%s: cancelado não toca nota" % control.name)
	assert_eq(c._stats.pitch_misses, 0, "nem conta erro")
	assert_null(AudioManager._pitch_player, "o tom do braço de afinação se cala")
	assert_eq(p._joystick._thumb_offset, Vector2.ZERO, "a roda volta ao repouso")
	for entry in controls:
		InputModeSettings.set_mode(entry[0])
		p._apply_input_mode()
		await wait_frames(2)
		var control: Control = entry[1]
		_tap(entry[2].call())
		assert_signal_emit_count(control, "note_triggered", 1, "%s: um toque de verdade toca" % control.name)

# As listas são subjanelas e a engine escolhe o item mesmo com o toque cancelado.
func test_a_canceled_touch_does_not_pick_an_item_of_an_open_list():
	var p = _practice_on_top()
	await wait_frames(2)
	var option: OptionButton = p._hud._preset_opt
	option.select(0)
	var list := option.get_popup()
	var second_item := func() -> Vector2:
		return Vector2(list.position.x + 20, list.position.y + list.size.y * 1.5 / list.item_count)
	option.show_popup()
	await wait_seconds(0.5)  # a lista ignora soltar nos primeiros 400 ms
	watch_signals(SceneManager)
	_taken_touch(second_item.call())
	assert_eq(option.selected, 0, "o gesto não escolhe o item")
	assert_true(list.visible)
	_gesture()
	assert_false(list.visible, "o gesto fecha a lista, e só")
	assert_signal_not_emitted(SceneManager, "transition_started")
	assert_null(p._pause_modal, "nem pausa a prática")
	await wait_frames(2)
	option.show_popup()
	await wait_seconds(0.5)
	_tap(second_item.call())
	assert_eq(option.selected, 1, "um toque de verdade escolhe")
	if SceneManager._is_transitioning:
		await _finish_transition()  # se o gesto vazar, a troca de cena não suja os outros testes

## A Prática livre numa camada acima da interface do GUT: a barra dela tem as listas que
## sobraram (os menus não têm mais nenhuma).
func _practice_on_top() -> Node:
	LevelManager.is_sandbox = true
	var p = _screen(PlaygroundScene)
	p.get_node("UI").layer = 200
	return p

# --------------------------------------------------------------------------
# Voltar, voltar, voltar: retomar e pausar de novo antes de a contagem acabar
# --------------------------------------------------------------------------

const STATION := "ch3_porta_vagao"  # tem relógio
const PAST_THE_COUNTDOWN_SEC := 1.2  # a contagem de retomada leva 0,8 s

func _station() -> Node:
	LevelManager.is_sandbox = true
	var p = _screen(PlaygroundScene)
	p._begin_preset(STATION, 3)
	return p

func _to_the_players_turn(c) -> void:
	while c.phase == c.Phase.PREVIEW:
		c._advance()

func test_pausing_again_during_the_countdown_keeps_the_demonstration_stopped():
	var p = _station()
	var c = p._conductor
	_gesture()
	_gesture()  # retoma
	_gesture()  # e pausa de novo
	var note: int = c._preview_index
	await wait_seconds(PAST_THE_COUNTDOWN_SEC)
	assert_not_null(p._pause_modal)
	assert_true(c._timer.paused, "a contagem antiga não solta o jogo atrás da pausa")
	assert_eq(c._preview_index, note)
	_gesture()
	await wait_seconds(PAST_THE_COUNTDOWN_SEC)
	assert_false(c._timer.paused, "retomando até o fim, o jogo anda")

func test_pausing_again_during_the_countdown_keeps_the_clock_stopped():
	var p = _station()
	var c = p._conductor
	_to_the_players_turn(c)
	_gesture()
	_gesture()
	_gesture()
	var left: float = c.time_left_sec
	await wait_seconds(PAST_THE_COUNTDOWN_SEC)
	assert_eq(c.time_left_sec, left, "o relógio não corre atrás da pausa")

func test_pausing_on_time_up_holds_the_restart_until_the_player_comes_back():
	var p = _station()
	var c = p._conductor
	_to_the_players_turn(c)
	c.tick_clock(c.time_limit_sec() + 1.0)
	_gesture()
	await wait_seconds(p.TIME_UP_RESTART_SEC + 0.3)
	assert_eq(c.phase, c.Phase.DONE, "a cena não recomeça atrás da pausa")
	assert_false(p._goal_beacon.is_active, "nem o farol volta a tocar")
	_gesture()
	await wait_seconds(p.TIME_UP_RESTART_SEC + 0.3)
	assert_eq(c.phase, c.Phase.PREVIEW, "de volta ao jogo, a cena recomeça")

func test_restarting_from_that_pause_drops_the_held_restart():
	var p = _station()
	var c = p._conductor
	_to_the_players_turn(c)
	c.tick_clock(c.time_limit_sec() + 1.0)
	_gesture()
	p._pause_modal.restart_requested.emit()
	_to_the_players_turn(c)
	_gesture()
	_gesture()
	c.time_left_sec = 30.0
	await wait_seconds(p.TIME_UP_RESTART_SEC + 0.3)
	assert_eq(c.phase, c.Phase.CALL, "o recomeço antigo não volta depois")

# --------------------------------------------------------------------------
# Vitória, Diário e menu
# --------------------------------------------------------------------------

func test_on_the_victory_screen_it_keeps_the_progress_and_goes_to_the_diary():
	var p = _campaign()
	p._story_intro_modal._on_start_pressed()
	p._story_intro_modal.dialogue.skip()
	_play_scene(p)
	assert_not_null(p._victory_modal)
	watch_signals(SceneManager)
	_gesture()
	assert_signal_emit_count(SceneManager, "transition_started", 1)
	if get_signal_emit_count(SceneManager, "transition_started") == 1:
		assert_signal_emitted_with_parameters(SceneManager, "transition_started", [SceneManager.LEVEL_SELECT_SCENE])
	assert_null(p._pause_modal)
	assert_gt(SaveManager.get_level_stars(HOUSE), 0)
	await _finish_transition()

func test_on_the_main_menu_it_closes_the_panels_and_only_then_asks_to_leave():
	var menu = _screen(MainMenuScene)
	menu._on_settings_pressed()
	var settings = menu._sub_screen
	settings._colors_btn.pressed.emit()
	_gesture()
	assert_null(settings._sub_modal, "fecha as cores")
	assert_eq(menu._sub_screen, settings)
	_gesture()
	assert_null(menu._sub_screen, "fecha os ajustes")
	assert_null(menu.get("_exit_sheet"), "um gesto, um efeito")
	_gesture()
	assert_not_null(menu.get("_exit_sheet"), "na Capa: pergunta antes de sair")
	assert_eq(_quits, 0)

## A Capa numa camada acima da interface do GUT: o toque passa pelo caminho real.
func _cover_on_top() -> Node:
	var layer := CanvasLayer.new()
	layer.layer = 200
	add_child_autofree(layer)
	var menu = MainMenuScene.instantiate()
	layer.add_child(menu)
	return menu

func _sheet_texts(sheet: Node) -> Array:
	return sheet.find_children("*", "Control", true, false).filter(func(n: Node):
		return (n is Label or n is Button) and n.text != "" and n.is_visible_in_tree()
		).map(func(n): return n.text)

func test_on_the_settings_the_gesture_closes_the_reset_sheet_first():
	var menu = _screen(MainMenuScene)
	menu._on_settings_pressed()
	var settings = menu._sub_screen
	settings._reset_btn.pressed.emit()
	await wait_frames(2)
	assert_not_null(settings._sheet)
	_gesture()
	await wait_frames(2)
	assert_null(settings._sheet, "fecha a folha")
	assert_eq(menu._sub_screen, settings, "os Ajustes ficam")
	assert_null(menu._exit_sheet)

## Créditos -> Ajustes -> Capa, pelo gesto, pelo Esc e pelo B; um passo de cada vez.
func test_on_the_credits_each_way_back_closes_one_screen():
	for way in ["gesto", "esc", "b"]:
		var menu = _screen(MainMenuScene)
		menu._on_settings_pressed()
		var settings = menu._sub_screen
		settings._credits_btn.pressed.emit()
		await wait_frames(2)
		for step in 2:
			if way == "gesto":
				_gesture()
			else:
				var event: InputEvent
				if way == "b":
					event = InputEventJoypadButton.new()
					event.button_index = JOY_BUTTON_B
				else:
					event = InputEventAction.new()
					event.action = &"ui_cancel"
				event.pressed = true
				menu.get_viewport().push_input(event)
			await wait_frames(2)
			if step == 0:
				assert_eq(menu._sub_screen, settings, "%s: os Ajustes ficam" % way)
				assert_null(settings._sub_modal, "%s: saem os créditos" % way)
			else:
				assert_null(menu._sub_screen, "%s: saem os Ajustes" % way)
				assert_null(menu.get("_exit_sheet"))
		menu.free()

func test_the_credits_of_a_match_go_back_to_the_pause():
	var p = _screen(PlaygroundScene)
	p._hud._pause_btn.pressed.emit()
	var pause = p._pause_modal
	pause._settings_btn.pressed.emit()
	var settings = pause._sub_modal
	settings._credits_btn.pressed.emit()
	await wait_frames(2)
	assert_not_null(settings._sub_modal)
	_gesture()
	assert_null(settings._sub_modal, "fecha os créditos")
	assert_eq(pause._sub_modal, settings)
	_gesture()
	assert_null(pause._sub_modal, "fecha os Ajustes")
	assert_eq(p._pause_modal, pause)

## Esc e o B andam o mesmo passo do gesto, também com as cores abertas por cima.
func test_escape_on_the_colors_over_the_cover_closes_one_screen_at_a_time():
	for pad in [false, true]:
		var menu = _screen(MainMenuScene)
		menu._on_settings_pressed()
		var settings = menu._sub_screen
		settings._colors_btn.pressed.emit()
		await wait_frames(2)
		if pad:
			var event := InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_B
			event.pressed = true
			menu.get_viewport().push_input(event)
		else:
			var event := InputEventAction.new()
			event.action = &"ui_cancel"
			event.pressed = true
			menu.get_viewport().push_input(event)
		await wait_frames(2)
		assert_eq(menu._sub_screen, settings, "os Ajustes ficam")
		assert_null(settings._sub_modal, "saem as cores")
		menu.free()

func test_on_the_cover_it_asks_before_leaving():
	var menu = _cover_on_top()
	await wait_frames(3)
	_gesture()
	assert_eq(_quits, 0, "o Voltar não sai direto")
	var sheet = menu.get("_exit_sheet")
	assert_not_null(sheet, "abre a folha")
	if sheet == null:
		return
	assert_eq(_sheet_texts(sheet), ["Sair do jogo?", "Ficar", "Sair"])
	assert_true(menu._stay_btn.has_focus(), "o foco fica em Ficar")
	await wait_frames(2)
	assert_eq(menu._stay_btn.size, Vector2(624, 120))
	assert_eq(menu._quit_btn.size, Vector2(624, 96))
	assert_eq(menu._quit_btn.theme_type_variation, &"BotaoPerigo")

	_gesture()
	assert_null(menu.get("_exit_sheet"), "o segundo Voltar fecha a folha")
	assert_true(menu._play_btn.has_focus(), "o foco volta para onde estava")
	assert_eq(_quits, 0)

	_gesture()
	await wait_frames(3)
	_tap(menu._quit_btn.get_global_rect().get_center())
	assert_eq(_quits, 0, "o toque logo em seguida não sai do jogo")
	await wait_seconds(0.5)
	_tap(menu._quit_btn.get_global_rect().get_center())
	assert_eq(_quits, 1, "Sair sai")

func test_staying_closes_the_sheet():
	var menu = _cover_on_top()
	await wait_frames(3)
	_gesture()
	await wait_seconds(0.5)
	var stay = menu.get("_stay_btn")
	assert_not_null(stay)
	if stay == null:
		return
	_tap(stay.get_global_rect().get_center())
	assert_null(menu.get("_exit_sheet"))
	assert_eq(_quits, 0)

func _key(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		get_tree().root.push_input(key)

func _pad_b() -> void:
	for down in [true, false]:
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_B
		button.pressed = down
		get_tree().root.push_input(button)

func test_escape_and_the_b_button_ask_before_leaving_too():
	var menu = _cover_on_top()
	await wait_frames(3)
	for back: Callable in [func(): _key(KEY_ESCAPE), _pad_b]:
		back.call()
		assert_not_null(menu.get("_exit_sheet"), "pergunta")
		back.call()
		assert_null(menu.get("_exit_sheet"), "e fecha")
	menu._on_settings_pressed()
	_key(KEY_ESCAPE)
	assert_null(menu._sub_screen, "com os Ajustes abertos, fecha os Ajustes")
	assert_null(menu.get("_exit_sheet"))
	assert_eq(_quits, 0)

func test_an_open_list_closes_before_the_screen_under_it():
	var p = _practice_on_top()
	await wait_frames(2)
	p._hud._preset_opt.show_popup()
	var list: PopupMenu = p._hud._preset_opt.get_popup()
	assert_true(list.visible)
	watch_signals(SceneManager)
	_gesture()
	assert_false(list.visible)
	assert_signal_not_emitted(SceneManager, "transition_started")
	assert_null(p._pause_modal, "a partida segue")

func test_from_the_diary_to_the_menu_and_nothing_else_while_the_scene_changes():
	SceneManager.go_to_level_select()
	await wait_for_signal(SceneManager.transition_finished, 3.0)
	watch_signals(SceneManager)
	_gesture()
	_gesture()  # no mesmo quadro
	assert_signal_emit_count(SceneManager, "transition_started", 1)
	if not SceneManager._is_transitioning:
		get_tree().unload_current_scene()
		return
	assert_signal_emitted_with_parameters(SceneManager, "transition_started", [SceneManager.MAIN_MENU_SCENE])
	for frame in 300:
		var current := get_tree().current_scene
		if current != null and current.scene_file_path == SceneManager.MAIN_MENU_SCENE:
			break
		await get_tree().process_frame
	assert_true(SceneManager._is_transitioning, "o menu acabou de entrar")
	_gesture()
	assert_eq(_quits, 0, "o gesto durante a troca não fecha o app")
	await wait_for_signal(SceneManager.transition_finished, 3.0)
	_gesture()
	assert_eq(_quits, 0, "na Capa o Voltar pergunta antes de sair")
	assert_not_null(get_tree().current_scene.get("_exit_sheet"))
	get_tree().unload_current_scene()
