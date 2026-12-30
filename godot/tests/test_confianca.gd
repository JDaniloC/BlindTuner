extends GutTest
## A confiança do Arthur (spec 2026-12-30): as regras, sem tela.

const Confianca := preload("res://scripts/Confianca.gd")
const ConductorScript := preload("res://scripts/Conductor.gd")
const Preset := preload("res://scripts/SequencePreset.gd")

func _preset(notes: Array) -> Resource:
	var p = Preset.new()
	p.id = "t"
	p.map_id = "quarto"
	var typed: Array[String] = []
	for n in notes:
		typed.append(n)
	p.notes = typed
	return p

## Um Conductor já na vez do jogador, com a regra pedida.
func _na_vez(notes: Array, regra: int = Confianca.Regra.HISTORIA) -> Node:
	var c = ConductorScript.new()
	add_child_autofree(c)
	c.confianca.regra = regra
	c.load_preset(_preset(notes))
	c.start()
	for i in range(notes.size() + 1):
		c._advance()
	watch_signals(c)
	return c

## Erra a nota da vez `vezes` vezes (Ré onde se pede Dó).
func _errar(c, vezes: int, errada := "D4") -> void:
	for i in range(vezes):
		c.submit_note(errada)

# --- A classe das regras ----------------------------------------------------

func test_cada_fase_comeca_com_cinco():
	var k = Confianca.new()
	assert_eq(k.valor, 5)
	assert_false(k.testando())
	assert_true(k.tem_dica)

func test_o_humor_de_cada_valor():
	for par in [[5, "confiante"], [4, "tranquilo"], [3, "em dúvida"], [2, "triste"], [1, "abatido"]]:
		assert_eq(Confianca.humor(par[0]), par[1])

func test_erros_fora_do_teste_nao_passam_de_um():
	var k = Confianca.new()
	k.regra = Confianca.Regra.HISTORIA
	for i in range(9):
		k.errar(i)
	assert_eq(k.valor, 1)

func test_quatro_de_primeira_seguidos_devolvem_um():
	var k = Confianca.new()
	k.regra = Confianca.Regra.HISTORIA
	k.errar(0)
	k.errar(0)
	assert_eq(k.valor, 3)
	for i in range(3):
		k.acertar(true)
	assert_eq(k.valor, 3, "três ainda não bastam")
	k.acertar(true)
	assert_eq(k.valor, 4)
	for i in range(3):
		k.acertar(true)
	assert_eq(k.valor, 4, "a sequência recomeça a contar depois de devolver")
	k.acertar(true)
	assert_eq(k.valor, 5)
	for i in range(8):
		k.acertar(true)
	assert_eq(k.valor, 5, "o máximo é cinco")

func test_um_acerto_que_nao_foi_de_primeira_zera_a_sequencia():
	var k = Confianca.new()
	k.regra = Confianca.Regra.HISTORIA
	k.errar(0)
	for i in range(3):
		k.acertar(true)
	k.acertar(false)
	k.acertar(true)
	assert_eq(k.valor, 4)

func test_no_estudo_a_confianca_nao_anda():
	var k = Confianca.new()
	k.regra = Confianca.Regra.ESTUDO
	for i in range(3):
		k.errar(0)
	assert_eq(k.valor, 5)
	assert_false(k.tem_medidor())
	assert_true(k.testando(), "o teste liga no terceiro erro mesmo sem medidor")

func test_sem_regra_nada_liga():
	var k = Confianca.new()
	for i in range(6):
		k.errar(0)
	assert_eq(k.valor, 5)
	assert_false(k.testando())
	assert_false(k.diz_o_sentido())

func test_a_regra_de_cada_fase():
	var antiga = LevelCatalog.by_id("ch1_tempo_partitura")
	var nova = LevelCatalog.by_id("hist_bengala_no_cabide")
	var aula = LevelCatalog.by_id("hist_plim_plim")
	var caderno = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	assert_eq(Confianca.regra_para(antiga, false), Confianca.Regra.HISTORIA)
	assert_eq(Confianca.regra_para(nova, false), Confianca.Regra.HISTORIA)
	assert_eq(Confianca.regra_para(aula, false), Confianca.Regra.ESTUDO, "as aulas da infância são o tutorial")
	assert_eq(Confianca.regra_para(caderno, false), Confianca.Regra.ESTUDO)
	assert_eq(Confianca.regra_para(antiga, true), Confianca.Regra.LIVRE, "Prática Livre: como hoje")
	assert_eq(Confianca.regra_para(SequencePresets.by_id("curto"), false), Confianca.Regra.LIVRE)

