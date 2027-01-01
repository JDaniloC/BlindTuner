extends GutTest
## As cenas animadas entre fases: ilustração, luz que fecha e melodia. Cada quadro espera o toque.
## O piloto é "A luz desce" (T01-020, o exame); a segunda, "Os adesivos saem" (T00-010): docs/campanha/backlog-assets.md.

const Cena := preload("res://scripts/Cena.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_cena_save.json"
const EXAME := "hist_o_exame"
const AULA := "hist_primeira_aula"
const VENDA := "hist_de_venda"  # a cena vem antes da música
const CASA := "ch1_tempo_partitura"  # fase sem cena
const BATUTA := "hist_a_batuta"
const MALA := "hist_o_cancelamento"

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
	for id in [EXAME, AULA, VENDA, CASA, BATUTA, MALA]:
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
func _cena(id := "luz_desce") -> Cena:
	var cena := Cena.new()
	cena.setup(id)
	_screen.add_child(cena)
	cena.set_process(false)
	return cena

## Assiste o quadro até o fim e passa para o próximo.
func _proximo(cena: Cena) -> void:
	cena.avancar(20.0)
	cena.continuar()

## A cena no quadro `n` (contado do zero), no começo dele.
func _no_quadro(n: int, id := "luz_desce") -> Cena:
	var cena := _cena(id)
	cena.avancar(0.01)
	for i in n:
		_proximo(cena)
	return cena

func _toque(cena: Cena, cancelado := false) -> void:
	for apertado in [true, false]:
		var evento := InputEventMouseButton.new()
		evento.button_index = MOUSE_BUTTON_LEFT
		evento.pressed = apertado
		evento.canceled = cancelado and not apertado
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
	if p._aviso_de_controle != null:  # a fase sugere outro controle e espera a resposta
		p._aviso_de_controle.responder(false)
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
		for pedida: String in [lvl.cutscene, lvl.cutscene_before]:
			if pedida != "":
				assert_true(Cena.existe(pedida), "%s pede a cena %s" % [lvl.id, pedida])
	for id in Cena.CENAS:
		var cena: Dictionary = Cena.CENAS[id]
		for q: Dictionary in cena["quadros"]:
			var imagem: String = q.get("imagem", cena.get("imagem", ""))
			for f: Dictionary in q.get("figuras", []):
				assert_not_null(load(f["textura"]) as Texture2D, "%s: %s" % [id, f["textura"]])
			if imagem == "":
				assert_true(q.has("imagem") or cena.has("imagem"), "%s: a tela preta tem de estar escrita" % id)
				continue
			for caminho: String in [imagem, q.get("falando", cena.get("falando", imagem))]:
				var arte := load(caminho) as Texture2D
				assert_not_null(arte, "%s: %s" % [id, caminho])
				if arte != null:
					assert_eq(arte.get_size(), Vector2(570, 320), "%s: %s" % [id, caminho])

func test_the_two_drawings_differ_only_around_the_mouth():
	var fechada := (load(Cena.CENAS["luz_desce"]["imagem"]) as Texture2D).get_image()
	var aberta := (load(Cena.CENAS["luz_desce"]["falando"]) as Texture2D).get_image()
	var foco: Vector2 = Cena.CENAS["luz_desce"]["foco"]
	var boca := Vector2(195.0 + foco.x * 180.0, foco.y * 320.0)  # o miolo de 180 começa no px 195
	var mudou := 0
	var longe := 0
	for y in 320:
		for x in 570:
			if fechada.get_pixel(x, y) != aberta.get_pixel(x, y):
				mudou += 1
				if Vector2(x + 0.5, y + 0.5).distance_to(boca) > 28.0:
					longe += 1
	assert_gt(mudou, 20, "a boca abre")
	assert_eq(longe, 0, "o resto da cena não treme")

func test_the_song_of_the_scene_is_the_song_of_the_level():
	for caso: Array in [[EXAME, "luz_desce"], [BATUTA, "batuta"], [MALA, "mala"]]:
		var lvl = LevelCatalog.by_id(caso[0])
		var da_cena: Array = []
		for quadro in _cena(caso[1])._eventos:
			for evento in quadro:
				if evento.tipo == "nota":
					da_cena.append([evento.nota, evento.oitava])
		var da_fase: Array = []
		for i in lvl.notes.size():
			da_fase.append([lvl.notes[i], lvl.note_octaves[i]])
		assert_eq(da_cena, da_fase, caso[1])

# --------------------------------------------------------------------------
# Um quadro por toque
# --------------------------------------------------------------------------

func test_each_picture_waits_for_the_touch():
	var cena := _cena()
	watch_signals(cena)
	for i in 100:
		cena.avancar(0.5)
	assert_eq(cena.quadro(), 0, "nada anda sozinho")
	assert_eq(cena.estado().legenda, "Vê a luz?")
	assert_signal_not_emitted(cena, "finished")

func test_a_touch_goes_to_the_next_picture_and_a_double_tap_goes_only_once():
	var cena := _cena()
	_toque(cena)
	assert_eq(cena.quadro(), 0, "o toque da última nota da fase não passa o quadro")
	cena.avancar(0.7)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Vê a luz?")
	_toque(cena)
	assert_eq(cena.quadro(), 1)
	assert_eq(cena.estado().legenda, "Não volta.")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Não volta.", "a legenda sai na hora")
	_toque(cena)
	assert_eq(cena.quadro(), 1, "o toque repetido não pula um quadro")

func test_each_picture_shows_its_line_of_the_song():
	var cena := _cena()
	var falas: Array = []
	for i in 4:
		cena.avancar(0.01)
		falas.append(cena.estado().legenda)
		if i < 3:
			_proximo(cena)
	assert_eq(falas, ["Vê a luz?", "Não volta.", "Vai sumir.", ""])

func test_the_touch_on_the_last_picture_ends_the_scene_once():
	var cena := _no_quadro(3)
	watch_signals(cena)
	cena.avancar(20.0)
	assert_signal_not_emitted(cena, "finished", "o papel dobrado também espera")
	cena.continuar()
	cena.continuar()
	assert_signal_emit_count(cena, "finished", 1)

func test_a_line_is_spoken_only_once_while_its_picture_waits():
	var cena := _cena()
	cena.avancar(0.05)
	AccessibleAnnouncer._last_announced_text = ""
	for i in 100:
		cena.avancar(0.07)
	assert_eq(AccessibleAnnouncer._last_announced_text, "")

func test_a_release_without_its_press_does_nothing():
	var cena := _cena()
	cena.avancar(0.7)
	var solta := InputEventMouseButton.new()
	solta.button_index = MOUSE_BUTTON_LEFT
	solta.pressed = false
	cena._gui_input(solta)
	assert_eq(cena.quadro(), 0)

## O gesto de voltar e a barra de notificações cancelam o toque: o quadro não passa por isso.
func test_a_touch_cancelled_by_the_system_does_nothing():
	var cena := _cena()
	cena.avancar(0.7)
	_toque(cena, true)
	assert_eq(cena.quadro(), 0)

func _enter(apertado: bool) -> void:
	var tecla := InputEventKey.new()
	tecla.keycode = KEY_ENTER
	tecla.physical_keycode = KEY_ENTER
	tecla.pressed = apertado
	_screen.push_input(tecla)

## O foco fica no "Continuar": Enter (ou A no controle) passa o quadro, não pula a cena.
## Segurar a tecla não passa dois: vale uma vez, ao soltar.
func test_enter_goes_to_the_next_picture_once_even_when_held():
	var cena := _cena()
	watch_signals(cena)
	await wait_frames(2)
	cena.avancar(0.7)
	assert_true(cena._continuar_btn.has_focus())
	_enter(true)
	cena.avancar(0.7)
	_enter(false)
	assert_eq(cena.quadro(), 1)
	assert_signal_not_emitted(cena, "finished")

func test_enter_on_skip_only_skips():
	var cena := _cena()
	watch_signals(cena)
	await wait_frames(2)
	cena.avancar(0.7)
	cena._pular_btn.grab_focus()
	_enter(true)
	assert_eq(cena.quadro(), 0, "apertar não passa o quadro por baixo do Pular")
	_enter(false)
	assert_signal_emit_count(cena, "finished", 1)

## Um dedo que ficou encostado na ilustração enquanto outro tocou o "Continuar" não passa outro quadro.
func test_a_resting_finger_does_not_pass_a_second_picture():
	var cena := _cena()
	cena.avancar(0.7)
	var encosta := InputEventMouseButton.new()
	encosta.button_index = MOUSE_BUTTON_LEFT
	encosta.pressed = true
	cena._gui_input(encosta)
	cena._continuar_btn.pressed.emit()
	cena.avancar(0.7)
	var levanta := InputEventMouseButton.new()
	levanta.button_index = MOUSE_BUTTON_LEFT
	levanta.pressed = false
	cena._gui_input(levanta)
	assert_eq(cena.quadro(), 1)

func test_the_continue_button_goes_to_the_next_picture():
	var cena := _cena()
	cena.avancar(0.7)
	cena._continuar_btn.pressed.emit()
	assert_eq(cena.quadro(), 1)

# --------------------------------------------------------------------------
# O que se vê
# --------------------------------------------------------------------------

func test_the_light_closes_picture_by_picture_while_the_camera_comes_closer():
	var cena := _cena()
	cena.avancar(1.9)
	var aceso := cena.estado()
	assert_eq(aceso.forca, 0.0, "o consultório inteiro, aceso")
	_proximo(cena)
	cena.avancar(0.1)
	var comecando := cena.estado()
	cena.avancar(20.0)
	var bordas := cena.estado()
	assert_lt(comecando.fora, aceso.fora, "a luz começa a fechar")
	assert_gt(comecando.fora, bordas.fora, "e fecha aos poucos, não de uma vez")
	assert_gt(bordas.forca, 0.9, "as bordas apagam")
	_proximo(cena)
	cena.avancar(20.0)
	var boca := cena.estado()
	assert_lt(boca.fora, bordas.fora, "sobra só a boca")
	assert_lt(aceso.zoom, bordas.zoom)
	assert_lt(bordas.zoom, boca.zoom)
	_proximo(cena)
	cena.avancar(20.0)
	assert_lte(cena.estado().fora, 0.0, "tudo escuro")

func test_tapping_before_the_light_settles_does_not_jump():
	var cena := _no_quadro(1)
	cena.avancar(0.64)  # no meio da transição, já depois da guarda
	var antes := cena.estado()
	cena.continuar()
	var depois := cena.estado()
	assert_eq(cena.quadro(), 2)
	for chave in ["zoom", "dentro", "fora", "forca", "altura"]:
		assert_almost_eq(depois[chave], antes[chave], 0.001, chave)

func test_the_mouth_moves_only_while_a_note_sounds():
	var cena := _cena()
	cena.avancar(0.1)
	assert_true(cena.estado().boca_aberta)
	cena.avancar(0.35)
	assert_false(cena.estado().boca_aberta, "fecha entre uma nota e outra")
	cena.avancar(0.15)
	assert_true(cena.estado().boca_aberta)
	cena.avancar(20.0)
	assert_false(cena.estado().boca_aberta, "esperando o toque, calada")

func test_without_visual_effects_there_is_no_zoom_and_no_gradual_change():
	CueSettings.vision_effects_enabled = false
	var cena := _no_quadro(1)
	var comeco := cena.estado()
	cena.avancar(20.0)
	var fim := cena.estado()
	assert_eq(comeco.zoom, 1.0)
	assert_eq(fim.zoom, 1.0)
	assert_eq(comeco.fora, fim.fora, "a luz muda de uma vez")
	assert_eq(comeco.forca, fim.forca)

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
	for i in 3:
		_proximo(cena)
	assert_not_null(cena._papel)
	assert_same(cena._papel.stream, AudioManager._paper_fold_stream, "o laudo se ouve")

# --------------------------------------------------------------------------
# Narrador, pausa e botões
# --------------------------------------------------------------------------

func test_with_the_narrator_on_the_voice_comes_before_the_notes():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _cena()
	var espera: Array = []
	for quadro in cena._eventos.slice(0, 3):
		var notas: Array = quadro.filter(func(e): return e.tipo == "nota")
		espera.append(notas[0].t)
	assert_gte(espera[0], 2.4, "a primeira fala também diz o que fazer")
	assert_gte(espera[1], 1.0)
	assert_gte(espera[2], 1.0)
	cena.avancar(0.05)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Toque na tela para continuar. Vê a luz?")
	cena.avancar(0.45)
	assert_false(cena.estado().boca_aberta, "a boca espera a nota")

func test_the_narrator_does_not_change_the_scene_for_the_next_one():
	AccessibleAnnouncer.tts_enabled = true
	_cena()
	AccessibleAnnouncer.tts_enabled = false
	assert_almost_eq(_cena()._eventos[0].filter(func(e): return e.tipo == "nota")[0].t, 0.0, 0.001)

func test_each_button_says_its_name_when_it_gets_the_focus():
	var cena := _cena()
	cena._pular_btn.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Pular. Botão.")
	cena._continuar_btn.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Continuar. Botão.")

func test_coming_back_from_the_pause_repeats_the_line_and_holds_the_paper():
	var cena := _no_quadro(1)
	AccessibleAnnouncer._last_announced_text = ""
	cena.paused = true
	assert_eq(AccessibleAnnouncer._last_announced_text, "", "pausar não fala")
	cena.paused = false
	assert_eq(AccessibleAnnouncer._last_announced_text, "Não volta.")
	_proximo(cena)
	_proximo(cena)
	cena.paused = true
	assert_true(cena._papel.stream_paused, "o papel não toca por baixo da pausa")
	cena.paused = false
	assert_false(cena._papel.stream_paused)

## Recomeçar pela pausa leva a cena com o papel parado no meio: o tocador não pode ficar para sempre.
func test_a_scene_dropped_while_paused_takes_the_paper_sound_with_it():
	var cena := _no_quadro(3)
	var papel: AudioStreamPlayer = cena._papel
	cena.paused = true
	cena.get_parent().remove_child(cena)
	assert_true(papel.is_queued_for_deletion())
	cena.free()

func test_a_paused_scene_does_not_move():
	var cena := _cena()
	watch_signals(cena)
	cena.avancar(0.7)  # já passou da guarda: quem segura é a pausa
	cena.paused = true
	cena._process(5.0)
	cena.continuar()
	cena.pular()
	assert_eq(cena.quadro(), 0)
	assert_almost_eq(cena.tempo(), 0.7, 0.001)
	assert_signal_not_emitted(cena, "finished")
	cena.paused = false
	cena._process(0.5)
	assert_almost_eq(cena.tempo(), 1.2, 0.001)

## Com o narrador, a legenda repetida na volta acaba antes de as notas seguirem.
func test_with_the_narrator_the_notes_wait_for_the_repeated_line():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(1)
	cena.avancar(1.0)
	cena.paused = true
	cena.paused = false
	cena._process(0.5)
	assert_almost_eq(cena.tempo(), 1.0, 0.001, "o relógio espera a fala")
	cena._process(1.0)
	cena._process(0.5)
	assert_gt(cena.tempo(), 1.0, "e depois segue")

## O último quadro é escuro e sem legenda: quem não vê precisa ouvir que a cena espera o toque.
func test_with_the_narrator_the_dark_picture_says_it_is_waiting():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(3)
	AccessibleAnnouncer._last_announced_text = ""
	cena.avancar(1.0)
	assert_eq(AccessibleAnnouncer._last_announced_text, "", "primeiro o papel")
	cena.avancar(0.5)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Toque na tela para continuar.")
	assert_eq(cena._legenda.text, "", "só falado")

## Sobre o fundo escuro, o botão de seguir é o claro.
func test_the_continue_button_stands_out_in_the_dark():
	var cena := _cena()
	await wait_frames(2)
	var caixa := cena._continuar_btn.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(caixa)
	assert_gt(caixa.bg_color.get_luminance(), 0.5)

func test_the_skip_button_leaves_the_whole_scene():
	var cena := _cena()
	watch_signals(cena)
	cena._pular_btn.pressed.emit()
	assert_signal_not_emitted(cena, "finished", "o toque da última nota não leva a cena")
	cena.avancar(0.7)
	cena._pular_btn.pressed.emit()
	assert_signal_emit_count(cena, "finished", 1)

func test_it_covers_the_screen_with_skip_on_top_and_continue_at_the_bottom():
	var cena := _cena()
	cena.avancar(0.01)
	await wait_frames(2)
	assert_eq(cena.size, Vector2(720, 1280))
	assert_eq(cena._arte.size, Vector2(720, 1280), "a arte cobre a tela")
	var tela := Rect2(0, 0, 720, 1280)
	var pular: Rect2 = cena._pular_btn.get_global_rect()
	var continuar: Rect2 = cena._continuar_btn.get_global_rect()
	var legenda: Rect2 = cena._legenda.get_global_rect()
	for botao in [pular, continuar]:
		assert_gte(botao.size.y, 88.0)
		assert_true(tela.encloses(botao))
	assert_almost_eq(pular.end.x, 696.0, 1.0, "à direita, com a margem")
	assert_gt(continuar.size.x, 600.0, "largo, como o das falas")
	assert_gt(continuar.position.y, 1000.0, "embaixo")
	assert_lte(legenda.end.y, continuar.position.y, "a legenda não fica por baixo do botão")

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
	for i in 4:
		_proximo(p._cutscene)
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

# --------------------------------------------------------------------------
# "Os adesivos saem" (a primeira aula)
# --------------------------------------------------------------------------

func _notas_dos_adesivos(cena: Cena) -> Array:
	return cena.adesivos().map(func(a): return a.nota)

func _tempos(cena: Cena, q: int, tipo: String) -> Array:
	var tempos: Array = cena._eventos[q].filter(func(e): return e.tipo == tipo).map(func(e): return e.t)
	tempos.sort()
	return tempos

func test_the_first_lesson_asks_for_the_stickers_scene():
	assert_eq(LevelCatalog.by_id(AULA).cutscene, "adesivos")

func test_five_stickers_in_the_colours_of_the_player():
	var cena := _cena("adesivos")
	cena.avancar(0.01)
	assert_eq(_notas_dos_adesivos(cena), ["C4", "D4", "E4", "F4", "G4"])
	for a: Dictionary in cena.adesivos():
		assert_eq(a.cor, NoteMapping.color_for(a.nota), a.nota)
	var esquema: String = ColorSchemeSettings.scheme_id
	var antes: Color = cena.adesivos()[0].cor
	ColorSchemeSettings.set_scheme("alto_contraste")
	assert_ne(cena.adesivos()[0].cor, antes, "outro esquema, outra cor")
	assert_eq(cena.adesivos()[0].cor, NoteMapping.color_for("C4"))
	ColorSchemeSettings.set_scheme(esquema)

func test_each_picture_of_the_lesson_has_its_own_drawing():
	var cena := _cena("adesivos")
	var artes: Array = []
	for i in 3:
		cena.avancar(0.01)
		artes.append((cena._arte.material as ShaderMaterial).get_shader_parameter("arte"))
		if i < 2:
			_proximo(cena)
	assert_ne(artes[0], artes[1])
	assert_ne(artes[1], artes[2])
	assert_ne(artes[0], artes[2])

func test_arthur_peels_them_one_by_one_with_a_plec_each():
	var cena := _no_quadro(1, "adesivos")
	var tempos := _tempos(cena, 1, "plec")
	assert_eq(tempos.size(), 5)
	assert_eq(cena.adesivos().size(), 5, "começa com todos")
	var sons: Array = []
	for i in tempos.size():
		cena.avancar(tempos[i] - cena.tempo() + 0.3)
		assert_eq(cena.adesivos().size(), 4 - i)
		assert_not_null(cena._plec)
		assert_does_not_have(sons, cena._plec, "cada um se ouve")
		sons.append(cena._plec)
	cena.avancar(20.0)
	assert_eq(cena.adesivos().size(), 0, "e não voltam enquanto o quadro espera")

func test_one_sticker_stays_on_her_nose():
	var cena := _no_quadro(2, "adesivos")
	cena.avancar(20.0)
	assert_eq(_notas_dos_adesivos(cena), ["E4"])

func test_the_stickers_follow_the_zoom_of_the_picture():
	var cena := _cena("adesivos")
	await wait_frames(2)
	var q: Dictionary = Cena.CENAS["adesivos"]["quadros"][0]
	var tela := Vector2(720, 1280)
	var em: Vector2 = q["adesivos"][0]["em"]
	assert_almost_eq(cena.adesivos()[0].em, em * tela, Vector2(0.5, 0.5), "sem zoom, no ponto da arte")
	cena.avancar(20.0)
	var foco: Vector2 = q["foco"] * tela
	assert_gt(float(q["zoom"]), 1.0)
	assert_almost_eq(cena.adesivos()[0].em, foco + (em * tela - foco) * float(q["zoom"]), Vector2(0.5, 0.5))

## Quem não vê a ilustração ouve o que acontece; a legenda na tela fica só com a fala.
func test_the_lesson_is_told_to_who_cannot_see_it():
	var cena := _cena("adesivos")
	cena.avancar(0.01)
	assert_eq(cena._legenda.text, "Coloquei uma cor em cada uma, pai!")
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Nas teclas do piano, um adesivo de cada cor. Coloquei uma cor em cada uma, pai!")
	_proximo(cena)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "arranca")
	_proximo(cena)
	assert_eq(cena._legenda.text, "")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "nariz")
	var dito: String = AccessibleAnnouncer._last_announced_text
	AccessibleAnnouncer._last_announced_text = ""
	cena.paused = true
	cena.paused = false
	assert_eq(AccessibleAnnouncer._last_announced_text, dito, "a volta da pausa conta de novo")

