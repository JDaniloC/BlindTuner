extends GutTest
## As cenas animadas entre fases: ilustração, luz que fecha e melodia, passo a passo.
## O piloto é "A luz desce" (T01-020, o exame): docs/campanha/backlog-assets.md.

const Cena := preload("res://scripts/Cena.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_cena_save.json"
const EXAME := "hist_o_exame"
const CASA := "ch1_tempo_partitura"  # fase sem cena

var _level_before = null
var _falas_originais := {}
var _efeitos := true
var _narrador := false
var _screen: SubViewport

func before_each():
	_level_before = LevelManager.current_level
	_efeitos = CueSettings.vision_effects_enabled
	_narrador = AccessibleAnnouncer.tts_enabled
	AccessibleAnnouncer.tts_enabled = false
	CueSettings.vision_effects_enabled = true
	LevelManager.is_sandbox = true
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	for id in [EXAME, CASA]:
		var lvl = LevelCatalog.by_id(id)
		_falas_originais[id] = [lvl.dialogue_before, lvl.dialogue_after]
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)

func after_each():
	for id in _falas_originais:
		var lvl = LevelCatalog.by_id(id)
		lvl.dialogue_before = _falas_originais[id][0]
		lvl.dialogue_after = _falas_originais[id][1]
	CueSettings.vision_effects_enabled = _efeitos
	AccessibleAnnouncer.tts_enabled = _narrador
	SceneManager._is_transitioning = false
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## A cena sozinha numa tela de celular, sem rodar o relógio dela por conta própria.
func _cena() -> Cena:
	var cena := Cena.new()
	cena.setup("luz_desce")
	_screen.add_child(cena)
	cena.set_process(false)
	return cena

func _toque(cena: Cena) -> void:
	for apertado in [true, false]:
		var evento := InputEventMouseButton.new()
		evento.button_index = MOUSE_BUTTON_LEFT
		evento.pressed = apertado
		cena._gui_input(evento)

## Sem as falas, para a partida começar no "começar" do bilhete.
func _partida(id: String) -> Node:
	var lvl = LevelCatalog.by_id(id)
	lvl.dialogue_before = []
	lvl.dialogue_after = []
	LevelManager.is_sandbox = false
	LevelManager.select_level(id)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	return p

## Ouve a prévia, responde certo e assiste à repetição até o fim.
func _vencer(p) -> void:
	p._story_intro_modal._on_start_pressed()
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for note in c._preset.notes:
		p._on_note_triggered(note)
	while c.phase == c.Phase.REPLAY:
		c._advance()

# --------------------------------------------------------------------------
# Os dados
# --------------------------------------------------------------------------

func test_the_exam_asks_for_its_scene_and_every_scene_asked_for_exists():
	assert_eq(LevelCatalog.by_id(EXAME).cutscene, "luz_desce")
	assert_eq(LevelCatalog.by_id(CASA).cutscene, "")
	for lvl in LevelCatalog.ALL:
		if lvl.cutscene != "":
			assert_true(Cena.existe(lvl.cutscene), "%s pede a cena %s" % [lvl.id, lvl.cutscene])
	for id in Cena.CENAS:
		for chave in ["imagem", "falando"]:
			var arte := load(Cena.CENAS[id][chave]) as Texture2D
			assert_not_null(arte, "%s: %s" % [id, chave])
			if arte != null:
				assert_eq(arte.get_size(), Vector2(180, 320), "%s: %s" % [id, chave])

func test_the_two_drawings_differ_only_around_the_mouth():
	var fechada := (load(Cena.CENAS["luz_desce"]["imagem"]) as Texture2D).get_image()
	var aberta := (load(Cena.CENAS["luz_desce"]["falando"]) as Texture2D).get_image()
	var foco: Vector2 = Cena.CENAS["luz_desce"]["foco"]
	var boca := Vector2(foco.x * 180.0, foco.y * 320.0)
	var mudou := 0
	var longe := 0
	for y in 320:
		for x in 180:
			if fechada.get_pixel(x, y) != aberta.get_pixel(x, y):
				mudou += 1
				if Vector2(x + 0.5, y + 0.5).distance_to(boca) > 28.0:
					longe += 1
	assert_gt(mudou, 20, "a boca abre")
	assert_eq(longe, 0, "o resto da cena não treme")

