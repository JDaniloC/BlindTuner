extends Node
class_name Conductor
## Dono da máquina de estados do loop (jogo de conhecimento, sem pressão de tempo).
## IDLE (livre) → PREVIEW (ouve a melodia 1×) → CALL (eco nota-a-nota, sem relógio)
## → REPLAY (personagem "toca" e anda o caminho) → DONE (stats).
## CALL avança SÓ por submit_note (resolução imediata); sem dano, sem fail.
## Com a regra da confiança (Confianca.gd) há o teste: a nota só soa e dar_o_passo() confirma;
## um passo errado na história termina a fase.

const ConfiancaScript := preload("res://scripts/Confianca.gd")

signal preview_note(note_key: String, index: int)
signal call_cue(note_key: String, index: int)
signal replay_note(note_key: String, index: int)
signal note_resolved(hit: bool, index: int)
signal phase_changed(phase: int)
signal sequence_complete(stats: Dictionary)
signal time_expired
## No teste: a nota só soou.
signal note_tested(note_key: String, index: int)
## No 2º erro: a apertada de novo, antes da pedida.
signal compare_note(note_key: String, index: int)
signal test_changed(on: bool)
signal confidence_changed(value: int)
signal confidence_lost(stats: Dictionary)
signal phrase_changed(listening: bool)

enum Phase { IDLE, PREVIEW, CALL, REPLAY, DONE }

const DEFAULT_BPM := 90.0
const CUE_GAP_AFTER_USER_SEC := 0.7  # ~note_duration + margem; cancelável por novo submit_note

var bpm: float = DEFAULT_BPM
var phase: int = Phase.IDLE

var _preset: Resource = null
var _index: int = 0
var _preview_index: int = 0
var _replay_index: int = 0
var _attempted_current: bool = false  # true se o índice atual já teve ao menos um erro
var _stats: Dictionary = {}
var _start_ticks_ms: int = 0
var _timer: Timer = null
var _pending_cue_timer: SceneTreeTimer = null
## Segundos restantes nos níveis com relógio.
var time_left_sec: float = 0.0
## A confiança e a ajuda. Quem abre a fase diz a regra antes de load_preset().
var confianca := ConfiancaScript.new()
## Treino do trecho: o último acerto encerra, sem a repetição dos passos.
var sem_caminhada := false
## A frase inteira está tocando de novo, no meio da vez.
var ouvindo_a_frase := false
var _frase_index := 0
var _testava := false
var _valor_avisado := ConfiancaScript.MAXIMO

func _ready() -> void:
	_reset_state()
	_timer = Timer.new()
	_timer.one_shot = false
	_timer.timeout.connect(_advance)
	add_child(_timer)

func beat_sec() -> float:
	return 60.0 / bpm

func time_limit_sec() -> float:
	var limit = _preset.get("time_limit_sec") if _preset != null else null
	return float(limit) if limit != null else 0.0

func _process(delta: float) -> void:
	tick_clock(delta)

## O relógio só corre na vez do jogador: a demonstração e a pausa não contam.
func tick_clock(delta: float) -> void:
	if phase != Phase.CALL or time_limit_sec() <= 0.0:
		return
	# Testar e ouvir a frase não gastam o relógio.
	if ouvindo_a_frase or confianca.testando():
		return
	if _timer != null and _timer.paused:
		return
	time_left_sec = maxf(0.0, time_left_sec - delta)
	if time_left_sec <= 0.0:
		_pending_cue_timer = null
		_set_phase(Phase.DONE)
		time_expired.emit()

## Carrega o preset e volta a IDLE. Não re-emite phase_changed se já estava em IDLE.
func load_preset(preset: Resource) -> void:
	_preset = preset
	if _preset != null and _preset.get("bpm") != null and float(_preset.bpm) > 0.0:
		bpm = float(_preset.bpm)
	else:
		bpm = DEFAULT_BPM
	if _timer:
		_timer.stop()
	_reset_state()
	_set_phase(Phase.IDLE)

func _reset_state() -> void:
	_index = 0
	_preview_index = 0
	_replay_index = 0
	_attempted_current = false
	time_left_sec = time_limit_sec()
	confianca.reiniciar()
	ouvindo_a_frase = false
	_frase_index = 0
	_testava = false
	_valor_avisado = confianca.valor
	_stats = {
		"first_try_hits": 0,
		"pitch_misses": 0,
		"wall_bumps": 0,
		"total_trips": 0,
		"elapsed_sec": 0.0
	}

