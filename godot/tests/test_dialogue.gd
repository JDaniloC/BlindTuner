extends GutTest

# Falas antes e depois de cada cena. O texto mora em scripts/Roteiro.gd; aqui se testa
# o comportamento com falas de mentira, para o roteiro mudar sem quebrar nada.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const DialogueScene := preload("res://scenes/DialogueModal.tscn")

const TEST_SAVE_PATH := "user://test_dialogue_save.json"
const LINES := [
	{ "quem": "Arthur", "texto": "Primeira." },
	{ "quem": "Helena", "texto": "Segunda." },
]
const HOUSE := "ch1_tempo_partitura"
const STATION := "ch3_porta_vagao"  # tem relógio

var _level_before = null
var _originals := {}
var _screen: SubViewport

func before_each():
	_level_before = LevelManager.current_level
	LevelManager.is_sandbox = true
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	for id in [HOUSE, STATION]:
		var lvl = LevelCatalog.by_id(id)
		_originals[id] = [lvl.get("dialogue_before"), lvl.get("dialogue_after")]
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)

func after_each():
	for id in _originals:
		var lvl = LevelCatalog.by_id(id)
		lvl.set("dialogue_before", _originals[id][0])
		lvl.set("dialogue_after", _originals[id][1])
	SceneManager._is_transitioning = false
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## A cena como o jogador a recebe, com as falas trocadas pelas do teste.
func _campaign(id: String, before: Array = [], after: Array = []) -> Node:
	var lvl = LevelCatalog.by_id(id)
	lvl.dialogue_before = before.duplicate(true)
	lvl.dialogue_after = after.duplicate(true)
	LevelManager.is_sandbox = false
	LevelManager.select_level(id)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	return p

## Fecha o bilhete de abertura, como o jogador.
func _close_card(p) -> void:
	p._story_intro_modal._on_start_pressed()

## Ouve a prévia, responde certo e assiste à repetição até o fim.
func _play_scene(p) -> void:
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for note in c._preset.notes:
		p._on_note_triggered(note)
	while c.phase == c.Phase.REPLAY:
		c._advance()

func _tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_screen.push_input(event)

