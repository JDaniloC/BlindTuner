extends GutTest
## A confiança do Arthur na partida: o que se vê, se ouve e se toca.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
const Confianca := preload("res://scripts/Confianca.gd")
const Destaque := preload("res://scripts/DicaDestaque.gd")
const SAVE_DE_TESTE := "user://test_confianca_partida_save.json"
const Modos := InputModeSettings.Mode

var _fase_antes = null
var _sandbox_antes := true

func before_each():
	_fase_antes = LevelManager.current_level
	_sandbox_antes = LevelManager.is_sandbox
	SaveManager.save_file_path = SAVE_DE_TESTE
	SaveManager.load_data()
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(Modos.JOYSTICK)

func after_each():
	if FileAccess.file_exists(SAVE_DE_TESTE):
		DirAccess.remove_absolute(SAVE_DE_TESTE)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _fase_antes
	LevelManager.is_sandbox = _sandbox_antes
	InputModeSettings.set_mode(Modos.JOYSTICK)
	CueSettings.set_level(0)

## A partida da fase, já na vez do jogador (sem o bilhete).
func _jogar(fase: String) -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	LevelManager.is_sandbox = false
	LevelManager.select_level(fase)
	var lvl = LevelCatalog.by_id(fase)
	p._begin_preset(fase, lvl.default_cue_level, InputModeSettings.mode)
	_ate_a_vez(p)
	return p

func _ate_a_vez(p) -> void:
	for i in range(p._conductor._preset.notes.size() + 1):
		p._conductor._advance()

## Uma nota de movimento diferente da pedida.
func _errada(p) -> String:
	var pedida: String = p._conductor._preset.notes[p._conductor._index]
	return "D4" if pedida != "D4" else "F4"

## Toca uma nota errada `vezes` vezes, deixando o tropeço passar.
func _errar(p, vezes: int) -> void:
	for i in range(vezes):
		p._character._exit_trip()
		p._on_note_triggered(_errada(p))
	p._character._exit_trip()

func _passo(p) -> void:
	p._apoio.barra.passo_btn.pressed.emit()

# --- Onde o medidor e a ajuda aparecem ----------------------------------------

func test_na_historia_ha_medidor_cheio_e_ouvir_a_frase():
	var p = _jogar("ch1_tempo_partitura")
	assert_true(p._apoio.medidor.visible)
	assert_eq(p._apoio.medidor.valor, 5)
	assert_true(p._apoio.barra.visible)
	assert_true(p._apoio.barra.frase_btn.visible)
	assert_false(p._apoio.barra.passo_btn.visible)
	assert_false(p._apoio.barra.dica_btn.visible)

func test_nos_cadernos_e_nas_aulas_ha_ajuda_sem_medidor():
	for fase in ["arcade_suzuki_1_1_1", "hist_plim_plim"]:
		var p = _jogar(fase)
		assert_false(p._apoio.medidor.visible, fase)
		assert_true(p._apoio.barra.visible, fase)

func test_na_pratica_livre_nada_aparece():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset("curto", 0)
	assert_false(p._apoio.medidor.visible)
	assert_false(p._apoio.barra.visible)
	assert_eq(p._layout.board, HudLayout.compute(p.get_viewport_rect().size, 0, 0, Modos.JOYSTICK, false, true).board)

func test_os_alvos_tem_96_e_nao_cobrem_os_controles():
	for modo in [Modos.JOYSTICK, Modos.PIANO, Modos.PITCH_SCROLL]:
		var l := HudLayout.compute(Vector2(720, 1280), 0, 0, modo, false, false, true)
		var ajuda: Rect2 = l.help
		assert_gte(ajuda.size.y, HudLayout.TARGET)
		assert_lte(l.board.end.y, ajuda.position.y, "o tabuleiro termina acima da ajuda (modo %d)" % modo)
		var outros: Array = [l.replay]
		match modo:
			# O adesivo com o nome da nota passa 18 do topo das ações.
			Modos.JOYSTICK: outros.append_array([l.wheel, l.actions.grow_side(SIDE_TOP, 18.0)])
			Modos.PIANO: outros.append(l.piano)
			Modos.PITCH_SCROLL: outros.append(l.pitch)
		for r: Rect2 in outros:
			# Errar o passo pode encerrar a fase: folga entre ele e o que se toca sem medo.
			assert_false(ajuda.grow(15.0).intersects(r), "ajuda colada em %s no modo %d" % [r, modo])
		assert_false(l.meter.intersects(l.pause))
		assert_gte(l.meter.size.x, HudLayout.TARGET)
		assert_gte(l.meter.size.y, HudLayout.TARGET)