func start() -> void:
	if _preset == null:
		return
	if _timer:
		_timer.stop()
	_reset_state()
	if _preset.notes.is_empty():
		_finish()  # nada a tocar: IDLE -> DONE
		return
	_set_phase(Phase.PREVIEW)
	if _timer:
		_timer.start(beat_sec())

## Entrada do jogador no CALL. Resolve imediatamente (sem esperar tick).
## O próximo call_cue é agendado via timer para dar tempo à nota do jogador tocar.
func submit_note(note_key: String) -> void:
	if phase != Phase.CALL or ouvindo_a_frase:
		return
	if _preset == null:
		return
	if _index >= _preset.notes.size():
		return
	# Cancela qualquer cue agendada — entrada do usuário interrompe o cue pendente
	_pending_cue_timer = null
	if confianca.testando():
		confianca.nota_testada = note_key
		note_tested.emit(note_key, _index)
		return
	_resolve(note_key, false)

## Está na vez do jogador e testando: as notas só soam.
func em_teste() -> bool:
	return phase == Phase.CALL and confianca.testando()

## Confirma a última nota testada. Devolve se havia passo a dar.
func dar_o_passo() -> bool:
	if not em_teste() or ouvindo_a_frase or confianca.nota_testada == "":
		return false
	var note_key: String = confianca.nota_testada
	confianca.nota_testada = ""
	_pending_cue_timer = null
	_resolve(note_key, true)
	return true

## A dica: uma por fase, só no teste. Devolve a nota certa, ou "".
func pedir_dica() -> String:
	if not em_teste() or ouvindo_a_frase or not confianca.usar_dica():
		return ""
	return _preset.notes[_index]

func _resolve(note_key: String, do_passo: bool) -> void:
	var idx := _index
	var target: String = _preset.notes[idx]
	if note_key == target:
		var first_try := not _attempted_current
		if first_try:
			_stats.first_try_hits += 1
		confianca.acertar(first_try)
		note_resolved.emit(true, idx)
		_index += 1
		_attempted_current = false
		if _index < _preset.notes.size():
			_schedule_call_cue(_preset.notes[_index], _index)
		elif sem_caminhada:
			_finish()
		else:
			_begin_replay()
		_avisar()
		return
	_stats.pitch_misses += 1
	_stats.total_trips += 1
	_attempted_current = true
	if do_passo and confianca.errar_o_passo(idx):
		# DONE antes dos avisos: nada de pista agendada nem de salto rearmado.
		_set_phase(Phase.DONE)
		note_resolved.emit(false, idx)
		_avisar()
		confidence_lost.emit(_stats.duplicate())
		return
	if not do_passo:
		confianca.errar(idx)
	note_resolved.emit(false, idx)
	_avisar()
	if confianca.diz_o_sentido():
		_schedule_comparison(note_key, idx)
	else:
		_schedule_call_cue(target, idx)

## Conta o que mudou na confiança e no teste, depois do que se disse sobre a nota.
func _avisar() -> void:
	if confianca.valor != _valor_avisado:
		_valor_avisado = confianca.valor
		confidence_changed.emit(_valor_avisado)
	if em_teste() != _testava:
		_testava = em_teste()
		test_changed.emit(_testava)

## A frase inteira de novo, sem perder o que já andou. Pedir outra vez para de tocar.
func ouvir_a_frase() -> void:
	if phase != Phase.CALL or _preset == null:
		return
	if ouvindo_a_frase:
		parar_a_frase()
		return
	_pending_cue_timer = null
	ouvindo_a_frase = true
	_frase_index = 0
	phrase_changed.emit(true)
	if _timer:
		_timer.one_shot = true
		_timer.start(beat_sec() * 0.5)

func parar_a_frase() -> void:
	if not ouvindo_a_frase:
		return
	ouvindo_a_frase = false
	if _timer:
		_timer.stop()
	phrase_changed.emit(false)
	call_cue.emit(_preset.notes[_index], _index)

func _phrase_step() -> void:
	if _frase_index >= _preset.notes.size():
		parar_a_frase()
		return
	var idx := _frase_index
	_frase_index += 1
	preview_note.emit(_preset.notes[idx], idx)
	if _timer:
		_timer.one_shot = true
		_timer.start(get_replay_step_sec(idx))

## Registra colisão física com obstáculo ou parede
func record_wall_bump() -> void:
	if _stats.has("wall_bumps"):
		_stats.wall_bumps += 1
		_stats.total_trips += 1

