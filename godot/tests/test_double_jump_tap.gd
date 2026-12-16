extends GutTest
## O 2º Si (Si Si, desarmar o pulo no lugar) ganha um pulinho: dois quiques curtos na pose do pulo,
## só no y do sprite, que acaba em idle. Pedido do dono, 2026-12-15. O pulinho NÃO prende nada:
## state, grid_position, position, _jumping e _after_jump ficam como estão, e qualquer outra coisa
## que o personagem faça o corta e devolve o sprite ao chão. Nada aqui espera tempo real: o tween
## do pulinho (o _arc_tween) é pausado e andado com custom_step.

const CharacterScene := preload("res://scenes/Character.tscn")
const PlaygroundScene := preload("res://scenes/Playground.tscn")
## Concluir uma sequência grava progresso: nunca no save de quem joga.
const TEST_SAVE_PATH := "user://test_double_jump_tap_save.json"

const START := Vector2i(5, 5)
const EAST := Vector2i(1, -1)  # D4
## As 8 direções que o personagem conhece (as chaves de Character.DIRECTION_TO_KEY): as 5 vistas
## (s, se, e, ne, n) e as 3 que são espelho (ne, e e se virados).
const ALL_DIRECTIONS := [
	Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]
## Os dois quiques: a altura de cada um em px; e a duração do pulinho inteiro
## (2 x 0,07 + 0,05 de toque + 2 x 0,06 + 0,05 de toque = 0,36 s).
const PEAKS := [9.0, 6.0]
const HOP_SEC := 0.36

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	SaveManager.load_data()
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _make_character(blocked := {}) -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = START
	c.blocked_tiles = blocked
	add_child_autofree(c)
	return c

func _anim(c: Node) -> String:
	return String(c._animated_sprite.animation).get_slice("_", 0)

## Quanto o sprite está acima do chão, em px.
func _lift(c: Node) -> float:
	return c._sprite_base_y - c._animated_sprite.position.y

## O tween vivo e andável (um tween morto ou terminado não é).
func _alive(t: Tween) -> bool:
	return t != null and t.is_valid()

## O 2º Si: arma e desarma. Devolve o tween do pulinho, já pausado (null se não houve pulinho).
func _second_si(c: Node) -> Tween:
	c.handle_action("B4")
	c.handle_action("B4")
	var hop: Tween = c._arc_tween
	if hop != null:
		hop.pause()
	return hop

## O que o pulinho não pode tocar: o personagem segue parado e livre na casa.
func _problems_with_the_character(c: Node) -> Array:
	var out: Array = []
	if c.state != c.State.IDLE:
		out.append("state=%s" % c.state)
	if c.grid_position != START:
		out.append("grid_position=%s" % c.grid_position)
	if c.position != c.grid_to_world(START):
		out.append("position=%s" % c.position)
	if c._jumping:
		out.append("_jumping")
	if not c._after_jump.is_empty():
		out.append("_after_jump cheia")
	if c._jump_next:
		out.append("_jump_next")
	return out

# --- O que o 2º Si dispara -----------------------------------------------------------------------

func test_the_second_si_starts_a_hop_that_ends_standing_on_the_ground():
	var c = _make_character()
	var hop := _second_si(c)
	assert_not_null(hop, "o pulinho vive no _arc_tween: tudo o que já corta o arco do salto o corta também")
	if hop == null:
		return
	assert_true(_alive(hop))
	assert_eq(_anim(c), "jump", "a pose do pulo entra no próprio toque")
	assert_eq(_lift(c), 0.0, "no toque o sprite ainda está no chão")
	watch_signals(hop)
	hop.custom_step(1.0)
	assert_signal_emitted(hop, "finished", "o pulinho chegou ao fim")
	assert_eq(_anim(c), "idle", "acaba de pé")
	assert_eq(_lift(c), 0.0, "o y volta EXATO ao do chão")
	assert_eq(c._animated_sprite.offset, c._sprite_base_offset, "o offset nunca foi mexido")
	assert_eq(_problems_with_the_character(c), [])

