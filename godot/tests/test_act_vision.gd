extends GutTest

# Visão por ato, como em docs/story.md: Ato II com cone frontal no bairro,
# Ato III com 0% de visão do cenário nas três cenas da estação.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const CaneAcousticPulseScript := preload("res://scripts/CaneAcousticPulse.gd")

const NEIGHBORHOOD := ["ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro"]
const ACT_THREE := ["ch3_rumo_estacao", "ch3_saguao_embarque", "ch3_porta_vagao"]
const STATION := "ch3_saguao_embarque"

func before_each():
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	CueSettings.set_vision_effects_enabled(true)
	CueSettings.set_level(0)

func _playground_at(level_id: String, cue: int = 1) -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(level_id, cue)
	return p

func _param(p: Node, name: String):
	return p._vision_overlay._material.get_shader_parameter(name)

func _pulses(p: Node) -> Array:
	return p.get_children().filter(func(c): return c is CaneAcousticPulseScript)

func test_neighborhood_levels_use_a_front_cone_narrow_to_soft():
	var levels: Array = NEIGHBORHOOD.map(func(id): return LevelCatalog.by_id(id))
	for lvl in levels:
		assert_eq(lvl.vision_mode, "cone", lvl.id)
	assert_lt(levels[0].cone_angle_deg, levels[1].cone_angle_deg, "2.1 estreito, 2.2 médio")
	assert_gt(levels[2].cone_motion_boost_deg, 0.0, "2.3 dinâmico: abre ao andar")
	assert_gt(levels[3].cone_angle_deg, levels[1].cone_angle_deg, "2.4 suave: mais aberto")
	assert_gt(levels[3].cone_softness, levels[0].cone_softness, "2.4 suave: borda macia")

func test_levels_outside_the_neighborhood_and_station_see_normally():
	for lvl in LevelCatalog.ALL:
		if lvl.id in NEIGHBORHOOD or lvl.id in ACT_THREE:
			continue
		assert_eq(lvl.vision_mode, "full", lvl.id)

func test_cone_level_turns_the_cone_on_with_its_angle():
	var p = _playground_at("ch2_sem_baba")
	var lvl = LevelCatalog.by_id("ch2_sem_baba")
	assert_true(_param(p, "cone_enabled"))
	assert_almost_eq(_param(p, "cone_half_angle"), deg_to_rad(lvl.cone_angle_deg * 0.5), 0.001)

func test_leaving_a_cone_level_turns_the_cone_off():
	var p = _playground_at("ch2_sem_baba")
	p._begin_preset("curto", 0)
	assert_false(_param(p, "cone_enabled"))

func test_cone_points_where_arthur_is_facing():
	var p = _playground_at("ch2_sem_baba")
	var c = p._character
	c._last_direction = Vector2i(1, 0)
	p._process(0.016)
	var expected: Vector2 = (c.grid_to_world(c.grid_position + Vector2i(1, 0)) - c.grid_to_world(c.grid_position)).normalized()
	var facing: Vector2 = _param(p, "facing")
	assert_almost_eq(facing.x, expected.x, 0.001)
	assert_almost_eq(facing.y, expected.y, 0.001)

func test_arthur_starts_each_level_facing_into_the_room():
	var p = _playground_at("ch2_sem_baba")  # start (1,8) em 10x10: centro a nordeste
	assert_eq(p._character._last_direction, Vector2i(1, -1))

func test_station_controls_carry_no_color_or_name():
	for id in ACT_THREE:
		assert_true(LevelCatalog.by_id(id).remove_control_colors, "%s: HUD só som no Ato III" % id)
		assert_eq(LevelCatalog.by_id(id).get("remove_control_names"), true, "%s: nem o nome" % id)

func test_station_hides_the_scenery_and_arthur():
	var p = _playground_at(STATION, 3)
	assert_eq(LevelCatalog.by_id(STATION).vision_mode, "blackout")
	assert_false(p._floor_node.visible)
	assert_false(p._walls_node.visible)
	assert_false(p._goal_node.visible)
	assert_false(p._character.visible)
	for mob in p._mobs:
		assert_false(mob.visible)

func test_station_still_shows_the_sound_pulses():
	var p = _playground_at(STATION, 3)
	p.trigger_synesthesia_acoustic_wave(p._character.position, "C4")
	assert_gt(_pulses(p).size(), 0)
	assert_true(_pulses(p)[-1].is_visible_in_tree())

func test_station_cane_tap_does_not_outline_the_obstacles():
	var p = _playground_at(STATION, 3)
	var before: int = p.get_child_count()
	p._on_tactile_pulse_requested(p._character.position, p._character.grid_position, Vector2i(1, 0))
	assert_eq(p.get_child_count(), before + 1, "só a ondulação da batida, nenhum contorno")

func test_after_the_station_the_scenery_comes_back():
	var p = _playground_at(STATION, 3)
	p._begin_preset("curto", 0)
	assert_true(p._floor_node.visible)
	assert_true(p._walls_node.visible)
	assert_true(p._goal_node.visible)
	assert_true(p._character.visible)

func test_turning_vision_effects_off_also_lifts_the_blackout():
	CueSettings.set_vision_effects_enabled(false)
	var p = _playground_at(STATION, 3)
	assert_true(p._walls_node.visible)
	assert_true(p._character.visible)
	CueSettings.set_vision_effects_enabled(true)
	assert_false(p._walls_node.visible, "religar no meio do nível escurece de novo")

func test_sound_only_levels_never_paint_the_note_color():
	var p = _playground_at("curto", 3)
	p.trigger_synesthesia_acoustic_wave(p._character.position, "Cs4")
	assert_eq(_pulses(p)[-1]._note_color, p.NEUTRAL_PULSE_COLOR)

func test_color_levels_keep_painting_the_note_color():
	var p = _playground_at("curto", 2)
	p.trigger_synesthesia_acoustic_wave(p._character.position, "Cs4")
	assert_eq(_pulses(p)[-1]._note_color, NoteMapping.color_for("Cs4"))
