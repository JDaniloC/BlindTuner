extends Node
## O que a partida mostra da confiança do Arthur (regras em Confianca.gd e no Conductor): o
## medidor, a fileira da ajuda, o teste, a dica, o fim sem confiança e o treino do trecho.
## Filho do Playground. Sem class_name (usar por preload).

const Confianca := preload("res://scripts/Confianca.gd")
const Medidor := preload("res://scripts/MedidorDeConfianca.gd")
const Barra := preload("res://scripts/BarraDeAjuda.gd")
const Destaque := preload("res://scripts/DicaDestaque.gd")
const Sentado := preload("res://scripts/ArthurSentado.gd")
const Laboratorio := preload("res://scripts/Laboratorio.gd")

## Do passo errado até o Arthur se sentar: o tropeço termina primeiro.
const ESPERA_DO_FIM_SEC := 1.4
const FALAS_DA_DERROTA: Array[String] = [
	"Senta um pouquinho, pai. A música não vai a lugar nenhum.",
	"Foi você que me ensinou: errou, respira e toca de novo.",
	"Se quiser, a gente deixa essa para depois. Eu espero, pai.",
]
const FALA_DA_DICA := "Calma, pai. É este aqui."
const TITULO_DA_DICA := "É este aqui, pai."
const FALA_DO_TREINO := "Viu? O trecho já é seu, pai."
const TITULO_DO_TREINO := "Treino do trecho"
const INSTRUCAO_DO_TREINO := "Treino do trecho. Ouça e repita: aqui nada se perde."
const INSTRUCAO_DO_TESTE := "Modo teste. Toque para ouvir sem andar. Depois, dê o passo."

var medidor: Medidor
var barra: Barra
## A folha do Arthur sentado, quando está na tela.
var tela: Control = null
var treinando := false

var _jogo: Node
var _conductor: Node
var _espera: Tween
var _destaque: Control
var _dica := ""
## Os índices errados na tentativa perdida: o trecho do treino.
var _erradas: Array = []

func montar(jogo: Node) -> void:
	_jogo = jogo
	_conductor = jogo._conductor
	medidor = Medidor.new()
	medidor.visible = false
	var ui: Node = jogo.get_node("UI")
	ui.add_child(medidor)
	# Atrás do retrato: o cartão do medidor emoldura o rosto.
	ui.move_child(medidor, jogo._character_portrait.get_index())
	barra = Barra.new()
	barra.visible = false
	jogo.get_node("UI").add_child(barra)
	barra.frase_btn.pressed.connect(_conductor.ouvir_a_frase)
	barra.dica_btn.pressed.connect(_pedir_dica)
	barra.passo_btn.pressed.connect(_dar_o_passo)
	_conductor.phase_changed.connect(func(_fase: int): atualizar())
	_conductor.note_tested.connect(_on_note_tested)
	_conductor.compare_note.connect(_on_compare_note)
	_conductor.note_resolved.connect(_on_note_resolved)
	_conductor.test_changed.connect(_on_test_changed)
	_conductor.confidence_changed.connect(_on_confidence_changed)
	_conductor.confidence_lost.connect(_on_confidence_lost)
	_conductor.phrase_changed.connect(_on_phrase_changed)

# --- O começo de cada tentativa ----------------------------------------------

## Antes de o Conductor carregar a fase: a regra dela, e o que sobrou da tentativa anterior sai.
func preparar(preset: Resource, treino: bool) -> void:
	_fechar_o_fim()
	_tirar_a_dica()
	treinando = treino
	var passos = preset.get("aula")
	_conductor.confianca.regra = Confianca.Regra.ESTUDO if treino \
			else Confianca.regra_para(preset, LevelManager.is_sandbox)
	# A aula tem a própria ajuda: nem medidor, nem a fileira do teste.
	if passos != null and not passos.is_empty():
		_conductor.confianca.regra = Confianca.Regra.LIVRE
	_conductor.sem_caminhada = treino

## Os retângulos do HudLayout.
func dispor(layout: Dictionary) -> void:
	_jogo._place(medidor, layout.meter)
	_jogo._place(barra, layout.help)

func ajuda() -> bool:
	return _conductor.confianca.ajuda()

func set_night(night: bool) -> void:
	barra.set_night(night)

## O medidor, a fileira, o selo e o rosto como estão agora.
func atualizar() -> void:
	var confianca = _conductor.confianca
	var na_vez: bool = _conductor.phase == _conductor.Phase.CALL
	var testando: bool = _conductor.em_teste()
	medidor.visible = confianca.tem_medidor()
	medidor.set_valor(confianca.valor)
	barra.visible = confianca.ajuda()
	barra.mostrar(na_vez, testando, confianca.tem_dica, _conductor.ouvindo_a_frase)
	_jogo._note_panel.set_testing(testando)
	_jogo._character_portrait.set_mood(confianca.valor if confianca.tem_medidor() else -1)

# --- A vez do jogador ----------------------------------------------------------

func _on_note_tested(note_key: String, _index: int) -> void:
	# Só aponta: nada aqui diz se é a certa.
	_jogo._character.apontar(NoteMapping.direction_for(note_key), Confianca.com_bengala(_conductor._preset))

## A apertada soa de novo, para a pedida vir logo depois.
func _on_compare_note(note_key: String, index: int) -> void:
	var octave: int = _jogo._octave_at(index)
	AudioManager.play_note(note_key, AudioManager.NOTE_DURATION_SEC, octave)
	_jogo._note_panel.display_note(note_key, octave)

func _on_note_resolved(hit: bool, _index: int) -> void:
	if hit:
		_tirar_a_dica()