func _action(name: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event

## Uma tecla apertada e solta, como o teclado e o controle a mandam.
func _key(name: String) -> void:
	for pressed in [true, false]:
		var event := _action(name)
		event.pressed = pressed
		_screen.push_input(event)

## Como se a fala já estivesse na tela há tempo bastante para aceitar um toque.
func _settle(dialogue) -> void:
	dialogue.completar()
	dialogue._shown_at_ms -= 1000

# --------------------------------------------------------------------------
# Antes da cena
# --------------------------------------------------------------------------

func test_the_card_is_followed_by_the_lines_and_only_then_the_scene_starts():
	var p = _campaign(HOUSE, LINES)
	var card = p._story_intro_modal
	var c = p._conductor
	watch_signals(card)
	_close_card(p)
	assert_signal_not_emitted(card, "started")
	assert_eq(c.phase, c.Phase.IDLE, "a melodia espera as falas")
	var d = card.dialogue
	assert_not_null(d, "depois do bilhete vêm as falas")
	if d == null:
		return
	assert_eq(d._speaker_lbl.text, "Arthur")
	assert_eq(d._text_lbl.text, "Primeira.")
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Arthur: Primeira.")
	assert_lt(p._goal_beacon._player.volume_db, 0.0, "o farol baixa enquanto se fala")
	d.advance()
	assert_eq(d._speaker_lbl.text, "Helena")
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Helena: Segunda.")
	assert_eq(c.phase, c.Phase.IDLE)
	d.advance()
	assert_signal_emit_count(card, "started", 1)
	assert_eq(c.phase, c.Phase.PREVIEW)
	assert_null(p._story_intro_modal)

func test_skipping_goes_straight_to_the_scene_only_once():
	var p = _campaign(HOUSE, LINES)
	var card = p._story_intro_modal
	watch_signals(card)
	_close_card(p)
	var d = card.dialogue
	d.skip()
	d.skip()
	d.advance()
	assert_signal_emit_count(card, "started", 1)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_a_scene_without_lines_starts_when_the_card_closes():
	var p = _campaign(HOUSE)
	_close_card(p)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
	assert_null(p._story_intro_modal)

func test_a_quick_double_tap_does_not_eat_a_line():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	await wait_frames(2)
	var on_the_text: Vector2 = d._text_lbl.get_global_rect().get_center()
	d._shown_at_ms = Time.get_ticks_msec()
	_tap(on_the_text)
	assert_eq(d._index, 0, "o toque que fechou o bilhete não leva a primeira fala")
	_settle(d)
	_tap(on_the_text)
	_tap(on_the_text)
	assert_eq(d._index, 1, "um toque, uma fala")

## A guarda contra o toque repetido vale igual nas falas de antes: o bilhete, que as
## segura, não pode sair antes delas.
func test_a_double_tap_on_the_last_line_before_the_scene_does_not_reach_the_controls():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	await wait_frames(2)
	var up_arrow: Vector2 = p._joystick.get_global_rect().get_center() + Vector2(0, -90)
	watch_signals(p._joystick)
	p._story_intro_modal.dialogue.skip()
	await wait_seconds(0.3)  # já sumiu de vista (0,22 s), ainda dentro da guarda (0,45 s)
	_tap(up_arrow)
	assert_signal_not_emitted(p._joystick, "note_triggered")
	await wait_seconds(0.4)
	_tap(up_arrow)
	assert_signal_emitted(p._joystick, "note_triggered", "passado o toque duplo, a roda responde")

## O botão em foco age ao soltar; a fala não pode andar também no aperto.
func test_holding_enter_passes_one_line_only():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	await wait_frames(2)
	_settle(d)
	_screen.push_input(_action("ui_accept"))  # aperta e segura
	_settle(d)  # o tempo passa com a tecla presa
	var solta := _action("ui_accept")
	solta.pressed = false
	_screen.push_input(solta)
	assert_eq(d._index, 1, "uma tecla, uma fala")
	assert_false(d._closing)

func test_tapping_outside_the_panel_also_advances():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	await wait_frames(2)
	_settle(d)
	_tap(Vector2(360, 120))
	assert_eq(d._index, 1)

# --------------------------------------------------------------------------
# Tela
# --------------------------------------------------------------------------

func test_big_buttons_and_the_longest_line_fit_the_phone():
	var longest := "Eu fui chamada para tocar fora do país, pai. Não preciso da sua batuta. " \
			+ "E, se um dia o senhor quiser me ouvir de verdade, vai ter de aprender a esperar."
	var d = DialogueScene.instantiate()
	d.setup([{ "quem": "Seu Alberto", "texto": longest }])
	_screen.add_child(d)
	await wait_frames(2)
	var view := _screen.get_visible_rect()
	assert_eq(d._count_lbl.text, "", "uma fala só não precisa de contador")
	for button: Button in [d._next_btn, d._skip_btn, d._pause_btn]:
		var area := button.get_global_rect()
		assert_gte(area.size.y, 88.0, "%s: baixo demais para o dedo" % button.text)
		assert_true(view.encloses(area), "%s: fora da tela" % button.text)
	assert_true(view.encloses(d._panel.get_global_rect()), "painel fora da tela")
	assert_gte(d._text_lbl.get_theme_font_size("font_size"), 32)
	assert_eq(d._text_lbl.get_visible_line_count(), d._text_lbl.get_line_count(), "texto cortado")

# --------------------------------------------------------------------------
# Depois da cena
# --------------------------------------------------------------------------

func test_lines_after_come_before_the_victory_screen_with_progress_already_saved():
	var p = _campaign(STATION, [], LINES)
	_close_card(p)
	_play_scene(p)
	var c = p._conductor
	assert_eq(c.phase, c.Phase.DONE)
	assert_null(p._victory_modal, "a vitória espera as falas")
	assert_not_null(p._dialogue_modal)
	if p._dialogue_modal == null:
		return
	assert_gt(SaveManager.get_level_stars(STATION), 0, "a cena concluída já está gravada")
	assert_false(p._hud._stats_panel.visible, "nada concorre com a fala")
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Arthur: Primeira.")
	var left: float = c.time_left_sec
	c.tick_clock(30.0)
	assert_eq(c.time_left_sec, left, "o relógio não corre nas falas")
	p._dialogue_modal.advance()
	p._dialogue_modal.advance()
	assert_null(p._dialogue_modal)
	assert_not_null(p._victory_modal)
	assert_false(p._hud._stats_panel.visible, "a Vitória é a tela inteira: nada atrás dela")

## "Tocar de novo" volta ao bilhete da cena, em vez de recomeçar no lugar.
func test_play_again_after_the_victory_asks_for_the_scene_card():
	var p = _campaign(HOUSE)
	_close_card(p)
	_play_scene(p)
	assert_not_null(p._victory_modal)
	assert_false(p._hud._stats_panel.visible)
	LevelManager.current_level = LevelCatalog.by_id(STATION)
	SceneManager._is_transitioning = true  # sem trocar de cena no teste
	p._victory_modal._retry_btn.pressed.emit()
	assert_eq(LevelManager.get_current_level().id, HOUSE, "pede a mesma cena, que abre no bilhete")
	assert_eq(p._conductor.phase, p._conductor.Phase.DONE, "não recomeça no lugar")

func test_the_clock_waits_while_the_station_speaks():
	var p = _campaign(STATION, LINES)
	_close_card(p)
	var c = p._conductor
	c.tick_clock(30.0)
	assert_eq(c.time_left_sec, c.time_limit_sec())
	p._story_intro_modal.dialogue.skip()
	assert_eq(c.phase, c.Phase.PREVIEW)
	assert_eq(c.time_left_sec, c.time_limit_sec())

func test_a_double_tap_on_the_last_line_does_not_press_the_victory_buttons():
	var p = _campaign(HOUSE, [], LINES)
	_close_card(p)
	_play_scene(p)
	SceneManager._is_transitioning = true  # "Seguir" não troca de cena no teste
	var d = p._dialogue_modal
	d.advance()
	await wait_frames(2)
	_settle(d)
	_tap(d._text_lbl.get_global_rect().get_center())
	var victory = p._victory_modal
	assert_not_null(victory)
	if victory == null:
		return
	await wait_frames(2)  # o botão de seguir fica fora da rolagem: já está à vista
	watch_signals(victory)
	var next_at: Vector2 = victory._next_btn.get_global_rect().get_center()
	_tap(next_at)
	assert_signal_not_emitted(victory, "next_level_requested")
	await wait_seconds(0.8)
	_tap(next_at)
	assert_signal_emitted(victory, "next_level_requested", "passado o toque duplo, o botão responde")

# --------------------------------------------------------------------------
# Pausa, recomeço e saída
# --------------------------------------------------------------------------

func test_pause_during_the_lines_freezes_them_and_resume_repeats_the_line():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	d.advance()
	_screen.push_input(_action("ui_cancel"))
	assert_not_null(p._pause_modal, "Esc pausa, em vez de pular a fala")
	if p._pause_modal == null:
		return
	_settle(d)
	_key("ui_accept")
	d._unhandled_input(_action("ui_accept"))
	assert_eq(d._index, 1, "pausado, nada anda")
	assert_not_null(p._story_intro_modal)
	AccessibleAnnouncer._last_announced_text = ""
	p._pause_modal.resume_requested.emit()
	assert_null(p._pause_modal)
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Helena: Segunda.")
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	assert_false(p._conductor._timer.paused)
	_settle(d)
	_key("ui_accept")
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_the_second_tap_of_a_double_tap_on_resume_does_not_eat_a_line():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	_screen.push_input(_action("ui_cancel"))
	assert_not_null(p._pause_modal)
	if p._pause_modal == null:
		return
	_settle(d)  # a fala já estava na tela havia tempo quando o jogador pausou
	p._pause_modal.resume_requested.emit()
	_key("ui_accept")
	assert_eq(d._index, 0, "voltar da pausa rearma a guarda de toque duplo")

func test_the_pause_button_of_the_lines_and_restart_go_back_to_the_first_line():
	var p = _campaign(HOUSE, LINES)
	_close_card(p)
	var d = p._story_intro_modal.dialogue
	d.advance()
	d._pause_btn.pressed.emit()
	assert_not_null(p._pause_modal, "a HUD fica coberta: a pausa vem da fala")
	if p._pause_modal == null:
		return
	p._pause_modal.restart_requested.emit()
	assert_null(p._pause_modal)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "a cena ainda não começou")
	assert_eq(d._index, 0)
	assert_false(d.paused)