func test_the_song_of_the_scene_is_the_song_of_the_level():
	var lvl = LevelCatalog.by_id(EXAME)
	var da_cena: Array = []
	for evento in _cena().eventos_entre(-1.0, 99.0):
		if evento.tipo == "nota":
			da_cena.append([evento.nota, evento.oitava])
	var da_fase: Array = []
	for i in lvl.notes.size():
		da_fase.append([lvl.notes[i], lvl.note_octaves[i]])
	assert_eq(da_cena, da_fase)

# --------------------------------------------------------------------------
# A linha do tempo
# --------------------------------------------------------------------------

func test_it_lasts_the_eight_seconds_of_the_plan():
	assert_almost_eq(_cena().duracao(), 8.0, 0.001)

func test_the_light_closes_step_by_step_while_the_camera_comes_closer():
	var cena := _cena()
	assert_eq(cena.estado(0.5).forca, 0.0, "o consultório inteiro, aceso")
	var bordas := cena.estado(3.8)
	var boca := cena.estado(5.8)
	assert_gt(bordas.forca, 0.9, "as bordas apagam")
	assert_lt(boca.fora, bordas.fora, "sobra só a boca")
	assert_lte(cena.estado(7.9).fora, 0.0, "tudo escuro")
	assert_lt(cena.estado(0.5).zoom, cena.estado(3.8).zoom)
	assert_lt(cena.estado(3.8).zoom, cena.estado(5.8).zoom)
	assert_lt(cena.estado(2.1).fora, cena.estado(1.9).fora, "a luz começa a fechar")
	assert_gt(cena.estado(2.1).fora, bordas.fora, "e fecha aos poucos, não de uma vez")

func test_each_step_shows_its_line_of_the_song():
	var cena := _cena()
	assert_eq(cena.estado(1.0).legenda, "Vê a luz?")
	assert_eq(cena.estado(3.0).legenda, "Não volta.")
	assert_eq(cena.estado(5.0).legenda, "Vai sumir.")
	assert_eq(cena.estado(7.0).legenda, "")

func test_the_mouth_moves_only_while_a_note_sounds():
	var cena := _cena()
	assert_true(cena.estado(0.1).boca_aberta)
	assert_false(cena.estado(0.45).boca_aberta, "fecha entre uma nota e outra")
	assert_true(cena.estado(0.6).boca_aberta)
	assert_false(cena.estado(6.5).boca_aberta, "no silêncio")

func test_without_visual_effects_there_is_no_zoom_and_no_gradual_change():
	CueSettings.vision_effects_enabled = false
	var cena := _cena()
	for t in [0.5, 3.0, 5.0, 7.0]:
		assert_eq(cena.estado(t).zoom, 1.0, "t=%s" % t)
	var comeco := cena.estado(2.01)
	var fim := cena.estado(3.99)
	assert_eq(comeco.fora, fim.fora, "a luz muda de uma vez")
	assert_eq(comeco.forca, fim.forca)

func test_every_event_happens_exactly_once_however_the_time_is_cut():
	var cena := _cena()
	var tudo := cena.eventos_entre(-1.0, 99.0)
	var aos_poucos: Array = []
	var t := -1.0
	while t < 9.0:
		aos_poucos.append_array(cena.eventos_entre(t, t + 0.07))
		t += 0.07
	assert_eq(aos_poucos, tudo)
	var tipos := tudo.map(func(e): return e.tipo)
	assert_eq(tipos.count("legenda"), 3)
	assert_eq(tipos.count("nota"), 9)
	assert_eq(tipos.count("papel"), 1)

func test_it_plays_narrates_and_finishes_once():
	var cena := _cena()
	watch_signals(cena)
	cena.avancar(0.05)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Vê a luz?")
	cena.avancar(2.0)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Não volta.")
	assert_signal_not_emitted(cena, "finished")
	cena.avancar(6.0)
	cena.avancar(6.0)
	assert_signal_emit_count(cena, "finished", 1)