func test_ao_lado_do_braco_os_botoes_nao_se_encavalam():
	InputModeSettings.set_mode(Modos.PITCH_SCROLL)
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	await wait_frames(2)
	var barra = p._apoio.barra
	assert_lte(barra.frase_btn.get_rect().end.x, barra.dica_btn.position.x)
	assert_lte(barra.dica_btn.get_rect().end.x, barra.passo_btn.position.x)
	assert_lte(barra.passo_btn.get_global_rect().end.x, p._pitch_scroll_input.global_position.x)
	for botao: Button in [barra.frase_btn, barra.dica_btn, barra.passo_btn]:
		assert_eq(botao.size.y, HudLayout.HELP_HEIGHT, botao.text)

func test_os_botoes_da_ajuda_ficam_no_lugar_e_tem_o_tamanho():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	await wait_frames(2)
	var barra = p._apoio.barra
	for botao: Button in [barra.frase_btn, barra.dica_btn, barra.passo_btn]:
		assert_true(botao.visible)
		assert_gte(botao.size.x, 96.0, botao.text)
		assert_eq(botao.size.y, HudLayout.HELP_HEIGHT, botao.text)
	assert_lte(barra.frase_btn.get_rect().end.x, barra.dica_btn.position.x)
	assert_lte(barra.dica_btn.get_rect().end.x, barra.passo_btn.position.x)
	var onde: float = barra.passo_btn.position.x
	p._apoio.barra.dica_btn.pressed.emit()
	assert_false(barra.dica_btn.visible, "uma dica por fase")
	assert_eq(barra.passo_btn.position.x, onde)

# --- O que o jogador vê e ouve a cada erro -------------------------------------

func test_a_voz_diz_o_humor_e_o_rosto_muda():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 1)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Arthur está tranquilo.")
	assert_eq(p._apoio.medidor.valor, 4)
	p._character_portrait.reset()
	assert_eq(p._character_portrait._texture_rect.texture,
		load("res://assets/sprites/pipeline/character/portrait_idle_98x98.png"))
	_errar(p, 1)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Arthur está em dúvida.")
	p._character_portrait.reset()
	assert_eq(p._character_portrait._texture_rect.texture,
		load("res://assets/sprites/pipeline/character/portrait_confused_98x98.png"))

func test_tocar_no_medidor_diz_a_confianca():
	var p = _jogar("ch1_tempo_partitura")
	p._apoio.medidor.pressed.emit()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Confiança do Arthur: confiante, 5 de 5.")

func test_no_segundo_erro_o_sentido_aparece_mesmo_na_fase_so_com_cor():
	var p = _jogar("hist_bengala_no_cabide")
	_errar(p, 1)
	assert_false(p._note_panel._error_row.visible, "no primeiro, a fase só com cor não diz o sentido")
	_errar(p, 1)
	assert_true(p._note_panel._error_row.visible)
	assert_string_contains(p._note_panel._guide_lbl.text, "mais")

func test_no_segundo_erro_a_apertada_soa_antes_da_pedida():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 2)
	await wait_seconds(p._conductor.CUE_GAP_AFTER_USER_SEC + 0.2)
	assert_eq(p._note_panel._last_note, "D4" if p._conductor._preset.notes[0] != "D4" else "F4")
	await wait_seconds(p._conductor.CUE_GAP_AFTER_USER_SEC)
	assert_eq(p._note_panel._last_note, p._conductor._preset.notes[0])

# --- Testar antes de pisar -----------------------------------------------------

