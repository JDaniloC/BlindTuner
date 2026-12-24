extends GutTest

# O pulo passa por cima da casa do meio e cai na segunda. Nas cenas da campanha o Si
# seguido de uma nota de movimento é esse salto, e a casa saltada é um bueiro.

const CharacterScene := preload("res://scenes/Character.tscn")
const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")

const EAST := Vector2i(1, -1)  # D4: direita na tela
const START := Vector2i(5, 5)
const OVER := Vector2i(6, 4)
const LANDING := Vector2i(7, 3)
## A cena 2.1: o que se toca até a beira do bueiro, onde ela salta e para que lado.
const BEFORE_THE_SI := ["D4", "D4", "Ds4", "D4", "C4", "D4", "As4", "G4", "D4", "D4", "Ds4", "D4"]
const EDGE := Vector2i(9, 6)
const PIT := Vector2i(8, 5)
const BEYOND := Vector2i(7, 4)
const JUMP_NOTE := "C4"
const JUMP_DIR := Vector2i(-1, -1)
const CROUCH_SHEET := "res://assets/sprites/pipeline/character/arthur_agacha_poses_64x320.png"

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _make_character(blocked := {}, hazards := {}) -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = START
	c.blocked_tiles = blocked
	c.hazard_tiles = hazards
	add_child_autofree(c)
	return c

func _anim(c: Node) -> String:
	return String(c._animated_sprite.animation).get_slice("_", 0)

## Quanto o sprite está acima do chão, em px.
func _lift(c: Node) -> float:
	return c._sprite_base_y - c._animated_sprite.position.y

func _jump_sec(c: Node) -> float:
	return c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC + c.JUMP_LAND_SEC

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

## Um quadro de jogo por amostra, por `sec` segundos.
func _record(c: Node, sec: float) -> Array:
	var out: Array = []
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		out.append({ "anim": _anim(c), "lift": _lift(c), "pos": c.position })
	return out

func _assert_grounded(c: Node, anim: String, context: String) -> void:
	assert_eq(_anim(c), anim, "%s: animação" % context)
	assert_eq(_lift(c), 0.0, "%s: sprite no chão" % context)
	assert_eq(c.position, c.grid_to_world(c.grid_position), "%s: desenhado na casa de grid_position" % context)

# --- A regra ------------------------------------------------------------------

func test_jump_crosses_a_hole_and_lands_two_tiles_ahead():
	var c = _make_character({}, { OVER: true })
	c.handle_action("B4")
	c.handle_note("D4")
	assert_false(c.is_tripping())
	assert_eq(c.grid_position, LANDING)

func test_jump_with_the_landing_taken_trips_in_place():
	for taken in [[{ LANDING: true }, {}], [{}, { LANDING: true }]]:
		for armed in [["B4"], ["As4", "B4"]]:
			var c = _make_character(taken[0], taken[1])
			for note in armed:
				c.handle_action(note)
			c.handle_note("D4")
			assert_true(c.is_tripping(), "%s %s" % [taken, armed])
			assert_eq(c.grid_position, START, "não pousa na casa do meio: %s %s" % [taken, armed])
			assert_eq(c.position, c.grid_to_world(START), "%s %s" % [taken, armed])

func test_a_wall_in_the_middle_is_not_jumped():
	var c = _make_character({ OVER: true })
	c.handle_action("B4")
	c.handle_note("D4")
	assert_true(c.is_tripping())
	assert_eq(c.grid_position, START)

func test_walking_or_running_into_a_hole_trips_without_entering():
	var walk = _make_character({}, { OVER: true })
	walk.handle_note("D4")
	assert_true(walk.is_tripping(), "andando")
	assert_eq(walk.grid_position, START, "andando")
	var armed = _make_character({}, { OVER: true })
	armed.handle_action("As4")
	armed.handle_note("D4")
	assert_true(armed.is_tripping(), "corrida armada")
	assert_eq(armed.grid_position, START, "corrida armada")
	var double_tap = _make_character({}, { OVER: true })
	double_tap._last_note_key = "D4"
	double_tap._last_note_time_ms = Time.get_ticks_msec()
	double_tap.handle_note("D4")
	assert_true(double_tap.is_tripping(), "toque duplo")
	assert_eq(double_tap.grid_position, START, "toque duplo")

