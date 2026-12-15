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
