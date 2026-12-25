extends GutTest

# A escolha de instrumento de quem joga: uma preferência só, para os cadernos e a Prática Livre.
# Sem escolha, cada lugar segue o seu padrão (cadernos no violino, Prática no piano). A história
# não muda: cada cena toca no instrumento dela, e os menus ficam no piano.

const Instrumentos := preload("res://scripts/Instrumentos.gd")
const HudLayout := preload("res://scripts/HudLayout.gd")

const TEST_SAVE_PATH := "user://test_escolha_de_instrumento_save.json"
const CADERNO := "arcade_suzuki_1_1_1"
const CENA_DE_CELLO := "ch1_tempo_partitura"

var _fase_antes = null
var _sandbox_antes := true
var _controle_antes := 0

func before_each():
	_fase_antes = LevelManager.current_level
	_sandbox_antes = LevelManager.is_sandbox
	_controle_antes = InputModeSettings.mode
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	AudioManager.set_instrument("piano")
	AudioManager._stop_current()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	AudioManager.set_instrument("piano")
	AudioManager._stop_current()
	LevelManager.current_level = _fase_antes
	LevelManager.is_sandbox = _sandbox_antes
	InputModeSettings.set_mode(_controle_antes)
	CueSettings.set_level(0)

# --- A preferência ------------------------------------------------------------

func test_without_a_choice_each_place_follows_its_own_instrument():
	assert_eq(Instrumentos.escolhido(), "")
	assert_eq(Instrumentos.para(null), "piano", "Prática parada")
	assert_eq(Instrumentos.para(SequencePresets.by_id("curto")), "piano", "sequência da Prática")
	assert_eq(Instrumentos.para(LevelCatalog.by_id(CADERNO)), "violin", "caderno")
	assert_eq(Instrumentos.para(LevelCatalog.by_id(CENA_DE_CELLO)), "cello", "cena da história")
	assert_eq(Instrumentos.dos_cadernos(), "violin")

## A linha do Diário diz o instrumento dos cadernos: vale enquanto todos forem de violino.
func test_every_notebook_is_written_for_the_violin():
	var fora := LevelCatalog.ALL.filter(func(n): return n.chapter >= 101 and n.instrument != "violin")
	assert_eq(fora.map(func(n): return n.id), [])

func test_a_choice_rules_the_notebooks_and_free_practice_and_not_the_story():
	Instrumentos.escolher("flute")
	assert_eq(Instrumentos.para(null), "flute")
	assert_eq(Instrumentos.para(SequencePresets.by_id("curto")), "flute")
	assert_eq(Instrumentos.para(LevelCatalog.by_id(CADERNO)), "flute")
	assert_eq(Instrumentos.dos_cadernos(), "flute")
	for nivel in LevelCatalog.ALL:
		if nivel.chapter < 101:
			assert_eq(Instrumentos.para(nivel), nivel.instrument, "história: %s" % nivel.id)

func test_the_choice_is_saved():
	Instrumentos.escolher("guitar")
	SaveManager.load_data()
	assert_eq(Instrumentos.escolhido(), "guitar")

func test_an_unknown_saved_value_counts_as_no_choice():
	for valor in ["banjo", 3, null]:
		SaveManager.set_preference(Instrumentos.PREFERENCIA, valor)
		assert_eq(Instrumentos.escolhido(), "", str(valor))
		assert_eq(Instrumentos.para(LevelCatalog.by_id(CADERNO)), "violin", str(valor))
	Instrumentos.escolher("banjo")
	assert_eq(Instrumentos.escolhido(), "", "escolher o que não existe não grava")

func test_the_five_instruments_are_the_ones_the_game_can_play():
	assert_eq(Instrumentos.ORDEM, ["piano", "violin", "cello", "flute", "guitar"])
	assert_eq(Instrumentos.ORDEM.map(func(i): return Instrumentos.NOMES[i]),
		["Piano", "Violino", "Violoncelo", "Flauta", "Violão"])
	for id in Instrumentos.ORDEM:
		assert_has(AudioManager.VALID_INSTRUMENTS, id)

