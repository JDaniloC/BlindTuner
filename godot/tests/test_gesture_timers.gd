extends GutTest
## Gestos e tropeço: os timers que marcam o fim do pegar (0,5 s), do interagir (0,667 s) e do
## tropeço (0,6 s) não podem sobreviver ao que veio depois (outro gesto, outro tropeço, o reset).
## Os relógios do teste e os do Character são todos SceneTreeTimer, movidos pelos mesmos quadros:
## a ordem entre eles é a do tempo de jogo, sem depender da velocidade da máquina.

const CharacterScene := preload("res://scenes/Character.tscn")

const START := Vector2i(5, 5)
const EAST := Vector2i(1, -1)  # D4
const WALL := Vector2i(4, 4)   # a casa de C4 (noroeste) partindo de START

func _make_character(blocked := {}) -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = START
	c.blocked_tiles = blocked
	add_child_autofree(c)
	return c

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _anim(c: Node) -> String:
	return String(c._animated_sprite.animation).get_slice("_", 0)

func _lift(c: Node) -> float:
	return c._sprite_base_y - c._animated_sprite.position.y

# --- O defeito: o timer de antes mexe no que veio depois --------------------------------------

## [primeira nota, segunda nota, segundos entre os toques, quanto esperar depois do 2º, animação do 2º]
## O timer do 1º acorda (0,5 s ou 0,667 s depois dele) no meio do 2º.
const GESTURE_PAIRS := [
	["A4", "A4", 0.40, 0.15, "interact"],    # Lá Lá: o 2º play() só retoma e o timer do 1º o corta
	["A4", "Gs4", 0.26, 0.29, "attack"],     # Lá Sol#
	["Gs4", "A4", 0.40, 0.30, "interact"],   # Sol# Lá (a REPLAY de S1.8 faz isso a 0,26 s)
]

func test_a_second_gesture_is_not_cut_short_by_the_first_ones_timer():
	for pair in GESTURE_PAIRS:
		var c = _make_character()
		var label := "%s e %s a %.2f s" % [pair[0], pair[1], pair[2]]
		c.handle_action(pair[0])
		await _wait(pair[2])
		c.handle_action(pair[1])
		await _wait(pair[3])
		assert_eq(_anim(c), pair[4], "%s: o gesto novo continua na tela depois do timer do antigo" % label)
		await _wait(0.6)
		assert_eq(_anim(c), "idle", "%s: e o timer do gesto novo ainda o encerra" % label)

## O 2º play() da mesma animação só retoma de onde estava (Godot 4.6.2, medido): sem o reinício
## explícito, o 2º Lá não recomeça.
func test_a_gesture_over_the_same_gesture_restarts_from_frame_zero():
	for pair in [["A4", "interact", 2], ["Gs4", "attack", 4]]:
		var c = _make_character()
		c.handle_action(pair[0])
		c._animated_sprite.set_frame_and_progress(pair[2], 0.5)  # no meio do gesto
		c.handle_action(pair[0])
		assert_eq(_anim(c), pair[1])
		assert_eq(c._animated_sprite.frame, 0, "%s: o 2º toque recomeça do quadro 0" % pair[1])
		assert_eq(c._animated_sprite.frame_progress, 0.0, "%s: e do começo do quadro" % pair[1])

## A última nota da CALL pode ser um gesto, e a entrada na REPLAY chama reset() no mesmo quadro
## (Playground.gd:559): o timer desse gesto sobrevive e cortaria o 1º gesto da REPLAY. Quem o
## invalida aqui é o gesto novo (a marca de reset() é o teste test_reset_raises_the_gesture_mark_on_its_own).
func test_a_gesture_after_a_reset_is_not_cut_by_the_timer_of_the_one_before():
	var c = _make_character()
	c.handle_action("A4")
	await _wait(0.05)
	c.reset()
	await _wait(0.35)
	c.handle_action("A4")
	await _wait(0.15)  # 0,55 s do 1º toque: o timer dele (0,5 s) já acordou
	assert_eq(_anim(c), "interact", "o gesto depois do reset não é cortado pelo timer de antes do reset")