func test_running_jump_crosses_the_hole_too():
	var c = _make_character({}, { OVER: true })
	c.handle_action("As4")
	c.handle_action("B4")
	c.handle_note("D4")
	assert_eq(c.grid_position, LANDING)
	await _wait(c.JUMP_RUN_UP_SEC + c.JUMP_AIR_SEC + c.JUMP_LAND_SEC + 0.15)
	_assert_grounded(c, "idle", "depois do salto com embalo")

# --- Armado -------------------------------------------------------------------

func test_armed_jump_waits_crouched_and_still():
	var c = _make_character()
	c.handle_action("B4")
	assert_eq(_anim(c), "crouch")
	var offset: Vector2 = c._animated_sprite.offset
	for sample in await _record(c, 0.4):
		assert_eq(sample.anim, "crouch")
		assert_eq(sample.lift, 0.0)
		assert_eq(sample.pos, c.grid_to_world(START))
		assert_eq(c._animated_sprite.offset, offset, "agachado não balança")

func test_armed_run_waits_in_the_start_stance():
	var c = _make_character()
	c.handle_action("As4")
	assert_true(c._run_next)
	_assert_grounded(c, "runprep", "corrida armada")

func test_disarming_stands_up():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_action("B4")
	assert_false(c._jump_next)
	# Pedido do dono (2026-12-15): o 2º Si ganhou um pulinho (test_double_jump_tap.gd). Este teste o
	# deixa terminar para ver o que sempre quis ver: de pé, no chão, na casa.
	c._arc_tween.pause()
	c._arc_tween.custom_step(1.0)
	_assert_grounded(c, "idle", "pulo desarmado")
	c.handle_action("As4")
	c.handle_action("B4")
	c.handle_action("As4")
	_assert_grounded(c, "crouch", "a corrida sai, o pulo continua armado")

func test_gesture_with_the_jump_armed_goes_back_to_the_crouch():
	var c = _make_character()
	c.handle_action("B4")
	c.handle_action("A4")
	assert_eq(_anim(c), "interact")
	await _wait(c.INTERACT_DURATION_SEC + 0.1)
	_assert_grounded(c, "crouch", "depois de pegar")

func test_arming_during_a_step_crouches_when_the_step_ends():
	var c = _make_character()
	c.handle_note("D4")
	c.handle_action("B4")
	assert_eq(_anim(c), "walk", "armar não congela o passo")
	await _wait(c.MOVE_DURATION + 0.15)
	_assert_grounded(c, "crouch", "fim do passo")

func test_crouch_uses_the_drawn_pose_or_a_stand_in_made_from_the_idle():
	var c = _make_character()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	var rows := ["s", "se", "e", "ne", "n"]
	for row in range(rows.size()):
		var atlas := sf.get_frame_texture("crouch_" + rows[row], 0) as AtlasTexture
		assert_not_null(atlas, rows[row])
		# sem a folha, o dublê é montado na memória: não tem caminho
		var path: String = CROUCH_SHEET if FileAccess.file_exists(CROUCH_SHEET) else ""
		assert_eq(atlas.atlas.resource_path, path, rows[row])
		assert_eq(atlas.region, Rect2(0, row * 64, 64, 64), rows[row])

## O que há de desenhado dentro do quadro.
func _drawn(texture: Texture2D) -> Rect2i:
	var atlas := texture as AtlasTexture
	return atlas.atlas.get_image().get_region(Rect2i(atlas.region)).get_used_rect()

