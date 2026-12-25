extends GutTest

const StoryIntroModalScript := preload("res://scripts/StoryIntroModal.gd")
const STORY_INTRO_MODAL_SCENE := preload("res://scenes/StoryIntroModal.tscn")
const LevelDataScript := preload("res://scripts/LevelData.gd")

var _modal: Control = null
var _effects_before: bool

func before_each():
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false  # a folha nasce no lugar
	_modal = STORY_INTRO_MODAL_SCENE.instantiate()
	add_child_autofree(_modal)

func after_each():
	CueSettings.vision_effects_enabled = _effects_before

func test_modal_instantiates_ui_elements():
	assert_not_null(_modal)
	assert_not_null(_modal._title_lbl, "Título deve existir")
	assert_not_null(_modal._story_lbl, "Texto de história deve existir")
	assert_not_null(_modal._beacon_lbl, "Label do farol sonoro deve existir")
	assert_not_null(_modal._start_btn, "Botão de início deve existir")

func test_setup_populates_data_from_level_data():
	var lvl = LevelDataScript.new()
	lvl.id = "test_lvl"
	lvl.chapter = 1
	lvl.level_number = 2
	lvl.title = "A Canção de Ninar"
	lvl.story_intro = "Caminho no escuro em direção à cama."
	lvl.beacon_hint = "Siga o som da caixinha de música."
	lvl.default_cue_level = 1
	lvl.default_input_mode = 0

	_modal.setup(lvl)

	assert_eq(_modal._title_lbl.text, "A Canção de Ninar")
	assert_eq(_modal._story_lbl.text, "“Caminho no escuro em direção à cama.”", "entre aspas")
	assert_eq(_modal._beacon_lbl.text, "Siga o som da caixinha de música.", "sem prefixo")
	assert_eq(_modal._chapter_tag_lbl.text, "CAPÍTULO 1 · MEMÓRIA 1.2")

## Os cadernos aparecem como S1.1 no Diário, na Pausa e na Vitória: o Bilhete não mostra nem
## diz o número interno do capítulo (101.1).
func test_a_notebook_scene_is_numbered_like_in_the_other_screens():
	var lvl = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	_modal.setup(lvl)
	assert_eq(_modal._chapter_tag_lbl.text, "MEMÓRIA S1.1")
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Memória S1.1: %s." % lvl.title)
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter >= 100):
		_modal.setup(level)
		var expected := "S%d.%d" % [level.chapter - 100, level.level_number]
		assert_eq(_modal._chapter_tag_lbl.text, "MEMÓRIA %s" % expected, level.id)
		assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Memória %s: " % expected)

## Em 720x1280 a linha de pistas, a última do cartão, aparece inteira sem rolar em todas as
## cenas.
func test_every_note_shows_its_cue_line_without_scrolling():
	for level in LevelCatalog.ALL:
		var screen := SubViewport.new()
		screen.size = Vector2i(720, 1280)
		add_child_autofree(screen)
		var modal = STORY_INTRO_MODAL_SCENE.instantiate()
		modal.setup(level)
		screen.add_child(modal)
		await wait_frames(3)
		assert_lte(modal._config_lbl.get_global_rect().end.y,
			_scroll_of(modal).get_global_rect().end.y, level.id)
		screen.queue_free()

## Uma cena qualquer, com a pista, o relógio e a peça pedidos.
func _level(cue := 0, clock := 0.0, song := "Canção de Ninar") -> Resource:
	var lvl = LevelDataScript.new()
	lvl.chapter = 3
	lvl.level_number = 1
	lvl.title = "Rumo à Estação"
	lvl.song_title = song
	lvl.composer = "G.F. Händel (1746)"
	lvl.story_intro = "O trem da orquestra sai às sete em ponto."
	lvl.beacon_hint = "Siga o apito distante dos trens."
	lvl.default_cue_level = cue
	lvl.time_limit_sec = clock
	return lvl

func test_the_cue_line_names_each_level_of_cues():
	var names := ["Tudo à vista", "Sem nomes", "Só cor", "Só som"]
	for cue in names.size():
		_modal.setup(_level(cue))
		assert_eq(_modal._config_lbl.text, names[cue])

func test_only_a_timed_scene_mentions_the_clock():
	_modal.setup(_level(3, 70.0))
	assert_eq(_modal._config_lbl.text, "Só som · o relógio de 1:10 corre só na sua vez")
	_modal.setup(_level(2, 85.0))
	assert_eq(_modal._config_lbl.text, "Só cor · o relógio de 1:25 corre só na sua vez")
	_modal.setup(_level(2))
	assert_eq(_modal._config_lbl.text, "Só cor")