## A linha do tempo: pose do pulo, quique de 9 px, toque agachado, quique de 6 px, toque, idle.
func test_the_hop_has_two_bounces_with_a_crouch_touch_between_them():
	var c = _make_character()
	var hop := _second_si(c)
	assert_not_null(hop)
	if hop == null:
		return
	var step := 0.005
	var t := 0.0
	var poses: Array = [_anim(c)]
	var max_lift := 0.0
	var air_spans := 0
	var peaks: Array = []
	var in_air := false
	var span_peak := 0.0
	var first_crouch_at := -1.0
	var idle_at := -1.0
	var ground_problems: Array = []
	var char_problems: Array = []
	while _alive(hop) and t < 0.6:
		hop.custom_step(step)
		t += step
		var pose := _anim(c)
		var lift := _lift(c)
		if pose != poses[poses.size() - 1]:
			poses.append(pose)
		max_lift = maxf(max_lift, lift)
		if lift < -0.0001:
			ground_problems.append("abaixo do chão em %.3f: %f" % [t, lift])
		if (pose == "crouch" or pose == "idle") and lift != 0.0:
			ground_problems.append("%s no ar em %.3f: %f" % [pose, t, lift])
		if pose == "crouch" and first_crouch_at < 0.0:
			first_crouch_at = t
		if pose == "idle" and idle_at < 0.0:
			idle_at = t
		if lift > 0.05 and not in_air:
			in_air = true
			air_spans += 1
			span_peak = 0.0
		if in_air:
			span_peak = maxf(span_peak, lift)
		if lift <= 0.05 and in_air:
			in_air = false
			peaks.append(span_peak)
		char_problems.append_array(_problems_with_the_character(c))
	assert_eq(poses, ["jump", "crouch", "jump", "crouch", "idle"], "as poses, em ordem")
	assert_eq(air_spans, 2, "dois quiques")
	assert_eq(peaks.size(), 2)
	if peaks.size() == 2:
		assert_almost_eq(peaks[0], PEAKS[0], 0.2, "o 1º quique sobe 9 px")
		assert_almost_eq(peaks[1], PEAKS[1], 0.2, "o 2º sobe 6 px")
	assert_lte(max_lift, PEAKS[0] + 0.0001, "nunca passa de 9 px (o salto de verdade sobe 20)")
	assert_almost_eq(first_crouch_at, 0.14, 0.012, "o 1º quique inteiro acaba em 0,14 s")
	assert_almost_eq(idle_at, HOP_SEC, 0.012, "o pulinho inteiro dura 0,36 s")
	assert_eq(ground_problems, [], "agachado e de pé o sprite está no chão, e nunca abaixo dele")
	assert_eq(char_problems, [], "state, grade, posição do mundo, _jumping e _after_jump não se mexem em nenhum quadro")
	assert_eq(_anim(c), "idle")
	assert_eq(_lift(c), 0.0)

## O pulinho olha para onde Arthur olha, nas 5 vistas e no espelho, em cada pose (pulo, agachado,
## idle). O auxiliar _anim() só compara o nome da pose, sem a vista nem o flip_h; aqui se confere a
## animação inteira e o espelho contra o que _animation_for devolve para a direção. Todos os outros
## testes usam a direção padrão (0, 1), a vista "se" espelhada: sozinhos, deixariam passar um pulinho
## virado para o lado errado.
func test_the_hop_faces_where_arthur_faces():
	var views := {}
	var mirrored := 0
	for dir in ALL_DIRECTIONS:
		var c = _make_character()
		c._last_direction = dir
		var hop := _second_si(c)
		if hop == null:
			assert_not_null(hop, "direção %s: sem pulinho" % [dir])
			continue
		var jump: Dictionary = c._animation_for("jump", dir)
		var crouch: Dictionary = c._animation_for("crouch", dir)
		var idle: Dictionary = c._animation_for("idle", dir)
		views[jump.anim] = true
		if jump.flip:
			mirrored += 1
		assert_eq(String(c._animated_sprite.animation), jump.anim, "direção %s: a vista do pulo" % [dir])
		assert_eq(c._animated_sprite.flip_h, jump.flip, "direção %s: o espelho do pulo" % [dir])
		hop.custom_step(0.16)  # no toque agachado entre os dois quiques
		assert_eq(String(c._animated_sprite.animation), crouch.anim, "direção %s: a vista do agachado" % [dir])
		assert_eq(c._animated_sprite.flip_h, crouch.flip, "direção %s: o espelho do agachado" % [dir])
		hop.custom_step(1.0)  # o fim
		assert_eq(String(c._animated_sprite.animation), idle.anim, "direção %s: a vista do idle" % [dir])
		assert_eq(c._animated_sprite.flip_h, idle.flip, "direção %s: o espelho do idle" % [dir])
	assert_eq(views.size(), 5, "as 5 vistas do pulo foram vistas")
	assert_eq(mirrored, 3, "e as 3 direções espelhadas")