## "Dobrar os joelhos e depois pular": o corpo desce e os pés não saem do lugar. Vale
## para a folha desenhada e para o dublê.
func test_crouching_lowers_the_head_and_keeps_the_feet_on_the_ground():
	var c = _make_character()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	for row in ["s", "se", "e", "ne", "n"]:
		var standing := _drawn(sf.get_frame_texture("idle_" + row, 0))
		var crouched := _drawn(sf.get_frame_texture("crouch_" + row, 0))
		assert_gte(crouched.position.y - standing.position.y, 4, "%s: a cabeça desce" % row)
		assert_between(crouched.end.y - standing.end.y, -1, 1, "%s: os pés ficam no chão" % row)

# --- A animação ---------------------------------------------------------------

func test_the_jump_is_a_crouch_one_arc_over_the_hole_and_a_crouched_landing():
	var c = _make_character({}, { OVER: true })
	c.handle_action("B4")
	c.handle_note("D4")
	var samples: Array = [{ "anim": _anim(c), "lift": _lift(c), "pos": c.position }]
	samples.append_array(await _record(c, _jump_sec(c) + 0.2))

	var steps: Array = []
	for s in samples:
		if steps.is_empty() or steps.back() != s.anim:
			steps.append(s.anim)
	assert_eq(steps, ["crouch", "jump", "crouch", "idle"])

	var takeoff: Vector2 = c.grid_to_world(START)
	var landing: Vector2 = c.grid_to_world(LANDING)
	var peak := 0.0
	var falling := false
	var rose_again := false
	var previous := 0.0
	var over_hole: Array = []
	for s in samples:
		peak = maxf(peak, s.lift)
		if s.lift < previous - 0.01:
			falling = true
		elif falling and s.lift > previous + 0.01:
			rose_again = true
		previous = s.lift
		if s.anim == "crouch":
			assert_almost_eq(s.lift, 0.0, 0.01, "agachado é no chão")
			assert_true(s.pos.is_equal_approx(takeoff) or s.pos.is_equal_approx(landing),
				"agachado só na saída ou na chegada, nunca no meio: %s" % s.pos)
		# a casa do meio na tela: o losango de 64x32 em volta do centro do bueiro
		var from_hole: Vector2 = s.pos - c.grid_to_world(OVER)
		if absf(from_hole.x) / 32.0 + absf(from_hole.y) / 16.0 < 0.5:
			over_hole.append(s.lift)
	assert_between(peak, c.JUMP_ARC_HEIGHT_PX - 2.0, c.JUMP_ARC_HEIGHT_PX, "altura do arco")
	assert_false(rose_again, "um arco só, sem tocar o chão no meio")
	assert_gt(over_hole.size(), 0, "passou sobre a casa do meio")
	for lift in over_hole:
		assert_gt(lift, c.JUMP_ARC_HEIGHT_PX * 0.7, "bem acima do chão sobre o bueiro")
	_assert_grounded(c, "idle", "fim do salto")

## O preparo precisa sobrar mesmo quando o quadro do toque engasga na síntese da nota.
func test_the_jump_takes_an_old_man_not_a_rabbit():
	var c = _make_character()
	assert_between(c.JUMP_CROUCH_SEC, 0.25, 0.3)
	assert_between(c.JUMP_AIR_SEC, 0.4, 0.6, "um salto só, para duas casas")
	assert_between(c.JUMP_LAND_SEC, 0.1, 0.18)

## No ar a sombra precisa aparecer até sobre a boca preta, e continuar sombra no piso.
func test_the_shadow_still_shows_over_the_black_mouth():
	var c = _make_character()
	var mouth := Color(0.10, 0.08, 0.06)       # o escuro do bueiro
	var pavement := Color(0.54, 0.35, 0.17)    # o piso da calçada
	var grounded: Color = c._shadow.color
	c.leap(EAST)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	assert_gt(mouth.blend(c._shadow.color).get_luminance() - mouth.get_luminance(), 0.1,
		"aparece sobre o buraco")
	assert_lt(pavement.blend(c._shadow.color).get_luminance(), pavement.get_luminance() - 0.02,
		"no piso ainda escurece")
	await _wait(c.JUMP_AIR_SEC * 0.5 + c.JUMP_LAND_SEC + 0.1)
	assert_eq(c._shadow.color, grounded, "no chão volta ao que era")