func test_with_the_narrator_the_peeling_waits_for_the_voice():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(1, "adesivos")
	assert_gt(float(_tempos(cena, 1, "plec")[0]), 4.0, "a frase inteira sai antes")
	cena.avancar(1.5)
	assert_eq(cena.adesivos().size(), 5)

## Na volta da pausa, a fala repetida conta junto com o que faltava esperar: não sobra silêncio depois dela.
func test_with_the_narrator_resuming_does_not_wait_for_the_line_twice():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(1, "adesivos")
	var primeiro: float = _tempos(cena, 1, "plec")[0]
	cena.avancar(1.0)
	cena.paused = true
	cena.paused = false
	var passado := 0.0
	while cena.adesivos().size() == 5 and passado < 30.0:
		cena._process(0.1)
		passado += 0.1
	assert_between(passado, primeiro - 0.4, primeiro + 0.8, "como na primeira vez")

func test_without_visual_effects_a_sticker_leaves_at_once():
	CueSettings.vision_effects_enabled = false
	var cena := _no_quadro(1, "adesivos")
	cena.avancar(_tempos(cena, 1, "plec")[0] + 0.01)
	assert_eq(cena.adesivos().size(), 4)

## Num celular comprido a arte que cobre a tela perderia as teclas das pontas.
func test_on_a_tall_phone_the_five_keys_stay_in_sight():
	_screen.size = Vector2i(720, 1600)
	var cena := _cena("adesivos")
	await wait_frames(2)
	cena.avancar(20.0)
	var tela := Rect2(0, 0, 720, 1600)
	assert_eq(cena.adesivos().size(), 5)
	for a: Dictionary in cena.adesivos():
		assert_true(tela.encloses(Rect2(a.em - Vector2.ONE * a.lado / 2.0, Vector2.ONE * a.lado)), a.nota)