func _schedule_call_cue(note: String, idx: int) -> void:
	var t := get_tree().create_timer(CUE_GAP_AFTER_USER_SEC)
	_pending_cue_timer = t
	t.timeout.connect(_fire_call_cue.bind(note, idx, t))

## No 2º erro: a apertada soa de novo e só então a pedida.
func _schedule_comparison(played: String, idx: int) -> void:
	var t := get_tree().create_timer(CUE_GAP_AFTER_USER_SEC)
	_pending_cue_timer = t
	t.timeout.connect(_fire_comparison.bind(played, idx, t))

func _fire_comparison(played: String, idx: int, timer: SceneTreeTimer) -> void:
	if _pending_cue_timer != timer or phase != Phase.CALL or _index != idx:
		return
	compare_note.emit(played, idx)
	_schedule_call_cue(_preset.notes[idx], idx)

func _fire_call_cue(note: String, idx: int, timer: SceneTreeTimer) -> void:
	# Bail se outra submit_note do usuário substituiu este timer pendente
	if _pending_cue_timer != timer:
		return
	if phase != Phase.CALL:
		return
	if _index != idx:
		return
	_pending_cue_timer = null
	call_cue.emit(note, idx)

## Reemite o call_cue da nota atual no modo CALL sem computar tropeço nem penalizar estrelas.
func replay_current_cue() -> void:
	if phase != Phase.CALL:
		return
	if _preset == null:
		return
	if _index >= _preset.notes.size():
		return
	if ouvindo_a_frase:
		parar_a_frase()
		return
	_pending_cue_timer = null
	call_cue.emit(_preset.notes[_index], _index)

func _set_phase(p: int) -> void:
	if phase == p:
		return
	phase = p
	phase_changed.emit(p)

## Dispatcher de tick. Timer chama isto; testes chamam direto (relógio injetável).
## A vez do jogador (CALL) não é pautada por tick: sem pressão de tempo.
func _advance() -> void:
	match phase:
		Phase.PREVIEW:
			_preview_step()
		Phase.CALL:
			# Só a frase pedida de novo anda por tick: a vez do jogador não tem pressa.
			if ouvindo_a_frase:
				_phrase_step()
		Phase.REPLAY:
			_replay_step()

func get_replay_note_duration_sec(idx: int) -> float:
	if _preset == null:
		return beat_sec()
	if _preset.get("note_durations") != null and idx < _preset.note_durations.size():
		return float(_preset.note_durations[idx]) * beat_sec()
	return beat_sec()

func get_replay_note_rest_sec(idx: int) -> float:
	if _preset == null:
		return 0.0
	if _preset.get("note_rests") != null and idx < _preset.note_rests.size():
		return float(_preset.note_rests[idx]) * beat_sec()
	return 0.0

func get_replay_step_sec(idx: int) -> float:
	return get_replay_note_duration_sec(idx) + get_replay_note_rest_sec(idx)

func _preview_step() -> void:
	if _preview_index >= _preset.notes.size():
		_begin_call()
		return
	var idx := _preview_index
	_preview_index += 1
	preview_note.emit(_preset.notes[idx], idx)
	if _timer:
		_timer.one_shot = true
		_timer.start(get_replay_step_sec(idx))

func _begin_call() -> void:
	if _timer:
		_timer.stop()  # CALL é orientado a input, sem relógio
	_pending_cue_timer = null
	_index = 0
	_attempted_current = false
	_start_ticks_ms = Time.get_ticks_msec()
	_set_phase(Phase.CALL)
	call_cue.emit(_preset.notes[_index], _index)

func _begin_replay() -> void:
	_pending_cue_timer = null
	_stats.elapsed_sec = float(Time.get_ticks_msec() - _start_ticks_ms) / 1000.0
	_replay_index = 0
	_set_phase(Phase.REPLAY)
	if _timer:
		_timer.one_shot = true
		_timer.start(beat_sec())

func _replay_step() -> void:
	if _replay_index >= _preset.notes.size():
		_finish()
		return
	var idx := _replay_index
	_replay_index += 1
	replay_note.emit(_preset.notes[idx], idx)
	if _timer:
		_timer.one_shot = true
		_timer.start(get_replay_step_sec(idx))

func _finish() -> void:
	if _timer:
		_timer.stop()
	_set_phase(Phase.DONE)
	sequence_complete.emit(_stats.duplicate())