# --- Bordas -------------------------------------------------------------------

func test_trip_while_armed_stands_up_to_stumble():
	var c = _make_character()
	c.handle_action("B4")
	c._enter_trip(EAST, c.TripReason.NOTE_MISS)
	assert_false(c._jump_next)
	_assert_grounded(c, "trip", "tropeço armado")
	c._exit_trip()
	_assert_grounded(c, "idle", "depois do tropeço")

## Errar no ar não teleporta: o arco termina e o tropeço é na chegada.
func test_a_miss_in_mid_air_lets_the_arc_finish_and_trips_on_landing():
	var c = _make_character({}, { OVER: true })
	c.handle_action("B4")
	c.handle_note("D4")
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.4)
	assert_gt(_lift(c), 0.0, "no ar")
	var where: Vector2 = c.position
	watch_signals(c)
	c._enter_trip(EAST, c.TripReason.NOTE_MISS)
	assert_true(c.is_tripping(), "já não aceita nota")
	assert_signal_emitted_with_parameters(c, "trip_state_changed", [true])
	assert_signal_emitted(c, "blocked", "o erro se ouve na hora")
	assert_eq(c.position, where, "sem teleporte")
	assert_eq(_anim(c), "jump")
	c.handle_note("E4")
	assert_eq(c.grid_position, LANDING, "nota no ar depois do erro não anda")
	var steps: Array = []
	for s in await _record(c, c.JUMP_AIR_SEC * 0.6 + c.JUMP_LAND_SEC + 0.15):
		if steps.is_empty() or steps.back() != s.anim:
			steps.append(s.anim)
	assert_eq(steps, ["jump", "crouch", "trip"])
	_assert_grounded(c, "trip", "tropeço na chegada")
	await _wait(c.TRIP_DURATION_SEC + 0.1)
	assert_false(c.is_tripping())
	_assert_grounded(c, "idle", "nada do salto sobra depois")

func test_a_miss_after_a_queued_step_trips_after_that_step():
	var c = _make_character()
	c.leap(EAST)
	c.handle_note("E4")  # um passo esperando o chão
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	c._enter_trip(EAST, c.TripReason.NOTE_MISS)
	var steps: Array = []
	for s in await _record(c, _jump_sec(c) + c.MOVE_DURATION):
		if steps.is_empty() or steps.back() != s.anim:
			steps.append(s.anim)
	assert_eq(steps.slice(0, 4), ["jump", "crouch", "walk", "trip"])
	assert_eq(c.position, c.grid_to_world(LANDING + Vector2i(1, 1)))

func test_reset_with_a_miss_waiting_for_the_ground_leaves_nothing_behind():
	var c = _make_character()
	c.leap(EAST)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	c._enter_trip(EAST, c.TripReason.NOTE_MISS)
	c.reset()
	assert_false(c.is_tripping())
	_assert_grounded(c, "idle", "reset com o erro pendente")
	await _wait(_jump_sec(c) + 0.1)
	assert_false(c.is_tripping())
	_assert_grounded(c, "idle", "o tropeço não volta")

func test_a_step_during_the_jump_waits_for_the_ground():
	var c0 = _make_character()
	var moments := [c0.JUMP_CROUCH_SEC * 0.4, c0.JUMP_CROUCH_SEC + c0.JUMP_AIR_SEC * 0.5,
		c0.JUMP_CROUCH_SEC + c0.JUMP_AIR_SEC + c0.JUMP_LAND_SEC * 0.5]
	for moment in moments:
		var c = _make_character({}, { OVER: true })
		c.handle_action("B4")
		c.handle_note("D4")
		await _wait(moment)
		var anim := _anim(c)
		c.handle_note("E4")  # para baixo, a partir da chegada
		var target: Vector2i = LANDING + Vector2i(1, 1)
		assert_eq(c.grid_position, target, "a casa vale na hora (%s)" % moment)
		assert_eq(_anim(c), anim, "o salto não é cortado (%s)" % moment)
		await _wait(_jump_sec(c) + c.MOVE_DURATION + 0.2)
		_assert_grounded(c, "idle", "passo depois do salto (%s)" % moment)
		assert_eq(c.grid_position, target)

