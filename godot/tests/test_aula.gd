extends GutTest
## As aulas da infância (roteiro da roteirista): as falas intercaladas com os toques pedidos,
## no lugar da música. Sem tropeço e sem derrota: erra, ouve e tenta de novo.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Destaque := preload("res://scripts/DicaDestaque.gd")

const TEST_SAVE_PATH := "user://test_aula_save.json"
const PRIMEIRA := "hist_primeira_aula"
const DE_NOVO := "hist_de_novo"
const SAPO := "hist_sapo_passarinho"
const AULAS := [PRIMEIRA, DE_NOVO, SAPO]

var _level_before = null
var _narrador := false
var _efeitos := true
var _screen: SubViewport

func before_each():
	_level_before = LevelManager.current_level
	_narrador = AccessibleAnnouncer.tts_enabled
	_efeitos = CueSettings.vision_effects_enabled
	AccessibleAnnouncer.tts_enabled = false
	CueSettings.vision_effects_enabled = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	InputModeSettings.recusados.clear()
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)

func after_each():
	AccessibleAnnouncer.tts_enabled = _narrador
	CueSettings.vision_effects_enabled = _efeitos
	SceneManager._is_transitioning = false
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	AudioManager.set_instrument("piano")

## A fase aberta até depois do bilhete, com as esperas da aula encurtadas.
func _abrir(id: String) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(id)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	p._aula.chamado_seg = 0.05
	p._aula.elogio_seg = 0.05
	p._aula.passo_seg = 0.05
	p._story_intro_modal._on_start_pressed()
	if p._aviso_de_controle != null:
		p._aviso_de_controle.responder(false)
	return p

## Anda pela aula até ela pedir uma nota (ou acabar): dispensa falas e cenas do caminho.
func _ate_o_pedido(p) -> Dictionary:
	for i in 90:  # com o narrador ligado as esperas passam de 4 s
		if p._dialogue_modal != null:
			p._dialogue_modal.skip()
		elif not p._aula.ativa:
			return {}  # a cena de vitória, se houver, fica para o teste ver
		elif p._cutscene != null:
			_pular_a_cena(p)
		elif not p._aula.pedido().is_empty() and not p._aula.ouvindo:
			return p._aula.pedido()
		else:
			await wait_seconds(0.08)
	fail_test("a aula não chegou a um pedido")
	return {}

## Faz a aula toda acertando.
func _completar(p) -> void:
	for i in 40:
		var pedido: Dictionary = await _ate_o_pedido(p)
		if pedido.is_empty():
			return
		p._on_note_triggered(pedido.pede)

## Pular só vale depois de a cena rodar um instante.
func _pular_a_cena(p) -> void:
	p._cutscene.avancar(1.0)
	p._cutscene.pular()

func _destaque(p) -> Node:
	return p._joystick.find_child(Destaque.NOME, true, false)

func test_the_three_childhood_lessons_are_lessons_and_no_other_level_is():
	var aulas: Array = LevelCatalog.ALL.filter(func(l): return not l.aula.is_empty()) \
		.map(func(l): return l.id)
	assert_eq(aulas, AULAS)

## O mapa e a conta das estrelas saem das notas: são as pedidas, menos a de experimentar.
func test_the_notes_of_a_lesson_are_the_ones_it_asks_for():
	for id: String in AULAS:
		var lvl = LevelCatalog.by_id(id)
		var pedidas: Array = lvl.aula.filter(func(p): return p.has("pede") and not p.get("livre", false)) \
			.map(func(p): return p.pede)
		assert_eq(Array(lvl.notes), pedidas, id)

func test_the_lesson_takes_the_place_of_the_song():
	var p = _abrir(PRIMEIRA)
	assert_true(p._aula.ativa)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "a música não toca")
	assert_eq(p._aula.pedido().get("pede"), "D4")
	assert_true(p._note_panel._title_on, "o pedido fica na pílula")
	assert_string_contains(p._note_panel._title_name.text, "Toca um Ré")

func test_the_first_lesson_starts_in_black_and_white_and_gets_the_colors_with_the_stickers():
	var p = _abrir(PRIMEIRA)
	assert_false(p._joystick.shows_colors(), "antes dos adesivos, sem cor")
	assert_false(p._joystick.shows_names(), "e sem nome")
	p._on_note_triggered("G4")  # o primeiro pedido é só para experimentar
	await _ate_o_pedido(p)
	assert_true(p._joystick.shows_colors(), "depois dos adesivos, com cor")
	assert_true(p._joystick.shows_names())