func test_a_tap_skips_only_after_the_guard():
	var cena := _cena()
	watch_signals(cena)
	_toque(cena)
	assert_signal_not_emitted(cena, "finished", "o toque da última nota não leva a cena")
	cena.avancar(0.7)
	_toque(cena)
	assert_signal_emit_count(cena, "finished", 1)

func test_a_release_without_its_press_does_not_skip():
	var cena := _cena()
	watch_signals(cena)
	cena.avancar(0.7)
	var solta := InputEventMouseButton.new()
	solta.button_index = MOUSE_BUTTON_LEFT
	solta.pressed = false
	cena._gui_input(solta)
	assert_signal_not_emitted(cena, "finished")

## O gesto de voltar e a barra de notificações cancelam o toque: a cena não pode sumir por isso.
func test_a_touch_cancelled_by_the_system_does_not_skip():
	var cena := _cena()
	watch_signals(cena)
	cena.avancar(0.7)
	for apertado in [true, false]:
		var evento := InputEventMouseButton.new()
		evento.button_index = MOUSE_BUTTON_LEFT
		evento.pressed = apertado
		evento.canceled = not apertado
		cena._gui_input(evento)
	assert_signal_not_emitted(cena, "finished")

func test_the_scene_is_heard_and_the_mouth_reaches_the_screen():
	var cena := _cena()
	await wait_frames(2)
	var tinta := cena._arte.material as ShaderMaterial
	AudioManager._stop_current()
	cena.avancar(0.05)
	assert_not_null(AudioManager._current_player, "a melodia toca")
	assert_same(tinta.get_shader_parameter("arte"), cena._aberta)
	cena.avancar(0.40)
	assert_same(tinta.get_shader_parameter("arte"), cena._fechada)
	cena.avancar(5.6)
	assert_not_null(cena._papel)
	assert_same(cena._papel.stream, AudioManager._paper_fold_stream, "o laudo se ouve")

func test_with_the_narrator_on_the_voice_comes_before_the_notes():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _cena()
	var ultima_fala := -99.0
	var falas := 0
	var primeira_nota := {}
	for evento in cena.eventos_entre(-1.0, 99.0):
		if evento.tipo == "legenda":
			ultima_fala = evento.t
			falas += 1
		elif evento.tipo == "nota" and not primeira_nota.has(falas):
			primeira_nota[falas] = evento.t - ultima_fala
	assert_gte(primeira_nota[1], 2.4, "a primeira fala também diz como pular")
	assert_gte(primeira_nota[2], 1.0)
	assert_gte(primeira_nota[3], 1.0)
	assert_gt(cena.duracao(), 8.0)
	cena.avancar(0.05)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Toque na tela para pular. Vê a luz?")
	assert_false(cena.estado(0.5).boca_aberta, "a boca espera a nota")

func test_the_narrator_does_not_change_the_scene_for_the_next_one():
	AccessibleAnnouncer.tts_enabled = true
	_cena()
	AccessibleAnnouncer.tts_enabled = false
	assert_almost_eq(_cena().duracao(), 8.0, 0.001)

func test_the_skip_button_says_its_name_when_it_gets_the_focus():
	var cena := _cena()
	cena._pular_btn.release_focus()
	cena._pular_btn.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Pular. Botão.")

func test_coming_back_from_the_pause_repeats_the_line_and_holds_the_paper():
	var cena := _cena()
	cena.avancar(2.1)
	AccessibleAnnouncer._last_announced_text = ""
	cena.paused = true
	assert_eq(AccessibleAnnouncer._last_announced_text, "", "pausar não fala")
	cena.paused = false
	assert_eq(AccessibleAnnouncer._last_announced_text, "Não volta.")
	cena.avancar(4.0)
	cena.paused = true
	assert_true(cena._papel.stream_paused, "o papel não toca por baixo da pausa")
	cena.paused = false
	assert_false(cena._papel.stream_paused)