## Uma vez só com o relógio da cena (o resto usa custom_step): o pulinho acaba sozinho, de pé e
## no chão. A folga é grande (0,6 s para 0,36 s): chegar tarde não muda o estado final.
func test_the_hop_ends_by_itself_with_the_scene_clock():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_action("B4")
	assert_true(_alive(c._arc_tween), "pré-condição: o pulinho começou")
	await wait_seconds(0.6)
	assert_eq(_anim(c), "idle")
	assert_eq(_lift(c), 0.0)
	assert_eq(_problems_with_the_character(c), [])

# --- O que NÃO muda no 2º Si ---------------------------------------------------------------------

## O sinal, a bandeira, o anúncio e o earcon saem no toque, antes de qualquer quadro: o pulinho
## só reforça.
func test_the_second_si_keeps_the_signals_the_flag_and_the_announcement():
	var c = _make_character()
	c.handle_action("B4")
	watch_signals(c)
	c.handle_action("B4")
	assert_false(c._jump_next)
	assert_signal_emit_count(c, "armed_state_changed", 1)
	assert_signal_emitted_with_parameters(c, "armed_state_changed", [false, false])
	assert_signal_emit_count(c, "action_performed", 1)
	assert_signal_emitted_with_parameters(c, "action_performed", ["pular", START, c._last_direction])
	assert_eq(AccessibleAnnouncer._last_announced_text, "Salto desarmado.")
	assert_eq(AccessibleAnnouncer._ui_player.stream, AccessibleAnnouncer._get_or_create_earcon("cancel"),
		"o earcon de cancelar")

## A ordem no toque do 2º Si: primeiro o sinal (a luz do botão, a pílula e o piano se apagam por
## ele), depois o anúncio, e só então o pulinho. O pulinho reforça, nunca atrasa o resto: quem
## empurrasse o sinal ou o anúncio para depois dele não derrubaria nenhum outro teste. Cada
## momento é fotografado quando acontece: o sinal, e a primeira pose do pulo.
func test_the_signal_and_the_announcement_come_before_the_hop_starts():
	var c = _make_character()
	c.handle_action("B4")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Salto armado.", "pré-condição: o anúncio do 1º Si")
	var at_signal: Array = []
	var at_hop: Array = []
	var on_armed := func(_running: bool, jumping: bool) -> void:
		at_signal.append({"jumping": jumping, "hop_alive": _alive(c._arc_tween), "pose": _anim(c)})
	var on_pose := func() -> void:
		if _anim(c) == "jump" and at_hop.is_empty():
			at_hop.append({"said": AccessibleAnnouncer._last_announced_text, "signals": at_signal.size()})
	c.armed_state_changed.connect(on_armed)
	c._animated_sprite.animation_changed.connect(on_pose)
	c.handle_action("B4")
	assert_eq(at_signal.size(), 1, "o sinal saiu dentro do toque")
	if at_signal.size() == 1:
		assert_false(at_signal[0].jumping, "o sinal diz que o salto desarmou")
		assert_false(at_signal[0].hop_alive, "no instante do sinal o pulinho ainda não existe")
		assert_ne(at_signal[0].pose, "jump", "nem a pose do pulo entrou")
	assert_eq(at_hop.size(), 1, "o pulinho começou: a pose do pulo entrou uma vez")
	if at_hop.size() == 1:
		assert_eq(at_hop[0].said, "Salto desarmado.", "quando o pulinho começa o anúncio já saiu")
		assert_eq(at_hop[0].signals, 1, "e o sinal também")