func test_antes_do_cabide_o_arthur_estende_a_mao():
	assert_false(Confianca.com_bengala(LevelCatalog.by_id("hist_plim_plim")))
	assert_false(Confianca.com_bengala(LevelCatalog.by_id("hist_quantos_degraus")))
	assert_true(Confianca.com_bengala(LevelCatalog.by_id("hist_bengala_no_cabide")))
	assert_true(Confianca.com_bengala(LevelCatalog.by_id("hist_sem_baba")))
	assert_true(Confianca.com_bengala(LevelCatalog.by_id("hist_corre_maestro")), "T07 vem depois de T04")
	assert_true(Confianca.com_bengala(LevelCatalog.by_id("ch1_tempo_partitura")))

# --- No Conductor: os erros na mesma nota -----------------------------------

func test_o_primeiro_erro_e_como_hoje():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 1)
	assert_eq(c.confianca.valor, 4)
	assert_eq(c.confianca.erros_na_nota, 1)
	assert_false(c.confianca.diz_o_sentido())
	assert_signal_emitted_with_parameters(c, "confidence_changed", [4])
	await wait_seconds(c.CUE_GAP_AFTER_USER_SEC + 0.2)
	assert_signal_not_emitted(c, "compare_note")
	assert_signal_emit_count(c, "call_cue", 1)

func test_o_segundo_erro_toca_a_apertada_e_depois_a_pedida():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 2)
	assert_true(c.confianca.diz_o_sentido())
	await wait_seconds(c.CUE_GAP_AFTER_USER_SEC + 0.2)
	assert_signal_emitted_with_parameters(c, "compare_note", ["D4", 0])
	assert_signal_not_emitted(c, "call_cue")
	await wait_seconds(c.CUE_GAP_AFTER_USER_SEC)
	assert_signal_emitted_with_parameters(c, "call_cue", ["C4", 0])

func test_o_terceiro_erro_liga_o_teste_sem_tocar_as_anteriores():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 2)
	assert_false(c.em_teste())
	_errar(c, 1)
	assert_true(c.em_teste())
	assert_signal_emitted_with_parameters(c, "test_changed", [true])
	await wait_seconds(c.CUE_GAP_AFTER_USER_SEC + 0.2)
	assert_signal_not_emitted(c, "compare_note")
	assert_signal_not_emitted(c, "preview_note")
	assert_signal_emit_count(c, "call_cue", 1)

func test_a_contagem_de_erros_e_por_nota():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 2)
	c.submit_note("C4")
	assert_eq(c.confianca.erros_na_nota, 0)
	_errar(c, 1)
	assert_eq(c.confianca.erros_na_nota, 1)
	assert_false(c.em_teste())

# --- O teste ------------------------------------------------------------------

func test_no_teste_a_nota_so_soa():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 3)
	var valor: int = c.confianca.valor
	for i in range(12):
		c.submit_note("A4")
		c.submit_note("C4")
	assert_eq(c._index, 0, "nem a nota certa anda sem o passo")
	assert_eq(c.confianca.valor, valor, "testar não custa")
	assert_eq(c._stats.pitch_misses, 3)
	assert_eq(c.confianca.nota_testada, "C4")
	assert_signal_emit_count(c, "note_resolved", 3)
	assert_signal_emit_count(c, "note_tested", 24)

func test_o_passo_certo_anda_e_desliga_o_teste():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 3)
	c.submit_note("C4")
	assert_true(c.dar_o_passo())
	assert_eq(c._index, 1)
	assert_false(c.em_teste())
	assert_signal_emitted_with_parameters(c, "note_resolved", [true, 0])
	assert_signal_emitted_with_parameters(c, "test_changed", [false])

func test_o_passo_sem_nota_testada_nao_faz_nada():
	var c = _na_vez(["C4", "E4"])
	assert_false(c.dar_o_passo(), "fora do teste não há passo")
	_errar(c, 3)
	assert_false(c.dar_o_passo(), "nada foi testado")
	assert_eq(c.confianca.valor, 2)
	assert_eq(c.phase, c.Phase.CALL)

func test_o_passo_errado_na_historia_termina_a_fase():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 3)
	c.submit_note("D4")
	assert_true(c.dar_o_passo())
	assert_eq(c.confianca.valor, 0)
	assert_eq(c.phase, c.Phase.DONE)
	assert_signal_emitted(c, "confidence_lost")
	assert_signal_emitted_with_parameters(c, "confidence_changed", [0])
	assert_signal_not_emitted(c, "sequence_complete")
	assert_eq(c.confianca.notas_erradas, [0])
	await wait_seconds(c.CUE_GAP_AFTER_USER_SEC + 0.2)
	assert_signal_not_emitted(c, "call_cue")

