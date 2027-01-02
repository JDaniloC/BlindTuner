extends GutTest
## As cenas ligadas às fases: cada uma segue a música da fase, nota por nota, e nenhuma sobra solta.

const Cena := preload("res://scripts/Cena.gd")
const Historia := preload("res://scripts/NovaHistoria.gd")

## Cena -> fase que ela encerra.
const DAS_FASES := {
	"mapa": "hist_rumo_a_estacao",
	"saguao": "hist_no_saguao",
	"sapo": "hist_sapo_passarinho",
	"fita": "hist_a_fita",
	"poste": "hist_perdao_seu_poste",
	"papel": "hist_papel_no_chao",
	"janela": "hist_sol_na_janela",
	"boa_noite": "hist_boa_noite_casa",
	"ligacao": "hist_a_ligacao",
	"escada": "hist_sem_baba",
	"banco": "hist_atras_da_arvore",
}

var _narrador := false

func before_each():
	_narrador = AccessibleAnnouncer.tts_enabled
	AccessibleAnnouncer.tts_enabled = false

func after_each():
	AccessibleAnnouncer.tts_enabled = _narrador

func test_every_level_that_asks_for_a_scene_finds_it():
	for fase: Dictionary in Historia.CENAS:
		for chave in ["cena", "cena_antes"]:
			if fase.has(chave):
				assert_true(Cena.existe(fase[chave]), "%s pede %s" % [fase.id, fase[chave]])

func test_each_of_these_levels_asks_for_its_scene():
	for cena: String in DAS_FASES:
		assert_eq(LevelCatalog.by_id(DAS_FASES[cena]).cutscene, cena, DAS_FASES[cena])

func test_the_song_of_each_scene_is_the_song_of_its_level():
	for cena: String in DAS_FASES:
		assert_true(Cena.existe(cena), cena)
		if not Cena.existe(cena):
			continue
		var da_cena: Array = []
		for quadro: Dictionary in Cena.CENAS[cena]["quadros"]:
			for n: Array in quadro["notas"]:
				da_cena.append([n[0], n[1]])
		var fase = LevelCatalog.by_id(DAS_FASES[cena])
		if not fase.aula.is_empty():
			continue  # a aula pede toques soltos; a cena guarda a canção inteira
		var da_fase: Array = []
		for i in fase.notes.size():
			da_fase.append([fase.notes[i], fase.note_octaves[i]])
		assert_eq(da_cena, da_fase, cena)

func test_the_notes_of_a_frame_end_before_it_does():
	for cena: String in DAS_FASES:
		for quadro: Dictionary in Cena.CENAS.get(cena, {}).get("quadros", []):
			for n: Array in quadro["notas"]:
				assert_lte(n[2] + n[3], quadro["dura"] + 0.01, "%s: %s" % [cena, quadro["legenda"]])

## Na coluna do celular a legenda quebra sozinha; uma palavra que sobra numa linha só fica feio.
func test_no_caption_leaves_a_word_alone_on_the_phone():
	var rotulo: Label = autofree(Label.new())
	rotulo.theme = Cena.UI_THEME
	var fonte := rotulo.get_theme_font("font")
	var cabe := 720.0 - 80.0  # a tela do celular menos as margens do rodapé
	var linhas := 0
	for cena: String in Cena.CENAS:
		for quadro: Dictionary in Cena.CENAS[cena]["quadros"]:
			for linha: String in quadro["legenda"].split("\n"):
				var visuais: Array = [""]
				for palavra: String in linha.split(" ", false):
					var junta: String = palavra if visuais[-1] == "" else "%s %s" % [visuais[-1], palavra]
					if visuais[-1] == "" or fonte.get_string_size(junta, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x <= cabe:
						visuais[-1] = junta
					else:
						visuais.append(palavra)
				if visuais.size() > 1:
					assert_gt(visuais[-1].split(" ").size(), 1, "%s: %s" % [cena, visuais])
				linhas += 1
	assert_gt(linhas, 0, "há legendas para conferir")