func test_peeling_a_sticker_sounds_like_a_short_snap():
	var stream: AudioStreamWAV = AudioManager._generate_peel_stream()
	var pcm := stream.data
	var total := pcm.size() / 2
	var pico := 0
	for i in total:
		pico = maxi(pico, absi(pcm.decode_s16(i * 2)))
	assert_gt(pico, 6000)
	assert_between(float(total) / stream.mix_rate, 0.04, 0.2)
	assert_eq(AudioManager._generate_peel_stream().data, pcm, "sempre o mesmo som")

func test_winning_the_first_lesson_shows_the_stickers_before_victory():
	var p = _partida(AULA)
	_vencer(p)
	assert_not_null(p._cutscene)
	assert_null(p._victory_modal, "a vitória espera a cena")
	if p._cutscene == null:
		return
	for i in 3:
		_proximo(p._cutscene)
	assert_null(p._cutscene)
	assert_not_null(p._victory_modal)

# --------------------------------------------------------------------------
# "A venda": a cena de abertura, entre o bilhete e a música
# --------------------------------------------------------------------------

## Fecha o bilhete, como o jogador, sem esperar a música.
func _abrir(id: String) -> Node:
	var p = _partida(id)
	p._story_intro_modal._on_start_pressed()
	if p._aviso_de_controle != null:
		p._aviso_de_controle.responder(false)
	return p