func _on_test_changed(on: bool) -> void:
	atualizar()
	if on:
		AccessibleAnnouncer.announce("", INSTRUCAO_DO_TESTE, false)
	else:
		_tirar_a_dica()

func _on_confidence_changed(value: int) -> void:
	atualizar()
	if value > 0:
		AccessibleAnnouncer.announce("", Confianca.frase_do_humor(value), false)

func _on_phrase_changed(listening: bool) -> void:
	atualizar()
	_jogo._set_controls_alpha(0.65 if listening else 1.0)
	# Enquanto a frase soa, o selo é o da escuta.
	_jogo._note_panel.set_phase(_conductor.Phase.PREVIEW if listening else _conductor.Phase.CALL)

func _dar_o_passo() -> void:
	if _jogo._character.is_tripping():
		AudioManager.play_trip_blocked_sfx()
		return
	var nota: String = _conductor.confianca.nota_testada
	if nota == "":
		AccessibleAnnouncer.announce("locked", "Toque uma nota primeiro.")
		return
	_jogo._last_triggered_note = nota
	var octave: int = _jogo._octave_at(_conductor._index)
	# No braço sem cor, a marca se pinta enquanto a nota dada soa (como no toque).
	_jogo._pitch_scroll_input.acender(nota,
			AudioManager.play_note(nota, AudioManager.NOTE_DURATION_SEC, octave))
	_jogo._note_panel.display_note(nota, octave)
	_conductor.dar_o_passo()

# --- A dica da Helena ------------------------------------------------------------

func _pedir_dica() -> void:
	var nota: String = _conductor.pedir_dica()
	if nota == "":
		return
	_dica = nota
	posicionar_a_dica()
	atualizar()
	_jogo._note_panel.show_title("Helena", TITULO_DA_DICA)
	AccessibleAnnouncer.announce("confirm", "Helena: %s %s" % [FALA_DA_DICA,
		Destaque.onde_fica(nota, InputModeSettings.mode)])

## O contorno vai para o controle do modo ativo (chamado de novo quando o modo muda).
func posicionar_a_dica() -> void:
	_remover_destaque()
	if _dica == "":
		return
	_destaque = Destaque.por(_dica, InputModeSettings.mode, _jogo._joystick, _jogo._special_actions,
		_jogo._piano_input, _jogo._pitch_scroll_input)

func _tirar_a_dica() -> void:
	_dica = ""
	_remover_destaque()

func _remover_destaque() -> void:
	if _destaque != null and is_instance_valid(_destaque):
		_destaque.get_parent().remove_child(_destaque)
		_destaque.queue_free()
	_destaque = null

# --- Sem confiança -------------------------------------------------------------

func _on_confidence_lost(_stats: Dictionary) -> void:
	var derrotas := SaveManager.record_defeat(_conductor._preset.id)
	_erradas = _conductor.confianca.notas_erradas.duplicate()
	_tirar_a_dica()
	_espera = create_tween()
	_espera.tween_interval(ESPERA_DO_FIM_SEC)
	_espera.tween_callback(_sentar.bind(derrotas))

func _sentar(derrotas: int) -> void:
	_espera = null
	if _jogo._goal_beacon != null and is_instance_valid(_jogo._goal_beacon):
		_jogo._goal_beacon.stop()
	_jogo._character.sentar()
	_abrir_a_folha("Vamos sentar um pouco",
		FALAS_DA_DERROTA[clampi(derrotas, 1, FALAS_DA_DERROTA.size()) - 1], derrotas)

## O trecho chegou ao fim: a mesma folha volta.
func treino_concluido() -> void:
	_abrir_a_folha.call_deferred("Trecho treinado", FALA_DO_TREINO,
		SaveManager.get_defeats(_conductor._preset.id))

func _abrir_a_folha(titulo: String, fala: String, derrotas: int) -> void:
	_fechar_o_fim()
	tela = Sentado.new(titulo, fala, Confianca.pode_pular(derrotas))
	tela.tentar_pedido.connect(_tentar_de_novo)
	tela.treinar_pedido.connect(_treinar)
	tela.pular_pedido.connect(_pular)
	tela.diario_pedido.connect(SceneManager.go_to_level_select)
	_jogo.get_node("UI").add_child(tela)

func _fechar_o_fim() -> void:
	if _espera != null:
		_espera.kill()
		_espera = null
	if tela != null and is_instance_valid(tela):
		tela.queue_free()
	tela = null

## A Pausa segura a espera junto com o resto.
func pausar(pausado: bool) -> void:
	if _espera != null and _espera.is_valid():
		if pausado:
			_espera.pause()
		else:
			_espera.play()

func _tentar_de_novo() -> void:
	_jogo._begin_preset(_conductor._preset.id, CueSettings.cue_level, InputModeSettings.mode)

## Só as notas erradas na tentativa, sem andar e sem medidor.
func _treinar() -> void:
	# Do catálogo: depois de um treino, o preset do Conductor já é o trecho.
	var fase: Resource = Laboratorio.variante(LevelCatalog.by_id(_conductor._preset.id))
	_jogo._begin_preset(fase.id, CueSettings.cue_level, InputModeSettings.mode, true,
		Confianca.trecho(fase, _erradas))
	_jogo._note_panel.show_title("", TITULO_DO_TREINO)
	AccessibleAnnouncer.announce("", INSTRUCAO_DO_TREINO, false)

func _pular() -> void:
	var proxima := LevelManager.skip_level()
	if proxima.is_empty():
		SceneManager.go_to_level_select()
	else:
		SceneManager.start_level(proxima)