## P (ou Start do controle) abre a pausa com o bilhete ainda na tela.
func test_restart_with_the_card_on_screen_does_not_play_the_melody_behind_it():
	var p = _campaign(HOUSE, LINES)
	var card = p._story_intro_modal
	_screen.push_input(_action("pause"))
	assert_not_null(p._pause_modal)
	if p._pause_modal == null:
		return
	p._pause_modal.restart_requested.emit()
	assert_null(p._pause_modal)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "a cena ainda não começou")
	assert_eq(p._story_intro_modal, card, "o bilhete continua lá")
	assert_null(card.dialogue)
	_close_card(p)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "e as falas vêm normalmente")
	assert_not_null(card.dialogue)

func test_pause_after_the_scene_says_it_is_saved_and_keeps_the_beacon_quiet():
	var p = _campaign(STATION, [], LINES)
	_close_card(p)
	_play_scene(p)
	p._dialogue_modal._pause_btn.pressed.emit()
	assert_not_null(p._pause_modal)
	if p._pause_modal == null:
		return
	p._pause_modal._on_menu_pressed()
	var warning: Label = p._pause_modal._confirm_dialog.find_children("*", "Label", true, false)[0]
	assert_string_contains(warning.text, "guardada")
	assert_false(warning.text.contains("desfeitos"), warning.text)
	p._pause_modal.resume_requested.emit()
	assert_false(p._goal_beacon.is_active, "o farol já tinha se calado no fim da cena")
	assert_not_null(p._dialogue_modal)