func test_the_piece_never_breaks_inside_the_parentheses():
	_modal.setup(_level(0, 0.0, "See, the Conquering Hero Comes (Judas Macabeu)"))
	assert_eq(_modal._song_lbl.text, "See, the Conquering Hero Comes (Judas\u00a0Macabeu)")
	assert_eq(_modal._composer_lbl.text, "G.F. Händel (1746)")

func test_no_note_talks_about_modes_keys_or_the_beacon_prefix():
	for level in LevelCatalog.ALL:
		_modal.setup(level)
		var texts: Array = _modal.find_children("*", "Control", true, false).filter(
			func(n: Node): return n is Label or n is Button).map(func(n): return n.text)
		for text: String in texts:
			for gone in ["Modo", "Espaço", "Enter", "Farol Sonoro", "Pistas:"]:
				assert_false(text.contains(gone), "%s: \"%s\"" % [level.id, text])
		assert_eq(_modal._story_lbl.text, "“%s”" % level.story_intro, "o texto do dono, inteiro")
		assert_eq(_modal._title_lbl.text, level.title)

func test_the_note_is_read_aloud_in_order():
	_modal.setup(_level(3, 70.0))
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Memória 3.1: Rumo à Estação. Música: Canção de Ninar de G.F. Händel (1746). "
		+ "O trem da orquestra sai às sete em ponto. Siga o apito distante dos trens. "
		+ "Só som. Toque na tela para começar a ouvir.")

func test_escape_no_longer_starts_the_melody():
	watch_signals(_modal)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	_modal._unhandled_input(ev)
	assert_signal_not_emitted(_modal, "started")

func test_the_note_is_a_bottom_sheet_with_the_button_outside_the_scroll():
	var modal := _on_phone()
	await wait_frames(4)
	var sheet = modal.get("_folha")
	assert_not_null(sheet)
	if sheet == null:
		return
	assert_almost_eq(sheet.veu.color.a, 0.80, 0.001)
	assert_eq(sheet.vao, 12)
	assert_eq(sheet.painel.get_global_rect().end.y, 1280.0, "encostada embaixo")
	assert_eq(sheet.rodape.get_children(), [modal._start_btn], "o botão não rola")
	assert_eq(modal._start_btn.size, Vector2(624, 120))
	assert_eq(modal._start_btn.text, "Começar a ouvir")
	assert_eq(modal._start_btn.icone, &"play")
	assert_true(modal._start_btn.has_focus())

func test_the_note_fades_only_with_transition_effects():
	var still := _on_phone()
	CueSettings.vision_effects_enabled = true
	var fading := _on_phone()
	await wait_frames(4)
	CueSettings.vision_effects_enabled = false
	still._on_start_pressed()
	assert_eq(still.modulate.a, 0.0, "sem efeitos: some de uma vez")
	CueSettings.vision_effects_enabled = true
	fading._on_start_pressed()
	assert_eq(fading.modulate.a, 1.0, "com efeitos: esmaece aos poucos")
	await wait_seconds(0.4)
	assert_false(is_instance_valid(fading), "e sai")

func test_clicking_start_button_emits_started_signal():
	watch_signals(_modal)
	_modal._on_start_pressed()
	assert_signal_emitted(_modal, "started")

func test_key_press_ui_accept_triggers_start():
	watch_signals(_modal)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	_modal._unhandled_input(ev)
	assert_signal_emitted(_modal, "started")

# --------------------------------------------------------------------------
# "Toque em qualquer lugar", com o dedo de verdade sobre o bilhete
# --------------------------------------------------------------------------

## O bilhete como o celular o mostra, sem falas depois dele.
func _on_phone(story := "Caminho no escuro em direção à cama.") -> Control:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	var lvl = LevelDataScript.new()
	lvl.chapter = 1
	lvl.level_number = 2
	lvl.title = "A Canção de Ninar"
	lvl.song_title = "Canção de Ninar"
	lvl.composer = "Brahms"
	lvl.story_intro = story
	lvl.beacon_sound_id = "radio"
	var modal = STORY_INTRO_MODAL_SCENE.instantiate()
	modal.setup(lvl)
	screen.add_child(modal)
	watch_signals(modal)
	return modal

## Como se o bilhete já estivesse na tela há tempo bastante para aceitar um toque.
func _settle(modal: Control) -> void:
	modal._shown_at_ms -= 1000

func _long_story() -> String:
	return "Caminho no escuro em direção à cama, sem pressa. ".repeat(40)