func test_two_jumps_in_a_row_are_two_arcs():
	var c = _make_character()
	c.leap(EAST)
	c.leap(EAST)
	assert_eq(c.grid_position, START + EAST * 4)
	var arcs := 0
	var in_air := false
	for s in await _record(c, _jump_sec(c) * 2.0 + 0.3):
		if s.lift > 1.0 and not in_air:
			arcs += 1
		in_air = s.lift > 1.0
	assert_eq(arcs, 2)
	_assert_grounded(c, "idle", "segundo salto")

func test_a_gesture_during_the_jump_waits_for_the_ground():
	var c = _make_character()
	c.leap(EAST)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	c.handle_action("A4")
	assert_eq(_anim(c), "jump")
	await _wait(c.JUMP_AIR_SEC * 0.5 + c.JUMP_LAND_SEC + 0.05)
	_assert_grounded(c, "interact", "o gesto vem na chegada")
	await _wait(c.INTERACT_DURATION_SEC + 0.1)
	_assert_grounded(c, "idle", "fim do gesto")

func test_arming_during_the_jump_crouches_after_landing():
	var c = _make_character()
	c.leap(EAST)
	c.handle_action("B4")
	assert_true(c._jump_next)
	await _wait(_jump_sec(c) + 0.15)
	_assert_grounded(c, "crouch", "armado no ar")

func test_reset_mid_jump_leaves_nothing_behind():
	var c = _make_character()
	c.leap(EAST)
	c.handle_note("D4")  # um passo esperando o chão
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	c.reset()
	_assert_grounded(c, "idle", "reset no ar")
	var where: Vector2 = c.position
	for s in await _record(c, _jump_sec(c) + c.MOVE_DURATION + 0.1):
		assert_eq(s.anim, "idle")
		assert_eq(s.lift, 0.0)
		assert_eq(s.pos, where)

func test_leap_consumes_what_was_armed():
	var c = _make_character()
	c.handle_action("B4")
	watch_signals(c)
	c.leap(EAST)
	assert_false(c._jump_next)
	assert_signal_emitted_with_parameters(c, "armed_state_changed", [false, false])

# --- O caminho da melodia -----------------------------------------------------

func test_scene_2_1_jumps_a_hole_and_still_reaches_the_gate():
	var lvl = LevelCatalog.by_id("ch2_sem_baba")
	assert_eq(lvl.notes, BEFORE_THE_SI + ["B4", JUMP_NOTE, "D4", "D4"])
	assert_true(SinglePath.jumps_in(lvl))
	var map = MapPresets.by_id(lvl.map_id)
	var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, true)
	assert_eq(path, [Vector2i(2, 14), Vector2i(3, 13), Vector2i(4, 12), Vector2i(5, 12),
		Vector2i(6, 11), Vector2i(5, 10), Vector2i(6, 9), Vector2i(5, 9), Vector2i(6, 8),
		Vector2i(7, 7), Vector2i(8, 7), EDGE, BEYOND, Vector2i(8, 3), Vector2i(9, 2)])
	assert_eq(path.back(), map.goal_grid)
	assert_eq(SinglePath.holes(map.start_grid, lvl.notes, true), [PIT])
	assert_does_not_have(SinglePath.obstacles(map, lvl.notes, true), PIT, "bueiro não é bloco")

func test_si_only_jumps_when_a_movement_note_follows_it():
	assert_eq(SinglePath.path_cells(START, ["B4", "D4"], true), [START, LANDING])
	assert_eq(SinglePath.path_cells(START, ["B4", "A4", "D4"], true), [START, OVER])
	assert_eq(SinglePath.holes(START, ["B4", "A4", "D4", "B4"], true), [])