# --- A folha ------------------------------------------------------------------

const FOLHA := "res://scripts/FolhaDeInstrumento.gd"

## A folha sozinha numa tela de 720x1280, aberta em `atual`.
func _folha(atual := "piano") -> Control:
	var tela := SubViewport.new()
	tela.size = Vector2i(720, 1280)
	add_child_autofree(tela)
	var folha: Control = load(FOLHA).new(atual)
	tela.add_child(folha)
	return folha

## Instrumento do som que está tocando (o cache de notas separa por instrumento).
## Depois de lido, o som é parado: a próxima pergunta não herda este.
func _ouvido() -> String:
	var player: AudioStreamPlayer = AudioManager._current_player
	var instrumento := ""
	if player != null:
		for chave in AudioManager._note_stream_cache:
			if AudioManager._note_stream_cache[chave] == player.stream:
				instrumento = chave.get_slice("|", 0)
	AudioManager._stop_current()
	return instrumento

## A marca são as duas coisas à vista: a palavra e o check.
func _marcada(linha: Button) -> bool:
	var palavra := linha.find_children("*", "Label", true, false).any(
		func(l): return l.text == "Escolhido" and l.is_visible_in_tree())
	var check := linha.find_children("*", "Control", true, false).any(
		func(c): return c.get("glifo") == &"check" and c.is_visible_in_tree())
	return palavra and check

func test_the_sheet_lists_five_big_rows_and_marks_the_current_one():
	var folha = _folha("violin")
	await wait_frames(3)
	assert_eq(folha.linhas.keys(), Instrumentos.ORDEM)
	for id in Instrumentos.ORDEM:
		var linha: Button = folha.linhas[id]
		assert_gte(linha.size.y, 96.0, "%s: alvo de toque" % id)
		assert_gte(linha.size.x, 600.0, "%s: a linha é larga" % id)
		assert_eq(_marcada(linha), id == "violin", "%s: marca" % id)
		assert_has(linha.find_children("*", "Label", true, false).map(func(l): return l.text),
			Instrumentos.NOMES[id])
		assert_eq(linha.find_children("*", "Control", true, false).filter(
			func(c): return c.get("glifo") == Instrumentos.GLIFOS[id]).size(), 1, "%s: o desenho" % id)
	assert_eq(folha.pronto.text, "Pronto")
	assert_true(folha.linhas["violin"].has_focus(), "o foco abre no atual")

func test_tapping_a_row_chooses_it_and_plays_a_short_sample():
	var folha = _folha("piano")
	await wait_frames(2)
	watch_signals(folha)
	folha.linhas["flute"].pressed.emit()
	assert_eq(Instrumentos.escolhido(), "flute")
	assert_signal_emitted_with_parameters(folha, "escolhido", ["flute"])
	assert_eq(_ouvido(), "flute", "a amostra")
	assert_eq(AudioManager.get_instrument(), "piano", "a amostra não troca o instrumento de quem abriu")
	assert_true(_marcada(folha.linhas["flute"]), "a marca anda")
	assert_false(_marcada(folha.linhas["piano"]))
	assert_false(folha.is_queued_for_deletion(), "a folha fica: dá para ouvir outro")

## Com o narrador ligado a amostra espera o nome ser dito, para a fala não cobrir a nota.
func test_with_the_narrator_on_the_sample_waits_for_the_name():
	var narrador := AccessibleAnnouncer.tts_enabled
	AccessibleAnnouncer.tts_enabled = true
	var folha = _folha("piano")
	await wait_frames(2)
	folha.linhas["cello"].pressed.emit()
	AccessibleAnnouncer.tts_enabled = narrador
	assert_eq(_ouvido(), "", "ainda não")
	await wait_seconds(folha.ESPERA_DA_FALA + 0.3)
	assert_eq(_ouvido(), "cello")