## Com a corrida armada o 2º Si segue devolvendo a largada, como antes (test_run_stance.gd).
func test_with_the_run_armed_the_second_si_gives_the_start_stance_and_no_hop():
	var c = _make_character()
	c.handle_action("As4")
	c.handle_action("B4")
	c.handle_action("B4")
	assert_eq(_anim(c), "runprep")
	assert_false(_alive(c._arc_tween), "sem pulinho: a largada é a resposta")

## Desarmar em pleno salto continua sendo só desarmar: o arco é o do salto.
func test_unarming_in_the_air_is_still_just_unarming():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_note("D4")
	var arc: Tween = c._arc_tween
	assert_true(_alive(arc), "pré-condição: o arco do salto")
	c.handle_action("B4")  # arma de novo no ar
	c.handle_action("B4")  # e desarma no ar
	assert_true(c._jumping)
	assert_eq(c.state, c.State.RUN)
	assert_true(c._arc_tween == arc, "o arco continua o do salto")
	assert_false(c._jump_next)

## Si Si no meio de um passo (state WALK, sem _jumping): o 2º Si desarma, mas o pulinho fica de
## fora, senão a pose do pulo e o y subindo rodariam em cima do passo. É a guarda de state de
## _start_unarm_hop, sozinha: a de _jumping não pega este caso (test_unarming_in_the_air...
## tem _jumping junto, e uma guarda esconderia a outra).
func test_the_second_si_in_the_middle_of_a_step_does_not_hop():
	var c = _make_character()
	c.handle_note("D4")
	assert_eq(c.state, c.State.WALK, "pré-condição: andando")
	assert_false(c._jumping, "pré-condição: sem salto, só o passo")
	c.handle_action("B4")
	assert_true(c._jump_next, "pré-condição: o 1º Si armou no meio do passo")
	c.handle_action("B4")
	assert_false(c._jump_next, "o 2º Si desarmou")
	assert_false(_alive(c._arc_tween), "sem pulinho no meio do passo")
	assert_eq(_anim(c), "walk", "a pose segue a de andar")
	assert_eq(_lift(c), 0.0, "o sprite não saiu do chão")
	assert_eq(c.state, c.State.WALK, "o passo segue")

## O desarme silencioso do código (a melodia não usou o Si para saltar) não ganha o pulinho.
func test_the_silent_disarm_does_not_hop():
	var c = _make_character()
	c.handle_action("B4")
	var names: Array = []
	c._animated_sprite.animation_changed.connect(func(): names.append(_anim(c)))
	watch_signals(c)
	c.disarm()
	assert_false(c._jump_next)
	assert_eq(_anim(c), "idle", "levanta na hora, como sempre")
	assert_eq(names, ["idle"], "nenhuma pose de pulo passou por aqui")
	assert_false(_alive(c._arc_tween))
	assert_signal_emitted_with_parameters(c, "armed_state_changed", [false, false])

# --- Não bloqueia: a próxima nota começa na hora ---------------------------------------------------

func test_walking_right_after_the_second_si_starts_at_once_and_cuts_the_hop():
	var c = _make_character()
	var hop := _second_si(c)
	assert_not_null(hop)
	if hop == null:
		return
	assert_true(c._after_jump.is_empty() and not c._jumping, "o pulinho não pega a fila do salto")
	hop.custom_step(0.03)  # no meio do 1º quique
	assert_gt(_lift(c), 0.0, "pré-condição: no ar")
	c.handle_note("D4")
	assert_eq(c.grid_position, START + EAST, "o passo saiu no mesmo instante")
	assert_eq(c.state, c.State.WALK)
	assert_eq(_anim(c), "walk")
	assert_eq(_lift(c), 0.0, "o sprite voltou ao chão")
	assert_false(_alive(hop), "o pulinho acabou")
	assert_true(c._after_jump.is_empty())
	hop.custom_step(1.0)  # o resto do pulinho não acontece
	assert_eq(_anim(c), "walk")
	assert_eq(_lift(c), 0.0)
	assert_true(_alive(c._tween), "o passo anda")
	c._tween.pause()
	c._tween.custom_step(1.0)
	assert_eq(c.position, c.grid_to_world(START + EAST))
	assert_eq(c.state, c.State.IDLE)
	assert_eq(_anim(c), "idle")
	assert_eq(_lift(c), 0.0)

