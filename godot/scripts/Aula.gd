extends Node
## A aula da infância: no lugar da música, a fase anda em passos (NovaHistoria "aula"). Falas em
## bloco, uma cena no meio, a hora em que as cores chegam e os toques pedidos. Não há tropeço nem
## derrota: erra, ouve e tenta de novo; no terceiro erro a tecla se mostra. Cada nota certa anda,
## como na música. Filho do Playground. Sem class_name (usar por preload).
##
## Passos: {"quem", "texto"} fala · {"cena": id} · {"cores": true} · {"pede": nota, "texto": lembrete,
## "livre": qualquer toque serve, "ouvir": instrumento que toca antes, "oitava", "resposta_oitava"}.

signal concluida(stats: Dictionary)

const Destaque := preload("res://scripts/DicaDestaque.gd")
const Cena := preload("res://scripts/Cena.gd")

const ERROS_ATE_MOSTRAR := 3
const LEMBRETE_PADRAO := "Sua vez."

var chamado_seg := 1.2  ## o tempo do instrumento que chama; só depois a resposta vale
var elogio_seg := 1.8
var passo_seg := 0.5  ## entre o acerto sem elogio e o pedido seguinte

var ativa := false
var cores_ligadas := false
var ouvindo := false

var _jogo: Node
var _passos: Array = []
var _retorno: Dictionary = {}
var _i := 0
var _pedido: Dictionary = {}
var _erros := 0
var _indice := 0  ## a próxima nota da melodia que o Arthur anda
var _pedidos := 0
var _de_primeira := 0
var _todos_os_erros := 0
var _comeco_ms := 0
var _espera: Tween
var _destaque: Control

func montar(jogo: Node) -> void:
	_jogo = jogo

func preparar() -> void:
	_parar_a_espera()
	_tirar_o_destaque()
	ativa = false
	cores_ligadas = false
	ouvindo = false
	_pedido = {}

func comecar(preset: Resource) -> void:
	preparar()
	ativa = true
	_passos = preset.aula.duplicate(true)
	_retorno = preset.aula_retorno
	_i = 0
	_indice = 0
	_pedidos = 0
	_de_primeira = 0
	_todos_os_erros = 0
	_comeco_ms = Time.get_ticks_msec()
	_seguir()

## O passo que espera uma nota, ou vazio.
func pedido() -> Dictionary:
	return _pedido

func _seguir() -> void:
	if not ativa:
		return
	if _i >= _passos.size():
		_concluir()
		return
	var passo: Dictionary = _passos[_i]
	if _e_fala(passo):
		var falas: Array = []
		while _i < _passos.size() and _e_fala(_passos[_i]):
			falas.append(_passos[_i])
			_i += 1
		_jogo._show_dialogue_after(falas, _seguir)
		return
	_i += 1
	if passo.has("cena"):
		# O farol se cala até a cena acabar, como na de antes da música.
		_jogo._farol(false)
		_jogo._show_cutscene(passo.cena, func():
			_jogo._farol(true)
			_seguir())
	elif passo.has("cores"):
		cores_ligadas = true
		_jogo._set_control_cues_level_allowed(true)
		_seguir()
	else:
		_pedir(passo)

static func _e_fala(passo: Dictionary) -> bool:
	return passo.has("quem") and not passo.has("pede")

func _pedir(passo: Dictionary) -> void:
	_pedido = passo
	_erros = 0
	# No Braço, o deslizar soa na oitava em que a resposta vai soar.
	_jogo._pitch_scroll_input.sound_octave = _oitava_da_resposta()
	if passo.has("ouvir"):
		_chamar()
	else:
		_lembrar()

## Arthur toca a nota pedida no instrumento dele. Com o narrador, a fala vem antes: por cima
## dela a nota, que é a informação, não se ouve.
func _chamar() -> void:
	ouvindo = true
	_jogo._set_controls_alpha(0.65)
	_dizer("Escute...", "")  # sem o som do aviso, que seria outra nota no ouvido
	var voz := _tempo_da_voz("Arthur: Escute...")
	if voz > 0.0:
		_depois(voz, _soar)
	else:
		_soar()

## A nota soa e o instrumento do jogador volta em seguida; só depois a resposta vale.
func _soar() -> void:
	var meu := AudioManager.get_instrument()
	AudioManager.set_instrument(_pedido.ouvir)
	AudioManager.play_note(_pedido.pede, chamado_seg, int(_pedido.get("oitava", 4)))
	AudioManager.set_instrument(meu)
	_depois(chamado_seg, func():
		ouvindo = false
		_jogo._set_controls_alpha(1.0)
		_lembrar()
	)