func test_the_sheet_speaks_what_it_is_and_each_row():
	var folha = _folha("violin")
	await wait_frames(3)
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Escolha o instrumento. Toque para ouvir e escolher. Foco em Violino, escolhido.")
	folha.linhas["cello"].grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Violoncelo. Botão 3 de 5.")
	folha.linhas["violin"].grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Violino. Botão 2 de 5, escolhido.")
	folha.pronto.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Pronto. Fecha a escolha de instrumento. Botão.")
	folha.linhas["cello"].pressed.emit()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Violoncelo, escolhido.")

func test_done_closes_the_sheet():
	var folha = _folha("piano")
	await wait_frames(2)
	watch_signals(folha)
	folha.pronto.pressed.emit()
	assert_signal_emitted(folha, "fechada")
	assert_true(folha.is_queued_for_deletion())
	assert_eq(AccessibleAnnouncer._last_announced_text, "Instrumento: Piano.")

## Voltar do Android, Esc, B do controle e P: fecham a folha e não passam adiante.
func test_back_and_pause_close_the_sheet():
	for evento in _voltas():
		var folha = _folha("piano")
		await wait_frames(2)
		watch_signals(folha)
		folha.get_viewport().push_input(evento)
		assert_signal_emitted(folha, "fechada", evento.as_text())
		assert_true(folha.get_viewport().is_input_handled(), evento.as_text())
	var folha = _folha("piano")
	await wait_frames(2)
	watch_signals(folha)
	assert_true(folha.is_in_group(SceneManager.BACK_GROUP))
	folha.handle_go_back()
	assert_signal_emitted(folha, "fechada")

func _voltas() -> Array[InputEvent]:
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	var p := InputEventKey.new()
	p.keycode = KEY_P
	p.physical_keycode = KEY_P
	p.pressed = true
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	return [esc, p, b]

# --- A linha nos cadernos -----------------------------------------------------

const DiarioScene := preload("res://scenes/LevelSelectScreen.tscn")

func _diario(altura := 1280) -> Control:
	var tela := SubViewport.new()
	tela.size = Vector2i(720, altura)
	add_child_autofree(tela)
	SceneManager.level_left = ""
	var diario: Control = DiarioScene.instantiate()
	tela.add_child(diario)
	return diario

## A folha aberta sobre `tela`, ou null.
func _folha_aberta(tela: Node) -> Control:
	for filho in tela.get_children():
		if not filho.is_queued_for_deletion() and filho.get_script() == load(FOLHA):
			return filho
	return null

func _textos(botao: Button) -> Array:
	return botao.find_children("*", "Label", true, false).map(func(l): return l.text)

func test_the_line_is_only_on_the_notebooks_tab():
	var d = _diario()
	await wait_frames(3)
	assert_false(d._linha.is_visible_in_tree(), "Capítulos")
	d._abas.botoes[2].button_pressed = true
	assert_false(d._linha.is_visible_in_tree(), "Em teste")
	d._abas.botoes[1].button_pressed = true
	await wait_frames(3)
	assert_true(d._linha.is_visible_in_tree(), "Cadernos")
	assert_has(_textos(d._linha), "Instrumento")
	assert_has(_textos(d._linha), "Violino")
	assert_has(_textos(d._linha), "Trocar")
	var linha: Rect2 = d._linha.get_global_rect()
	assert_gte(linha.size.y, 96.0, "alvo de toque")
	# As abas pedem 97 de altura (margens do tema): o vão é o mesmo que a lista já tinha.
	assert_almost_eq(linha.position.y - d._abas.get_global_rect().end.y, 16.0, 1.0, "abaixo das abas")
	assert_false(linha.intersects(d._scroll.get_global_rect()), "a lista começa depois dela")

func test_leaving_the_notebooks_gives_the_list_its_place_back():
	var d = _diario()
	await wait_frames(3)
	var antes: Rect2 = d._scroll.get_global_rect()
	d._abas.botoes[1].button_pressed = true
	d._abas.botoes[0].button_pressed = true
	await wait_frames(3)
	assert_eq(d._scroll.get_global_rect(), antes)