## Cada coisa que o personagem faz depois do 2º Si corta o pulinho: [nome, o que faz, a pose que fica].
func test_everything_that_comes_after_cuts_the_hop_and_leaves_the_sprite_on_the_ground():
	var cuts := [
		["andar", func(c): c.handle_note("D4"), "walk"],
		["correr", func(c): c._try_run(EAST), "run"],
		["pegar (Lá)", func(c): c.handle_action("A4"), "interact"],
		["interagir (Sol#)", func(c): c.handle_action("Gs4"), "attack"],
		["armar a corrida (Lá#)", func(c): c.handle_action("As4"), "runprep"],
		["armar o pulo de novo (3º Si)", func(c): c.handle_action("B4"), "crouch"],
		["tropeço", func(c): c._enter_trip(EAST), "trip"],
		["salto da melodia (leap)", func(c): c.leap(EAST), "crouch"],
		["reset", func(c): c.reset(), "idle"],
		["armar de novo depois de um tropeço (rearm_jump)", func(c): c.rearm_jump(), "crouch"],
	]
	for cut in cuts:
		# em duas fases do pulinho: no ar do 1º quique e no toque entre os dois
		for at_sec in [0.03, 0.16]:
			var c = _make_character()
			var label: String = "%s, a %.2f s" % [cut[0], at_sec]
			var hop := _second_si(c)
			if hop == null:
				assert_not_null(hop, "%s: sem pulinho" % label)
				continue
			hop.custom_step(at_sec)
			cut[1].call(c)
			assert_false(_alive(hop), "%s: o pulinho foi cortado" % label)
			assert_eq(_lift(c), 0.0, "%s: sprite no chão" % label)
			assert_eq(_anim(c), cut[2], "%s: a pose é a de quem cortou" % label)
			hop.custom_step(1.0)  # o que sobrava dele não pode acontecer
			assert_eq(_anim(c), cut[2], "%s: nenhum callback do pulinho tocou a pose depois" % label)
			assert_eq(_lift(c), 0.0, "%s: nem o y" % label)

func test_the_third_si_arms_again_and_the_crouch_comes_back_at_once_without_any_hop_left():
	var c = _make_character()
	for at_sec in [0.0, 0.03, 0.07, 0.15, 0.22, 0.33]:
		var hop := _second_si(c)
		if hop == null:
			assert_not_null(hop, "sem pulinho")
			return
		hop.custom_step(at_sec)
		c.handle_action("B4")  # o 3º Si
		assert_true(c._jump_next, "a %.2f s: armou de novo" % at_sec)
		assert_eq(_anim(c), "crouch", "a %.2f s: o agachado de espera voltou na hora" % at_sec)
		assert_eq(_lift(c), 0.0)
		assert_false(_alive(hop))
		hop.custom_step(1.0)
		assert_eq(_anim(c), "crouch", "a %.2f s: sem resto do pulinho" % at_sec)
		assert_eq(_lift(c), 0.0)
		assert_false(_alive(c._arc_tween))
		assert_eq(_problems_with_the_character(c).size(), 1, "só o _jump_next armado")
		c.handle_action("B4")  # o 4º desarma de novo: o ciclo recomeça limpo e termina de pé
		var again: Tween = c._arc_tween
		assert_true(_alive(again), "a %.2f s: o 4º Si faz um pulinho novo" % at_sec)
		if again != null:
			again.pause()
			again.custom_step(1.0)
		assert_eq(_anim(c), "idle")
		assert_eq(_lift(c), 0.0)
		assert_eq(_problems_with_the_character(c), [])

