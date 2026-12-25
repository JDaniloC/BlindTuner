extends RefCounted
## Os cadernos dos volumes 1 a 3: cada música inteira, uma fase por parte. As notas vêm de
## CadernosPartituras.gd (gerado); aqui fica o que é da casa: o título, o que se lê antes da
## primeira parte e depois da última, o farol, o cômodo e os bichos de cada música.
## O cômodo de cada parte sai das notas dela (ver `sala`): o LevelCatalog e o MapPresets fazem a
## mesma conta. Sem class_name (usar por preload).

const Partituras := preload("res://scripts/CadernosPartituras.gd")
const SinglePathRes := preload("res://scripts/SinglePath.gd")

const PREFIXO_DO_MAPA := "mapa_arcade_suzuki_"

## [desfoque, vinheta, escuro, sem cor] de cada volume.
const VISAO := {1: [0.0, 0.85, 0.1, 0.1], 2: [0.0, 0.95, 0.25, 0.35], 3: [0.0, 0.95, 0.25, 0.35]}

## Casas logo atrás, na tela, de uma casa: um bicho nelas fica na frente de quem anda ali.
const ATRAS := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1)]

## Uma música por id de peça. "pistas": o nível de pista das partes. "cenario": o objeto do
## objetivo e o ar do cômodo (os nomes de Playground._spawn_goal_prop).
## "compositor" só onde o da partitura traz nota de edição, e "musica" onde o nome da partitura
## está em inglês ou não cabe no cartão (o " - Tema" do 1_1, cujas variações saíram).
const CASA := {
	"1_1": {
		"titulo": "A Janela e as Estrelas da Noite",
		"abertura": "A noite cai serena sobre a casa e as primeiras estrelas começam a brilhar no céu limpo. Do outro lado da sala, a caixinha de música antiga começa a tocar suavemente perto da janela.",
		"fechamento": "O mecanismo de corda da caixinha repousou com um acorde doce. A melodia das estrelas embala o silêncio da casa.",
		"farol": "music_box", "dica": "Siga o tilintar cristalino da caixinha de música sobre a cômoda.",
		"tema": "quarto", "cenario": "caderno_comoda", "pistas": 0, "bichos": [],
		"musica": "Brilha, Brilha Estrelinha (Twinkle, Twinkle, Little Star)",
	},
	"1_2": {
		"titulo": "O Barquinho no Riacho",
		"abertura": "O riacho corre manso no jardim dos fundos e o som rítmico do regador gotejando marca o compasso da tarde. Caminho até a varanda sentindo a brisa suave.",
		"fechamento": "Alcancei o parapeito de madeira da varanda. O murmúrio da água traz uma calma profunda.",
		"farol": "watering_can", "dica": "Siga o gotejar ritmado da água no canto da varanda.",
		"tema": "sala", "cenario": "arcade_s1_planta", "pistas": 0, "bichos": [],
	},
	"1_3": {
		"titulo": "A Janela Batendo no Vento",
		"abertura": "O vento da tarde começou a soprar forte e a janela da sala está batendo sem parar. Preciso atravessar o tapete até a parede leste e girar a tranca antes que a chuva comece.",
		"fechamento": "A tranca girou com um estalo firme. A chuva lá fora agora é só um sussurro gostoso contra o vidro.",
		"farol": "window_wind", "dica": "Siga o som da veneziana batendo com o vento.",
		"tema": "sala", "cenario": "arcade_s1_vento", "pistas": 0, "bichos": [],
	},
	"1_4": {
		"titulo": "O Recado da Tia Rhody",
		"abertura": "Tia Rhody pediu para guardar as chaves do celeiro no aparador de mogno. Entre o tapete felpudo e as cadeiras de palha, ouço o tilintar dos aros de latão.",
		"fechamento": "As chaves repousaram sobre a bandeja polida. A tarefa está cumprida com zelo.",
		"farol": "keys_jingle", "dica": "Siga o tilintar leve do molho de chaves de latão.",
		"tema": "sala", "cenario": "arcade_s2_chaves", "pistas": 0, "bichos": [],
	},
	"1_5": {
		"titulo": "O Convite das Crianças",
		"abertura": "Risos de crianças ecoam no jardim vizinho. O relógio cuco da parede esteve marcando as horas com sua batida grave e compassada.",
		"fechamento": "Cheguei sob o relógio antigo. O pêndulo segue oscilando em perfeita harmonia.",
		"farol": "clock", "dica": "Siga as batidas regulares do relógio cuco de parede.",
		"tema": "sala", "cenario": "arcade_s2_pendulo", "pistas": 0, "bichos": [],
		"compositor": "J. A. P. Schulz",
	},
	"1_6": {
		"titulo": "A Canção de Maio e as Flores",
		"abertura": "Na primavera, o aroma das madressilvas invade o atelier. Piu-Piu cantarola alegremente na gaiola aberta perto do vaso de flores.",
		"fechamento": "O canário deu um trinado festivo e pousou manso no meu ombro. A primavera floresce na sala.",
		"farol": "watering_can", "dica": "Siga o aroma de terra e o cantar do canário no vaso florido.",
		"tema": "sala", "cenario": "arcade_s1_planta", "pistas": 1, "bichos": [{"type": "canary", "name": "Piu-Piu"}],
	},
	"1_7": {
		"titulo": "O Baú das Lembranças",
		"abertura": "No sótão da casa, o cheiro de cedro e alfazema me guia até o velho baú de viagens. Cada tábua do assoalho guarda uma história antiga.",
		"fechamento": "Levantei a tampa de madeira aromática. Entre partituras antigas e veludo azul, o passado volta em melodia.",
		"farol": "music_box", "dica": "Siga a suave caixinha musical entre os baús de madeira.",
		"tema": "quarto", "cenario": "caderno_bau", "pistas": 1, "bichos": [],
	},
	"1_13": {
		"titulo": "O Pão da Tarde e a Louça de Domingo",
		"abertura": "O aroma de bolo de fubá acabou de sair do forno. Agora é hora de encontrar o açucareiro na bancada alta para adoçar o café das visitas.",
		"fechamento": "A xícara tilinta em harmonia com a colher de prata. Café quente servido com carinho.",
		"farol": "tea_cup", "dica": "Siga o tilintar suave da colher de prata na xícara de porcelana.",
		"tema": "sala", "cenario": "arcade_s1_louca", "pistas": 2, "bichos": [],
		"compositor": "J. S. Bach",
	},
	"1_14": {
		"titulo": "O Brilho dos Candelabros",
		"abertura": "Na sala de visitas iluminada por velas, o arpejo nobre do minueto conduz passos medidos entre as tapeçarias e o aparador de mogno.",
		"fechamento": "O castiçal de bronze emite seu calor suave. O minueto barroco encerrou seu baile cortesão.",
		"farol": "keys_jingle", "dica": "Siga o tilintar dos pingentes de cristal do candelabro.",
		"tema": "sala", "cenario": "arcade_s2_chaves", "pistas": 2, "bichos": [],
		"compositor": "J. S. Bach",
	},
	"1_15": {
		"titulo": "A Harmonia das Três Vozes",
		"abertura": "As frases líricas do terceiro minueto entrelaçam-se como conversas amigáveis na biblioteca. Desvio das estantes altas até a mesa de estudo.",
		"fechamento": "Cheguei à mesa de mogno sob o som reverente do minueto. Três vozes unidas num único sentimento.",
		"farol": "music_box", "dica": "Siga a harmonia suave da caixinha de música na escrivaninha.",
		"tema": "sala", "cenario": "arcade_s1_oculos", "pistas": 2, "bichos": [],
		"compositor": "Christian Petzold (BWV Anh. 114)",
	},
	"1_16": {
		"titulo": "A Samambaia da Sala",
		"abertura": "A samambaia chorona no canto da sala sente quando o ar fica seco. Com o regador de latão em mãos, sigo o aroma de terra úmida até o vaso suspenso.",
		"fechamento": "As gotas caem frescas sobre a folhagem verde. O ar da sala fica mais leve e perfumado.",
		"farol": "watering_can", "dica": "Siga o gotejar do regador de bico fino perto da planta.",
		"tema": "sala", "cenario": "arcade_s1_planta", "pistas": 2,
		"bichos": [{"type": "canary", "name": "Piu-Piu"}],
	},
	"1_17": {
		"titulo": "Cadê os Meus Óculos?",
		"musica": "Gavota",
		"abertura": "Tenho certeza de que deixei meus óculos de leitura em cima da escrivaninha. Sem eles, as partituras viram névoa. Sigo o estalo ritmado da gaveta até alcançar o veludo do estojo.",
		"fechamento": "Encontrei! O aro de metal frio se encaixa no rosto. As linhas da pauta voltam a ter contornos nítidos.",
		"farol": "wrist_watch", "dica": "Siga o tique-taque suave do relógio de pulso junto ao estojo.",
		"tema": "sala", "cenario": "arcade_s1_oculos", "pistas": 2,
		"bichos": [{"type": "cat", "name": "Mimi"}],
	},
	"2_1": {
		"titulo": "A Poltrona das Visitas",
		"musica": "Coro de \"Judas Macabeu\"",
		"abertura": "Domingo tem visita. Antes da campainha, quero a poltrona boa virada para a porta e o piano sem os jornais de ontem. Vou pelo tapete contando os passos.",
		"fechamento": "Poltrona no lugar, jornais dobrados. Podem bater: a casa está pronta para receber.",
		"farol": "radio", "dica": "Siga o rádio baixinho até a poltrona.",
		"tema": "sala", "cenario": "caderno_poltrona", "pistas": 1, "bichos": [],
	},
	"2_2": {
		"titulo": "O Botão do Casaco",
		"musica": "Musette",
		"abertura": "O botão do casaco soltou e a cesta de costura não está onde sempre esteve. O estalo das agulhas no pote de vidro me chama lá do canto.",
		"fechamento": "Linha, agulha e botão na palma da mão. Costurar sem ver é questão de paciência.",
		"farol": "loom_shuttle", "dica": "Siga o estalo seco das agulhas na cesta de costura.",
		"tema": "quarto", "cenario": "arcade_s2_gato", "pistas": 2, "bichos": [],
	},
	"2_3": {
		"titulo": "A Fuga do Gato Mimi",
		"musica": "Coro dos Caçadores",
		"abertura": "Mimi pegou meu novelo de linha favorito e saiu correndo pela sala de estar. O sininho na coleira dele me diz exatamente por onde ele passou: embaixo do sofá e atrás da estante!",
		"fechamento": "Peguei o novelo de volta e ainda ganhei um carinho ronronado nos tornozelos.",
		"farol": "cat_bell", "dica": "Siga o tilintar do sininho na coleira travessa do Mimi.",
		"tema": "sala", "cenario": "arcade_s2_gato", "pistas": 2,
		"bichos": [{"type": "cat", "name": "Mimi"}],
	},
	"2_4": {
		"titulo": "O Álbum de Retratos",
		"musica": "Há Muito, Muito Tempo (tema e variação)",
		"abertura": "Há um álbum de capa mole em cima da cristaleira. Já não enxergo os rostos, mas sei cada página de cor. Sigo a caixinha de música até ele.",
		"fechamento": "Abri no meio. Pelo relevo da moldura, reconheci a foto: Helena pequena, de pijama, ao lado do piano.",
		"farol": "music_box", "dica": "Siga a caixinha de música em cima da cristaleira.",
		"tema": "quarto", "cenario": "arcade_s1_louca", "pistas": 2, "bichos": [],
	},
	"2_5": {
		"titulo": "A Valsa da Vassoura",
		"musica": "Valsa",
		"abertura": "Varrer o chão no escuro é como dançar: um passo para frente, dois balanços de vassoura. O som da palha recolhendo as folhas secas me diz onde o piso já está limpo.",
		"fechamento": "O chão ficou brilhante e limpo, sem uma única folha para trás. Um passo de valsa perfeito.",
		"farol": "broom_sweep", "dica": "Siga o roçar cadenciado das cerdas da vassoura de palha.",
		"tema": "quarto", "cenario": "arcade_s2_valsa", "pistas": 2, "bichos": [],
	},
	"2_6": {
		"titulo": "As Compras da Feira",
		"musica": "Bourrée",
		"abertura": "Dona Rosa deixou as compras na entrada: laranjas, pão e um maço de cheiro-verde. Preciso levar tudo para a cozinha antes que o gato descubra o pacote.",
		"fechamento": "Laranjas na fruteira, pão no saco de pano. A cozinha voltou a cheirar a dia de feira.",
		"farol": "shop_bell", "dica": "Siga o sininho amarrado na sacola da feira.",
		"tema": "sala", "cenario": "arcade_s5_sanfona", "pistas": 2, "bichos": [],
	},
	"2_7": {
		"titulo": "As Botas no Capacho",
		"musica": "Os Dois Granadeiros",
		"abertura": "Choveu a tarde inteira e as botas ficaram largadas no meio do caminho. Antes de tropeçar nelas, marcho devagar até a entrada para pô-las no lugar.",
		"fechamento": "As duas botas lado a lado no capacho, em posição de sentido. O corredor está livre.",
		"farol": "drip", "dica": "Siga o pingar das botas molhadas na entrada.",
		"tema": "sala", "cenario": "arcade_s2_chaves", "pistas": 2, "bichos": [],
	},
	"2_8": {
		"titulo": "O Vento no Corredor",
		"musica": "Tema da \"Dança das Bruxas\"",
		"abertura": "Uma janela ficou aberta e o vento faz a casa dançar: papel que gira, cortina que estala, tábua que range. Vou atrás do barulho, um passo de cada vez.",
		"fechamento": "Janela fechada, trinco passado. A bruxaria era só uma corrente de ar.",
		"farol": "window_wind", "dica": "Siga o vento assobiando na janela esquecida.",
		"tema": "quarto", "cenario": "arcade_s1_vento", "pistas": 2, "bichos": [],
	},
	"2_9": {
		"titulo": "O Vaso de Violetas",
		"musica": "Gavota de \"Mignon\"",
		"abertura": "As violetas pedem água, pouca e devagar. Sigo o gotejar até o regador e volto sem encostar nos móveis.",
		"fechamento": "A terra bebeu tudo. Passo o dedo nas folhas aveludadas e viro o vaso para o sol.",
		"farol": "watering_can", "dica": "Siga o gotejar do regador ao lado das violetas.",
		"tema": "sala", "cenario": "arcade_s1_planta", "pistas": 2, "bichos": [],
	},
	"2_10": {
		"titulo": "O Pêndulo da Meia-Noite",
		"musica": "Gavota",
		"abertura": "O tique-taque ritmado do relógio de parede no corredor marca a cadência da casa que adormece. Sigo o compasso das badaladas leves para conferir os trincos antes de deitar.",
		"fechamento": "O pêndulo de latão oscila calmo à minha frente. A casa inteira respira no mesmo compasso sereno.",
		"farol": "clock", "dica": "Siga o tique-taque constante e metálico do grande relógio de pêndulo.",
		"tema": "quarto", "cenario": "arcade_s2_pendulo", "pistas": 2,
		"bichos": [{"type": "cat", "name": "Mimi"}],
	},
	"2_11": {
		"titulo": "O Molho de Chaves Antigo",
		"musica": "Minueto em Sol Maior",
		"abertura": "Três chaves de dentes grandes e uma redondinha do guarda-comida. Preciso chegar até o aparador da entrada para pegar o chaveiro antes que o entregador chegue.",
		"fechamento": "O chaveiro de latão tilintou na minha mão. A porta está pronta para ser aberta.",
		"farol": "keys_jingle", "dica": "Siga o tinir metálico das chaves pesadas penduradas no aparador.",
		"tema": "sala", "cenario": "arcade_s2_chaves", "pistas": 2,
		"bichos": [{"type": "dog", "name": "Thor"}],
	},
	"2_12": {
		"titulo": "As Cortinas da Sala",
		"musica": "Minueto",
		"abertura": "A tarde pede cortinas abertas. Sei o caminho até a janela: o braço do sofá, a quina da mesa e, por fim, o cordão que sempre se esconde atrás do pano.",
		"fechamento": "O cordão correu e o calor entrou na sala. Não vejo o sol, mas ele está aqui, no rosto.",
		"farol": "wind_chimes", "dica": "Siga o mensageiro dos ventos pendurado na janela.",
		"tema": "sala", "cenario": "arcade_s1_vento", "pistas": 2, "bichos": [],
	},
	"3_1": {
		"titulo": "A Toalha de Domingo",
		"musica": "Gavota",
		"abertura": "A toalha bordada mora na última gaveta e só sai em dia de festa. Vou até a cômoda alisando o que encontro pelo caminho.",
		"fechamento": "Estendi a toalha na mesa e alisei as pontas. O bordado me conta, ponto por ponto, quem o fez.",
		"farol": "keys_jingle", "dica": "Siga o tilintar dos puxadores de latão da cômoda.",
		"tema": "sala", "cenario": "arcade_s1_louca", "pistas": 2, "bichos": [],
	},
	"3_2": {
		"titulo": "A Luz do Abajur",
		"musica": "Minueto",
		"abertura": "A sala escureceu sem eu perceber. O minueto volta por outro caminho, mais baixo, e me leva até o abajur.",
		"fechamento": "Um clique e uma mancha morna se acende no canto. Para ler já não serve, mas ainda serve de farol.",
		"farol": "clock", "dica": "Siga o tique-taque até o abajur.",
		"tema": "quarto", "cenario": "caderno_abajur", "pistas": 2, "bichos": [],
	},
	"3_3": {
		"titulo": "O Aroma do Café Moído",
		"musica": "Gavota em Sol menor",
		"abertura": "Na despensa de madeira, o velho moedor manual guarda os grãos torrados da manhã. Pelo ranger ritmado da manivela de ferro e o aroma tostado, encontro o caminho até a bancada rústica.",
		"fechamento": "O pó fino de café perfuma o ar da cozinha. A madeira áspera do balcão me dá as boas-vindas ao novo dia.",
		"farol": "coffee_grinder", "dica": "Siga o ranger cadenciado e seco da manivela do moedor de café na bancada.",
		"tema": "sala", "cenario": "arcade_s3_moedor", "pistas": 2,
		"bichos": [{"type": "canary", "name": "Pitoquinho"}],
	},
	"3_4": {
		"titulo": "A Bicicleta do Carteiro",
		"musica": "Humoresca",
		"abertura": "A campainha da bicicleta anuncia uma carta de longe. O carteiro tem pressa, então conto os passos na calçada até a caixa de correio.",
		"fechamento": "A carta de papel encorpado está segura na minha mão. O cheiro de maresia e tinta fresca me lembra velhos amigos.",
		"farol": "bike_bell", "dica": "Siga o trim-trim alegre da campainha da bicicleta encostada no portão.",
		"tema": "sala", "cenario": "arcade_s3_carteiro", "pistas": 2,
		"bichos": [{"type": "postman", "name": "Tiago o Carteiro"}, {"type": "pigeon", "name": "Pipo"}],
	},
	"3_5": {
		"titulo": "O Apito da Chaleira",
		"musica": "Gavota",
		"abertura": "A água ferveu sobre o fogão de lenha. O apito fino e constante da chaleira corta a penumbra da cozinha com um calor amigo.",
		"fechamento": "Retirei a chaleira da chama com a luva acolchoada. O chiado cessa devagar, deixando apenas a fumaça acolhedora.",
		"farol": "kettle_whistle", "dica": "Siga o apito contínuo e aveludado do vapor subindo da chaleira.",
		"tema": "sala", "cenario": "arcade_s3_chaleira", "pistas": 2,
		"bichos": [{"type": "cat", "name": "Mimi"}],
	},
	"3_6": {
		"titulo": "As Duas Janelas",
		"musica": "Gavota em Ré maior (I e II)",
		"abertura": "São duas janelas, uma na sala e outra no fim do corredor, e a noite vem fria. Fecho uma, volto e vou à outra.",
		"fechamento": "Duas trancas, dois estalos. A casa fica morna, e o último eco da gavota ainda gira no corredor.",
		"farol": "window_wind", "dica": "Siga o assobio do vento pela fresta da janela.",
		"tema": "sala", "cenario": "arcade_s4_vento", "pistas": 2, "bichos": [],
	},
	"3_7": {
		"titulo": "O Chá na Cozinha Tarde da Noite",
		"musica": "Bourrée",
		"abertura": "Duas da manhã e o sono não vem. Caminho descalço pela cozinha fria até a bancada do bule, sentindo a mudança de temperatura nos azulejos.",
		"fechamento": "A caneca esmaltada aquece minhas mãos. O aroma de camomila e mel traz a calma de que a noite precisava.",
		"farol": "tea_cup", "dica": "Siga o vapor quente e o tilintar da colher de chá na caneca esmaltada.",
		"tema": "sala", "cenario": "arcade_s3_cha", "pistas": 2,
		"bichos": [{"type": "cat", "name": "Mimi"}],
	},
}