func _finger(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	return event

func _moved(from: Vector2, step: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = from + step
	event.global_position = event.position
	event.relative = step
	return event

## Um dedo que encosta em `from`, desliza `motion` e levanta.
func _touch(modal: Control, from: Vector2, motion := Vector2.ZERO) -> void:
	var screen := modal.get_viewport()
	screen.push_input(_finger(from, true))
	if motion != Vector2.ZERO:
		for i in 4:
			screen.push_input(_moved(from + motion * i / 4.0, motion / 4.0))
	screen.push_input(_finger(from + motion, false))

func _scroll_of(modal: Control) -> ScrollContainer:
	return modal.find_children("*", "ScrollContainer", true, false)[0]

func test_a_tap_anywhere_on_the_note_starts_the_scene():
	var targets := ["_chapter_tag_lbl", "_title_lbl", "_song_lbl", "_composer_lbl",
		"_story_lbl", "_beacon_lbl", "_config_lbl"]
	var notes: Array = targets.map(func(_t): return _on_phone())
	await wait_frames(3)
	for i in targets.size():
		_settle(notes[i])
		var target: Control = notes[i].get(targets[i])
		_touch(notes[i], target.get_global_rect().get_center())
		assert_signal_emitted(notes[i], "started", "o toque sobre %s não começa" % targets[i])

func test_a_tap_on_the_veil_above_the_note_starts_the_scene():
	var modal := _on_phone()
	await wait_frames(3)
	_settle(modal)
	_touch(modal, Vector2(360, 60))
	assert_signal_emitted(modal, "started")

func test_the_tap_that_opened_the_note_does_not_start_it():
	var modal := _on_phone()
	await wait_frames(3)
	var at: Vector2 = modal._story_lbl.get_global_rect().get_center()
	_touch(modal, at)
	assert_signal_not_emitted(modal, "started", "toque repetido, logo que o bilhete abre")
	_settle(modal)
	_touch(modal, at)
	assert_signal_emitted(modal, "started")

func test_dragging_to_read_does_not_start_the_scene():
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)  # sem toque o ScrollContainer ignora o arrasto
	var long := _on_phone(_long_story())
	var short := _on_phone()
	await wait_frames(3)
	_settle(long)
	_settle(short)
	var scroll := _scroll_of(long)
	assert_gt(scroll.get_v_scroll_bar().max_value, scroll.size.y, "há o que rolar")
	_touch(long, scroll.get_global_rect().get_center(), Vector2(0, -200))
	assert_gt(scroll.scroll_vertical, 100, "o arrasto rola o bilhete")
	assert_signal_not_emitted(long, "started")
	# Num bilhete que cabe inteiro a rolagem não muda: conta o quanto o dedo andou.
	_touch(short, short._story_lbl.get_global_rect().get_center(), Vector2(0, -200))
	assert_signal_not_emitted(short, "started")
	Input.set_emulate_touch_from_mouse(emulating)

func test_a_tap_with_a_trembling_finger_still_starts():
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)
	var modal := _on_phone(_long_story())
	await wait_frames(3)
	_settle(modal)
	var scroll := _scroll_of(modal)
	_touch(modal, scroll.get_global_rect().get_center(), Vector2(5, -12))
	assert_eq(scroll.scroll_vertical, 0, "tocar não mexe o bilhete")
	assert_signal_emitted(modal, "started")
	Input.set_emulate_touch_from_mouse(emulating)

func test_the_tap_that_stops_the_gliding_note_does_not_start():
	var emulating := Input.is_emulating_touch_from_mouse()
	var max_fps := Engine.max_fps
	Engine.max_fps = 60  # ritmo de aparelho: sem tela a velocidade do dedo sai enorme
	Input.set_emulate_touch_from_mouse(true)
	var modal := _on_phone(_long_story().repeat(4))
	await wait_frames(3)
	_settle(modal)
	var scroll := _scroll_of(modal)
	var screen := modal.get_viewport()
	var at: Vector2 = scroll.get_global_rect().get_center()
	await get_tree().process_frame
	screen.push_input(_finger(at, true))
	for i in 4:
		screen.push_input(_moved(at, Vector2(0, -40)))
		at.y -= 40
		# A velocidade do dedo é medida nos quadros de desenho, não nos de física.
		await get_tree().process_frame
	screen.push_input(_finger(at, false))
	var released_at := scroll.scroll_vertical
	for frame in 4:
		await get_tree().process_frame
	assert_gt(scroll.scroll_vertical, released_at, "pré-condição: o bilhete segue no embalo")
	_touch(modal, at)
	assert_signal_not_emitted(modal, "started", "o toque só parou a rolagem")
	await wait_frames(3)
	_touch(modal, at)
	assert_signal_emitted(modal, "started", "parado, o toque começa")
	Input.set_emulate_touch_from_mouse(emulating)
	Engine.max_fps = max_fps