func test_no_teste_tocar_so_aponta():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	assert_true(p._apoio.barra.passo_btn.visible)
	assert_eq(p._note_panel._badge_label.text, "TESTAR")
	var casa: Vector2i = p._character.grid_position
	for nota in ["C4", "D4", "E4", "F4", "Fs4", "G4", "Ds4", "Cs4"]:
		p._on_note_triggered(nota)
		assert_eq(p._character.grid_position, casa, nota)
		assert_eq(p._character._last_direction, NoteMapping.direction_for(nota), nota)
		assert_false(p._character.is_tripping(), nota)
	assert_string_starts_with(String(p._character._animated_sprite.animation), "attack_")

func test_antes_do_cabide_ele_estende_a_mao():
	var p = _jogar("hist_quantos_degraus")
	_errar(p, 3)
	p._on_note_triggered("E4")
	assert_string_starts_with(String(p._character._animated_sprite.animation), "interact_")

func test_no_teste_a_nota_de_acao_nao_faz_o_gesto_de_acao():
	for modo in [Modos.JOYSTICK, Modos.PIANO, Modos.PITCH_SCROLL]:
		InputModeSettings.set_mode(modo)
		var p = _jogar("ch1_tempo_partitura")
		_errar(p, 3)
		watch_signals(p._character)
		for nota in ["Gs4", "A4", "As4", "B4"]:
			match modo:
				Modos.JOYSTICK: p._special_actions.note_triggered.emit(nota)
				Modos.PIANO: p._piano_input.note_triggered.emit(nota)
				Modos.PITCH_SCROLL: p._pitch_scroll_input.note_triggered.emit(nota)
		assert_signal_not_emitted(p._character, "action_performed")
		assert_signal_not_emitted(p._character, "armed_state_changed")
		assert_signal_not_emitted(p._character, "tactile_pulse_requested")
		assert_eq(p._conductor.confianca.nota_testada, "B4")

func test_no_braco_o_passo_pinta_a_marca_da_nota_dada():
	InputModeSettings.set_mode(Modos.PITCH_SCROLL)
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	var certa: String = p._conductor._preset.notes[0]
	p._on_note_triggered(certa)
	p._pitch_scroll_input.acender("", null)
	_passo(p)
	assert_eq(p._pitch_scroll_input._nota_acesa, certa)

func test_dar_o_passo_certo_anda():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	var casa: Vector2i = p._character.grid_position
	var certa: String = p._conductor._preset.notes[0]
	p._on_note_triggered(certa)
	assert_eq(p._character.grid_position, casa)
	_passo(p)
	assert_eq(p._character.grid_position, casa + NoteMapping.direction_for(certa))
	assert_eq(p._conductor._index, 1)
	assert_false(p._apoio.barra.passo_btn.visible)
	assert_eq(p._note_panel._badge_label.text, "SUA VEZ")

func test_dar_o_passo_sem_testar_pede_uma_nota():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	_passo(p)
	assert_eq(AccessibleAnnouncer._last_announced_text, "Toque uma nota primeiro.")
	assert_eq(p._conductor.confianca.valor, 2)
	assert_eq(p._conductor.phase, p._conductor.Phase.CALL)

# --- A dica ---------------------------------------------------------------------

func test_a_dica_destaca_o_controle_certo_e_fala_onde_fica():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	p._apoio.barra.dica_btn.pressed.emit()
	var destaque = p._joystick.find_child("DicaDestaque", true, false)
	assert_not_null(destaque)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Helena")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, Destaque.onde_fica("F4", Modos.JOYSTICK))
	assert_eq(p._conductor._index, 0, "a pessoa ainda toca e dá o passo")
	InputModeSettings.set_mode(Modos.PIANO)
	assert_not_null(p._piano_input.get_node_or_null("DicaDestaque"), "a dica segue o controle")
	InputModeSettings.set_mode(Modos.PITCH_SCROLL)
	assert_not_null(p._pitch_scroll_input.get_node_or_null("DicaDestaque"))
	p._on_note_triggered("F4")
	_passo(p)
	await wait_frames(2)
	assert_null(p._pitch_scroll_input.get_node_or_null("DicaDestaque"))