func test_o_passo_errado_no_estudo_so_tropeca_e_o_teste_continua():
	var c = _na_vez(["C4", "E4"], Confianca.Regra.ESTUDO)
	_errar(c, 3)
	c.submit_note("D4")
	assert_true(c.dar_o_passo())
	assert_eq(c.phase, c.Phase.CALL)
	assert_true(c.em_teste())
	assert_eq(c.confianca.valor, 5)
	assert_signal_not_emitted(c, "confidence_lost")
	assert_signal_not_emitted(c, "confidence_changed")
	assert_signal_emit_count(c, "note_resolved", 4)

func test_com_a_confianca_em_um_toda_nota_e_testada():
	var c = _na_vez(["C4", "E4", "G4", "C4", "E4", "G4", "C4"])
	c.submit_note("D4")
	c.submit_note("D4")
	c.submit_note("C4")
	c.submit_note("D4")
	c.submit_note("D4")
	assert_eq(c.confianca.valor, 1)
	assert_true(c.em_teste(), "dois erros nesta nota bastam: a confiança chegou a um")
	c.submit_note("E4")
	assert_eq(c._index, 1, "só soa")
	c.dar_o_passo()
	assert_eq(c._index, 2)
	assert_true(c.em_teste(), "continua ligado enquanto a confiança está em um")
	# A nota 1 teve erros; as quatro seguintes, de primeira, devolvem um e desligam o teste.
	for nota in ["G4", "C4", "E4", "G4"]:
		c.submit_note(nota)
		assert_true(c.dar_o_passo())
	assert_eq(c.confianca.valor, 2)
	assert_false(c.em_teste())

func test_o_relogio_para_enquanto_se_testa():
	var p = LevelCatalog.by_id("ch3_rumo_estacao")
	var c = ConductorScript.new()
	add_child_autofree(c)
	c.confianca.regra = Confianca.Regra.HISTORIA
	c.load_preset(p)
	c.start()
	for i in range(p.notes.size() + 1):
		c._advance()
	var errada := "D4" if p.notes[0] != "D4" else "E4"
	c.tick_clock(5.0)
	assert_almost_eq(c.time_left_sec, p.time_limit_sec - 5.0, 0.01)
	for i in range(3):
		c.submit_note(errada)
	c.tick_clock(30.0)
	assert_almost_eq(c.time_left_sec, p.time_limit_sec - 5.0, 0.01, "no teste o relógio não anda")
	c.submit_note(p.notes[0])
	c.dar_o_passo()
	c.tick_clock(1.0)
	assert_almost_eq(c.time_left_sec, p.time_limit_sec - 6.0, 0.01)

func test_recomecar_devolve_a_confianca_cheia_e_a_dica():
	var c = _na_vez(["C4", "E4"])
	_errar(c, 3)
	c.pedir_dica()
	c.start()
	assert_eq(c.confianca.valor, 5)
	assert_eq(c.confianca.erros_na_nota, 0)
	assert_true(c.confianca.tem_dica)
	assert_eq(c.confianca.notas_erradas, [])
	assert_false(c.em_teste())

# --- A dica -------------------------------------------------------------------

func test_a_dica_so_no_teste_e_uma_vez_por_fase():
	var c = _na_vez(["C4", "E4"])
	assert_eq(c.pedir_dica(), "", "fora do teste não há dica")
	_errar(c, 3)
	assert_eq(c.pedir_dica(), "C4")
	assert_eq(c.pedir_dica(), "", "uma por fase")
	assert_eq(c._index, 0, "a dica não dá o passo")
	assert_true(c.em_teste())
	c.submit_note("C4")
	c.dar_o_passo()
	_errar(c, 3, "D4")
	assert_eq(c.pedir_dica(), "")

# --- A frase inteira ----------------------------------------------------------

func test_ouvir_a_frase_inteira_nao_perde_o_que_ja_andou():
	var c = _na_vez(["C4", "E4", "G4"])
	c.submit_note("C4")
	c.ouvir_a_frase()
	assert_true(c.ouvindo_a_frase)
	assert_signal_emitted_with_parameters(c, "phrase_changed", [true])
	c.submit_note("A4")
	assert_eq(c._index, 1, "enquanto a frase soa, a nota não conta")
	assert_eq(c._stats.pitch_misses, 0)
	for i in range(4):
		c._advance()
	assert_signal_emit_count(c, "preview_note", 3)
	assert_false(c.ouvindo_a_frase)
	assert_eq(c.phase, c.Phase.CALL)
	assert_eq(c._index, 1)
	assert_signal_emitted_with_parameters(c, "phrase_changed", [false])
	assert_signal_emitted_with_parameters(c, "call_cue", ["E4", 1])