func _assistir(p) -> void:
	for i in 3:
		_proximo(p._cutscene)

func test_the_blindfold_level_asks_for_its_scene_before_the_song():
	assert_eq(LevelCatalog.by_id(VENDA).cutscene_before, "amarra_venda")
	assert_eq(LevelCatalog.by_id(VENDA).cutscene, "")
	assert_eq(LevelCatalog.by_id(EXAME).cutscene_before, "")

func test_the_opening_scene_comes_before_the_song():
	var p = _abrir(VENDA)
	assert_not_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "a música espera a cena")
	if p._cutscene == null:
		return
	_assistir(p)
	assert_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_skipping_the_opening_scene_starts_the_song():
	var p = _abrir(VENDA)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	p._cutscene.avancar(0.7)
	p._cutscene.pular()
	assert_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_a_level_without_an_opening_scene_goes_straight_to_the_song():
	var p = _abrir(EXAME)
	assert_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_keys_do_not_walk_behind_the_opening_scene():
	var p = _abrir(VENDA)
	var onde: Vector2i = p._character.grid_position
	for nota: String in ["C4", "Cs4", "D4", "Ds4", "E4", "F4", "Fs4", "G4"]:
		p._on_note_triggered(nota)
	assert_eq(p._character.grid_position, onde)

