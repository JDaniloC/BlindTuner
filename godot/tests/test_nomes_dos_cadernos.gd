extends GutTest
## Nomes das músicas dos cadernos como o jogador os lê: em português.

const NOMES := {
	"1_17": "Gavota",
	"2_1": "Coro de \"Judas Macabeu\"",
	"2_2": "Musette",
	"2_3": "Coro dos Caçadores",
	"2_4": "Há Muito, Muito Tempo (tema e variação)",
	"2_5": "Valsa",
	"2_6": "Bourrée",
	"2_7": "Os Dois Granadeiros",
	"2_8": "Tema da \"Dança das Bruxas\"",
	"2_9": "Gavota de \"Mignon\"",
	"2_10": "Gavota",
	"2_11": "Minueto em Sol Maior",
	"2_12": "Minueto",
	"3_1": "Gavota",
	"3_2": "Minueto",
	"3_3": "Gavota em Sol menor",
	"3_4": "Humoresca",
	"3_5": "Gavota",
	"3_6": "Gavota em Ré maior (I e II)",
	"3_7": "Bourrée",
}

func test_as_musicas_dos_cadernos_aparecem_em_portugues() -> void:
	var vistas := {}
	for lvl in LevelCatalog.ALL:
		if lvl.chapter < 101:
			continue
		var pedacos: PackedStringArray = lvl.id.trim_prefix("arcade_suzuki_").split("_")
		var peca := "%s_%s" % [pedacos[0], pedacos[1]]
		if NOMES.has(peca):
			vistas[peca] = true
			assert_eq(lvl.song_title, NOMES[peca], lvl.id)
	assert_eq(vistas.size(), NOMES.size(), "toda música da lista existe no jogo")
