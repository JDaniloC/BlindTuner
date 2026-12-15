extends GutTest

# Ato III: tempo limitado. O relógio corre só na vez do jogador; zerou, a cena
# recomeça.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const ConductorScript := preload("res://scripts/Conductor.gd")
const STATION := "ch3_saguao_embarque"

func after_each():
	CueSettings.set_level(0)
	LevelManager.is_sandbox = true

func _conductor(limit: float) -> Node:
	var c = ConductorScript.new()
	add_child_autofree(c)
	var lvl := LevelData.new()
	lvl.notes = ["C4", "C4"]
	lvl.time_limit_sec = limit
	c.load_preset(lvl)
	c.start()
	return c

func _to_call(c: Node) -> void:
	while c.phase == c.Phase.PREVIEW:
		c._advance()

func test_clock_only_runs_while_the_player_answers():
	var c = _conductor(30.0)
	c.tick_clock(5.0)  # demonstração
	assert_eq(c.time_left_sec, 30.0)
	_to_call(c)
	c.tick_clock(5.0)
	assert_eq(c.time_left_sec, 25.0)

func test_clock_stops_while_paused():
	var c = _conductor(30.0)
	_to_call(c)
	c._timer.paused = true
	c.tick_clock(5.0)
	assert_eq(c.time_left_sec, 30.0)

func test_clock_runs_out_once_and_ends_the_run():
	var c = _conductor(30.0)
	_to_call(c)
	watch_signals(c)
	c.tick_clock(31.0)
	c.tick_clock(1.0)
	assert_signal_emit_count(c, "time_expired", 1)
	assert_eq(c.phase, c.Phase.DONE)
	assert_eq(c.time_left_sec, 0.0)
	assert_signal_not_emitted(c, "sequence_complete")

func test_level_without_a_limit_never_expires():
	var c = _conductor(0.0)
	_to_call(c)
	watch_signals(c)
	c.tick_clock(9999.0)
	assert_signal_not_emitted(c, "time_expired")
	assert_eq(c.phase, c.Phase.CALL)

func _station_limit() -> float:
	return LevelCatalog.by_id(STATION).time_limit_sec

func test_station_has_a_limit_and_shows_the_clock():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	assert_gt(_station_limit(), 0.0)
	p._begin_preset(STATION, 3)
	p._process(0.016)
	assert_true(p._clock_label.visible)
	assert_eq(p._clock_label.text, "1:10")

## A Pausa de uma cena com relógio diz o tempo que ficou parado, escrito e falado; no
## bilhete, antes de o relógio valer, não.
func test_the_pause_of_a_timed_scene_says_the_stopped_time():
	var level_before = LevelManager.current_level
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch3_rumo_estacao")
	var scene: String = LevelManager.get_current_level().numbered_title()
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	await wait_frames(2)

	p._on_pause_requested()
	await get_tree().process_frame
	assert_eq(p._pause_modal._subtitulo_lbl.text, scene)
	assert_false(AccessibleAnnouncer._last_announced_text.contains("Relógio"))
	p._on_resume_from_pause()

	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		p._story_intro_modal.dialogue.skip()
	_to_call(p._conductor)
	p._conductor.time_left_sec = 31.0
	p._on_pause_requested()
	await get_tree().process_frame
	assert_eq(p._pause_modal._subtitulo_lbl.text, "%s · parado em 0:31" % scene)
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Um instante de silêncio. Jogo pausado. Relógio parado em 31 segundos. Foco em Voltar a tocar.")
	LevelManager.current_level = level_before

func test_the_stopped_time_is_spoken_in_words():
	var pause = load("res://scripts/PauseModal.gd")
	assert_eq(pause.tempo_falado(1), "1 segundo")
	assert_eq(pause.tempo_falado(31), "31 segundos")
	assert_eq(pause.tempo_falado(60), "1 minuto")
	assert_eq(pause.tempo_falado(70), "1 minuto e 10 segundos")
	assert_eq(pause.tempo_falado(121), "2 minutos e 1 segundo")

func test_levels_without_a_limit_show_no_clock():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(STATION, 3)
	p._begin_preset("curto", 0)
	p._process(0.016)
	assert_false(p._clock_label.visible)

func test_running_out_of_time_restarts_the_scene():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(STATION, 3)
	_to_call(p._conductor)
	p._conductor.tick_clock(_station_limit() + 1.0)
	assert_eq(p._clock_label.text, "O trem partiu")
	assert_true(p._note_panel._timeup_lbl.visible, "perder o trem não é concluir a cena")
	assert_eq(p._note_panel._timeup_lbl.text, "Tempo esgotado")
	assert_false(p._note_panel._badge.visible)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Tempo esgotado")
	await get_tree().create_timer(p.TIME_UP_RESTART_SEC + 0.1).timeout
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
	assert_eq(p._note_panel._badge_label.text, "OUÇA")
	assert_false(p._note_panel._timeup_lbl.visible, "o aviso sai no recomeço")
	assert_eq(p._conductor.time_left_sec, _station_limit())

func test_restarting_by_hand_cancels_the_automatic_restart():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(STATION, 3)
	_to_call(p._conductor)
	p._conductor.tick_clock(_station_limit() + 1.0)
	p._on_restart_requested()
	_to_call(p._conductor)
	p._conductor._timer.paused = true  # congela o relógio real durante a espera
	p._conductor.time_left_sec = 12.0
	await get_tree().create_timer(p.TIME_UP_RESTART_SEC + 0.1).timeout
	assert_eq(p._conductor.phase, p._conductor.Phase.CALL)
	assert_eq(p._conductor.time_left_sec, 12.0)