func test_pausing_the_opening_scene_holds_it_and_saves_nothing():
	var p = _abrir(VENDA)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	p._on_pause_requested()
	assert_true(p._cutscene.paused)
	assert_false(p._pause_modal.progress_saved, "a fase nem começou")
	p._on_resume_from_pause()
	assert_false(p._cutscene.paused)
	assert_null(p._resume_countdown)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)

func test_restarting_during_the_opening_scene_goes_back_to_its_first_picture():
	var p = _abrir(VENDA)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	_proximo(p._cutscene)
	p._on_pause_requested()
	p._on_restart_from_pause()
	assert_not_null(p._cutscene)
	if p._cutscene == null:
		return
	assert_eq(p._cutscene.quadro(), 0)
	assert_false(p._cutscene.paused)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	_assistir(p)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW, "e a música vem uma vez só")

func test_restarting_in_the_middle_of_the_level_does_not_replay_the_scene():
	var p = _abrir(VENDA)
	if p._cutscene == null:
		fail_test("sem cena")
		return
	_assistir(p)
	p._on_pause_requested()
	p._on_restart_from_pause()
	assert_null(p._cutscene)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)

func test_the_knee_bumps_with_a_thud_and_a_shake():
	var cena := _no_quadro(2, "amarra_venda")
	var quando: float = _tempos(cena, 2, "batida")[0]
	assert_eq(cena.tremor(), Vector2.ZERO)
	cena.avancar(quando + 0.05)
	assert_ne(cena.tremor(), Vector2.ZERO)
	assert_not_null(cena._baque, "o baque se ouve")
	cena.avancar(0.5)
	assert_eq(cena.tremor(), Vector2.ZERO, "e para")

## O joelho e o banco estão embaixo no desenho: a ilustração sobe para a legenda e o botão não os cobrirem.
func test_the_knee_stays_above_the_words():
	var cena := _no_quadro(2, "amarra_venda")
	await wait_frames(2)
	cena.avancar(20.0)
	var joelho: Vector2 = cena.ponto_na_tela(Vector2(0.59, 0.835))
	assert_lt(joelho.y, cena._legenda.get_global_rect().position.y)