func test_the_line_opens_the_sheet_and_says_the_choice():
	var d = _diario()
	await wait_frames(3)
	d._abas.botoes[1].button_pressed = true
	await wait_frames(2)
	d._linha.pressed.emit()
	await wait_frames(2)
	var folha = _folha_aberta(d)
	assert_not_null(folha)
	assert_eq(folha.atual, "violin", "sem escolha, a marca é a do que vai soar")
	d._linha.pressed.emit()
	assert_eq(d.get_children().filter(func(c): return c.get_script() == load(FOLHA)).size(), 1,
		"uma folha só")
	folha.linhas["flute"].pressed.emit()
	assert_has(_textos(d._linha), "Flauta")
	assert_eq(AudioManager.get_instrument(), "piano", "os menus seguem no piano")
	folha.pronto.pressed.emit()
	await wait_frames(2)
	assert_null(_folha_aberta(d))
	assert_true(d._linha.has_focus(), "o foco volta à linha")

func test_back_closes_the_sheet_and_not_the_diary():
	var d = _diario()
	await wait_frames(3)
	d._abas.botoes[1].button_pressed = true
	await wait_frames(2)
	d._linha.pressed.emit()
	await wait_frames(2)
	AccessibleAnnouncer._last_announced_text = ""
	d.get_viewport().push_input(_voltas()[0])
	await wait_frames(2)
	assert_null(_folha_aberta(d), "a folha saiu")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Instrumento: Violino.",
		"o Voltar parou na folha: o Diário não foi para o menu")

func test_the_line_speaks_on_focus_and_keeps_its_place_in_the_order():
	var d = _diario()
	await wait_frames(3)
	d._abas.botoes[1].button_pressed = true
	await wait_frames(3)
	d._linha.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Instrumento: Violino. Trocar. Botão.")
	assert_eq(d._abas.botoes[2].find_next_valid_focus(), d._linha, "Tab: das abas para a linha")
	assert_true(d._cards_container.is_ancestor_of(d._linha.find_next_valid_focus()),
		"e dela para os cartões")
	assert_eq(d._linha.find_valid_focus_neighbor(SIDE_TOP).get_parent(), d._abas, "seta para cima")
	assert_true(d._cards_container.is_ancestor_of(d._linha.find_valid_focus_neighbor(SIDE_BOTTOM)),
		"seta para baixo")
	assert_eq(d._abas.botoes[1].find_valid_focus_neighbor(SIDE_BOTTOM), d._linha, "das abas, para baixo")

func test_coming_back_from_a_notebook_shows_the_line_with_the_choice():
	Instrumentos.escolher("cello")
	var tela := SubViewport.new()
	tela.size = Vector2i(720, 1280)
	add_child_autofree(tela)
	SceneManager.level_left = CADERNO
	var d: Control = DiarioScene.instantiate()
	tela.add_child(d)
	await wait_frames(4)
	assert_true(d._linha.is_visible_in_tree())
	assert_has(_textos(d._linha), "Violoncelo")

# --- Na Prática Livre ---------------------------------------------------------

const PlaygroundScene := preload("res://scenes/Playground.tscn")

## A partida numa tela de 720 por `altura`: a Prática Livre, ou a cena `fase`.
func _jogo(fase := "", altura := 1280) -> Node:
	var tela := SubViewport.new()
	tela.size = Vector2i(720, altura)
	add_child_autofree(tela)
	LevelManager.is_sandbox = fase == ""
	if fase != "":
		LevelManager.select_level(fase)
	var p: Node = PlaygroundScene.instantiate()
	tela.add_child(p)
	return p