func test_na_roda_a_dica_fica_debaixo_da_seta_do_nome_e_da_mao():
	var p = _jogar("ch1_tempo_partitura")
	_errar(p, 3)
	p._apoio.barra.dica_btn.pressed.emit()
	var roda = p._joystick
	var destaque: Control = roda.find_child("DicaDestaque", true, false)
	assert_eq(destaque.get_parent(), roda._slices_root)
	for desenho in roda._slice_icons + roda._slice_labels:
		assert_lt(destaque.get_index(), desenho.get_index())
	for fatia in roda._slice_polygons:
		assert_gt(destaque.get_index(), fatia.get_index(), "por cima das fatias")
	assert_gt(roda._thumb.get_index(), roda._slices_root.get_index(), "a mão vem depois")

func test_onde_fica_cada_nota():
	assert_eq(Destaque.onde_fica("C4", Modos.JOYSTICK), "Na roda, em cima.")
	assert_eq(Destaque.onde_fica("D4", Modos.JOYSTICK), "Na roda, à direita.")
	assert_eq(Destaque.onde_fica("A4", Modos.JOYSTICK), "É o botão Pegar.")
	assert_eq(Destaque.onde_fica("C4", Modos.PIANO), "No piano, a tecla branca número 1, contando da esquerda.")
	assert_eq(Destaque.onde_fica("Fs4", Modos.PIANO), "No piano, a tecla preta número 3, contando da esquerda.")
	assert_eq(Destaque.onde_fica("B4", Modos.PITCH_SCROLL), "No braço, a marca 12 de 12, contando de cima.")

func test_a_dica_de_nota_de_acao_destaca_o_botao():
	var p = _jogar("ch1_tempo_partitura")
	var indice: int = p._conductor._preset.notes.find("A4")
	p._conductor._index = indice
	_errar(p, 3)
	p._apoio.barra.dica_btn.pressed.emit()
	assert_not_null(p._special_actions.get_node_or_null("DicaDestaque"))

func test_no_piano_a_dica_contorna_so_a_tecla_certa():
	InputModeSettings.set_mode(Modos.PIANO)
	var p = _jogar("ch1_tempo_partitura")
	await wait_frames(2)
	_errar(p, 3)
	p._apoio.barra.dica_btn.pressed.emit()
	var contorno: PackedVector2Array = p._piano_input.get_node("DicaDestaque").pontos
	var piano = p._piano_input
	var fa: Button = piano._buttons[piano._button_notes.find("F4")]
	assert_true(Geometry2D.is_point_in_polygon(fa.position + Vector2(fa.size.x * 0.5, fa.size.y - 20.0), contorno))
	for preta in ["Ds4", "Fs4", "Gs4"]:
		var tecla: Button = piano._buttons[piano._button_notes.find(preta)]
		for x: float in [6.0, tecla.size.x * 0.5, tecla.size.x - 6.0]:
			var ponto := tecla.position + Vector2(x, tecla.size.y * 0.5)
			assert_false(Geometry2D.is_point_in_polygon(ponto, contorno), "%s em %s" % [preta, ponto])

# --- Ouvir a frase -----------------------------------------------------------------

func test_ouvir_a_frase_segura_os_controles_e_volta():
	var p = _jogar("ch1_tempo_partitura")
	var certa: String = p._conductor._preset.notes[0]
	p._on_note_triggered(certa)
	p._apoio.barra.frase_btn.pressed.emit()
	assert_eq(p._apoio.barra.frase_btn.text, "Parar")
	assert_eq(p._note_panel._badge_label.text, "OUÇA")
	var casa: Vector2i = p._character.grid_position
	p._on_note_triggered("C4")
	assert_eq(p._character.grid_position, casa)
	assert_eq(p._conductor._stats.pitch_misses, 0)
	for i in range(p._conductor._preset.notes.size() + 1):
		p._conductor._advance()
	assert_eq(p._apoio.barra.frase_btn.text, "Ouvir a\nfrase")
	assert_eq(p._note_panel._badge_label.text, "SUA VEZ")
	assert_eq(p._conductor._index, 1)
	assert_eq(p._character.grid_position, casa)

# --- Sem confiança --------------------------------------------------------------