## O timer do Lá (0,5 s), solto, acordaria no meio do pulinho (Si Lá Si em S1.4 e S1.8) e o
## cortaria. A marca do gesto sobe no 2º Si: o timer velho já não é o do momento.
func test_the_timer_of_a_la_before_the_second_si_does_not_cut_the_hop():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_action("A4")  # Lá com o pulo armado: pega, e o timer do gesto fica pendente
	var gen: int = c._gesture_gen
	c.handle_action("B4")
	var hop: Tween = c._arc_tween
	assert_not_null(hop)
	if hop == null:
		return
	hop.pause()
	hop.custom_step(0.03)
	assert_gt(_lift(c), 0.0, "pré-condição: no ar do 1º quique")
	c._on_gesture_timeout(gen)  # o timer do Lá acorda agora
	assert_true(_alive(hop), "o pulinho segue")
	assert_eq(_anim(c), "jump")
	assert_gt(_lift(c), 0.0)
	hop.custom_step(1.0)
	assert_eq(_anim(c), "idle")
	assert_eq(_lift(c), 0.0)

func test_freeing_the_character_during_the_hop_leaves_nothing_behind():
	var c = CharacterScene.instantiate()
	c.grid_position = START
	add_child(c)
	c.handle_action("B4")
	c.handle_action("B4")
	var hop: Tween = c._arc_tween
	assert_not_null(hop, "pré-condição: o pulinho")
	if hop == null:
		return
	watch_signals(hop)
	c.queue_free()
	await wait_seconds(0.45)  # mais que os 0,36 s do pulinho: o único teste que olha o tempo da cena
	assert_false(is_instance_valid(c))
	assert_signal_not_emitted(hop, "finished", "o tween morreu com o personagem: nada do pulinho rodou depois")

# --- O salto aprovado não muda ----------------------------------------------------------------------

## [t acumulado, animação, altura]: Si e direção, andados em passo com o _tween e o _arc_tween.
func _jump_timeline(c: Node) -> Array:
	var arc: Tween = c._arc_tween  # o _touch_down o solta (null) antes do fim: guarda-se este
	c._tween.pause()
	arc.pause()
	var out: Array = []
	var at := 0.0
	for step in [0.14, 0.13, 0.02, 0.23, 0.18, 0.07, 0.10, 0.02]:
		arc.custom_step(step)
		c._tween.custom_step(step)
		at += step
		out.append([snappedf(at, 0.001), _anim(c), snappedf(_lift(c), 0.01)])
	return out

func test_the_approved_jump_keeps_its_timeline():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_note("D4")
	var timeline := _jump_timeline(c)
	assert_eq(c.JUMP_CROUCH_SEC, 0.28)
	assert_eq(c.JUMP_AIR_SEC, 0.48)
	assert_eq(c.JUMP_LAND_SEC, 0.12)
	assert_eq(c.JUMP_ARC_HEIGHT_PX, 20.0)
	assert_eq(timeline[0], [0.14, "crouch", 0.0], "agachado e parado")
	assert_eq(timeline[1], [0.27, "crouch", 0.0])
	assert_eq(timeline[2][0], 0.29)
	assert_eq(timeline[2][1], "jump", "o ar começa em 0,28 s")
	assert_gt(timeline[2][2], 0.0)
	assert_lt(timeline[2][2], 2.0, "10 ms de subida: 1,6 px")
	assert_eq(timeline[3][1], "jump")
	assert_almost_eq(timeline[3][2], 20.0, 0.2, "o pico do arco, 20 px, em 0,52 s")
	assert_eq(timeline[4][1], "jump")
	assert_gt(timeline[4][2], 3.0)
	assert_eq(timeline[5], [0.77, "crouch", 0.0], "o pouso agachado em 0,76 s")
	assert_eq(timeline[6], [0.87, "crouch", 0.0])
	assert_eq(timeline[7], [0.89, "idle", 0.0], "de pé em 0,88 s")
	assert_eq(c.position, c.grid_to_world(START + EAST * 2))

## Com um pulinho feito antes (e cortado pelo 3º Si, ou pelo leap da melodia) o salto é igual.
func test_a_hop_before_the_jump_does_not_change_the_jump_timeline():
	var plain = _make_character()
	plain.handle_action("B4")
	plain.handle_note("D4")
	var expected := _jump_timeline(plain)
	var after_the_third = _make_character()
	var hop := _second_si(after_the_third)
	if hop == null:
		assert_not_null(hop)
		return
	hop.custom_step(0.03)
	after_the_third.handle_action("B4")
	after_the_third.handle_note("D4")
	assert_eq(_jump_timeline(after_the_third), expected, "Si Si Si e direção")
	var by_the_melody = _make_character()
	var hop2 := _second_si(by_the_melody)
	hop2.custom_step(0.03)
	by_the_melody.leap(EAST)
	assert_eq(_jump_timeline(by_the_melody), expected, "Si Si e o leap da melodia")

