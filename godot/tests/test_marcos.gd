extends GutTest

# O marco da fase: o objeto de que a história fala fica junto da chegada.
# Que ele não tape o caminho nem o bueiro, test_corridor_scenery confere em todas as fases.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Marcos := preload("res://scripts/Marcos.gd")

func before_each():
	LevelManager.is_sandbox = true

func test_every_marked_phase_exists_and_shows_its_object_once():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	assert_gt(Marcos.DA_FASE.size(), 20)
	for id: String in Marcos.DA_FASE:
		assert_not_null(LevelCatalog.by_id(id), id)
		p._begin_preset(id, 1, 0, false)
		var found: Array = p._walls_node.get_children().filter(func(n):
			return n.get_meta("obstacle_prop", "") == Marcos.DA_FASE[id] and not n.is_queued_for_deletion())
		if Marcos.DA_FASE[id] in CorridorScenery.ids_for(MapPresets.by_id(LevelCatalog.by_id(id).map_id)):
			assert_gt(found.size(), 0, id)
		else:
			assert_eq(found.size(), 1, "%s: %s" % [id, Marcos.DA_FASE[id]])

const CorridorScenery := preload("res://scripts/CorridorScenery.gd")

func test_the_first_lesson_has_the_piano_with_stickers_and_the_drawer_has_the_report():
	assert_eq(Marcos.DA_FASE["hist_primeira_aula"], "piano_adesivos")
	assert_eq(Marcos.DA_FASE["hist_a_gaveta"], "gaveta_laudo")
	assert_eq(Marcos.DA_FASE["hist_o_cancelamento"], "mala_viagem")