func test_notebooks_and_free_practice_paths_are_untouched():
	var melodies: Array = LevelCatalog.ALL.filter(func(l): return l.chapter > 100)
	melodies.append_array(SequencePresets.ALL)
	var with_si_before_a_step := 0
	for preset in melodies:
		assert_false(SinglePath.jumps_in(preset), preset.id)
		var map = MapPresets.by_id(preset.map_id)
		var walked: Array = [map.start_grid]
		var pos: Vector2i = map.start_grid
		for i in range(preset.notes.size()):
			if NoteMapping.is_movement_note(preset.notes[i]):
				pos += NoteMapping.direction_for(preset.notes[i])
				walked.append(pos)
				if i > 0 and preset.notes[i - 1] == "B4":
					with_si_before_a_step += 1
		assert_eq(SinglePath.path_cells(map.start_grid, preset.notes, SinglePath.jumps_in(preset)), walked, preset.id)
		assert_eq(SinglePath.holes(map.start_grid, preset.notes, SinglePath.jumps_in(preset)), [], preset.id)
	assert_gt(with_si_before_a_step, 0, "há cadernos com Si antes de um passo: o teste prova algo")

func test_no_hole_sits_on_the_path_on_a_wall_or_under_a_mob():
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		var map = MapPresets.by_id(lvl.map_id)
		var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		for hole in SinglePath.holes(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl)):
			assert_does_not_have(path, hole, lvl.id)
			assert_does_not_have(map.walls, hole, lvl.id)
			assert_between(hole.x, 1, map.size.x - 2, lvl.id)
			assert_between(hole.y, 1, map.size.y - 2, lvl.id)
			assert_eq(lvl.mobs_data.filter(func(m): return m.grid == hole), [], lvl.id)

## Parede tem 32 px, a altura de uma casa na tela: uma logo à frente (1,1) tapa o bueiro,
## ou as pernas de Arthur agachado na chegada (uma casa depois do bueiro).
func test_no_tall_wall_hides_a_hole_or_its_landing():
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		var map = MapPresets.by_id(lvl.map_id)
		var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		for i in range(1, path.size()):
			var step: Vector2i = path[i] - path[i - 1]
			if maxi(absi(step.x), absi(step.y)) != 2:
				continue  # passo comum, não é salto
			var hole: Vector2i = path[i - 1] + step / 2
			assert_does_not_have(map.walls, hole + Vector2i(1, 1), "%s: bueiro escondido em %s" % [lvl.id, hole])
			assert_does_not_have(map.walls, path[i] + Vector2i(1, 1), "%s: chegada escondida em %s" % [lvl.id, path[i]])

# --- Na cena ------------------------------------------------------------------

func _scene(id: String) -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(id, 1)
	return p

## Cena 2.1 já na vez do jogador, com Arthur na beira do bueiro (próxima nota: o Si).
func _at_the_hole() -> Node:
	var p = _scene("ch2_sem_baba")
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for note in BEFORE_THE_SI:
		p._on_note_triggered(note)
	assert_eq(p._character.grid_position, EDGE)
	return p

func _hole_nodes(p: Node) -> Array:
	return p._floor_node.get_children().filter(
		func(n): return n.has_meta("hole_cell") and not n.is_queued_for_deletion())

func test_the_hole_is_drawn_on_the_floor_under_arthur():
	var p = _scene("ch2_sem_baba")
	assert_true(p._hazard_tiles.has(PIT))
	assert_false(p._wall_tiles.has(PIT), "bueiro não é parede")
	assert_eq(p._character.hazard_tiles, p._hazard_tiles)
	var holes := _hole_nodes(p)
	assert_eq(holes.size(), 1)
	if holes.size() != 1:
		return
	assert_eq(holes[0].get_meta("hole_cell"), PIT)
	assert_eq(holes[0].position, p._character.grid_to_world(PIT))
	assert_lt(holes[0].z_index, 0, "abaixo de Arthur, que tem z a partir de 1")
	assert_gt(holes[0].z_index, -99, "acima do piso e das costuras")
	assert_gt(holes[0].get_child_count(), 0, "tem desenho")
	for face in holes[0].get_children():
		if face is Polygon2D:  # polígono que não triangula não aparece, sem erro nenhum
			assert_gt(Geometry2D.triangulate_polygon(face.polygon).size(), 0, "boca desenhável")
	assert_true(holes[0].is_visible_in_tree())