## Mesmo caso do tropeço: quem invalida a saída velha é o tropeço novo (a marca de reset() é o
## teste test_reset_raises_the_trip_mark_on_its_own).
func test_a_trip_after_a_reset_is_not_ended_by_the_timer_of_the_one_before():
	var c = _make_character({ WALL: true })
	var seen: Array = []
	c.trip_state_changed.connect(func(tripping): seen.append(tripping))
	c.handle_note("C4")
	await _wait(0.2)
	c.reset()
	await _wait(0.05)
	c.handle_note("C4")  # o 2º tropeço, 0,25 s depois do 1º: vai até 0,85 s
	assert_eq(c.state, c.State.TRIP)
	await _wait(0.40)    # 0,65 s: o timer do 1º tropeço (0,6 s) já acordou
	assert_eq(c.state, c.State.TRIP, "o timer do tropeço de antes do reset não encerra o novo")
	assert_eq(seen, [true, true], "e nenhum 'saiu do tropeço' antes da hora")
	await _wait(0.30)
	assert_eq(c.state, c.State.IDLE, "o tropeço novo acaba no tempo dele")
	assert_eq(seen, [true, true, false])

## Tropeço em cima de tropeço (o comentário de _show_trip diz que recomeça): o alcance por toque é
## nulo (handle_note e o Playground travam com is_tripping), mas _enter_trip não se defende sozinho.
func test_a_trip_over_a_trip_lasts_the_second_ones_full_duration():
	var c = _make_character()
	var seen: Array = []
	c.trip_state_changed.connect(func(tripping): seen.append(tripping))
	c._enter_trip(Vector2i(0, 1), c.TripReason.NOTE_MISS)
	await _wait(0.3)
	c._enter_trip(Vector2i(0, 1), c.TripReason.NOTE_MISS)  # vai até 0,9 s
	await _wait(0.35)  # 0,65 s: o timer do 1º já acordou
	assert_eq(c.state, c.State.TRIP)
	assert_eq(seen, [true, true])
	await _wait(0.35)
	assert_eq(c.state, c.State.IDLE)
	assert_eq(seen, [true, true, false], "um só 'saiu do tropeço', no fim do 2º")

# --- Guardas: o que já é assim e não pode mudar -----------------------------------------------

func test_a_trip_after_a_gesture_is_not_cut_by_the_gestures_timer():
	var c = _make_character({ WALL: true })
	c.handle_action("A4")
	await _wait(0.2)
	c.handle_note("C4")
	assert_eq(c.state, c.State.TRIP)
	await _wait(0.35)  # 0,55 s: o timer do pegar (0,5 s) já acordou, com o tropeço no meio
	assert_eq(c.state, c.State.TRIP)
	assert_eq(_anim(c), "trip")
	await _wait(0.40)  # 0,95 s: o tropeço (0,2 + 0,6 = 0,8 s) acabou
	assert_eq(c.state, c.State.IDLE)
	assert_eq(_anim(c), "idle")

func test_a_gesture_after_the_trip_ends_plays_in_full():
	var c = _make_character({ WALL: true })
	c.handle_note("C4")
	await _wait(c.TRIP_DURATION_SEC + 0.1)
	assert_eq(c.state, c.State.IDLE)
	c.handle_action("A4")
	await _wait(0.3)
	assert_eq(_anim(c), "interact")
	await _wait(0.35)
	assert_eq(_anim(c), "idle")

## O que o timer velho do tropeço faz (chamar _exit_trip) não toca num gesto que começou depois do reset.
func test_the_old_trip_exit_does_not_touch_a_gesture_started_after_a_reset():
	var c = _make_character({ WALL: true })
	c.handle_note("C4")
	c.reset()
	c.handle_action("Gs4")
	c._exit_trip()
	assert_eq(c.state, c.State.IDLE)
	assert_eq(_anim(c), "attack")

