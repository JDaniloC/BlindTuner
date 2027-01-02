extends GutTest
## A história nova (capítulo 4): docs/roteiro-com-musicas.md, do prólogo até "A batuta".

const SinglePath := preload("res://scripts/SinglePath.gd")

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")
const Fala := preload("res://scripts/Fala.gd")
const SceneryLook := preload("res://scripts/SceneryLook.gd")

func _ids() -> Array:
	return NovaHistoria.CENAS.map(func(c): return c["id"])

func _levels() -> Array:
	return LevelCatalog.by_chapter(4)

func test_the_chapter_has_the_eighty_six_scenes_in_the_order_of_the_script():
	assert_eq(_levels().map(func(l): return l.id), _ids())
	assert_eq(_ids().size(), 86)
	var fases: Array = NovaHistoria.CENAS.map(func(c): return c["fase"])
	var ordem := fases.duplicate()
	ordem.sort()
	assert_eq(fases, ordem)

## As dezesseis músicas do volume 2 do método: [fase, música, bpm, notas, batidas somadas].
const VOLUME_2 := [
	["T10-010", "Tem carta!", 96, 20, 24.0], ["T10-020", "Alô, daqui!", 84, 24, 24.0],
	["T10-030", "Meio tom", 76, 27, 32.0], ["T10-040", "Vejam só!", 92, 25, 18.0],
	["T11-010", "Bate na porta", 88, 28, 16.0], ["T11-020", "O adesivo", 90, 28, 24.0],
	["T11-025", "Dorme, gata", 72, 15, 12.0], ["T11-030", "Gata no piano", 80, 28, 16.0],
	["T11-040", "Marcha do Thor", 92, 20, 16.0], ["T11-045", "Bota o banco", 92, 20, 16.0],
	["T11-050", "Três pingos", 72, 21, 12.0], ["T11-055", "Bolo da Rosa", 72, 21, 12.0],
	["T12-010", "A cadeira dela", 66, 29, 32.0], ["T12-020", "Sova a massa", 80, 24, 12.0],
	["T12-025", "Tecla por tecla", 88, 22, 24.0], ["T12-030", "O recital", 88, 21, 24.0],
]

func test_the_sixteen_songs_of_the_second_volume_close_the_story_after_the_epilogue():
	var novas := NovaHistoria.CENAS.slice(70)
	assert_eq(NovaHistoria.CENAS[69]["id"], "hist_epilogo")
	assert_eq(novas.size(), VOLUME_2.size())
	for i in mini(novas.size(), VOLUME_2.size()):
		var esperada: Array = VOLUME_2[i]
		var lvl = LevelCatalog.by_id(novas[i]["id"])
		assert_eq(novas[i]["fase"], esperada[0])
		assert_eq(lvl.song_title, esperada[1], esperada[0])
		assert_eq(lvl.title, esperada[1], esperada[0])
		assert_eq(lvl.bpm, float(esperada[2]), esperada[0])
		assert_eq(lvl.notes.size(), esperada[3], esperada[0])
		var batidas: float = lvl.note_durations.reduce(func(a, b): return a + b, 0.0)
		assert_almost_eq(batidas, esperada[4], 0.01, esperada[0])
		assert_eq(lvl.note_rests, [] as Array[float], "%s: sem pausa" % esperada[0])
		assert_eq(novas[i]["tipo"], "checkpoint" if esperada[0] == "T12-030" else "ponte", esperada[0])
	assert_eq(LevelCatalog.get_next_level("hist_epilogo").song_title, "Tem carta!")

## Na infância, depois da primeira aula (que começa sem cor e as ganha no meio), as teclas seguem
## coloridas; com o aluno que cola os adesivos de novo, a cor volta.
func test_the_sticker_lesson_of_the_new_student_shows_the_colors_again():
	var com_cor: Array = NovaHistoria.CENAS.filter(func(c): return c.get("cores", false)) \
		.map(func(c): return c["fase"])
	assert_eq(com_cor, ["T00-005", "T00-020", "T00-030", "T11-020"])

func test_each_level_has_a_duration_and_an_octave_per_note():
	for lvl in _levels():
		assert_eq(lvl.note_durations.size(), lvl.notes.size(), lvl.id)
		assert_eq(lvl.note_octaves.size(), lvl.notes.size(), lvl.id)
		assert_true(lvl.is_valid(), lvl.id)

