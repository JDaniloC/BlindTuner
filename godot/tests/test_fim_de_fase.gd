extends GutTest

# A tela de fim de fase enxuta: o objeto de que a cena fala e uma linha por estrela, sem rosto.

const VictoryModalScene := preload("res://scenes/VictoryModal.tscn")

func _show(id: String, summary: Dictionary):
	var victory = VictoryModalScene.instantiate()
	add_child_autofree(victory)
	victory.display_result(LevelCatalog.by_id(id), summary)
	return victory

func _lines(victory) -> Array:
	return victory._badges_container.get_children().map(func(row):
		return row.find_children("*", "Label", true, false)[0].text)

func test_it_shows_the_object_of_the_scene_big_and_no_face():
	var victory = _show("hist_primeira_aula", { "stars": 3, "first_try_hits": 8 })
	assert_true(victory._object.visible)
	assert_eq(victory._object.custom_minimum_size, victory._object.texture.get_size() * 3)
	assert_eq(victory._object.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_string_contains(victory._object.texture.resource_path, "piano_adesivos")
	assert_eq(victory.find_children("*", "CharacterPortrait", true, false).size(), 0)

func test_a_scene_without_an_object_of_its_own_shows_no_picture():
	assert_false(_show("ch1_gaveta_trancada", { "stars": 3 })._object.visible)

func test_each_star_is_one_short_line_and_says_why_only_when_missed():
	var victory = _show("hist_primeira_aula", { "stars": 2, "first_try_hits": 8, "wall_bumps": 2 })
	assert_eq(_lines(victory), ["Memória Resgatada", "Ouvido Fino", "Passo Firme: 2 tropeços"])
	victory.display_result(LevelCatalog.by_id("hist_primeira_aula"),
		{ "stars": 2, "first_try_hits": 7, "pitch_misses": 1, "wall_bumps": 0 })
	assert_eq(_lines(victory), ["Memória Resgatada", "Ouvido Fino: 1 nota errada", "Passo Firme"])
