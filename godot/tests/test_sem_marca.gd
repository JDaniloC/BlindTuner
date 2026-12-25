extends GutTest
## Os cadernos são três (capítulos 101 a 103), e a marca do método de onde vieram as músicas é
## registrada: nada que o jogador vê ou ouve a usa, nem o README do repositório. Só os
## identificadores internos (arcade_suzuki_*) a guardam.

const LevelSelectScreen := preload("res://scripts/LevelSelectScreen.gd")
const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const Laboratorio := preload("res://scripts/Laboratorio.gd")
const BeaconArt := preload("res://scripts/BeaconArt.gd")

const TEST_SAVE_PATH := "user://test_sem_marca_save.json"
const MARCA := "suzuki"
const IDENTIFICADOR := "arcade_suzuki_"
## Os volumes 4 a 6 saíram (as fases foram escritas sem partitura); saves antigos ainda os citam.
const FASES_QUE_SAIRAM := ["arcade_suzuki_4_1", "arcade_suzuki_4_2", "arcade_suzuki_5_3",
	"arcade_suzuki_6_4"]
## Os sons de farol feitos para os volumes 4 a 6 que nenhuma outra fase toca.
const FAROIS_QUE_SAIRAM := ["paper_rustle", "accordion_drone", "castanets_click", "dock_bell",
	"organ_pipe", "tambourine_shake", "cathedral_echo"]

func before_each():
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	SceneManager.set("level_left", "")

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	SceneManager.set("level_left", "")
	LevelManager.is_sandbox = true

func _tem_marca(texto: String) -> bool:
	return texto.replace(IDENTIFICADOR, "").to_lower().contains(MARCA)

# --- A marca ------------------------------------------------------------------

func test_no_text_of_any_level_carries_the_trademark():
	var achados: Array = []
	for fase in LevelCatalog.ALL:
		var textos: Array = [fase.title, fase.piece_title, fase.story_intro, fase.story_outro,
			fase.song_title, fase.composer, fase.beacon_hint, fase.numbered_title(),
			fase.short_label()]
		for fala: Dictionary in fase.dialogue_before + fase.dialogue_after:
			textos.append_array(fala.values().map(func(v): return str(v)))
		textos.append_array(fase.mobs_data.map(func(m): return str(m.get("name", ""))))
		for texto: String in textos:
			if _tem_marca(texto):
				achados.append("%s: %s" % [fase.id, texto])
	for mapa in MapPresets.ALL:
		if _tem_marca(mapa.label):
			achados.append("%s: %s" % [mapa.id, mapa.label])
	assert_eq(achados, [])

func test_no_text_of_any_chapter_carries_the_trademark():
	var achados: Array = []
	for capitulo: int in LevelCatalog.CHAPTER_INFO:
		for campo: String in ["title", "subtitle", "description"]:
			var texto := str(LevelCatalog.get_chapter_info(capitulo).get(campo, ""))
			if _tem_marca(texto):
				achados.append("%d %s: %s" % [capitulo, campo, texto])
	assert_eq(achados, [])

## Telas, narração e créditos escrevem o texto no próprio script ou na cena: nenhum literal deles
## usa a marca (os comentários podem).
func test_no_string_of_the_screens_carries_the_trademark():
	var literal := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
	var achados: Array = []
	for caminho: String in _arquivos("res://scripts", ".gd") + _arquivos("res://scenes", ".tscn"):
		for linha: String in FileAccess.get_file_as_string(caminho).split("\n"):
			if linha.strip_edges().begins_with("#"):
				continue
			for achado in literal.search_all(linha):
				if _tem_marca(achado.get_string()):
					achados.append("%s: %s" % [caminho, achado.get_string()])
	assert_eq(achados, [])

func test_the_readme_does_not_use_the_trademark():
	var caminho := ProjectSettings.globalize_path("res://").path_join("../README.md")
	var readme := FileAccess.get_file_as_string(caminho)
	assert_false(readme.is_empty(), "pré-condição: o README foi lido")
	assert_false(_tem_marca(readme))

func _arquivos(pasta: String, fim: String) -> Array:
	var out: Array = []
	for arquivo in DirAccess.get_files_at(pasta):
		if arquivo.ends_with(fim):
			out.append(pasta.path_join(arquivo))
	for sub in DirAccess.get_directories_at(pasta):
		out.append_array(_arquivos(pasta.path_join(sub), fim))
	return out

