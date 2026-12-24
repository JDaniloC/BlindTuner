extends RefCounted
## A história nova (docs/roteiro-com-musicas.md), capítulo 4. Uma entrada por fase: o LevelCatalog
## faz o nível e o MapPresets tira o cômodo das próprias notas. Fase nova é uma entrada a mais.
##
## "notas": "NOTA+OITAVA:batidas", na ordem. "cores": os adesivos ainda estão nos controles.

const CAPITULO := 4

const CENAS: Array = [
	{
		"id": "hist_primeira_aula", "titulo": "A primeira aula", "tema": "sala", "bpm": 80, "cores": true,
		"musica": "Um, dois, três",
		"notas": "C4:1 C4:1 C4:1 C4:3 C4:1 C4:1 C4:1 C4:3",
		"abertura": "Anos atrás. Helena tem sete anos e adesivos coloridos nas teclas.",
		"fechamento": "Arthur arranca os adesivos, um por um.",
		"antes": [
			{ "quem": "Arthur", "texto": "Um, dois, três. Cante comigo e toque." },
		],
	},
	{
		"id": "hist_de_novo", "titulo": "De novo", "tema": "sala", "bpm": 84,
		"musica": "Daqui e de lá",
		"notas": "C4:1 C4:1 C4:1 C4:1 C5:1 C5:1 C5:1 C5:1",
		"abertura": "O mesmo Dó, grave e agudo. Sem adesivo nenhum.",
		"fechamento": "De novo.",
		"antes": [
			{ "quem": "Arthur", "texto": "Ouça! A cor não toca nada." },
		],
	},
	{
		"id": "hist_o_exame", "titulo": "O exame", "tema": "quarto", "bpm": 60,
		"musica": "O exame",
		"notas": "C5:1 C5:1 C5:2 C4:1 C4:1 C4:2 C3:1 C3:1 C3:2",
		"abertura": "Hoje. O médico fala baixo e devagar.",
		"fechamento": "O laudo vai para o bolso. Ninguém precisa saber.",
	},
	{
		"id": "hist_de_venda", "titulo": "De venda", "tema": "quarto", "bpm": 80,
		"musica": "Um, dois, três",
		"notas": "C4:1 C4:1 C4:1 C4:3 C4:1 C4:1 C4:1 C4:3",
		"abertura": "Primeira noite. Ele amarra um pano sobre os olhos.",
		"fechamento": "A mão encontra a estante.",
		"antes": [
			{ "quem": "Arthur", "texto": "Era assim que eu ensinava. Um, dois, três." },
		],
	},
	{
		"id": "hist_tres_sinos", "titulo": "Os três sinos", "tema": "sala", "bpm": 76,
		"musica": "Os três sinos",
		"notas": "C3:1 C3:1 C3:1 C4:1 C4:1 C4:1 C5:1 C5:1 C5:1 C3:3",
		"abertura": "O relógio da sala bate três vezes.",
		"fechamento": "Três horas. Helena chega às três.",
	},
	{
		"id": "hist_volta_da_mesa", "titulo": "A volta da mesa", "tema": "sala", "bpm": 80,
		"musica": "A volta da mesa",
		"notas": "C4:1 C4:1 D4:1 C4:3 C4:1 D4:1 D4:1 D4:3 C4:1 C4:1 D4:1 D4:3 D4:1 D4:1 D4:1 C4:3",
		"abertura": "A chave vira na porta. A venda ainda está no rosto.",
		"fechamento": "Ele se senta antes de ela entrar.",
		"antes": [
			{ "quem": "Arthur", "texto": "Mesa perto, mão no lado." },
		],
	},
	{
		"id": "hist_perto_e_longe", "titulo": "Perto e longe", "tema": "sala", "bpm": 76,
		"musica": "Perto e longe",
		"notas": "C4:1 C4:1 D4:1 D4:1 C5:1 C5:1 D5:1 D5:1 C3:2 D3:2 C4:4",
		"abertura": "Helena ensaia. O violoncelo muda de lugar pela casa.",
		"fechamento": "Um compasso sai apressado.",
	},
	{
		"id": "hist_a_batuta", "titulo": "A batuta", "tema": "sala", "bpm": 100,
		"musica": "A batuta",
		"notas": "C3:1 D3:1 D3:1 C3:1 C5:1 C5:1 D5:1 D5:1 D3:1 D3:1 C3:1 C3:1 D5:1 C5:1 D5:1 D5:1",
		"abertura": "Ele não consegue ouvir e ficar calado.",
		"fechamento": "Na terça a orquestra embarca. Desta vez ela vai.",
		"antes": [
			{ "quem": "Arthur", "texto": "Você apressou o compasso de novo, Helena." },
			{ "quem": "Helena", "texto": "Eu fui chamada para tocar fora do país, pai. Não preciso da sua batuta." },
		],
	},
]

static func map_id(cena: Dictionary) -> String:
	return "mapa_" + str(cena["id"])

## [{ "nota": "C4", "oitava": 5, "batidas": 1.0 }] de "C5:1 ...".
static func notas(cena: Dictionary) -> Array:
	var out: Array = []
	for token: String in str(cena["notas"]).split(" "):
		var parts := token.split(":")
		var nome := parts[0]
		out.append({
			"nota": nome.left(-1) + "4",
			"oitava": int(nome.right(1)),
			"batidas": float(parts[1]),
		})
	return out