func test_the_stickers_scene_plays_in_the_middle_of_the_lesson():
	var p = _abrir(PRIMEIRA)
	p._on_note_triggered("D4")
	var viu := false
	for i in 40:
		if p._cutscene != null:
			viu = true
			assert_false(p._joystick.shows_colors(), "as cores só chegam depois da cena")
			_pular_a_cena(p)
		elif p._dialogue_modal != null:
			p._dialogue_modal.skip()
		elif not p._aula.pedido().is_empty():
			break
		else:
			await wait_seconds(0.08)
	assert_true(viu)

func test_the_screenwriters_lines_are_said_in_order():
	var falas: Array = LevelCatalog.by_id(PRIMEIRA).aula.filter(func(p): return p.has("quem") and not p.has("pede")) \
		.map(func(p): return p.texto)
	assert_eq(falas[0], "Pai... elas são todas iguais. Qual é o Ré mesmo?")
	assert_eq(falas[1], "É verdade. Para quem está começando, parece tudo um mar branco e preto. Espere um pouco.")
	assert_eq(falas[3], "Parece um arco-íris, papai.")

func test_a_wrong_note_neither_trips_nor_advances_and_the_third_one_shows_the_key():
	var p = _abrir(PRIMEIRA)
	p._on_note_triggered("D4")
	await _ate_o_pedido(p)
	var casa: Vector2i = p._character.grid_position
	for i in 2:
		p._on_note_triggered("E4")
	assert_false(p._character.is_tripping())
	assert_eq(p._aula.pedido().get("pede"), "D4")
	assert_eq(p._character.grid_position, casa)
	assert_null(_destaque(p), "até o segundo erro, sem mostrar")
	p._on_note_triggered("E4")
	assert_not_null(_destaque(p), "no terceiro, a tecla se mostra")
	p._on_note_triggered("D4")
	assert_null(_destaque(p))
	assert_ne(p._character.grid_position, casa, "a nota certa anda")

func test_finishing_the_lesson_wins_the_level_with_three_stars():
	var p = _abrir(PRIMEIRA)
	await _completar(p)
	if p._cutscene != null:
		_pular_a_cena(p)
	assert_false(p._aula.ativa)
	assert_not_null(p._victory_modal)
	assert_eq(SaveManager.get_level_stars(PRIMEIRA), 3)
	assert_eq(p._character.grid_position, MapPresets.by_id(LevelCatalog.by_id(PRIMEIRA).map_id).goal_grid)

func test_a_mistake_costs_a_star_but_never_the_lesson():
	var p = _abrir(PRIMEIRA)
	p._on_note_triggered("D4")
	await _ate_o_pedido(p)
	for i in 6:
		p._on_note_triggered("E4")
	await _completar(p)
	assert_eq(SaveManager.get_level_stars(PRIMEIRA), 2)

func test_the_ear_lesson_waits_for_the_cello_to_finish():
	var p = _abrir(DE_NOVO)
	p._aula.chamado_seg = 0.4
	for i in 10:
		if p._dialogue_modal != null:
			p._dialogue_modal.skip()
		if p._aula.ouvindo:
			break
		await wait_seconds(0.05)
	assert_true(p._aula.ouvindo, "Arthur está tocando")
	assert_eq(AudioManager.get_instrument(), "piano", "o violoncelo é só o chamado")
	var pedida: String = p._aula.pedido().pede
	p._on_note_triggered(pedida)
	assert_eq(p._aula.pedido().get("pede"), pedida, "antes de ele terminar, não vale")
	await wait_seconds(0.5)
	assert_false(p._aula.ouvindo)
	p._replay_button.pressed.emit()
	assert_true(p._aula.ouvindo, "Ouvir de novo toca o chamado outra vez")

func test_the_ear_lesson_asks_three_low_notes_and_one_high():
	var pedidos: Array = LevelCatalog.by_id(DE_NOVO).aula.filter(func(p): return p.has("pede"))
	assert_eq(pedidos.map(func(p): return p.oitava), [3, 3, 3, 5])
	assert_true(pedidos.all(func(p): return p.get("ouvir") == "cello"))