func test_on_a_tall_phone_the_outstretched_hands_stay_in_sight():
	_screen.size = Vector2i(720, 1600)
	var cena := _no_quadro(2, "amarra_venda")
	await wait_frames(2)
	cena.avancar(20.0)
	var maos: Vector2 = cena.ponto_na_tela(Vector2(0.95, 0.47))
	assert_lt(maos.x, 720.0)

## A ilustração que subiu deixa um vão embaixo: a borda dela se desfaz no escuro, sem linha reta cortando o botão.
func test_the_lifted_picture_fades_out_at_the_bottom():
	var cena := _no_quadro(0, "amarra_venda")
	await wait_frames(2)
	assert_gt(float((cena._arte.material as ShaderMaterial).get_shader_parameter("beirada")), 0.0)
	var parada := _no_quadro(0, "luz_desce")
	await wait_frames(2)
	assert_eq(float((parada._arte.material as ShaderMaterial).get_shader_parameter("beirada")), 0.0)

## Numa tela mais larga que o desenho (tablet), cobrir pela largura empurrava o banco para trás do botão.
func test_on_a_tablet_the_knee_and_the_head_both_stay_in_sight():
	for tela: Vector2i in [Vector2i(960, 1280), Vector2i(800, 1280)]:
		_screen.size = tela
		var cena := _no_quadro(2, "amarra_venda")
		await wait_frames(2)
		cena.avancar(20.0)
		var joelho: Vector2 = cena.ponto_na_tela(Vector2(0.59, 0.835))
		assert_lt(joelho.y, cena._legenda.get_global_rect().position.y, "o joelho, em %s" % tela)
		var cabeca: Vector2 = cena.ponto_na_tela(Vector2(0.36, 0.21))
		assert_gt(cabeca.y, 0.0, "a cabeça, em %s" % tela)
		var meio: Vector2 = cena.ponto_na_tela(Vector2(0.82, 0.4))
		assert_almost_eq(meio.x, tela.x / 2.0 + (0.82 - 0.5) * 720.0, 1.0, "o desenho no meio, em %s" % tela)
		cena.free()

## O balanço tem de chegar ao desenho, não só à conta.
func test_the_thud_moves_the_picture_itself():
	var cena := _no_quadro(2, "amarra_venda")
	await wait_frames(2)
	var m := cena._arte.material as ShaderMaterial
	cena.avancar(1.4)
	var antes: Vector2 = m.get_shader_parameter("arte_origem")
	cena.avancar(0.25)
	assert_ne(m.get_shader_parameter("arte_origem") - antes, Vector2.ZERO)

## Com o narrador, o baque espera a fala, como as notas.
func test_with_the_narrator_the_thud_waits_for_the_line():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(2, "amarra_venda")
	await wait_frames(2)
	cena.avancar(1.7)
	assert_eq(cena.tremor(), Vector2.ZERO, "a fala ainda está no ar")

func test_without_visual_effects_the_picture_does_not_shake():
	CueSettings.vision_effects_enabled = false
	var cena := _no_quadro(2, "amarra_venda")
	cena.avancar(_tempos(cena, 2, "batida")[0] + 0.05)
	assert_eq(cena.tremor(), Vector2.ZERO)
	assert_not_null(cena._baque)

# --------------------------------------------------------------------------
# "A batuta": depois da música, a batuta vai para a gaveta
# --------------------------------------------------------------------------

func test_the_baton_level_asks_for_its_scene():
	assert_eq(LevelCatalog.by_id(BATUTA).cutscene, "batuta")
	assert_true(Cena.existe("batuta"))

func test_each_picture_of_the_baton_has_its_drawing_its_line_and_its_telling():
	var quadros: Array = Cena.CENAS.get("batuta", {}).get("quadros", [])
	# A frase nem sempre é de quem está no desenho: a legenda diz quem canta, ele no grave e ela no agudo.
	assert_eq(quadros.map(func(q): return q.legenda),
		["Arthur:\nCorre demais!", "Helena:\nVou na turnê!", "Arthur:\nDe novo, vai!", "Helena:\nNão vou voltar!"])
	var desenhos := {}
	for q: Dictionary in quadros:
		desenhos[q.get("imagem", "")] = true
		assert_ne(q.get("narracao", ""), "", q.legenda)
		var quem := "Arthur:\n" if q.notas[0][1] == 3 else "Helena:\n"
		assert_true(q.legenda.begins_with(quem), "%s na oitava %d" % [q.legenda, q.notas[0][1]])
	assert_eq(desenhos.size(), 4)

func test_the_drawer_closes_with_a_thud_after_the_words():
	var cena := _no_quadro(2, "batuta")
	var quando: float = _tempos(cena, 2, "batida")[0]
	assert_gt(quando, float(_tempos(cena, 2, "nota").max()))
	cena.avancar(quando + 0.05)
	assert_ne(cena.tremor(), Vector2.ZERO)

## A mão que rege no vazio é o que o último quadro conta: num celular comprido ela continua à vista.
func test_on_a_tall_phone_the_empty_hand_stays_in_sight():
	_screen.size = Vector2i(720, 1600)
	var cena := _no_quadro(3, "batuta")
	await wait_frames(2)
	cena.avancar(20.0)
	var mao: Vector2 = cena.ponto_na_tela(Vector2(0.27, 0.3))
	assert_between(mao.x, 0.0, 720.0)
	assert_lt(mao.y, cena._legenda.get_global_rect().position.y)

func test_winning_the_baton_level_shows_the_scene_before_victory():
	var p = _partida(BATUTA)
	_vencer(p)
	assert_not_null(p._cutscene)
	assert_null(p._victory_modal, "a vitória espera a cena")
	if p._cutscene == null:
		return
	for i in 4:
		_proximo(p._cutscene)
	assert_null(p._cutscene)
	assert_not_null(p._victory_modal)