## [{ "nota": "C4", "oitava": 5, "batidas": 1.0, "pausa": 0.0 }] de "C5:1 ...".
static func notas(texto: String) -> Array:
	var out: Array = []
	for token: String in texto.split(" "):
		var campos := token.split(":")
		var nome := campos[0]
		out.append({
			"nota": nome.left(-1) + "4",
			"oitava": int(nome.right(1)),
			"batidas": float(campos[1]),
			"pausa": float(campos[2]) if campos.size() > 2 else 0.0,
		})
	return out

## Uma entrada por parte, na ordem dos cadernos. "numero": o lugar da música no volume dela.
## A abertura fica na primeira parte e o fecho na última.
static func fases() -> Array:
	var out: Array = []
	var no_volume := {}
	for peca: Dictionary in Partituras.PECAS:
		var volume: int = peca["volume"]
		no_volume[volume] = int(no_volume.get(volume, 0)) + 1
		var casa: Dictionary = CASA[peca["id"]]
		var partes: Array = peca["partes"]
		for i in partes.size():
			out.append({
				"id": "arcade_suzuki_%s_%d" % [peca["id"], i + 1],
				"peca": peca["id"],
				"volume": volume,
				"numero": no_volume[volume],
				"parte": i + 1,
				"partes": partes.size(),
				"casa": casa,
				"abertura": casa["abertura"] if i == 0 else "",
				"fechamento": casa["fechamento"] if i == partes.size() - 1 else "",
				"musica": casa.get("musica", peca["musica"]),
				"compositor": casa.get("compositor", peca["compositor"]),
				"bpm": float(peca["bpm"]),
				"notas": notas(partes[i]),
			})
	return out