func test_another_scene_has_no_hole_left():
	var p = _scene("ch2_sem_baba")
	p._begin_preset("ch1_tempo_partitura", 0)
	assert_eq(p._hazard_tiles, {})
	assert_eq(_hole_nodes(p).size(), 0)
	p._begin_preset("ch2_sem_baba", 1)
	assert_eq(_hole_nodes(p).size(), 1)

func test_si_then_the_direction_jumps_the_hole():
	var p = _at_the_hole()
	p._on_note_triggered("B4")
	await _wait(p._character.MOVE_DURATION + 0.15)  # o último passo termina e ele agacha
	assert_eq(_anim(p._character), "crouch")
	assert_eq(p._character.grid_position, EDGE)
	p._on_note_triggered(JUMP_NOTE)
	assert_eq(p._character.grid_position, BEYOND)
	assert_false(p._character._jump_next)

func test_a_miss_between_si_and_the_direction_still_jumps():
	var p = _at_the_hole()
	p._on_note_triggered("B4")
	p._on_note_triggered("A4")  # erro: tropeça e desarma
	assert_true(p._character.is_tripping())
	assert_eq(p._character.grid_position, EDGE)
	p._character._exit_trip()
	p._on_note_triggered(JUMP_NOTE)
	assert_eq(p._character.grid_position, BEYOND, "a melodia pede o salto: não anda para o bueiro")
	assert_false(p._character.is_tripping())
	p._on_note_triggered("D4")
	p._on_note_triggered("D4")
	assert_eq(p._conductor.phase, p._conductor.Phase.REPLAY, "a cena não trava")

## Ao se recompor, o salto volta a estar armado, com Arthur virado como estava: o botão
## aceso diz que falta só a direção e o bueiro continua à vista.
func test_after_a_miss_the_jump_is_armed_again_facing_as_before():
	var p = _at_the_hole()
	var c = p._character
	await _wait(c.MOVE_DURATION + 0.15)  # o último passo termina
	p._on_note_triggered("B4")
	var facing: Vector2i = c._last_direction
	for wrong in ["G4", "B4"]:  # direção errada, e apertar Pular de novo
		p._on_note_triggered(wrong)
		assert_false(c._jump_next, "tropeçando não há salto armado (%s)" % wrong)
		c._exit_trip()
		assert_true(c._jump_next, "o salto continua valendo (%s)" % wrong)
		assert_eq(c._last_direction, facing, wrong)
		assert_true(p._special_actions._armed[3], "botão Pular aceso (%s)" % wrong)
		_assert_grounded(c, "crouch", wrong)
	assert_eq(p._conductor._stats.pitch_misses, 2, "rearmar não conta nada")
	assert_eq(p._conductor._stats.wall_bumps, 0)

func test_a_miss_before_the_si_arms_nothing():
	var p = _at_the_hole()
	p._on_note_triggered("A4")  # a vez era do Si
	p._character._exit_trip()
	assert_false(p._character._jump_next)
	assert_false(p._special_actions._armed[3])

func test_the_direction_without_si_is_just_a_wrong_note():
	var p = _at_the_hole()
	p._on_note_triggered(JUMP_NOTE)  # a vez era do Si
	assert_eq(p._conductor._stats.pitch_misses, 1)
	assert_eq(p._conductor._stats.wall_bumps, 0)
	assert_true(p._character.is_tripping())
	assert_eq(p._character.grid_position, EDGE)

func _to_replay_si(p: Node) -> void:
	p._conductor._timer.paused = true  # os testes dão as batidas na mão
	for note in ["B4", JUMP_NOTE, "D4", "D4"]:
		p._on_note_triggered(note)
	assert_eq(p._conductor.phase, p._conductor.Phase.REPLAY)
	for i in range(BEFORE_THE_SI.size() + 1):  # até o Si
		p._conductor._advance()