## Recomeçar pela pausa leva a cena com o papel parado no meio: o tocador não pode ficar para sempre.
func test_a_scene_dropped_while_paused_takes_the_paper_sound_with_it():
	var cena := _cena()
	cena.avancar(6.1)
	var papel: AudioStreamPlayer = cena._papel
	cena.paused = true
	cena.get_parent().remove_child(cena)
	assert_true(papel.is_queued_for_deletion())
	cena.free()

func test_the_skip_button_is_big_enough_and_skips():
	var cena := _cena()
	watch_signals(cena)
	await wait_frames(2)
	assert_gte(cena._pular_btn.get_global_rect().size.y, 88.0)
	assert_true(Rect2(0, 0, 720, 1280).encloses(cena._pular_btn.get_global_rect()))
	cena.avancar(0.7)
	cena._pular_btn.pressed.emit()
	assert_signal_emit_count(cena, "finished", 1)

func test_it_covers_the_whole_screen_with_the_skip_button_on_the_right():
	var cena := _cena()
	await wait_frames(2)
	assert_eq(cena.size, Vector2(720, 1280))
	assert_eq(cena._arte.size, Vector2(720, 1280), "a arte cobre a tela")
	var botao := cena._pular_btn.get_global_rect()
	assert_almost_eq(botao.end.x, 696.0, 1.0, "à direita, com a margem")

func test_a_paused_scene_does_not_move():
	var cena := _cena()
	cena.paused = true
	cena._process(5.0)
	assert_eq(cena.tempo(), 0.0)
	cena.paused = false
	cena._process(0.5)
	assert_almost_eq(cena.tempo(), 0.5, 0.001)

# --------------------------------------------------------------------------
# O som do papel
# --------------------------------------------------------------------------

func test_folding_in_four_sounds_like_two_rustles():
	var stream: AudioStreamWAV = AudioManager._generate_paper_fold_stream()
	var pcm := stream.data
	var total := pcm.size() / 2
	var janela := int(stream.mix_rate * 0.05)
	var altos: Array = []
	for i in range(0, total - janela, janela):
		var pico := 0
		for j in range(i, i + janela):
			pico = maxi(pico, absi(pcm.decode_s16(j * 2)))
		altos.append(pico > 2000)
	var trechos := 0
	var antes := false
	for alto in altos:
		if alto and not antes:
			trechos += 1
		antes = alto
	assert_eq(trechos, 2, "dobra, pausa, dobra")
	assert_between(float(total) / stream.mix_rate, 0.8, 1.6)
	assert_eq(AudioManager._generate_paper_fold_stream().data, pcm, "sempre o mesmo som")

# --------------------------------------------------------------------------
# Na partida
# --------------------------------------------------------------------------

func test_winning_the_exam_shows_the_scene_before_the_victory_screen():
	var p = _partida(EXAME)
	_vencer(p)
	assert_not_null(p._cutscene)
	assert_null(p._victory_modal, "a vitória espera a cena")
	assert_gt(SaveManager.get_level_stars(EXAME), 0, "a fase já está gravada")
	if p._cutscene == null:
		return
	p._cutscene.avancar(9.0)
	assert_null(p._cutscene)
	assert_not_null(p._victory_modal)

func test_a_level_without_a_scene_goes_straight_to_victory():
	var p = _partida(CASA)
	_vencer(p)
	assert_null(p._cutscene)
	assert_not_null(p._victory_modal)

func test_pause_stops_the_scene_and_leaving_the_app_pauses_it():
	var p = _partida(EXAME)
	_vencer(p)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	p.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_not_null(p._pause_modal)
	assert_true(p._cutscene.paused)
	assert_true(p._pause_modal.progress_saved, "sair não desfaz a fase")
	p._on_resume_from_pause()
	assert_false(p._cutscene.paused)
	assert_null(p._resume_countdown, "nada a contar: a melodia já acabou")

func test_restarting_from_the_pause_drops_the_scene():
	var p = _partida(EXAME)
	_vencer(p)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	p._on_pause_requested()
	p._on_restart_from_pause()
	assert_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