func test_on_a_tall_screen_the_practice_strip_opens_with_the_whole_line():
	for modo in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(modo)
		var p = _jogo("", 1600)
		await wait_frames(3)
		var linha: Button = p._hud._linha
		assert_true(linha.is_visible_in_tree(), "modo %d" % modo)
		assert_eq(p._hud._top_panel.get_child(0), linha, "no alto da faixa, modo %d" % modo)
		assert_eq(_textos_visiveis(linha), ["Instrumento", "Piano", "Trocar"], "modo %d" % modo)
		assert_eq(linha.get_global_rect(), Rect2(16, 142, 688, 96), "modo %d" % modo)
		assert_eq(p._hud._row1.get_global_rect(), Rect2(16, 246, 688, 96), "vão de 8, modo %d" % modo)
		_encerrar(p)

func test_the_practice_opens_on_the_choice():
	Instrumentos.escolher("guitar")
	var p = _jogo()
	await wait_frames(2)
	assert_has(_textos(p._hud._linha), "Violão")
	p._on_note_triggered("D4")
	assert_eq(_ouvido(), "guitar", "nota solta")
	p._begin_preset("curto", 0)
	p._conductor._advance()
	assert_eq(_ouvido(), "guitar", "sequência")

func test_changing_in_the_middle_applies_to_the_next_notes_without_restarting():
	var p = _jogo()
	await wait_frames(2)
	p._begin_preset("curto", 0)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	p._on_note_triggered(c._preset.notes[0])
	var fase: int = c.phase
	var indice: int = c._index
	var casa: Vector2i = p._character.grid_position
	p._hud._linha.pressed.emit()
	await wait_frames(2)
	var folha = _folha_aberta(p.get_node("UI"))
	assert_not_null(folha)
	assert_eq(folha.atual, "piano")
	assert_true(c._timer.paused, "a partida espera")
	folha.linhas["violin"].pressed.emit()
	AudioManager._stop_current()
	folha.pronto.pressed.emit()
	await wait_frames(2)
	assert_false(c._timer.paused, "e volta a andar")
	assert_has(_textos(p._hud._linha), "Violino")
	assert_eq([c.phase, c._index, p._character.grid_position], [fase, indice, casa], "nada recomeça")
	p._on_note_triggered(c._preset.notes[indice])
	assert_eq(_ouvido(), "violin")

func test_back_in_practice_closes_the_sheet_instead_of_pausing():
	var p = _jogo()
	await wait_frames(2)
	for evento in _voltas():
		p._hud._linha.pressed.emit()
		await wait_frames(2)
		p.get_viewport().push_input(evento)
		await wait_frames(2)
		assert_null(_folha_aberta(p.get_node("UI")), evento.as_text())
		assert_null(p._pause_modal, evento.as_text())
	assert_true(p._hud._linha.has_focus(), "o foco volta à linha")

func test_the_pause_that_comes_by_itself_closes_the_sheet():
	var p = _jogo()
	await wait_frames(2)
	p._begin_preset("curto", 0)
	p._hud._linha.pressed.emit()
	await wait_frames(2)
	p._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait_frames(2)
	assert_null(_folha_aberta(p.get_node("UI")))
	assert_not_null(p._pause_modal)
	assert_true(p._conductor._timer.paused)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Pausado")

## A contagem de "Retomando" solta o jogo no fim. Aberta durante ela, a folha a cancela.
func test_opening_the_sheet_during_the_countdown_keeps_the_game_waiting():
	var p = _jogo()
	await wait_frames(2)
	p._begin_preset("longo", 0)
	var c = p._conductor
	p._on_pause_requested()
	p._on_resume_from_pause()
	p._hud._linha.pressed.emit()
	await wait_seconds(1.5)  # a contagem dura 0,8 s
	assert_true(c._timer.paused, "a contagem não solta o jogo atrás da folha")
	assert_eq(c._preview_index, 0, "a melodia não anda")
	_folha_aberta(p.get_node("UI")).pronto.pressed.emit()
	assert_false(c._timer.paused, "fechada a folha, o jogo anda")