# --- Pela cena --------------------------------------------------------------------------------------

func _playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

func test_in_free_roam_the_second_si_hops_and_the_pill_and_the_light_go_away_at_once():
	var p = _playground()
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	p._on_note_triggered("B4")
	assert_true(p._note_panel._armed_row.visible, "pré-condição: armado")
	assert_true(p._special_actions._armed[3], "pré-condição: a luz do botão Pular acesa")
	assert_true(p._piano_input._armed[3], "pré-condição: o piano sabe que o salto está armado")
	p._on_note_triggered("B4")
	assert_false(p._note_panel._armed_row.visible, "a pílula apaga no toque")
	assert_false(p._special_actions._armed[3], "a luz do botão Pular apaga no mesmo toque")
	assert_false(p._piano_input._armed[3], "e o piano também, antes de qualquer quadro do pulinho")
	var hop: Tween = p._character._arc_tween
	assert_true(_alive(hop), "o pulinho do 2º Si no modo livre")
	assert_eq(_anim(p._character), "jump")

## Carrega a cena, passa a prévia e acerta todas as notas: cai na REPLAY, com o relógio parado.
func _into_the_replay(p: Node, preset_id: String) -> Array:
	p._begin_preset(preset_id, 0)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	var notes: Array = c._preset.notes
	for i in range(notes.size()):
		p._on_note_triggered(notes[i])
	assert_eq(c.phase, c.Phase.REPLAY, "pré-condição: na repetição")
	c._timer.stop()
	return notes

## Termina o passo que estiver andando (o tempo da melodia não é o do teste).
func _finish_the_step(ch: Node) -> void:
	if _alive(ch._tween):
		ch._tween.pause()
		ch._tween.custom_step(1.0)

func test_in_the_replay_of_s1_5_the_second_si_hops_and_the_next_step_cuts_it():
	var p = _playground()
	var notes := _into_the_replay(p, "arcade_suzuki_1_5")
	assert_eq(notes.slice(7, 10), ["B4", "B4", "Cs4"], "pré-condição: Si Si e depois movimento")
	var ch = p._character
	for i in range(9):
		p._on_replay_note(notes[i], i)
		_finish_the_step(ch)
	var hop: Tween = ch._arc_tween
	assert_true(_alive(hop), "o 2º Si da melodia ganha o pulinho")
	assert_eq(_anim(ch), "jump")
	var before: Vector2i = ch.grid_position
	p._on_replay_note(notes[9], 9)
	assert_ne(ch.grid_position, before, "o passo seguinte saiu na hora")
	assert_eq(ch.state, ch.State.WALK)
	assert_eq(_anim(ch), "walk")
	assert_false(_alive(hop))
	assert_eq(_lift(ch), 0.0)

## Si armado e uma nota de movimento: o disarm() do Playground é silencioso, sem pose de pulo.
func test_in_the_replay_of_s1_2_the_silent_disarm_does_not_hop():
	var p = _playground()
	var notes := _into_the_replay(p, "arcade_suzuki_1_2")
	assert_eq(notes.slice(7, 9), ["B4", "Cs4"], "pré-condição: Si armado e depois movimento")
	var ch = p._character
	for i in range(8):
		p._on_replay_note(notes[i], i)
		_finish_the_step(ch)
	assert_true(ch._jump_next, "pré-condição: o Si armou")
	var names: Array = []
	ch._animated_sprite.animation_changed.connect(func(): names.append(_anim(ch)))
	p._on_replay_note(notes[8], 8)
	assert_false(ch._jump_next)
	assert_false(names.has("jump"), "nenhum quique: o passo assume no mesmo quadro (viu %s)" % [names])
	assert_eq(_anim(ch), "walk")
