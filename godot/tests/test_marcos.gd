extends GutTest

# Os marcos da fase: os objetos de que a história fala ficam junto da chegada.
# Que eles não tapem o caminho nem o bueiro, test_corridor_scenery confere em todas as fases.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Marcos := preload("res://scripts/Marcos.gd")
const CorridorScenery := preload("res://scripts/CorridorScenery.gd")

func before_each():
	LevelManager.is_sandbox = true

func test_every_marked_phase_exists_and_shows_each_object_once():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	assert_gt(Marcos.DA_FASE.size(), 40)
	for id: String in Marcos.DA_FASE:
		assert_not_null(LevelCatalog.by_id(id), id)
		p._begin_preset(id, 1, 0, false)
		var scenery: Array = CorridorScenery.ids_for(MapPresets.by_id(LevelCatalog.by_id(id).map_id))
		for prop: String in Marcos.DA_FASE[id]:
			var found: Array = p._walls_node.get_children().filter(func(n):
				return n.get_meta("obstacle_prop", "") == prop and not n.is_queued_for_deletion())
			if prop in scenery:
				assert_gt(found.size(), 0, id)
			else:
				assert_eq(found.size(), 1, "%s: %s" % [id, prop])

func test_the_story_objects_are_where_the_story_talks_about_them():
	assert_has(Marcos.DA_FASE["hist_primeira_aula"], "piano_adesivos")
	assert_has(Marcos.DA_FASE["hist_o_cancelamento"], "mala_viagem")
	assert_eq(Marcos.DA_FASE["hist_o_exame"].size(), 4, "o consultório inteiro")
	assert_has(Marcos.DA_FASE["hist_porta_do_vagao"], "vagao_porta")
	assert_has(Marcos.DA_FASE["hist_estojo_nas_costas"], "estojo_cello")

# Um objeto largo cobre mais que a própria casa: conferido pelo desenho na tela.
func test_no_landmark_drawing_hides_the_way():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	for id: String in Marcos.DA_FASE:
		p._begin_preset(id, 1, 0, false)
		var map = MapPresets.by_id(LevelCatalog.by_id(id).map_id)
		var preset = p._conductor._preset
		var path: Array = SinglePath.path_cells(map.start_grid, preset.notes, SinglePath.jumps_in(preset))
		path.append_array(SinglePath.holes(map.start_grid, preset.notes, SinglePath.jumps_in(preset)))
		for node in p._walls_node.get_children():
			if node.is_queued_for_deletion() or not node.get_meta("obstacle_prop", "") in Marcos.DA_FASE[id]:
				continue
			for sprite: Sprite2D in node.get_children().filter(func(c): return c is Sprite2D and c.z_index == 0):
				var area: Rect2 = Rect2(node.position + sprite.position + sprite.get_rect().position, sprite.get_rect().size)
				if area.size.x <= 64.0:
					continue
				var hidden: Array = path.filter(func(cell: Vector2i):
					var at: Vector2 = p._character.grid_to_world(cell)
					return at.y <= node.position.y and area.grow_individual(-6, -6, -6, 0).has_point(at + Vector2(0, -8)))
				assert_eq(hidden, [], "%s: %s tapa o caminho" % [id, node.get_meta("obstacle_prop")])

const SinglePath := preload("res://scripts/SinglePath.gd")

func test_a_wide_object_hides_the_cells_behind_it_and_not_the_far_ones():
	var size := Vector2(111, 90)
	assert_true(Marcos.tapa(Vector2i(5, 5), { Vector2i(4, 4): true }, size), "logo atrás")
	assert_true(Marcos.tapa(Vector2i(5, 5), { Vector2i(3, 4): true }, size), "atrás e de lado, sob o desenho")
	assert_false(Marcos.tapa(Vector2i(5, 5), { Vector2i(6, 6): true }, size), "na frente")
	assert_false(Marcos.tapa(Vector2i(5, 5), { Vector2i(2, 8): true }, size), "longe, para o lado")

## Nas cartas da turnê: o telefone da mercearia, o piano com os adesivos que ficaram e a banca.
func test_the_letters_of_the_tour_show_their_objects() -> void:
	for id: String in ["hist_alo_daqui", "hist_meio_tom"]:
		assert_has(Marcos.DA_FASE.get(id, []), "telefone_mesa", id)
	for id: String in ["hist_o_adesivo", "hist_dorme_gata", "hist_gata_no_piano",
			"hist_tecla_por_tecla", "hist_o_recital"]:
		assert_has(Marcos.DA_FASE.get(id, []), "piano_adesivos", id)
	assert_has(Marcos.DA_FASE.get("hist_sova_a_massa", []), "banca_alberto")

func test_the_fights_show_the_baton_and_the_phone() -> void:
	var marcos = load("res://scripts/Marcos.gd")
	assert_has(marcos.DA_FASE["hist_a_batuta"], "batuta")
	assert_has(marcos.DA_FASE["hist_o_cancelamento"], "celular")