# --------------------------------------------------------------------------
# "A mala volta": o cancelamento, e a mala da turnê volta para o quarto
# --------------------------------------------------------------------------

func test_the_cancelling_level_asks_for_its_scene():
	assert_eq(LevelCatalog.by_id(MALA).cutscene, "mala")
	assert_true(Cena.existe("mala"))

func test_each_picture_of_the_suitcase_has_its_line_and_its_telling():
	var quadros: Array = Cena.CENAS.get("mala", {}).get("quadros", [])
	assert_eq(quadros.map(func(q): return q.legenda), ["Helena:\nVi o laudo.", "Helena:\nJá cancelei.",
		"Helena:\nEu não vou.", "Arthur:\nNão pedi!", "Helena:\nNem eu, pai."])
	var desenhos := {}
	for q: Dictionary in quadros:
		desenhos[q.get("imagem", "")] = true
		assert_ne(q.get("narracao", ""), "", q.legenda)
		var quem := "Arthur:\n" if q.notas[0][1] == 3 else "Helena:\n"
		assert_true(q.legenda.begins_with(quem), "%s na oitava %d" % [q.legenda, q.notas[0][1]])
	assert_eq(desenhos.size(), 4, "a resposta dela vem sobre a mesma porta vazia")

func test_dragging_the_suitcase_sounds_like_its_wheels():
	var stream: AudioStreamWAV = AudioManager._generate_wheels_stream()
	var pcm := stream.data
	var total := pcm.size() / 2
	var pico := 0
	for i in total:
		pico = maxi(pico, absi(pcm.decode_s16(i * 2)))
	assert_gt(pico, 6000)
	assert_between(float(total) / stream.mix_rate, 1.2, 2.4)
	assert_eq(AudioManager._generate_wheels_stream().data, pcm, "sempre o mesmo som")

func test_the_wheels_are_heard_only_while_she_drags_it():
	var cena := _no_quadro(1, "mala")
	assert_null(cena._rodas)
	_proximo(cena)
	cena.avancar(0.3)
	assert_not_null(cena._rodas, "as rodas se ouvem")
	if cena._rodas != null:
		assert_same(cena._rodas.stream, AudioManager._wheels_stream)

func test_with_the_narrator_the_wheels_wait_for_the_line():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _no_quadro(2, "mala")
	cena.avancar(1.0)
	assert_null(cena._rodas, "a fala ainda está no ar")
	cena.avancar(20.0)
	assert_not_null(cena._rodas)

func test_pausing_holds_the_wheels():
	var cena := _no_quadro(2, "mala")
	cena.avancar(0.3)
	if cena._rodas == null:
		fail_test("sem som")
		return
	cena.paused = true
	assert_true(cena._rodas.stream_paused)
	cena.paused = false
	assert_false(cena._rodas.stream_paused)

## As rodas no piso são o que o quadro conta: a legenda não pode ficar em cima delas.
func test_the_suitcase_wheels_stay_above_the_words():
	var cena := _no_quadro(2, "mala")
	await wait_frames(2)
	cena.avancar(20.0)
	var rodas: Vector2 = cena.ponto_na_tela(Vector2(0.83, 0.8))
	assert_lt(rodas.y, cena._legenda.get_global_rect().position.y)

func test_on_a_tall_phone_the_suitcase_and_the_reaching_hand_stay_in_sight():
	_screen.size = Vector2i(720, 1600)
	# quadro, ponto do desenho: a mala na porta, a mala arrastada e a mão de Arthur estendida
	for caso: Array in [[0, Vector2(0.86, 0.6)], [1, Vector2(0.31, 0.38)], [2, Vector2(0.83, 0.8)],
			[3, Vector2(0.78, 0.47)], [4, Vector2(0.78, 0.47)]]:
		var cena := _no_quadro(caso[0], "mala")
		await wait_frames(2)
		cena.avancar(20.0)
		var ponto: Vector2 = cena.ponto_na_tela(caso[1])
		assert_between(ponto.x, 0.0, 720.0, "quadro %d" % (caso[0] + 1))
		assert_lt(ponto.y, cena._legenda.get_global_rect().position.y, "quadro %d" % (caso[0] + 1))
		cena.free()

## A cena vai embora e leva os sons dela: nada de mala arrastando por cima da vitória.
func test_skipping_cuts_the_wheels():
	var cena := _no_quadro(2, "mala")
	cena.avancar(0.7)
	var rodas: AudioStreamPlayer = cena._rodas
	assert_not_null(rodas)
	if rodas == null:
		return
	assert_true(rodas.playing, "ainda arrastando")
	cena.pular()
	assert_false(rodas.playing)