func test_pause_in_the_middle_of_the_scene_still_warns_about_the_attempt():
	var p = _campaign(HOUSE)
	_close_card(p)
	p._on_pause_requested()
	p._pause_modal._on_menu_pressed()
	var warning: Label = p._pause_modal._confirm_dialog.find_children("*", "Label", true, false)[0]
	assert_string_contains(warning.text, "desfeitos")

func test_restart_after_the_scene_drops_the_lines_and_plays_again():
	var p = _campaign(STATION, [], LINES)
	_close_card(p)
	_play_scene(p)
	p._dialogue_modal._pause_btn.pressed.emit()
	p._pause_modal.restart_requested.emit()
	assert_null(p._dialogue_modal)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
	await wait_seconds(0.6)
	assert_null(p._victory_modal)
	assert_eq(p.get_node("UI").find_children("DialogueModal*", "", false, false), [])

func test_leaving_during_the_lines_keeps_the_finished_scene():
	var p = _campaign(HOUSE, [], LINES)
	_close_card(p)
	_play_scene(p)
	SceneManager._is_transitioning = true
	p._dialogue_modal._pause_btn.pressed.emit()
	p._pause_modal.level_select_requested.emit()
	assert_null(p._pause_modal)
	assert_gt(SaveManager.get_level_stars(HOUSE), 0)
	assert_null(p._victory_modal)

func test_free_play_never_stops_for_lines():
	var lvl = LevelCatalog.by_id(HOUSE)
	lvl.dialogue_before = LINES.duplicate(true)
	lvl.dialogue_after = LINES.duplicate(true)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	p._begin_preset(HOUSE, 0)
	_play_scene(p)
	assert_null(p._dialogue_modal)
	assert_null(p._story_intro_modal)
	assert_true(p._hud._stats_panel.visible)