func test_the_replay_jumps_the_hole():
	var p = _at_the_hole()
	_to_replay_si(p)
	assert_eq(p._character.grid_position, EDGE)
	await _wait(p._character.MOVE_DURATION + 0.15)  # o tempo entre duas notas da demonstração
	assert_eq(_anim(p._character), "crouch", "o Si da demonstração agacha")
	p._conductor._advance()
	assert_eq(p._character.grid_position, BEYOND)
	p._conductor._advance()
	p._conductor._advance()
	p._conductor._advance()
	assert_eq(p._conductor.phase, p._conductor.Phase.DONE)
	assert_eq(p._character.grid_position, MapPresets.by_id("jardim_portao").goal_grid)

func test_the_replay_jumps_even_if_the_armed_flag_was_lost():
	var p = _at_the_hole()
	_to_replay_si(p)
	p._character._enter_trip(JUMP_DIR)
	p._character._exit_trip()
	p._conductor._advance()
	assert_eq(p._character.grid_position, BEYOND)
	assert_false(p._character.is_tripping())

func test_restart_from_pause_mid_jump_starts_clean():
	var p = _at_the_hole()
	p._on_note_triggered("B4")
	p._on_note_triggered(JUMP_NOTE)
	var c = p._character
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC * 0.5)
	p._on_pause_requested()
	p._on_restart_from_pause()
	var start: Vector2i = MapPresets.by_id("jardim_portao").start_grid
	assert_eq(c.grid_position, start)
	_assert_grounded(c, "idle", "reinício no ar")
	await _wait(_jump_sec(c) + 0.1)
	_assert_grounded(c, "idle", "o salto antigo não volta")

func test_the_cane_sweep_lights_the_hole_on_the_floor_only():
	var p = _scene("ch2_sem_baba")
	p._on_tactile_pulse_requested(p._character.grid_to_world(EDGE), EDGE, JUMP_DIR)
	var echoes: Array = p.get_children().filter(
		func(n): return n.has_meta("echo_cell") and n.get_meta("echo_cell") == PIT)
	assert_eq(echoes.size(), 1)
	if echoes.size() != 1:
		return
	assert_eq(echoes[0].get_child_count(), 1, "só o contorno no chão")
	assert_lt(echoes[0].z_index, 1, "não cobre Arthur")

func test_the_cane_sweep_keeps_quiet_when_outlines_are_off():
	var lvl = LevelCatalog.by_id("ch2_sem_baba")
	var outlines: bool = lvl.show_obstacle_outlines
	lvl.show_obstacle_outlines = false
	var p = _scene("ch2_sem_baba")
	p._on_tactile_pulse_requested(p._character.grid_to_world(EDGE), EDGE, JUMP_DIR)
	lvl.show_obstacle_outlines = outlines
	assert_eq(p.get_children().filter(func(n): return n.has_meta("echo_cell")).size(), 0)

## Nos cadernos o Si é nota da melodia: Arthur anda uma casa e não fica agachado.
func test_a_notebook_si_leaves_arthur_walking_as_before():
	var found := false
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter > 3):
		var i: int = lvl.notes.find("B4")
		if i < 0 or i + 1 >= lvl.notes.size() - 1 or not NoteMapping.is_movement_note(lvl.notes[i + 1]):
			continue
		found = true
		var p = _scene(lvl.id)
		var c = p._conductor
		while c.phase == c.Phase.PREVIEW:
			c._advance()
		for k in range(i + 1):
			p._on_note_triggered(lvl.notes[k])
		var before: Vector2i = p._character.grid_position
		p._on_note_triggered(lvl.notes[i + 1])
		assert_eq(p._character.grid_position, before + NoteMapping.direction_for(lvl.notes[i + 1]), lvl.id)
		assert_false(p._character._jump_next, "%s: o Si ficou para trás" % lvl.id)
		assert_eq(p._hazard_tiles, {}, lvl.id)
		await _wait(p._character.MOVE_DURATION + 0.15)
		_assert_grounded(p._character, "idle", lvl.id)
		break
	assert_true(found)
