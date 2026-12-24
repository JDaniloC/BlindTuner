extends GutTest
## A história nova (capítulo 4): docs/roteiro-com-musicas.md, do prólogo até "A batuta".

const SinglePath := preload("res://scripts/SinglePath.gd")

const IDS := [
	"hist_primeira_aula", "hist_de_novo", "hist_o_exame", "hist_de_venda",
	"hist_tres_sinos", "hist_volta_da_mesa", "hist_perto_e_longe", "hist_a_batuta",
]

func _levels() -> Array:
	return LevelCatalog.by_chapter(4)

func test_the_chapter_has_the_scenes_in_order():
	assert_eq(_levels().map(func(l): return l.id), IDS)

func test_each_level_has_a_duration_and_an_octave_per_note():
	for lvl in _levels():
		assert_eq(lvl.note_durations.size(), lvl.notes.size(), lvl.id)
		assert_eq(lvl.note_octaves.size(), lvl.notes.size(), lvl.id)
		assert_true(lvl.is_valid(), lvl.id)

func test_re_only_appears_after_the_do_lessons():
	var levels := _levels()
	for i in levels.size():
		var allowed: Array = ["C4"] if i < 5 else ["C4", "D4"]
		for note in levels[i].notes:
			assert_has(allowed, note, levels[i].id)

func test_only_the_first_lesson_keeps_colors_on_the_controls():
	for lvl in _levels():
		assert_eq(lvl.remove_control_colors, lvl.id != "hist_primeira_aula", lvl.id)
		assert_eq(lvl.default_cue_level, 2, "%s: o chamado não mostra nome nem Hz" % lvl.id)

func test_the_path_of_each_song_fits_inside_its_room():
	for lvl in _levels():
		var map = MapPresets.by_id(lvl.map_id)
		assert_not_null(map, lvl.id)
		if map == null:
			continue
		var cells: Array = SinglePath.path_cells(map.start_grid, lvl.notes)
		for cell: Vector2i in cells:
			assert_true(Rect2i(Vector2i.ONE, map.size - Vector2i(2, 2)).has_point(cell),
				"%s: %s fora de %s" % [lvl.id, cell, map.size])
		assert_eq(map.goal_grid, cells[-1], "%s: o fim da música é o alvo" % lvl.id)

func test_every_scene_has_its_notes_of_story():
	for lvl in _levels():
		assert_false(lvl.story_intro.is_empty(), lvl.id)
		assert_false(lvl.story_outro.is_empty(), lvl.id)

func test_the_chain_of_next_levels_stops_at_the_end_of_the_chapter():
	for i in IDS.size() - 1:
		assert_eq(LevelCatalog.get_next_level(IDS[i]).id, IDS[i + 1])
	assert_null(LevelCatalog.get_next_level(IDS[-1]))

func test_leaving_a_trial_scene_returns_to_its_tab():
	SceneManager.level_left = "hist_de_venda"
	var diary = preload("res://scenes/LevelSelectScreen.tscn").instantiate()
	add_child_autofree(diary)
	await wait_frames(3)
	assert_eq(diary._abas.selecionado, 2)

func test_the_trial_chapter_is_open():
	for id in IDS:
		assert_true(SaveManager.is_level_unlocked(id), id)

func test_the_diary_lists_the_new_story_in_its_own_tab():
	var screen := preload("res://scripts/LevelSelectScreen.gd")
	assert_eq(screen.ABAS[2], "Em teste")
	assert_eq(screen.CAPITULOS_DA_ABA, [[1, 2, 3], [101, 102, 103, 104, 105, 106], [4]])
	assert_false(LevelCatalog.get_chapter_info(4).get("title", "").is_empty())