func test_the_frog_lesson_ends_with_the_frog_and_then_the_scene():
	var p = _abrir(SAPO)
	await _completar(p)
	assert_not_null(p._cutscene, "os dois riem na cena seguinte")
	var falas: Array = LevelCatalog.by_id(SAPO).aula.filter(func(passo): return passo.has("quem") and not passo.has("pede"))
	assert_eq(falas.back().texto, "...Ronc.")

func test_restarting_a_lesson_starts_it_over_in_black_and_white():
	var p = _abrir(PRIMEIRA)
	p._on_note_triggered("D4")
	await _ate_o_pedido(p)
	p._on_restart_requested()
	await wait_seconds(0.1)
	assert_eq(p._aula.pedido().get("livre"), true)
	assert_false(p._joystick.shows_colors())

func test_a_lesson_has_no_confidence_meter_nor_help_bar():
	var p = _abrir(PRIMEIRA)
	assert_false(p._apoio.medidor.visible)
	assert_false(p._apoio.barra.visible)

## A fase sugere o Piano: o aviso vem antes de a aula começar, e o pedido espera a resposta.
func test_the_control_suggestion_comes_before_the_lesson():
	LevelManager.is_sandbox = false
	LevelManager.select_level(PRIMEIRA)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	p._story_intro_modal._on_start_pressed()
	assert_not_null(p._aviso_de_controle)
	assert_false(p._aula.ativa)
	await wait_seconds(0.6)
	p._aviso_de_controle.usar_btn.pressed.emit()
	assert_true(p._aula.ativa)
	assert_eq(p._aula.pedido().get("pede"), "D4")

# --- Achados da revisão --------------------------------------------------------------------------

## Na aula de ouvido a nota é a informação: com o narrador, ela só soa depois da fala.
func test_with_the_narrator_the_call_waits_for_the_voice():
	AccessibleAnnouncer.tts_enabled = true
	var p = _abrir(DE_NOVO)
	for i in 10:
		if p._dialogue_modal != null:
			p._dialogue_modal.skip()
	await wait_seconds(0.4)
	assert_true(p._aula.ouvindo, "a fala 'Escute...' ainda soa, e a nota depois dela")
	assert_false((await _ate_o_pedido(p)).is_empty())

## O passo seguinte não corta o elogio que o narrador está dizendo.
func test_with_the_narrator_the_praise_is_not_cut_off():
	AccessibleAnnouncer.tts_enabled = true
	var p = _abrir(DE_NOVO)
	var pedido: Dictionary = await _ate_o_pedido(p)
	p._on_note_triggered(pedido.pede)
	await wait_seconds(0.4)
	assert_true(p._aula.pedido().is_empty(), "o elogio ainda soa")
	assert_null(p._dialogue_modal)
	assert_false((await _ate_o_pedido(p)).is_empty())

## Nota de ação é gesto, como nas músicas, e não passo no lugar.
func test_an_action_note_is_a_gesture():
	var p = _abrir(PRIMEIRA)
	var pedido: Dictionary = await _ate_o_pedido(p)
	while pedido.pede != "A4":
		p._on_note_triggered(pedido.pede)
		pedido = await _ate_o_pedido(p)
	watch_signals(p._character)
	p._on_note_triggered("A4")
	assert_signal_emitted(p._character, "action_performed")

func test_pausing_over_a_line_of_the_lesson_keeps_the_beacon():
	var p = _abrir(PRIMEIRA)
	p._on_note_triggered("G4")
	await wait_seconds(0.2)
	assert_not_null(p._dialogue_modal, "a Helena pergunta")
	p._on_pause_requested()
	p._on_resume_from_pause()
	assert_true(p._goal_beacon.is_active)

func test_the_beacon_is_silent_during_the_scene_of_the_lesson():
	var p = _abrir(PRIMEIRA)
	for i in 40:
		if p._cutscene != null:
			break
		if p._dialogue_modal != null:
			p._dialogue_modal.skip()
		elif not p._aula.pedido().is_empty():
			p._on_note_triggered(p._aula.pedido().pede)
		await wait_seconds(0.08)
	assert_not_null(p._cutscene)
	assert_false(p._goal_beacon.is_active)
	p._on_pause_requested()
	p._on_resume_from_pause()
	assert_false(p._goal_beacon.is_active, "a volta da pausa não o religa por cima da cena")
	_pular_a_cena(p)
	assert_true(p._goal_beacon.is_active)