# --- Os nomes -----------------------------------------------------------------

func test_the_notebooks_are_caderno_1_to_3_with_their_subtitles():
	assert_eq([101, 102, 103].map(func(c): return LevelCatalog.get_chapter_info(c).title),
		["Caderno 1: Primeiros Passos", "Caderno 2: A Casa em Movimento",
			"Caderno 3: Destreza e Encontros"])
	assert_eq([101, 102, 103].map(func(c): return LevelCatalog.get_chapter_info(c).subtitle), [
		"Pequenas canções para encontrar objetos queridos e arrumar a casa.",
		"O ritmo da valsa e os passos ligeiros acompanhando nossos companheiros.",
		"A bicicleta do carteiro e o calor reconfortante do chá na cozinha."])
	assert_eq(LevelCatalog.by_id("arcade_suzuki_1_2_2").number_label(), "C1.2")
	assert_eq(Laboratorio.NOMES[2], "C1.1 em Dó")

# --- Os volumes que saíram ----------------------------------------------------

func test_only_the_chapters_101_to_103_exist():
	var no_catalogo: Array = LevelCatalog.CHAPTER_INFO.keys().filter(func(c): return c >= 100)
	assert_eq(no_catalogo, [101, 102, 103])
	var com_fase := {}
	for fase in LevelCatalog.ALL.filter(func(l): return l.chapter >= 100):
		com_fase[fase.chapter] = true
		assert_gt(fase.parts, 0, "%s vem das partituras" % fase.id)
	assert_eq(com_fase.keys(), [101, 102, 103])
	assert_eq(LevelSelectScreen.CAPITULOS_DA_ABA[LevelSelectScreen.ABA_DOS_CADERNOS], [101, 102, 103])
	for id: String in FASES_QUE_SAIRAM:
		assert_null(LevelCatalog.by_id(id), id)
		assert_false(SaveManager.is_level_unlocked(id), "%s não nasce aberta" % id)
	var mapas: Array = MapPresets.ALL.map(func(m): return m.id).filter(func(id):
		return id.begins_with("arcade_s4_") or id.begins_with("arcade_s5_") \
			or id.begins_with("arcade_s6_"))
	assert_eq(mapas, [], "nem os mapas que só elas usavam")

func test_the_beacons_only_they_used_left_with_them():
	var sobras: Array = []
	for id: String in FAROIS_QUE_SAIRAM:
		if BeaconArt.PATHS.has(id) or id in BeaconArt.SEM_ARTE:
			sobras.append("%s: miniatura" % id)
		if AudioManager.has_method("_generate_%s_beacon_stream" % id):
			sobras.append("%s: sintetizador" % id)
	assert_eq(sobras, [])

## O progresso gravado nas fases que saíram fica no arquivo, sem contar nem atrapalhar.
func test_a_save_that_cites_the_removed_volumes_breaks_nothing():
	var velho := SaveManager.get_default_data()
	for id: String in FASES_QUE_SAIRAM:
		velho["unlocked_levels"].append(id)
		velho["completed_levels"][id] = {"stars": 3, "best_time": 10.0, "min_trips": 0}
	var arquivo := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	arquivo.store_string(JSON.stringify(velho))
	arquivo.close()
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 0)
	LevelManager.is_sandbox = false
	for id: String in FASES_QUE_SAIRAM:
		assert_false(LevelManager.select_level(id), id)
		assert_null(LevelCatalog.get_next_level(id), id)
	# Quem tinha saído de uma delas cai nos capítulos, e os cadernos abrem como sempre.
	SceneManager.set("level_left", "arcade_suzuki_4_1")
	var diario = LevelSelectScene.instantiate()
	add_child_autofree(diario)
	await wait_frames(2)
	assert_eq(diario._abas.selecionado, 0)
	diario._mostrar_aba(LevelSelectScreen.ABA_DOS_CADERNOS)
	assert_eq(diario._linhas.size(), 31)
	SaveManager.record_level_completion("arcade_suzuki_1_1_1", 2, 20.0, 0, 5)
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 2)
	assert_eq(SaveManager.get_level_stars("arcade_suzuki_4_1"), 3, "nada é apagado")