## Quanto o narrador leva para dizer `texto`; sem narrador, nada.
static func _tempo_da_voz(texto: String) -> float:
	if not AccessibleAnnouncer.is_tts_enabled():
		return 0.0
	return maxf(Cena.FALA_SEG, texto.length() * Cena.SEG_POR_LETRA)

func _oitava_da_resposta() -> int:
	return int(_pedido.get("resposta_oitava", _pedido.get("oitava", 4)))

func _lembrar() -> void:
	_dizer(str(_pedido.get("texto", LEMBRETE_PADRAO)))

## A pílula guarda o que Arthur disse até a próxima coisa; a narração diz também.
func _dizer(texto: String, som := "focus") -> void:
	_jogo._note_panel.show_title("", "Arthur: %s" % texto, true)
	AccessibleAnnouncer.announce(som, "Arthur: %s" % texto)

## "Ouvir de novo": o chamado do violoncelo ou, sem ele, o pedido outra vez.
func repetir() -> void:
	if _pedido.is_empty() or ouvindo:
		return
	if _pedido.has("ouvir"):
		_chamar()
	else:
		_lembrar()

## Um toque do jogador durante a aula.
func tocar(note_key: String) -> void:
	if _pedido.is_empty() or ouvindo:
		AudioManager.play_trip_blocked_sfx()
		return
	_jogo._pitch_scroll_input.acender(note_key,
			AudioManager.play_note(note_key, AudioManager.NOTE_DURATION_SEC, _oitava_da_resposta()))
	var livre: bool = _pedido.get("livre", false)
	if not livre and note_key != _pedido.pede:
		_errar()
		return
	_tirar_o_destaque()
	_pedido = {}
	var elogio := ""
	if not livre:
		_pedidos += 1
		_de_primeira += 1 if _erros == 0 else 0
		elogio = str(_retorno.get("melhor" if _erros > 0 else "acerto", ""))
		if NoteMapping.is_action_note(note_key):
			_jogo._perform_action(note_key)
		else:
			_jogo._step_character(note_key, _indice)
		_indice += 1
	if elogio != "":
		_dizer(elogio)
	# O passo seguinte não corta o elogio que o narrador está dizendo.
	_depois(maxf(elogio_seg, _tempo_da_voz("Arthur: %s" % elogio)) if elogio != "" else passo_seg, _seguir)

func _errar() -> void:
	_erros += 1
	_todos_os_erros += 1
	_dizer(str(_retorno.get("erro", "Ainda não é essa.")))
	if _erros >= ERROS_ATE_MOSTRAR:
		_mostrar_a_tecla()

func _mostrar_a_tecla() -> void:
	_tirar_o_destaque()
	_destaque = Destaque.por(_pedido.pede, InputModeSettings.mode, _jogo._joystick,
			_jogo._special_actions, _jogo._piano_input, _jogo._pitch_scroll_input)
	AccessibleAnnouncer.announce("confirm", Destaque.onde_fica(_pedido.pede, InputModeSettings.mode))

## O controle mudou no meio da aula: o contorno vai junto.
func ao_mudar_o_controle() -> void:
	if _destaque != null:
		_mostrar_a_tecla()

func _tirar_o_destaque() -> void:
	if _destaque != null and is_instance_valid(_destaque):
		_destaque.get_parent().remove_child(_destaque)
		_destaque.queue_free()
	_destaque = null

func _depois(segundos: float, faca: Callable) -> void:
	_parar_a_espera()
	_espera = create_tween()
	_espera.tween_interval(segundos)
	_espera.tween_callback(faca)

func _parar_a_espera() -> void:
	if _espera != null:
		_espera.kill()
		_espera = null

## A Pausa segura a espera junto com o resto.
func pausar(pausado: bool) -> void:
	if _espera != null and _espera.is_valid():
		if pausado:
			_espera.pause()
		else:
			_espera.play()

func _concluir() -> void:
	ativa = false
	concluida.emit({
		"first_try_hits": _de_primeira, "total_notes": _pedidos, "pitch_misses": _todos_os_erros,
		"wall_bumps": 0, "total_trips": 0,
		"elapsed_sec": (Time.get_ticks_msec() - _comeco_ms) / 1000.0,
	})