## Os dois sinais do gesto saem a cada toque: o reinício é só visual.
func test_the_restart_is_only_visual_both_signals_still_fire():
	var c = _make_character()
	watch_signals(c)
	c.handle_action("A4")
	c.handle_action("A4")
	c.handle_action("Gs4")
	c.handle_action("Gs4")
	assert_signal_emit_count(c, "listening_focus_requested", 2)
	assert_signal_emit_count(c, "tactile_pulse_requested", 2)
	assert_signal_emit_count(c, "action_performed", 4)

func test_the_durations_do_not_change():
	var c = _make_character()
	assert_eq(c.INTERACT_DURATION_SEC, 0.5)
	assert_eq(c.ATTACK_DURATION_SEC, 0.667)
	assert_eq(c.TRIP_DURATION_SEC, 0.6)

## Passo, gesto, passo: a posição, o estado e o pé da caminhada são os de sempre.
func test_a_gesture_between_two_steps_leaves_the_walk_as_it_was():
	var c = _make_character()
	c.handle_note("D4")
	c.handle_action("A4")
	c.handle_note("Cs4")  # outra nota: o mesmo D4 em menos de 400 ms seria o toque duplo (corrida)
	assert_eq(c.grid_position, START + EAST + Vector2i(0, -1))
	assert_eq(c.state, c.State.WALK)
	c._tween.pause()
	c._tween.custom_step(1.0)
	assert_eq(c.state, c.State.IDLE)
	assert_eq(c.position, c.grid_to_world(c.grid_position))
	assert_eq(c._next_walk_frame, 0, "dois passos devolvem o contador do pé ao começo")

## O pulo aprovado: a linha do tempo de agachar, voar, aterrissar e levantar, com um timer de gesto
## ainda pendente (ele acorda no meio do voo e tem de ser inofensivo).
func test_a_gesture_before_the_jump_leaves_the_jump_timeline_as_it_was():
	var c = _make_character()
	c.handle_action("A4")
	c.handle_action("B4")
	c.handle_note("D4")
	c._tween.pause()
	var seen: Array = [_anim(c)]
	for step in [0.27, 0.02, 0.5, 0.1]:
		c._tween.custom_step(step)
		seen.append(_anim(c))
	assert_eq(seen, ["crouch", "crouch", "jump", "crouch", "idle"])
	assert_eq(c.state, c.State.IDLE)
	assert_eq(c.position, c.grid_to_world(c.grid_position))

func test_the_gesture_timer_in_flight_does_not_touch_the_jump():
	var c = _make_character()
	c.handle_action("A4")  # o timer do gesto (0,5 s) acorda no ar
	c.handle_action("B4")
	c.handle_note("D4")
	await _wait(0.6)       # o ar vai de 0,28 s a 0,76 s
	assert_eq(_anim(c), "jump")
	assert_gt(_lift(c), 1.0)
	await _wait(0.4)       # 1,0 s: chegou aos 0,88 s
	assert_eq(_anim(c), "idle")
	assert_eq(_lift(c), 0.0)

func test_a_gesture_before_the_armed_run_leaves_the_run_timeline_as_it_was():
	var c = _make_character()
	c.handle_action("As4")
	c.handle_action("A4")
	c.handle_note("D4")
	c._tween.pause()
	assert_eq(_anim(c), "runset", "a antecipação")
	c._tween.custom_step(c.RUN_WINDUP_SEC + 0.001)
	assert_eq(_anim(c), "run", "a arrancada")
	c._tween.custom_step(1.0)
	assert_eq(c.state, c.State.IDLE)
	assert_eq(c.position, c.grid_to_world(c.grid_position))

# --- A marca de cada timer: o que o timer velho faz quando acorda ------------------------------