## Cinco quadros na mesma cozinha, em segundos: o que está em volta não pode trocar de lugar nem sumir.
func test_the_kitchen_stays_the_same_from_picture_to_picture():
	var quadros: Array = Cena.CENAS["mala"]["quadros"]
	var primeiro := (load(quadros[0]["imagem"]) as Texture2D).get_image()
	for q: Dictionary in quadros.slice(1):
		var arte := (load(q["imagem"]) as Texture2D).get_image()
		var mudou := 0
		var total := 0
		for y in range(0, 320, 2):
			for x in range(0, 570, 2):
				if x >= 190 and x < 380:
					continue  # no miolo estão as pessoas e a mala
				total += 1
				var a := primeiro.get_pixel(x, y)
				var b := arte.get_pixel(x, y)
				if (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0 > 0.12:
					mudou += 1
		assert_lt(float(mudou) / total, 0.03, q["imagem"].get_file())

func test_winning_the_cancelling_level_shows_the_scene_before_victory():
	var p = _partida(MALA)
	_vencer(p)
	assert_not_null(p._cutscene)
	assert_null(p._victory_modal, "a vitória espera a cena")
	if p._cutscene == null:
		return
	for i in 5:
		_proximo(p._cutscene)
	assert_null(p._cutscene)
	assert_not_null(p._victory_modal)

# --- tablet e desktop -------------------------------------------------------

const TABLET := Vector2i(960, 1280)
const DESKTOP := Vector2i(2276, 1280)

## Cada quadro de cada cena, já no fim do tempo dele.
func _em_cada_quadro(tela: Vector2i, conferir: Callable) -> void:
	_screen.size = tela
	for id: String in Cena.CENAS:
		for i in Cena.CENAS[id]["quadros"].size():
			var cena := _no_quadro(i, id)
			await wait_frames(2)
			cena.avancar(20.0)
			conferir.call(cena, "%s, quadro %d, em %s" % [id, i + 1, tela])
			cena.free()

func test_on_wide_screens_the_picture_reaches_both_edges():
	for tela: Vector2i in [TABLET, DESKTOP]:
		await _em_cada_quadro(tela, func(cena: Cena, onde: String):
			var arte: Rect2 = cena.arte_na_tela()
			assert_lte(arte.position.x, 0.0, onde)
			assert_gte(arte.end.x, float(tela.x), onde))

## O que o celular mostra fica com o mesmo tamanho e no meio; nada é cortado em cima nem embaixo.
func test_on_wide_screens_the_phone_frame_keeps_its_height_and_stays_centered():
	await _em_cada_quadro(DESKTOP, func(cena: Cena, onde: String):
		var miolo: Rect2 = cena.miolo_na_tela()
		assert_almost_eq(miolo.size, Vector2(720, 1280), Vector2.ONE, onde)
		assert_almost_eq(miolo.get_center().x, 1138.0, 1.0, onde))

func test_on_phones_the_frame_sits_where_it_always_did():
	_screen.size = Vector2i(720, 1280)
	var cena := _no_quadro(0)
	await wait_frames(2)
	assert_eq(cena.miolo_na_tela(), Rect2(0, 0, 720, 1280))
	_screen.size = Vector2i(720, 1600)
	await wait_frames(2)
	var foco: Vector2 = Cena.CENAS["luz_desce"]["foco"]
	assert_almost_eq(cena.miolo_na_tela().position.x, foco.x * (720.0 - 900.0), 0.5)
	assert_almost_eq(cena.miolo_na_tela().size, Vector2(900, 1600), Vector2.ONE)

## Os raios são fração do desenho do celular: numa tela larga, a luz fecha do mesmo jeito.
func test_the_light_is_measured_by_the_phone_frame_not_the_screen():
	for tela: Vector2i in [Vector2i(720, 1280), Vector2i(720, 1600), DESKTOP]:
		_screen.size = tela
		var cena := _no_quadro(1)
		await wait_frames(2)
		var m := cena._arte.material as ShaderMaterial
		assert_almost_eq(float(m.get_shader_parameter("base_da_luz")), 720.0, 0.5, str(tela))
		cena.free()

## Janela mais larga que a arte (21:9): as bordas se desfazem no escuro, sem linha reta.
func test_only_a_screen_wider_than_the_art_fades_its_sides():
	for caso: Array in [[DESKTOP, false], [Vector2i(2987, 1280), true]]:
		_screen.size = caso[0]
		var cena := _no_quadro(0)
		await wait_frames(2)
		var m := cena._arte.material as ShaderMaterial
		assert_eq(float(m.get_shader_parameter("beirada_lados")) > 0.0, caso[1], str(caso[0]))
		cena.free()

func test_the_words_stay_in_a_column_as_wide_as_a_phone():
	for tela: Vector2i in [Vector2i(720, 1280), DESKTOP]:
		_screen.size = tela
		var cena := _cena()
		await wait_frames(3)
		var botao := cena._continuar_btn.get_global_rect()
		assert_almost_eq(botao.size.x, 640.0, 1.0, str(tela))
		assert_almost_eq(botao.get_center().x, tela.x / 2.0, 1.0, str(tela))
		cena.free()

## O zoom e a luz param na boca: o shader conta na arte inteira, e o foco é dado em fração do miolo.
func test_the_shader_zooms_on_the_same_point_of_the_phone_frame():
	var foco: Vector2 = Cena.CENAS["luz_desce"]["foco"]
	for caso: Array in [[Vector2i(720, 1280), Vector2.ZERO], [DESKTOP, Vector2(778, 0)]]:
		_screen.size = caso[0]
		var cena := _no_quadro(1)
		await wait_frames(2)
		cena.avancar(20.0)
		var m := cena._arte.material as ShaderMaterial
		var origem: Vector2 = m.get_shader_parameter("arte_origem")
		var tamanho: Vector2 = m.get_shader_parameter("arte_tamanho")
		var no_shader: Vector2 = m.get_shader_parameter("foco")
		assert_almost_eq(tamanho, Vector2(2280, 1280), Vector2.ONE, str(caso[0]))
		assert_almost_eq(origem + no_shader * tamanho, caso[1] + foco * Vector2(720, 1280), Vector2.ONE, str(caso[0]))
		cena.free()

func test_the_words_follow_a_window_that_changes_size_in_the_middle_of_the_scene():
	var cena := _cena()
	await wait_frames(3)
	for tela: Vector2i in [DESKTOP, Vector2i(720, 1280)]:
		_screen.size = tela
		await wait_frames(3)
		var botao := cena._continuar_btn.get_global_rect()
		assert_almost_eq(botao.size.x, 640.0, 1.0, str(tela))
		assert_almost_eq(botao.get_center().x, tela.x / 2.0, 1.0, str(tela))