static func id_do_mapa(id_da_fase: String) -> String:
	return "mapa_" + id_da_fase

## O cenário da música dona do mapa, ou `id_do_mapa` quando o mapa não é de caderno.
static func cenario_do_mapa(mapa: String) -> String:
	if not mapa.begins_with(PREFIXO_DO_MAPA):
		return mapa
	var campos := mapa.trim_prefix(PREFIXO_DO_MAPA).split("_")
	return CASA.get("%s_%s" % [campos[0], campos[1]], {}).get("cenario", "")

## O cômodo de uma parte: o trajeto, a parede e uma casa de folga de cada lado para os objetos do
## corredor. { "tamanho", "inicio", "fim", "caminho" }.
static func sala(notas_da_parte: Array) -> Dictionary:
	var nomes: Array = notas_da_parte.map(func(n): return n["nota"])
	var casas: Array = SinglePathRes.path_cells(Vector2i.ZERO, nomes, false)
	var baixo := Vector2i.ZERO
	var alto := Vector2i.ZERO
	for casa: Vector2i in casas:
		baixo = baixo.min(casa)
		alto = alto.max(casa)
	var inicio := Vector2i(2, 2) - baixo
	var caminho: Array = casas.map(func(c): return inicio + c)
	return {"tamanho": alto - baixo + Vector2i(5, 5), "inicio": inicio, "fim": caminho[-1],
		"caminho": caminho}