## Em 16:9 a linha vira um botão na linha do Caminho, em todos os controles.
func test_on_a_low_screen_the_instrument_joins_the_path_row():
	for modo in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(modo)
		var q = _jogo()
		await wait_frames(3)
		var da_vez: Button = q._hud._linha
		assert_true(da_vez.is_visible_in_tree(), "modo %d" % modo)
		assert_eq(da_vez.get_parent(), q._hud._row1, "modo %d" % modo)
		assert_eq(_textos_visiveis(da_vez), ["Trocar"], "modo %d" % modo)
		assert_eq(q._hud._top_panel.get_global_rect(), Rect2(16, 142, 688, 200), "modo %d" % modo)
		_encerrar(q)
	var p = _jogo()
	await wait_frames(2)
	var hud = p._hud
	var linha: Button = hud._linha
	assert_eq(linha.get_parent(), hud._row1, "na linha do Caminho")
	assert_eq(linha.get_index(), 0, "antes dele, na ordem do Tab")
	var botao := linha.get_global_rect()
	assert_gte(minf(botao.size.x, botao.size.y), 96.0, "alvo de toque")
	assert_eq(hud._top_panel.get_global_rect(), Rect2(16, 142, 688, 200), "duas linhas, sem estourar a largura")
	assert_eq(hud._row1.get_global_rect(), Rect2(16, 142, 688, 96))
	assert_false(botao.intersects(hud._preset_opt.get_global_rect()))
	assert_eq(_textos_visiveis(linha), ["Trocar"], "o desenho e a palavra")
	assert_eq(linha.accessibility_name, "Instrumento: Piano. Trocar. Botão.")
	var desenho: Control = linha.find_children("*", "Control", true, false).filter(
		func(n): return n.get("glifo") == &"piano")[0]
	assert_eq(desenho.size.x, desenho.size.y, "o desenho não estica")
	assert_true(botao.encloses(desenho.get_global_rect()), "e cabe no botão")
	assert_eq(linha.find_valid_focus_neighbor(SIDE_TOP), hud._pause_btn, "para cima, a Pausa")
	assert_eq(linha.find_valid_focus_neighbor(SIDE_RIGHT), hud._preset_opt)
	assert_eq(hud._preset_opt.find_valid_focus_neighbor(SIDE_LEFT), linha)
	assert_eq(hud._mode_seg.botoes[0].find_valid_focus_neighbor(SIDE_TOP), linha)
	linha.pressed.emit()
	await wait_frames(2)
	var folha = _folha_aberta(p.get_node("UI"))
	folha.linhas["cello"].pressed.emit()
	folha.pronto.pressed.emit()
	await wait_frames(2)
	assert_eq(linha.accessibility_name, "Instrumento: Violoncelo. Trocar. Botão.")
	assert_true(linha.has_focus(), "o foco volta ao botão")
	# Com altura, a linha inteira volta ao alto da faixa. O painel de resultado aberto segue
	# alcançável pelas setas.
	hud.show_stats({"first_try_hits": 1, "total_trips": 0, "elapsed_sec": 1.0})
	var folgado := HudLayout.compute(Vector2(720, 1600), 0.0, 0.0,
		InputModeSettings.mode, false, true)
	hud.place(folgado.pause, folgado.practice_bar, folgado.practice_vao, folgado.practice_compact)
	await wait_frames(2)
	assert_eq(linha.get_parent(), hud._top_panel)
	assert_eq(linha.get_global_rect(), Rect2(16, 142, 688, 96))
	assert_eq(_textos_visiveis(linha), ["Instrumento", "Violoncelo", "Trocar"])
	assert_eq(linha.find_valid_focus_neighbor(SIDE_BOTTOM), hud._preset_opt)
	assert_eq(hud._preset_opt.find_valid_focus_neighbor(SIDE_LEFT), hud._preset_opt)
	assert_eq(hud._start_btn.find_valid_focus_neighbor(SIDE_BOTTOM), hud._again_btn, "até o Repetir")

## Tira a partida de `_jogo` da árvore antes de abrir a próxima.
func _encerrar(p: Node) -> void:
	p.get_parent().remove_child(p)
	p.free()