## A REPLAY de S1.8: o Lá a 0,26 s do Sol#. Num quadro lento o Timer do Conductor (que dispara o
## 2º gesto) e o timer solto do 1º caem no mesmo quadro, e o do Conductor vem primeiro (medido).
func test_the_old_gesture_timer_waking_in_the_same_frame_as_the_new_gesture_changes_nothing():
	var c = _make_character()
	c.handle_action("Gs4")
	var old: int = c._gesture_gen
	c.handle_action("A4")
	c._on_gesture_timeout(old)
	assert_eq(_anim(c), "interact", "o timer do Sol# acordou depois do Lá começar e não o cortou")
	c._on_gesture_timeout(c._gesture_gen)
	assert_eq(_anim(c), "idle", "o timer do Lá encerra o Lá")

## Pegar e interagir na fila de um pulo rodam no mesmo quadro, na chegada: vale o último, e só o
## timer do último age.
func test_two_gestures_queued_behind_a_jump_leave_one_valid_timer():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_note("D4")
	c.handle_action("A4")
	c.handle_action("Gs4")
	var before: int = c._gesture_gen
	c._tween.pause()
	c._tween.custom_step(1.0)  # o pouso: os dois gestos da fila rodam
	assert_eq(c._gesture_gen, before + 2)
	c._on_gesture_timeout(before + 1)
	assert_eq(_anim(c), "attack", "o timer do pegar (o 1º da fila) ficou velho")
	c._on_gesture_timeout(before + 2)
	assert_eq(_anim(c), "idle")

## O que o tropeço novo faz com a saída do tropeço de antes do reset: o _show_trip sobe a marca.
func test_a_new_trip_after_a_reset_makes_the_trip_exit_of_before_stale():
	var c = _make_character({ WALL: true })
	c.handle_note("C4")
	var old: int = c._trip_gen
	c.reset()
	c.handle_note("C4")
	c._on_trip_timeout(old)
	assert_eq(c.state, c.State.TRIP)
	c._on_trip_timeout(c._trip_gen)
	assert_eq(c.state, c.State.IDLE)

## O que o gesto novo faz com o fim do gesto de antes do reset: o _start_gesture_timer sobe a marca.
func test_a_new_gesture_after_a_reset_makes_the_gesture_end_of_before_stale():
	var c = _make_character()
	c.handle_action("A4")
	var old: int = c._gesture_gen
	c.reset()
	c.handle_action("A4")
	c._on_gesture_timeout(old)
	assert_eq(_anim(c), "interact")

## O reset() sobe as duas marcas por conta própria (spec 4.5): o timer marcado antes dele fica velho
## já ali, sem esperar o próximo gesto ou tropeço. Nenhuma pose depende disso hoje (o gesto e o
## tropeço seguintes sobem a marca de qualquer jeito, e o timer velho acordando em repouso só
## repõe o repouso), então os testes acima não o seguram: estes dois seguram as marcas.
func test_reset_raises_the_gesture_mark_on_its_own():
	var c = _make_character()
	c.handle_action("A4")
	var old: int = c._gesture_gen
	c.reset()
	assert_gt(c._gesture_gen, old, "o reset() invalida o fim do gesto que estava marcado")

func test_reset_raises_the_trip_mark_on_its_own():
	var c = _make_character({ WALL: true })
	c.handle_note("C4")
	var old: int = c._trip_gen
	c.reset()
	assert_gt(c._trip_gen, old, "o reset() invalida a saída do tropeço que estava marcada")

## tatear() e escutar() não olham is_tripping(): um gesto no meio do tropeço não pode orfanar a
## saída dele (por isso são dois contadores, e não um).
func test_a_gesture_during_a_trip_does_not_orphan_the_trip_exit():
	var c = _make_character({ WALL: true })
	c.handle_note("C4")
	var gen: int = c._trip_gen
	c.escutar()
	c._on_trip_timeout(gen)
	assert_eq(c.state, c.State.IDLE)