func test_pedir_a_frase_de_novo_para_de_tocar():
	var c = _na_vez(["C4", "E4", "G4"])
	c.ouvir_a_frase()
	c._advance()
	c.ouvir_a_frase()
	assert_false(c.ouvindo_a_frase)
	assert_signal_emitted_with_parameters(c, "call_cue", ["C4", 0])

func test_o_relogio_para_enquanto_a_frase_toca():
	var c = _na_vez(["C4", "E4"])
	c._preset = LevelCatalog.by_id("ch3_rumo_estacao")
	c.time_left_sec = 40.0
	c.ouvir_a_frase()
	c.tick_clock(10.0)
	assert_eq(c.time_left_sec, 40.0)

# --- Treinar o trecho ---------------------------------------------------------

func test_sem_caminhada_a_frase_acaba_no_ultimo_acerto():
	var c = _na_vez(["C4", "E4"], Confianca.Regra.ESTUDO)
	c.sem_caminhada = true
	c.submit_note("C4")
	c.submit_note("E4")
	assert_eq(c.phase, c.Phase.DONE)
	assert_signal_emitted(c, "sequence_complete")
	assert_signal_not_emitted(c, "replay_note")

func test_o_trecho_sao_as_notas_erradas_sem_repetir_e_na_ordem():
	var c = _na_vez(["C4", "E4", "G4"])
	c.submit_note("C4")
	_errar(c, 2)
	c.submit_note("E4")
	_errar(c, 1)
	assert_eq(c.confianca.notas_erradas, [1, 2])
	var fase = LevelCatalog.by_id("hist_bengala_no_cabide")
	var antes: int = fase.notes.size()
	var trecho = Confianca.trecho(fase, [1, 5])
	assert_eq(trecho.notes, [fase.notes[1], fase.notes[5]])
	assert_eq(trecho.note_octaves, [fase.octave_of(1), fase.octave_of(5)])
	assert_eq(trecho.id, fase.id)
	assert_eq(trecho.time_limit_sec, 0.0)
	assert_eq(fase.notes.size(), antes, "o catálogo não muda")

# --- Derrotas por fase e Pular -------------------------------------------------

const SAVE_DE_TESTE := "user://test_confianca_save.json"
var _fase_antes = null

func before_each():
	_fase_antes = LevelManager.current_level
	SaveManager.save_file_path = SAVE_DE_TESTE
	SaveManager.load_data()

func after_each():
	if FileAccess.file_exists(SAVE_DE_TESTE):
		DirAccess.remove_absolute(SAVE_DE_TESTE)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _fase_antes

func test_as_derrotas_ficam_gravadas_por_fase():
	assert_eq(SaveManager.get_defeats("ch1_tempo_partitura"), 0)
	assert_eq(SaveManager.record_defeat("ch1_tempo_partitura"), 1)
	assert_eq(SaveManager.record_defeat("ch1_tempo_partitura"), 2)
	SaveManager.load_data()
	assert_eq(SaveManager.get_defeats("ch1_tempo_partitura"), 2)
	assert_eq(SaveManager.get_defeats("hist_plim_plim"), 0)
	assert_false(Confianca.pode_pular(2))
	assert_true(Confianca.pode_pular(3))

func test_concluir_a_fase_zera_as_derrotas():
	SaveManager.record_defeat("ch1_tempo_partitura")
	SaveManager.record_level_completion("ch1_tempo_partitura", 1, 10.0, 0, 0)
	assert_eq(SaveManager.get_defeats("ch1_tempo_partitura"), 0)

func test_pular_abre_a_proxima_sem_estrela():
	LevelManager.select_level("ch1_tempo_partitura")
	var proxima = LevelCatalog.get_next_level("ch1_tempo_partitura")
	assert_false(SaveManager.is_level_unlocked(proxima.id))
	assert_eq(LevelManager.skip_level(), proxima.id)
	assert_true(SaveManager.is_level_unlocked(proxima.id))
	assert_true(SaveManager.is_level_unlocked("ch1_tempo_partitura"), "dá para voltar")
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 0)
	assert_eq(SaveManager.get_level_record("ch1_tempo_partitura"), {})

func test_pular_a_ultima_nao_tem_para_onde_ir():
	LevelManager.select_level("ch3_porta_vagao")
	assert_eq(LevelManager.skip_level(), "")