func _textos_visiveis(botao: Button) -> Array:
	return botao.find_children("*", "Label", true, false).filter(
		func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

func test_the_story_keeps_its_instrument_and_the_notebooks_follow_the_choice():
	Instrumentos.escolher("flute")
	var p = _jogo(CENA_DE_CELLO)
	await wait_frames(2)
	assert_eq(AudioManager.get_instrument(), "cello")
	assert_false(p._hud._linha.is_visible_in_tree(), "na campanha não há linha")
	p.get_parent().remove_child(p)
	p.free()
	assert_eq(AudioManager.get_instrument(), "piano", "os menus voltam ao piano")
	_jogo(CADERNO)
	await wait_frames(2)
	assert_eq(AudioManager.get_instrument(), "flute")

# Em 16:9 a faixa tem a altura de antes da linha do instrumento, e a sala é enquadrada como antes.
# Nas telas altas a linha cobre 104 px a mais do alto: o cômodo desce o que dá sem entrar nos
# controles, e o resto é parede atrás da faixa.

## Onde um ponto do mundo cai na tela, com a câmera onde ela quer estar.
func _na_tela(p, mundo: Vector2) -> Vector2:
	return (mundo - p._camera_target()) * p._camera.zoom + p.get_viewport_rect().size * 0.5

## O losango do chão do quarto na tela: fundo, direita, frente e esquerda.
func _chao_do_quarto(p) -> PackedVector2Array:
	var para := func(casa: Vector2i, canto: Vector2): \
		return _na_tela(p, p._character.grid_to_world(casa) + canto)
	return PackedVector2Array([para.call(Vector2i(1, 1), Vector2(0, -16)),
		para.call(Vector2i(6, 1), Vector2(32, 0)), para.call(Vector2i(6, 6), Vector2(0, 16)),
		para.call(Vector2i(1, 6), Vector2(-32, 0))])

func _por_cima(chao: PackedVector2Array, r: Rect2) -> bool:
	return not Geometry2D.intersect_polygons(chao, PackedVector2Array([r.position,
		Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])).is_empty()

func test_on_a_low_screen_the_room_is_framed_in_the_whole_board():
	for modo in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(modo)
		var p = _jogo()
		await wait_frames(2)
		assert_eq(p._quadro_da_sala(p.board_rect()), p.board_rect(), "modo %d" % modo)
		_encerrar(p)

func test_on_a_tall_screen_the_room_is_framed_higher_than_the_shorter_board():
	var p = _jogo("", 1600)
	await wait_frames(2)
	var quadro: Rect2 = p._quadro_da_sala(p.board_rect())
	assert_eq(quadro.position.y, p.board_rect().position.y - 64.0, "104 da linha menos os 40 que o chão desce")
	assert_eq(quadro.size.y, p.board_rect().size.y + 104.0)

func test_the_room_goes_down_as_far_as_the_wheel_controls_allow():
	var p = _jogo()
	await wait_frames(2)
	var chao := _chao_do_quarto(p)
	var controles: Array = p._layout.action_buttons + [p._layout.wheel, p._layout.replay]
	for r: Rect2 in controles:
		assert_false(_por_cima(chao, r.grow(-2.0)), "o chão do quarto entrou num controle: %s" % r)
	var faixa: Rect2 = p._hud._top_panel.get_global_rect()
	assert_gte(chao[0].y - faixa.end.y, 40.0, "sobra parede à vista no canto do fundo")
	var pes := _na_tela(p, p._character.position)
	assert_gte(pes.y - 115.0, faixa.end.y, "Arthur inteiro abaixo da faixa")

## Com o teclado o Ouvir sobe até a beira do tabuleiro: o cômodo fica onde estava.
func test_with_the_piano_the_room_stays_clear_of_the_listen_button():
	InputModeSettings.set_mode(InputModeSettings.Mode.PIANO)
	var p = _jogo()
	await wait_frames(2)
	var chao := _chao_do_quarto(p)
	for r: Rect2 in [p._layout.replay, p._layout.piano]:
		assert_false(_por_cima(chao, r.grow(-2.0)), "o chão do quarto entrou num controle: %s" % r)

## No braço sobra altura: o quarto inteiro, parede e tudo, fica abaixo da faixa.
func test_with_the_arm_the_whole_room_is_below_the_strip():
	InputModeSettings.set_mode(InputModeSettings.Mode.PITCH_SCROLL)
	var p = _jogo()
	await wait_frames(2)
	var alto: float = _na_tela(p, p._room_rect().position).y
	assert_gte(alto, p._hud._top_panel.get_global_rect().end.y)

func test_at_the_back_of_the_room_arthur_stays_below_the_strip():
	var p = _jogo()
	await wait_frames(2)
	var canto := Vector2i(1, 1)  # a primeira casa do quarto, junto das duas paredes
	p._character.grid_position = canto
	p._character.position = p._character.grid_to_world(canto)
	var pes := _na_tela(p, p._character.position)
	assert_gte(pes.y - 115.0, p._hud._top_panel.get_global_rect().end.y)

# --- A lista mais curta -------------------------------------------------------

## Os Cadernos com `feitas` lembranças afinadas, numa tela de 720 por `altura`, já rolados.
func _diario_com(feitas: int, altura: int) -> Control:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	var cadernos := LevelCatalog.ALL.filter(func(n): return n.chapter >= 101)
	if feitas < 0:  # contadas do fim
		feitas += cadernos.size()
	for i in feitas:
		SaveManager.record_level_completion(cadernos[i].id, 2, 20.0, 0, 5)
		SaveManager.unlock_level(cadernos[i + 1].id)
	var d = _diario(altura)
	d._abas.botoes[1].button_pressed = true
	for i in 8:
		await get_tree().process_frame
	return d

## Com a linha, a lista é mais curta e rola mais. Rolada, ela abre no começo de um item: nenhum
## título ou cartão pela metade logo abaixo da linha, e a próxima inteira à vista. Com só a última
## por afinar (-1) ela está no fim da lista, onde o começo do item passa do que dava para rolar.
func test_the_list_opens_at_the_start_of_an_item_with_the_next_one_whole():
	for caso: Array in [[2, 1280], [3, 1280], [4, 1280], [12, 1280], [36, 1280], [-1, 1280],
			[3, 1600], [4, 1600], [6, 1600], [8, 1600], [10, 1600], [12, 1600], [36, 1600], [-1, 1600]]:
		var d = await _diario_com(caso[0], caso[1])
		var what := "%d afinadas em %d" % caso
		var janela: Rect2 = d._scroll.get_global_rect()
		assert_true(janela.encloses(d._first_focusable.get_global_rect()), "%s: a próxima inteira" % what)
		for item: Control in d._cards_container.get_children():
			var r := item.get_global_rect()
			assert_false(r.position.y < janela.position.y and r.end.y > janela.position.y,
				"%s: item cortado no alto (%d px de fora)" % [what, janela.position.y - r.position.y])
		d.get_parent().queue_free()

## Onde o nome do caderno cabe junto com a próxima, é por ele que a lista abre.
func test_the_list_opens_on_the_notebook_name_when_it_fits():
	for caso: Array in [[0, 1280], [1, 1280], [2, 1600], [3, 1600]]:
		var d = await _diario_com(caso[0], caso[1])
		assert_eq(d._scroll.scroll_vertical, 0, "%d afinadas em %d" % caso)
		d.get_parent().queue_free()

## No fim, a lista ganha só o que falta para abrir no primeiro item que der: menos que um cartão. A
## folga sai quando se troca de aba.
func test_the_room_added_at_the_end_of_the_list_is_small_and_leaves_with_the_tab():
	var d = await _diario_com(-1, 1280)
	var folga: int = d._scroll.margem.get_theme_constant("margin_bottom") - 8
	assert_lt(float(folga), d._first_focusable.size.y, "vazio embaixo da última")
	d._abas.botoes[0].button_pressed = true
	await wait_frames(3)
	assert_eq(d._scroll.margem.get_theme_constant("margin_bottom"), 8)