## Uma novidade por vez: cada fase estreia no máximo uma nota, só em ponte e antes do T07. A aula
## é a exceção: a primeira, da roteirista, apresenta Ré, Mi e Lá de uma vez.
func test_one_new_note_at_a_time_and_all_twelve_before_the_final_arc():
	var vistas := {}
	for cena: Dictionary in NovaHistoria.CENAS:
		var novas := {}
		for n: Dictionary in NovaHistoria.notas(cena):
			if not vistas.has(n["nota"]):
				novas[n["nota"]] = true
		if not novas.is_empty() and not cena.has("aula"):
			assert_eq(novas.size(), 1, "%s estreia %s" % [cena.id, novas.keys()])
			assert_eq(cena.tipo, "ponte" if vistas.size() > 0 else cena.tipo, cena.id)
			assert_lt(str(cena.fase), "T07", cena.id)
		vistas.merge(novas)
	assert_eq(vistas.size(), 12)

func test_only_the_lessons_with_stickers_keep_colors_on_the_controls():
	for i in _levels().size():
		var lvl = _levels()[i]
		assert_eq(lvl.remove_control_colors, not NovaHistoria.CENAS[i].get("cores", false), lvl.id)
		assert_eq(lvl.default_cue_level, 2, "%s: o chamado não mostra nome nem Hz" % lvl.id)

func test_the_jump_really_jumps_in_this_chapter():
	for lvl in _levels():
		assert_true(lvl.jumps_over_holes, lvl.id)

func test_every_line_says_who_speaks():
	var lines := 0
	for cena: Dictionary in NovaHistoria.CENAS:
		var da_aula: Array = cena.get("aula", []).filter(func(p): return p.has("quem") and not p.has("pede"))
		for fala: Dictionary in cena.get("antes", []) + da_aula:
			lines += 1
			# Sem "quem" só o som da cena (o relógio).
			assert_false(str(fala.get("quem", "")).is_empty() and not fala.has("som"), cena.id)
			assert_false(str(fala.get("texto", "")).is_empty(), cena.id)
			assert_false(str(fala.texto).begins_with("("), "%s: rubrica na fala: %s" % [cena.id, fala.texto])
	assert_gt(lines, 100)

func test_each_setting_of_the_script_has_its_floor():
	for cena: Dictionary in NovaHistoria.CENAS:
		assert_has(NovaHistoria.PISOS, cena["cenario"], cena.id)
	var office := SceneryLook.floor_color("mapa_hist_o_exame", Color.BLACK)
	assert_eq(office, NovaHistoria.PISOS["CEN-consultorio"])

func test_the_path_of_each_song_fits_inside_its_room():
	for lvl in _levels():
		var map = MapPresets.by_id(lvl.map_id)
		assert_not_null(map, lvl.id)
		if map == null:
			continue
		var cells: Array = SinglePath.path_cells(map.start_grid, lvl.notes, true)
		for cell: Vector2i in cells:
			assert_true(Rect2i(Vector2i.ONE, map.size - Vector2i(2, 2)).has_point(cell),
				"%s: %s fora de %s" % [lvl.id, cell, map.size])
		assert_eq(map.goal_grid, cells[-1], "%s: o fim da música é o alvo" % lvl.id)

func test_every_scene_has_its_notes_of_story():
	for lvl in _levels():
		assert_false(lvl.story_intro.is_empty(), lvl.id)
		assert_false(lvl.story_outro.is_empty(), lvl.id)

func test_the_chain_of_next_levels_stops_at_the_end_of_the_chapter():
	var ids := _ids()
	for i in ids.size() - 1:
		assert_eq(LevelCatalog.get_next_level(ids[i]).id, ids[i + 1])
	assert_null(LevelCatalog.get_next_level(ids[-1]))

func test_leaving_a_trial_scene_returns_to_its_tab():
	SceneManager.level_left = "hist_de_venda"
	var diary = preload("res://scenes/LevelSelectScreen.tscn").instantiate()
	add_child_autofree(diary)
	await wait_frames(3)
	assert_eq(diary._abas.selecionado, 2)

func test_the_trial_chapter_is_open():
	for id in _ids():
		assert_true(SaveManager.is_level_unlocked(id), id)

func test_the_diary_lists_the_new_story_in_its_own_tab():
	var screen := preload("res://scripts/LevelSelectScreen.gd")
	assert_eq(screen.ABAS[2], "Em teste")
	assert_eq(screen.CAPITULOS_DA_ABA, [[1, 2, 3], [101, 102, 103], [4]])
	assert_false(LevelCatalog.get_chapter_info(4).get("title", "").is_empty())