## Três erros e um passo errado; devolve a tela do Arthur sentado, já aberta.
func _perder(p) -> Control:
	_errar(p, 3)
	p._on_note_triggered(_errada(p))
	_passo(p)
	await wait_seconds(p._apoio.ESPERA_DO_FIM_SEC + 0.2)
	return p._apoio.tela

func test_o_passo_errado_senta_o_arthur_com_uma_fala_da_helena():
	var p = _jogar("ch1_tempo_partitura")
	var tela = await _perder(p)
	assert_not_null(tela)
	assert_string_starts_with(String(p._character._animated_sprite.animation), "crouch_")
	assert_eq(p._apoio.medidor.valor, 0)
	assert_eq(SaveManager.get_defeats("ch1_tempo_partitura"), 1)
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 0)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Helena")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, p._apoio.FALAS_DA_DERROTA[0])
	assert_false(AccessibleAnnouncer._last_announced_text.to_lower().contains("game over"))
	assert_null(tela.pular_btn, "pular só depois de três")
	await wait_seconds(0.6)
	for botao: Button in [tela.tentar_btn, tela.treinar_btn, tela.diario_btn]:
		assert_gte(botao.size.y, 96.0, botao.text)
		assert_gte(botao.size.x, 96.0, botao.text)
		assert_true(p.get_viewport_rect().encloses(botao.get_global_rect()),
			"%s fora da tela: %s" % [botao.text, botao.get_global_rect()])

func test_tentar_de_novo_recomeca_com_a_confianca_cheia():
	var p = _jogar("ch1_tempo_partitura")
	var tela = await _perder(p)
	tela.tentar_btn.pressed.emit()
	await wait_frames(2)
	assert_null(p._apoio.tela)
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
	assert_eq(p._conductor.confianca.valor, 5)
	assert_eq(p._apoio.medidor.valor, 5)
	assert_eq(p._character.grid_position, MapPresets.by_id(p._current_map_id).start_grid)

func test_treinar_o_trecho_sem_andar_e_sem_medidor():
	var p = _jogar("ch1_tempo_partitura")
	var notas: Array = p._conductor._preset.notes.duplicate()
	p._on_note_triggered(notas[0])
	var tela = await _perder(p)
	tela.treinar_btn.pressed.emit()
	await wait_frames(2)
	assert_true(p._apoio.treinando)
	assert_eq(p._conductor._preset.notes, [notas[1]])
	assert_eq(p._note_panel._title_name.text, "Treino do trecho")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Treino do trecho. Ouça e repita: aqui nada se perde.")
	assert_false(p._apoio.medidor.visible)
	_ate_a_vez(p)
	var casa: Vector2i = p._character.grid_position
	p._on_note_triggered(notas[1])
	await wait_frames(2)
	assert_eq(p._character.grid_position, casa, "no treino não se anda")
	assert_not_null(p._apoio.tela, "de volta à tela, com o trecho treinado")
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 0)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, p._apoio.FALA_DO_TREINO)
	p._apoio.tela.tentar_btn.pressed.emit()
	await wait_frames(2)
	assert_false(p._apoio.treinando)
	assert_eq(p._conductor._preset.notes, notas)
	assert_true(p._apoio.medidor.visible)

func test_na_terceira_derrota_da_para_pular():
	SaveManager.record_defeat("ch1_tempo_partitura")
	SaveManager.record_defeat("ch1_tempo_partitura")
	var p = _jogar("ch1_tempo_partitura")
	var tela = await _perder(p)
	assert_not_null(tela.pular_btn)
	await wait_seconds(0.6)
	assert_gte(tela.pular_btn.size.y, 96.0)
	assert_gte(tela.pular_btn.size.x, 96.0)

func test_nos_cadernos_o_passo_errado_so_tropeca():
	var p = _jogar("arcade_suzuki_1_1_1")
	_errar(p, 3)
	p._on_note_triggered(_errada(p))
	_passo(p)
	assert_true(p._character.is_tripping())
	assert_eq(p._conductor.phase, p._conductor.Phase.CALL)
	p._character._exit_trip()
	assert_true(p._apoio.barra.passo_btn.visible)
	await wait_seconds(p._apoio.ESPERA_DO_FIM_SEC + 0.2)
	assert_null(p._apoio.tela)