## Os bichos da música, cada um numa casa ao lado do caminho (onde haveria um objeto), perto do
## fim e, se der, sem ficar na frente de quem anda.
static func bichos(comodo: Dictionary, lista: Array) -> Array:
	if lista.is_empty():
		return []
	var caminho: Array = comodo["caminho"]
	var fim: Vector2i = comodo["fim"]
	var ao_lado := {}
	for casa: Vector2i in caminho:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var vizinha := casa + Vector2i(dx, dy)
				if not caminho.has(vizinha):
					ao_lado[vizinha] = true
	var peso := func(casa: Vector2i) -> Array:
		var na_frente := ATRAS.any(func(atras): return caminho.has(casa + atras))
		return [int(na_frente), maxi(absi(casa.x - fim.x), absi(casa.y - fim.y)), casa.x + casa.y, casa.x]
	var livres: Array = ao_lado.keys()
	livres.sort_custom(func(a, b): return peso.call(a) < peso.call(b))
	var out: Array = []
	var usadas: Array = []
	for bicho: Dictionary in lista:
		for casa: Vector2i in livres:
			# Dois bichos não se encostam.
			if usadas.all(func(u): return maxi(absi(u.x - casa.x), absi(u.y - casa.y)) > 1):
				out.append({"type": bicho["type"], "name": bicho["name"], "grid": casa})
				usadas.append(casa)
				break
	return out
