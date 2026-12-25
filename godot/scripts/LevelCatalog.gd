extends Node
## Autoload / Catálogo oficial de níveis do BlindTuner.
## Agrupa todos os níveis da campanha narrativa e didática.

const LevelDataScript := preload("res://scripts/LevelData.gd")
const Roteiro := preload("res://scripts/Roteiro.gd")
const NovaHistoria := preload("res://scripts/NovaHistoria.gd")

const CHAPTER_INFO := {
	1: {
		"title": "Capítulo 1: A Casa Pesada",
		"subtitle": "Onde a cobrança pesa mais que o afeto e o silêncio tem voz.",
		"description": "Ato I. A casa de Arthur, ainda inteira à vista, com as bordas se fechando cena a cena. Todas as pistas ativas.",
		"status": "available"
	},
	2: {
		"title": "Capítulo 2: O Bairro",
		"subtitle": "O mundo além do portão: ruídos que se cruzam e passos que exigem coragem.",
		"description": "Ato II. O bairro visto só num cone à frente de Arthur. A pista perde primeiro os nomes e depois a frequência.",
		"status": "available"
	},
	3: {
		"title": "Capítulo 3: A Estação de Trem",
		"subtitle": "Quando os olhos descansam, a música se torna a única luz.",
		"description": "Ato III. Nenhuma visão do cenário, o relógio correndo e só o som para chegar até ela.",
		"status": "available"
	},
	4: {
		"title": "Capítulo 4: De venda",
		"subtitle": "A primeira aula, anos depois, do outro lado.",
		"description": "A história nova, em teste: poucas notas, várias oitavas e controles sem cor.",
		"status": "available"
	},
	101: {
		"title": "Caderno Suzuki: Vol. 1 — Primeiros Passos",
		"subtitle": "Pequenas canções para encontrar objetos queridos e arrumar a casa.",
		"description": "Estudos melódicos do Livro 1 do Método Suzuki contextualizados na rotina do lar. Pistas auditivas de vento, relógios e regadores.",
		"status": "available"
	},
	102: {
		"title": "Caderno Suzuki: Vol. 2 — A Casa em Movimento",
		"subtitle": "O ritmo da valsa e os passos ligeiros acompanhando nossos companheiros.",
		"description": "Estudos melódicos do Livro 2 com dinâmicas mais vivas, o gato brincalhão e o roçar cadenciado da vassoura.",
		"status": "available"
	},
	103: {
		"title": "Caderno Suzuki: Vol. 3 — Destreza e Encontros",
		"subtitle": "A bicicleta do carteiro e o calor reconfortante do chá na cozinha.",
		"description": "Estudos melódicos do Livro 3 do Método Suzuki. Ritmo sincopado gracioso e a calma do violoncelo em travessias cotidianas.",
		"status": "available"
	},
	104: {
		"title": "Caderno Suzuki: Vol. 4 — O Concerto e a Memória",
		"subtitle": "Partituras ao vento e a comunhão de dois violinos afinados.",
		"description": "Estudos do Livro 4 com semi-colcheias ligeiras e duetos barrocos. Desafios de agilidade auditiva e orientação espacial viva.",
		"status": "available"
	},
	105: {
		"title": "Caderno Suzuki: Vol. 5 — Danças e Romarias",
		"subtitle": "O aroma das flores frescas da feira e o cantar dos pássaros.",
		"description": "Estudos do Livro 5 em danças campestres. Pistas de borrifadores de água, transeuntes e desvios de caixotes.",
		"status": "available"
	},
	106: {
		"title": "Caderno Suzuki: Vol. 6 — Ecos e Catedrais",
		"subtitle": "A acústica sagrada da abóbada e os passos firmes sobre as lajes de pedra.",
		"description": "Estudos do Livro 6 com variações solenes de La Folia de Corelli. Ecolocalização em ambiente de alta reverberação.",
		"status": "available"
	}
}

# Array[LevelData] omitido de propósito: GUT requer compatibilidade com preload sem class_name.
## Oitava de cada nota, como está na partitura para violino (Suzuki, Vol. 1). Os outros
## cadernos ainda não foram conferidos e soam na 4ª.
const OITAVAS := {
	"arcade_suzuki_1_1": "4 4 5 5 5 5 5 5 5 5 5 4 4 4",
	"arcade_suzuki_1_2": "5 5 5 5 4 4 4 4 5 5 5 5 5",
	"arcade_suzuki_1_3": "4 4 5 5 5 5 5 5 5 5 5 5 5",
	"arcade_suzuki_1_4": "5 5 4 4 4 4 4 5 4 4 5 5 5 5 5 4 4 4 5 4",
	"arcade_suzuki_1_5": "5 5 5 5 5 5 5 4 4 5 5",
	"arcade_suzuki_1_6": "4 5 5 5 5 5 5 5 5 5 5 4 4 4",
	"arcade_suzuki_1_7": "4 4 4 5 5 5 5 5 5 5 5 5 5 4 5 5 4 4",
	"arcade_suzuki_1_8": "5 5 5 5 5 5 5 5 5 5 5 5 5 5 4 4 4 5 4",
	"arcade_suzuki_1_9": "4 4 5 5 4 5 5 5 5 5 5 5 5 4 5",
	"arcade_suzuki_1_10": "4 4 4 4 4 4 4 4 4 4 4",
	"arcade_suzuki_1_11": "4 4 4 4 4 4 4 4 4 4",
	"arcade_suzuki_1_12": "4 4 4 4 4 4 4 4 4 5 5 4 4 4",
	"arcade_suzuki_1_13": "5 5 5 4 4 4 4 4 5 5 4 4",
	"arcade_suzuki_1_14": "4 4 5 5 4 5 5 4 4 4 4 5 5",
	"arcade_suzuki_1_15": "5 4 4 4 5 5 4 4 5 5 5 5 5 5 4",
	"arcade_suzuki_1_16": "4 4 4 5 4 5 5 5 5 5",
	"arcade_suzuki_1_17": "5 5 5 4 5 5 5 4 4 5 4",
}

var ALL: Array = []

## Visão por ato (docs/story.md): no Ato II (bairro) um cone frontal; no Ato III
## (estação) o escuro e o relógio, que só corre na vez do jogador.
## Ângulos e tempos são um primeiro chute para ajustar em playtest.
const ACT_VISION := {
	"ch2_sem_baba":           { "vision_mode": "cone", "cone_angle_deg": 50.0 },  # estreito
	"ch2_gravacao_esquecida": { "vision_mode": "cone", "cone_angle_deg": 70.0 },  # médio
	"ch2_treino_bairro":      { "vision_mode": "cone", "cone_angle_deg": 60.0, "cone_motion_boost_deg": 30.0 },  # dinâmico
	"ch2_ligacao_maestro":    { "vision_mode": "cone", "cone_angle_deg": 100.0, "cone_softness": 0.45 },  # suave
	# Folga para uns 3 erros a 4 s por resposta: errar não pode ser fim de cena.
	"ch3_rumo_estacao":       { "vision_mode": "blackout", "time_limit_sec": 80.0 },
	"ch3_saguao_embarque":    { "vision_mode": "blackout", "time_limit_sec": 70.0 },
	"ch3_porta_vagao":        { "vision_mode": "blackout", "time_limit_sec": 85.0 },
}

func _ready() -> void:
	if ALL.is_empty():
		ALL = _build_all() + _nova_historia()
		for lvl in ALL:
			# Atos II e III: os controles deixam de dizer o nome das notas.
			# Só a campanha (capítulos 2 e 3); os cadernos Suzuki são 101 em diante.
			lvl.remove_control_names = lvl.chapter == 2 or lvl.chapter == 3
			# Só na campanha o Si salta bueiros: nos cadernos ele é nota da melodia.
			lvl.jumps_over_holes = lvl.chapter <= 4
			var vision: Dictionary = ACT_VISION.get(lvl.id, {})
			for key in vision:
				lvl.set(key, vision[key])
			if OITAVAS.has(lvl.id):
				var oitavas: Array[int] = []
				for o in str(OITAVAS[lvl.id]).split(" "):
					oitavas.append(int(o))
				lvl.note_octaves = oitavas
			_apply_script(lvl)

## Título, bilhetes e falas das cenas da campanha (os cadernos não estão no roteiro).
func _apply_script(lvl: Resource) -> void:
	var cena: Dictionary = Roteiro.CENAS.get(lvl.id, {})
	if cena.is_empty():
		return
	lvl.title = cena.get("titulo", lvl.title)
	lvl.story_intro = cena.get("abertura", lvl.story_intro)
	lvl.story_outro = cena.get("fechamento", lvl.story_outro)
	lvl.dialogue_before = cena.get("antes", []).duplicate(true)
	lvl.dialogue_after = cena.get("depois", []).duplicate(true)

func _build_all() -> Array:
	return [
		# --- CAMPANHA DA HISTÓRIA (docs/story.md) ---
		# Título, bilhetes e falas moram em Roteiro.gd (ver _apply_script); o andamento
		# vem de docs/story.md.
		# Melodias, peças, cenários e elenco (mobs) são PROVISÓRIOS. Ode à Alegria,
		# Primavera e When the Saints são de domínio público; o resto é tema original.
		# Só há de Dó4 a Si4, e de Sol# a Si são ações (interagir, pegar, correr, pular),
		# então o tom do roteiro vale quando a melodia cabe nessa oitava.
		# "Canção da Infância": a frase aparece na fita (2.2), a resposta no saguão (3.2)
		# e as duas juntas na porta do vagão (3.3).
		# Melodia e mapa andam juntos: o caminho sai das notas.

		# --- CAPÍTULO 1 / ATO I: A Casa Pesada ---
		# Visão completa, com a periferia se fechando cena a cena.
		# 1.1 O Tempo da Partitura
		_make(
			"ch1_tempo_partitura",
			1, 1,
			"", "", "", # título e bilhetes: Roteiro.gd
			"casa_estudio",
			["F4", "F4", "G4", "A4", "A4", "G4", "F4", "E4", "D4", "D4", "E4", "F4", "F4", "E4", "E4"], # Ré menor; o Lá é Arthur pegando bengala e café
			"cello",
			0, # Pista 0: tudo visível (nome, Hz e cor)
			0, # Joystick
			45.0,
			"radio",
			"Siga o som do rádio sobre a cômoda.",
			0.0, 0.35, 0.65, 0.0, # Leve vinheta
			true, true, true,
			"Ode à Alegria, em tom menor",
			"Ludwig van Beethoven (1824)",
			[],
			false,
			60.0,
			[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5, 0.5, 2]
		),

		# 1.2 A Gaveta Trancada
		_make(
			"ch1_gaveta_trancada",
			1, 2,
			"", "", "", # título e bilhetes: Roteiro.gd
			"quarto_lullaby",
			["E4", "E4", "F4", "E4", "D4", "C4", "D4", "E4", "E4", "F4", "E4", "D4", "E4", "A4"], # Lá menor; o Lá final guarda a receita
			"cello",
			0,
			0, # Joystick
			45.0,
			"music_box",
			"Siga a caixinha de música até a gaveta.",
			0.6, 0.25, 0.80, 0.20, # Perda periférica
			true, true, true,
			"A Gaveta",
			"Tema original",
			[{"type": "cat", "grid": Vector2i(4, 6), "name": "Mimi"}],
			false,
			66.0,
			[1, 0.5, 0.5, 1, 1, 2, 0.5, 0.5, 1, 0.5, 0.5, 1, 1, 2]
		),

		# 1.3 O Cancelamento
		_make(
			"ch1_cancelamento",
			1, 3,
			"", "", "", # título e bilhetes: Roteiro.gd
			"casa_cozinha",
			["E4", "G4", "Fs4", "E4", "Ds4", "E4", "Fs4", "G4", "E4", "Fs4", "Ds4", "E4", "G4", "Fs4"], # Mi menor, sem resolução
			"cello",
			0,
			0, # Joystick
			45.0,
			"clock",
			"Siga o relógio de pêndulo até a entrada.",
			1.2, 0.12, 1.0, 0.40, # Bordas mais fechadas
			true, true, true,
			"O Cancelamento",
			"Tema original",
			[
				{"type": "cat", "grid": Vector2i(5, 4), "name": "Mimi"},
				{"type": "canary", "grid": Vector2i(2, 6), "name": "Piu-Piu"}
			],
			false,
			72.0,
			[1, 1, 0.5, 0.5, 1, 1, 0.5, 0.5, 1.5, 0.5, 1, 1, 1, 3]
		),

		# --- CAPÍTULO 2 / ATO II: O Bairro (cone frontal, ver ACT_VISION) ---
		# 2.1 Sem Babá
		_make(
			"ch2_sem_baba",
			2, 1,
			"", "", "", # título e bilhetes: Roteiro.gd
			"jardim_portao",
			["D4", "D4", "Ds4", "D4", "C4", "D4", "As4", "G4", "D4", "D4", "Ds4", "D4", "B4", "C4", "D4", "D4"], # Sol menor; Sib + Sol: corre. Si + Dó: salta o bueiro em (8,5)
			"cello",
			1, # Pista 1: freq + cor
			0, # Joystick
			50.0,
			"gate_latch",
			"Siga o estalo do trinco do portão.",
			0.0, 1.0, 0.15, 0.3,
			true, true, true,
			"Marcha do Portão",
			"Tema original",
			[
				{"type": "dog", "grid": Vector2i(8, 6), "name": "Thor"},
				{"type": "postman", "grid": Vector2i(3, 10), "name": "Tiago o Carteiro"}
			],
			false,
			82.0,
			[1, 0.5, 0.5, 1, 0.5, 0.5, 1, 1, 1, 0.5, 0.5, 1, 0.5, 0.5, 1, 2]
		),

		# 2.2 A Gravação Esquecida
		_make(
			"ch2_gravacao_esquecida",
			2, 2,
			"", "", "", # título e bilhetes: Roteiro.gd
			"estudio_conservatorio",
			["Ds4", "G4", "F4", "Ds4", "D4", "D4", "C4", "E4", "G4", "F4", "E4", "D4", "D4", "C4"], # a mesma frase em Dó menor e depois em Dó maior
			"cello",
			1, # Pista 1: freq + cor
			0, # Joystick
			45.0,
			"cello_drone",
			"Siga a corda grave que sai do toca-fitas.",
			0.0, 1.0, 0.15, 0.3,
			true, true, true,
			"Canção da Infância",
			"Tema original",
			[{"type": "cat", "grid": Vector2i(7, 5), "name": "Mimi"}],
			false,
			92.0,
			[1, 1, 0.5, 0.5, 1, 1, 2, 1, 1, 0.5, 0.5, 1, 1, 2]
		),

		# 2.3 O Treino no Bairro
		_make(
			"ch2_treino_bairro",
			2, 3,
			"", "", "", # título e bilhetes: Roteiro.gd
			"praca_chafariz",
			["C4", "E4", "E4", "E4", "D4", "C4", "G4", "G4", "F4", "E4", "E4", "E4", "D4", "C4", "G4", "G4", "F4", "E4"], # Dó maior
			"cello",
			2, # Pista 2: só cor
			0, # Joystick
			55.0,
			"fountain_birds",
			"Escute o cruzamento e siga o chafariz da praça.",
			0.0, 1.0, 0.15, 0.3,
			true, false, false, # Sem pistas visuais nem contornos de obstáculo
			"Primavera: Allegro (Op. 8 nº 1)",
			"Antonio Vivaldi (1725)",
			[
				{"type": "pigeon", "grid": Vector2i(6, 2), "name": "Pombos da Praça"},
				{"type": "pigeon", "grid": Vector2i(7, 3), "name": "Pombos da Praça"},
				{"type": "baker", "grid": Vector2i(2, 6), "name": "Seu Alberto"}
			],
			false,
			104.0,
			[1, 1, 1, 1, 0.5, 0.5, 3, 0.5, 0.5, 1, 1, 1, 0.5, 0.5, 3, 0.5, 0.5, 2]
		),

		# 2.4 A Ligação do Maestro
		_make(
			"ch2_ligacao_maestro",
			2, 4,
			"", "", "", # título e bilhetes: Roteiro.gd
			"padaria_calcada",
			["D4", "F4", "Ds4", "D4", "C4", "D4", "As4", "F4", "G4", "F4", "Ds4", "D4", "C4", "D4", "Ds4", "F4", "D4"], # Si bemol maior; Sib + Fá: corre
			"cello",
			2, # Pista 2: só cor
			0, # Joystick
			55.0,
			"shop_bell",
			"Siga o sino da mercearia de Dona Rosa.",
			0.0, 1.0, 0.15, 0.3,
			true, false, false,
			"A Ligação",
			"Tema original",
			[
				{"type": "pedestrian", "grid": Vector2i(3, 3), "name": "Dona Rosa"},
				{"type": "baker", "grid": Vector2i(7, 5), "name": "Seu Alberto"}
			],
			false,
			114.0,
			[1, 1, 0.5, 0.5, 1, 1, 2, 1, 1, 0.5, 0.5, 1, 1, 0.5, 0.5, 1, 2]
		),

		# --- CAPÍTULO 3 / ATO III: A Estação de Trem (escuro e relógio, ver ACT_VISION) ---
		# 3.1 Rumo à Estação
		_make(
			"ch3_rumo_estacao",
			3, 1,
			"", "", "", # título e bilhetes: Roteiro.gd
			"largo_matriz",
			["C4", "E4", "F4", "G4", "C4", "E4", "F4", "G4", "C4", "E4", "F4", "G4", "E4", "C4", "E4", "D4"], # Dó maior, marcha
			"cello",
			3, # Pista 3: só som
			0, # Joystick
			55.0,
			"train_whistle",
			"Siga o apito distante dos trens.",
			0.0, 1.2, 0.0, 0.0,
			true, false, false,
			"When the Saints Go Marching In",
			"Spiritual tradicional",
			[],
			true, # remove_control_colors: controles sem cores
			122.0,
			[1, 1, 1, 4, 1, 1, 1, 4, 1, 1, 1, 2, 2, 2, 2, 4]
		),

		# 3.2 O Saguão do Embarque
		_make(
			"ch3_saguao_embarque",
			3, 2,
			"", "", "", # título e bilhetes: Roteiro.gd
			"estacao_plataforma",
			["D4", "F4", "E4", "D4", "E4", "G4", "F4", "E4", "D4", "C4", "E4", "G4", "F4", "E4"], # a resposta da canção, em Dó maior
			"cello",
			3,
			0, # Joystick
			45.0,
			"cello_drone",
			"No meio do saguão, siga o violoncelo distante.",
			0.0, 1.2, 0.0, 0.0,
			true, false, false,
			"Canção da Infância",
			"Tema original",
			[],
			true,
			130.0,
			[1, 1, 0.5, 0.5, 1, 1, 0.5, 0.5, 1, 2, 1, 1, 1, 2]
		),

		# 3.3 A Porta do Vagão (fim da campanha)
		_make(
			"ch3_porta_vagao",
			3, 3,
			"", "", "", # título e bilhetes: Roteiro.gd
			"teatro_palco",
			["Fs4", "A4", "G4", "Fs4", "E4", "E4", "D4", "E4", "G4", "Fs4", "E4", "Fs4", "A4", "G4", "Fs4", "E4", "D4"], # a canção inteira, em Ré maior
			"cello",
			3,
			0, # Joystick
			55.0,
			"cello_drone",
			"Siga a melodia de Helena até a porta do vagão.",
			0.0, 1.2, 0.0, 0.0,
			true, false, false,
			"Canção da Infância",
			"Tema original",
			[],
			true,
			136.0,
			[1, 1, 0.5, 0.5, 1, 1, 2, 1, 1, 0.5, 0.5, 1, 1, 0.5, 0.5, 1, 3]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 1 (PRIMEIROS PASSOS) ---
		# S1.1 Tema: Brilha, Brilha Estrelinha (Twinkle, Twinkle, Little Star)
		_make(
			"arcade_suzuki_1_1",
			101, 1,
			"A Janela e as Estrelas da Noite",
			"A noite cai serena sobre a casa e as primeiras estrelas começam a brilhar no céu limpo. Do outro lado da sala, a caixinha de música antiga começa a tocar suavemente perto da janela.",
			"O mecanismo de corda da caixinha repousou com um acorde doce. A melodia das estrelas embala o silêncio da casa.",
			"arcade_s1_twinkle",
			["A4", "A4", "E4", "E4", "Fs4", "Fs4", "E4", "D4", "D4", "Cs4", "Cs4", "B4", "B4", "A4"],
			"violin",
			0,
			0,
			25.0,
			"music_box",
			"Siga o tilintar cristalino da caixinha de música sobre a cômoda.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Tema: Brilha, Brilha Estrelinha (Twinkle, Twinkle, Little Star)",
			"Shinichi Suzuki / Folclore Tradicional",
			[],
			false,
			100.0,
			[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.2 Remando Suavemente (Lightly Row / Hänschen klein)
		_make(
			"arcade_suzuki_1_2",
			101, 2,
			"O Barquinho no Riacho",
			"O riacho corre manso no jardim dos fundos e o som rítmico do regador gotejando marca o compasso da tarde. Caminho até a varanda sentindo a brisa suave.",
			"Alcancei o parapeito de madeira da varanda. O murmúrio da água traz uma calma profunda.",
			"arcade_s1_remo",
			["E4", "Cs4", "Cs4", "D4", "B4", "B4", "A4", "B4", "Cs4", "D4", "E4", "E4", "E4"],
			"violin",
			0,
			0,
			25.0,
			"watering_can",
			"Siga o gotejar ritmado da água no canto da varanda.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Remando Suavemente (Lightly Row / Hänschen klein)",
			"Folclore Tradicional Alemão",
			[],
			false,
			104.0,
			[1.0, 1.0, 2.0, 1.0, 1.0, 2.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0],
			[0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.3 Canção do Vento (Song of the Wind)
		_make(
			"arcade_suzuki_1_3",
			101, 3,
			"A Janela Batendo no Vento",
			"O vento da tarde começou a soprar forte e a janela da sala está batendo sem parar. Preciso atravessar o tapete até a parede leste e girar a tranca antes que a chuva comece.",
			"A tranca girou com um estalo firme. A chuva lá fora agora é só um sussurro gostoso contra o vidro.",
			"arcade_s1_vento",
			["A4", "B4", "Cs4", "D4", "E4", "E4", "E4", "E4", "Fs4", "D4", "A4", "Fs4", "E4"],
			"violin",
			0,
			0,
			25.0,
			"window_wind",
			"Siga o som da veneziana batendo com o vento.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Canção do Vento (Song of the Wind)",
			"Folclore Tradicional / Shinichi Suzuki",
			[],
			false,
			104.0,
			[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.4 Vá Dizer à Tia Rhody (Go Tell Aunt Rhody)
		_make(
			"arcade_suzuki_1_4",
			101, 4,
			"O Recado da Tia Rhody",
			"Tia Rhody pediu para guardar as chaves do celeiro no aparador de mogno. Entre o tapete felpudo e as cadeiras de palha, ouço o tilintar dos aros de latão.",
			"As chaves repousaram sobre a bandeja polida. A tarefa está cumprida com zelo.",
			"arcade_s1_rhody",
			["Cs4", "Cs4", "B4", "A4", "A4", "B4", "B4", "Cs4", "B4", "A4", "E4", "E4", "D4", "Cs4", "Cs4", "B4", "A4", "B4", "Cs4", "A4"],
			"violin",
			0,
			0,
			25.0,
			"keys_jingle",
			"Siga o tilintar leve do molho de chaves de latão.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Vá Dizer à Tia Rhody (Go Tell Aunt Rhody)",
			"Folclore Americano / J.-J. Rousseau",
			[],
			false,
			96.0,
			[1.0, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 1.0, 1.0, 0.5, 0.5, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.5 Ó Vinde Meninos (O Come, Little Children)
		_make(
			"arcade_suzuki_1_5",
			101, 5,
			"O Convite das Crianças",
			"Risos de crianças ecoam no jardim vizinho. O relógio cuco da parede esteve marcando as horas com sua batida grave e compassada.",
			"Cheguei sob o relógio antigo. O pêndulo segue oscilando em perfeita harmonia.",
			"arcade_s1_criancas",
			["E4", "Cs4", "E4", "E4", "Cs4", "E4", "D4", "B4", "B4", "Cs4", "E4"],
			"violin",
			0,
			0,
			25.0,
			"clock",
			"Siga as batidas regulares do relógio cuco de parede.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Ó Vinde Meninos (O Come, Little Children)",
			"J. A. P. Schulz (1794) / C. von Schmid",
			[],
			false,
			108.0,
			[1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 1.0]
		),

		# S1.6 Canção de Maio (May Song / Alle Vögel)
		_make(
			"arcade_suzuki_1_6",
			101, 6,
			"A Canção de Maio e as Flores",
			"Na primavera, o aroma das madressilvas invade o atelier. Piu-Piu cantarola alegremente na gaiola aberta perto do vaso de flores.",
			"O canário deu um trinado festivo e pousou manso no meu ombro. A primavera floresce na sala.",
			"arcade_s1_maio",
			["A4", "Cs4", "E4", "A4", "Fs4", "A4", "Fs4", "E4", "D4", "E4", "Cs4", "A4", "B4", "A4"],
			"violin",
			1,
			0,
			25.0,
			"watering_can",
			"Siga o aroma de terra e o cantar do canário no vaso florido.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Canção de Maio (May Song / Alle Vögel)",
			"Folclore Tradicional Alemão",
			[{"type": "canary", "grid": Vector2i(5, 4), "name": "Piu-Piu"}],
			false,
			104.0,
			[1.5, 0.5, 1.0, 1.0, 1.0, 0.5, 0.5, 2.0, 1.5, 0.5, 1.0, 1.0, 2.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.7 Há Muito, Muito Tempo (Long, Long Ago)
		_make(
			"arcade_suzuki_1_7",
			101, 7,
			"O Baú das Lembranças",
			"No sótão da casa, o cheiro de cedro e alfazema me guia até o velho baú de viagens. Cada tábua do assoalho guarda uma história antiga.",
			"Levantei a tampa de madeira aromática. Entre partituras antigas e veludo azul, o passado volta em melodia.",
			"arcade_s1_lembrancas",
			["A4", "A4", "B4", "Cs4", "Cs4", "D4", "E4", "Fs4", "E4", "Cs4", "E4", "D4", "Cs4", "B4", "D4", "Cs4", "B4", "A4"],
			"violin",
			1,
			0,
			25.0,
			"music_box",
			"Siga a suave caixinha musical entre os baús de madeira.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Há Muito, Muito Tempo (Long, Long Ago)",
			"Thomas Haynes Bayly (1833)",
			[],
			false,
			92.0,
			[1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 2.0, 1.0, 0.5, 0.5, 2.0, 1.0, 0.5, 0.5, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.8 Allegro
		_make(
			"arcade_suzuki_1_8",
			101, 8,
			"O Passo Rápido pela Sala",
			"Passos firmes e dedos ágeis. O tique-taque apressado do relógio de pulso sobre a estante dita o ritmo alegre da caminhada.",
			"Toquei no tampo de carvalho da estante. O passo seguro venceu todas as curvas da sala.",
			"arcade_s1_allegro",
			["A4", "A4", "E4", "E4", "Fs4", "Gs4", "A4", "Fs4", "E4", "E4", "D4", "D4", "Cs4", "Cs4", "B4", "A4", "B4", "Cs4", "A4"],
			"violin",
			1,
			0,
			25.0,
			"wrist_watch",
			"Siga o tique-taque vivo do relógio sobre a estante.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Allegro",
			"Shinichi Suzuki",
			[],
			false,
			116.0,
			[1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.9 Movimento Perpétuo em Lá Maior (Perpetual Motion)
		_make(
			"arcade_suzuki_1_9",
			101, 9,
			"O Relógio de Movimento Perpétuo",
			"As engrenagens de latão do relógio monumental nunca param de girar. Um fluxo ininterrupto de semicolcheias vivas ecoa pelo corredor de pedra.",
			"Minhas mãos sentiram o pêndulo pesado balançando em sincronia perfeita. O movimento contínuo da música pulsa no ar.",
			"arcade_s1_perpetuo",
			["A4", "B4", "Cs4", "Cs4", "B4", "Cs4", "D4", "D4", "Cs4", "D4", "E4", "Cs4", "D4", "B4", "E4"],
			"violin",
			1,
			0,
			25.0,
			"clock",
			"Siga a cadência ininterrupta do carrilhão mecânico.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Movimento Perpétuo em Lá Maior (Perpetual Motion)",
			"Shinichi Suzuki",
			[],
			false,
			116.0,
			[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.10 Allegretto
		_make(
			"arcade_suzuki_1_10",
			101, 10,
			"A Dança Ligeira no Corredor",
			"Um ritmo saltitante e alegre que pede arco leve. Pelo corredor amplo, o aroma de chá recém-preparado atrai meus passos até a cristaleira.",
			"A porcelana tilintou suave quando cheguei à mesa. A dança ligeira completou seu desenho.",
			"arcade_s1_allegretto",
			["D4", "E4", "Fs4", "Fs4", "A4", "G4", "G4", "B4", "A4", "A4", "G4"],
			"violin",
			1,
			0,
			25.0,
			"tea_cup",
			"Siga o aroma acolhedor da xícara de chá fumegante.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Allegretto",
			"Shinichi Suzuki",
			[],
			false,
			108.0,
			[0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5, 0.5],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.11 Andantino
		_make(
			"arcade_suzuki_1_11",
			101, 11,
			"O Entardecer Calmo",
			"O sol dourado se põe suavemente na janela oeste. Uma melodia serena e pensativa me guia contornando a poltrona de veludo.",
			"Apoiei a mão no veludo quente da poltrona. A tarde se despede com elegância e repouso.",
			"arcade_s1_andantino",
			["Fs4", "G4", "A4", "G4", "Fs4", "E4", "Fs4", "E4", "D4", "E4"],
			"violin",
			1,
			0,
			25.0,
			"window_wind",
			"Siga a brisa tranquila do entardecer que entra pela veneziana.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Andantino",
			"Shinichi Suzuki",
			[],
			false,
			96.0,
			[0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 0.5, 0.5, 1.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.12 Estudo (Etude)
		_make(
			"arcade_suzuki_1_12",
			101, 12,
			"O Estudo da Destreza",
			"Na bancada da lutheria, as ferramentas de precisão esperam alinhadas. O dedo guia mantém o arco firme sobre as cordas em colcheias ágeis.",
			"Encontrei as goivas de corte e a lixa fina sobre a bancada. A destreza dos dedos traz firmeza a cada gesto.",
			"arcade_s1_etude",
			["B4", "D4", "G4", "A4", "B4", "D4", "G4", "A4", "B4", "D4", "C4", "B4", "A4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"wrist_watch",
			"Siga o tique-taque exato do cronômetro de lutheria na bancada.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Estudo (Etude)",
			"Shinichi Suzuki",
			[],
			false,
			112.0,
			[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.13 Minueto nº 1 (BWV Anh. 114)
		_make(
			"arcade_suzuki_1_13",
			101, 13,
			"O Pão da Tarde e a Louça de Domingo",
			"O aroma de bolo de fubá acabou de sair do forno. Agora é hora de encontrar o açucareiro na bancada alta para adoçar o café das visitas.",
			"A xícara tilinta em harmonia com a colher de prata. Café quente servido com carinho.",
			"arcade_s1_louca",
			["D4", "D4", "D4", "B4", "A4", "B4", "G4", "A4", "D4", "C4", "B4", "A4"],
			"violin",
			2,
			0,
			25.0,
			"tea_cup",
			"Siga o tilintar suave da colher de prata na xícara de porcelana.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Minueto nº 1 (BWV Anh. 114)",
			"J.S. Bach / Christian Petzold (1725)",
			[],
			false,
			112.0,
			[1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 2.0, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.14 Minueto nº 2 (BWV Anh. 116)
		_make(
			"arcade_suzuki_1_14",
			101, 14,
			"O Brilho dos Candelabros",
			"Na sala de visitas iluminada por velas, o arpejo nobre do minueto conduz passos medidos entre as tapeçarias e o aparador de mogno.",
			"O castiçal de bronze emite seu calor suave. O minueto barroco encerrou seu baile cortesão.",
			"arcade_s1_minueto2",
			["G4", "B4", "D4", "G4", "A4", "Fs4", "G4", "G4", "G4", "G4", "B4", "D4", "G4"],
			"violin",
			2,
			0,
			25.0,
			"keys_jingle",
			"Siga o tilintar dos pingentes de cristal do candelabro.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Minueto nº 2 (BWV Anh. 116)",
			"J.S. Bach (1725)",
			[],
			false,
			116.0,
			[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.15 Minueto nº 3 (BWV Anh. 115)
		_make(
			"arcade_suzuki_1_15",
			101, 15,
			"A Harmonia das Três Vozes",
			"As frases líricas do terceiro minueto entrelaçam-se como conversas amigáveis na biblioteca. Desvio das estantes altas até a mesa de estudo.",
			"Cheguei à mesa de mogno sob o som reverente do minueto. Três vozes unidas num único sentimento.",
			"arcade_s1_minueto3",
			["D4", "G4", "A4", "B4", "C4", "D4", "G4", "G4", "E4", "C4", "D4", "E4", "Fs4", "G4", "G4"],
			"violin",
			2,
			0,
			25.0,
			"music_box",
			"Siga a harmonia suave da caixinha de música na escrivaninha.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Minueto nº 3 (BWV Anh. 115)",
			"J.S. Bach (1725)",
			[],
			false,
			112.0,
			[1.0, 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 0.5, 0.5, 1.0, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.16 O Fazendeiro Alegre (The Happy Farmer)
		_make(
			"arcade_suzuki_1_16",
			101, 16,
			"A Samambaia da Sala",
			"A samambaia chorona no canto da sala sente quando o ar fica seco. Com o regador de latão em mãos, sigo o aroma de terra úmida até o vaso suspenso.",
			"As gotas caem frescas sobre a folhagem verde. O ar da sala fica mais leve e perfumado.",
			"arcade_s1_planta",
			["D4", "G4", "B4", "D4", "G4", "C4", "E4", "G4", "E4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"watering_can",
			"Siga o gotejar do regador de bico fino perto da planta.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"O Fazendeiro Alegre (The Happy Farmer)",
			"Robert Schumann (1848)",
			[{"type": "canary", "grid": Vector2i(5, 3), "name": "Piu-Piu"}],
			false,
			104.0,
			[0.5, 1.5, 0.5, 1.5, 0.5, 0.5, 0.5, 0.5, 0.5, 1.5],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S1.17 Gavotte
		_make(
			"arcade_suzuki_1_17",
			101, 17,
			"Cadê os Meus Óculos?",
			"Tenho certeza de que deixei meus óculos de leitura em cima da escrivaninha. Sem eles, as partituras viram névoa. Sigo o estalo ritmado da gaveta até alcançar o veludo do estojo.",
			"Encontrei! O aro de metal frio se encaixa no rosto. As linhas da pauta voltam a ter contornos nítidos.",
			"arcade_s1_oculos",
			["D4", "E4", "D4", "B4", "C4", "D4", "C4", "A4", "G4", "G4", "G4"],
			"violin",
			2,
			0,
			25.0,
			"wrist_watch",
			"Siga o tique-taque suave do relógio de pulso junto ao estojo.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Gavotte",
			"François-Joseph Gossec (1786)",
			[{"type": "cat", "grid": Vector2i(6, 4), "name": "Mimi"}],
			false,
			108.0,
			[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 2 (A CASA EM MOVIMENTO) ---
		# S2.1 Coro dos Caçadores (Weber): A Fuga do Gato Mimi (D E F# G | F# E D)
		_make(
			"arcade_suzuki_2_1",
			102, 1,
			"A Fuga do Gato Mimi",
			"Mimi pegou meu novelo de linha favorito e saiu correndo pela sala de estar. O sininho na coleira dele me diz exatamente por onde ele passou: embaixo do sofá e atrás da estante!",
			"Peguei o novelo de volta e ainda ganhei um carinho ronronado nos tornozelos.",
			"arcade_s2_gato",
			["D4", "E4", "Fs4", "G4", "Fs4", "E4", "D4"],
			"violin",
			1,
			0,
			25.0,
			"cat_bell",
			"Siga o tilintar do sininho na coleira travessa do Mimi.",
			0.0, 0.85, 0.1, 0.1,
			true, true, true,
			"Coro dos Caçadores (Der Freischütz)",
			"Carl Maria von Weber (1821)",
			[{"type": "cat", "grid": Vector2i(6, 4), "name": "Mimi"}],
			false,
			116.0,
			[0.5, 0.5, 1.0, 0.5, 0.5, 0.5, 1.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S2.2 Valsa Op. 39 nº 15 (Brahms): A Valsa da Vassoura (D D E | F# G E D)
		_make(
			"arcade_suzuki_2_2",
			102, 2,
			"A Valsa da Vassoura",
			"Varrer o chão no escuro é como dançar: um passo para frente, dois balanços de vassoura. O som da palha recolhendo as folhas secas me diz onde o piso já está limpo.",
			"O chão ficou brilhante e limpo, sem uma única folha para trás. Um passo de valsa perfeito.",
			"arcade_s2_valsa",
			["D4", "D4", "E4", "Fs4", "G4", "E4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"broom_sweep",
			"Siga o roçar cadenciado das cerdas da vassoura de palha.",
			0.0, 0.9, 0.2, 0.25,
			true, true, true,
			"Valsa Op. 39 nº 15",
			"Johannes Brahms (1865)",
			[],
			false,
			120.0,
			[1.0, 2.0, 1.0, 2.0, 1.0, 1.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S2.3 Minueto em Sol Maior (Beethoven): O Molho de Chaves Antigo (D D E | F# E C# D)
		_make(
			"arcade_suzuki_2_3",
			102, 3,
			"O Molho de Chaves Antigo",
			"Três chaves de dentes grandes e uma redondinha do guarda-comida. Preciso chegar até o aparador da entrada para pegar o chaveiro antes que o entregador chegue.",
			"O chaveiro de latão tilintou na minha mão. A porta está pronta para ser aberta.",
			"arcade_s2_chaves",
			["D4", "D4", "E4", "Fs4", "E4", "Cs4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"keys_jingle",
			"Siga o tinir metálico das chaves pesadas penduradas no aparador.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Minueto em Sol Maior",
			"Ludwig van Beethoven (1796)",
			[{"type": "dog", "grid": Vector2i(7, 3), "name": "Thor"}],
			false,
			108.0,
			[1.0, 1.0, 1.0, 0.5, 0.5, 1.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# S2.4 Gavotte (Lully): O Pêndulo da Meia-Noite (D D E | F# G E D)
		_make(
			"arcade_suzuki_2_4",
			102, 4,
			"O Pêndulo da Meia-Noite",
			"O tique-taque ritmado do relógio de parede no corredor marca a cadência da casa que adormece. Sigo o compasso das badaladas leves para conferir os trincos antes de deitar.",
			"O pêndulo de latão oscila calmo à minha frente. A casa inteira respira no mesmo compasso sereno.",
			"arcade_s2_pendulo",
			["D4", "D4", "E4", "Fs4", "G4", "E4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"clock",
			"Siga o tique-taque constante e metálico do grande relógio de pêndulo.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Gavotte",
			"Jean-Baptiste Lully (1632–1687)",
			[{"type": "cat", "grid": Vector2i(5, 6), "name": "Mimi"}],
			false,
			108.0,
			[1.0, 1.0, 2.0, 1.0, 1.0, 1.0, 2.0],
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 3 (DESTREZA E ENCONTROS) ---
		# S3.1 Humoresque (Dvořák): A Bicicleta do Carteiro
		_make(
			"arcade_suzuki_3_1",
			103, 1,
			"A Bicicleta do Carteiro",
			"A campainha dupla da bicicleta anuncia uma carta com selo distante. O carteiro tem pressa, então conto os passos na calçada de paralelepípedos até a caixa de correio.",
			"A carta de papel encorpado está segura na minha mão. O cheiro de maresia e tinta fresca me lembra velhos amigos.",
			"arcade_s3_carteiro",
			["D4", "D4", "Ds4", "Cs4", "D4", "D4", "Cs4"],
			"violin",
			2,
			0,
			25.0,
			"bike_bell",
			"Siga o trim-trim alegre da campainha da bicicleta encostada no portão.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Humoresque (Op. 101 nº 7)",
			"Antonín Dvořák (1894)",
			[
				{"type": "postman", "grid": Vector2i(6, 3), "name": "Tiago o Carteiro"},
				{"type": "pigeon", "grid": Vector2i(4, 5), "name": "Pipo"}
			]
		),

		# S3.2 Bourrée (Bach): O Chá na Cozinha Tarde da Noite
		_make(
			"arcade_suzuki_3_2",
			103, 2,
			"O Chá na Cozinha Tarde da Noite",
			"Duas da manhã e o sono não vem. Caminho descalço pela cozinha fria até a bancada do bule, sentindo a mudança de temperatura nos azulejos.",
			"A caneca esmaltada aquece minhas mãos. O aroma de camomila e mel traz a calma de que a noite precisava.",
			"arcade_s3_cha",
			["D4", "Cs4", "D4", "Ds4", "D4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"tea_cup",
			"Siga o vapor quente e o tilintar da colher de chá na caneca esmaltada.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Bourrée (Suíte para Cello nº 3)",
			"J. S. Bach (1720)",
			[{"type": "cat", "grid": Vector2i(5, 5), "name": "Mimi"}]
		),

		# S3.3 Gavotte em Sol Menor (Bach): O Aroma do Café Moído
		_make(
			"arcade_suzuki_3_3",
			103, 3,
			"O Aroma do Café Moído",
			"Na despensa de madeira, o velho moedor manual guarda os grãos torrados da manhã. Pelo ranger ritmado da manivela de ferro e o aroma tostado, encontro o caminho até a bancada rústica.",
			"O pó fino de café perfuma o ar da cozinha. A madeira áspera do balcão me dá as boas-vindas ao novo dia.",
			"arcade_s3_moedor",
			["D4", "D4", "Ds4", "D4", "Cs4", "D4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"coffee_grinder",
			"Siga o ranger cadenciado e seco da manivela do moedor de café na bancada.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Gavotte em Sol Menor",
			"J. S. Bach (1685–1750)",
			[{"type": "canary", "grid": Vector2i(4, 4), "name": "Pitoquinho"}]
		),

		# S3.4 Canção Triste (Tchaikovsky): O Apito da Chaleira
		_make(
			"arcade_suzuki_3_4",
			103, 4,
			"O Apito da Chaleira",
			"A água ferveu sobre o fogão de lenha. O apito fino e constante da chaleira corta a penumbra da cozinha com um calor amigo.",
			"Retirei a chaleira da chama com a luva acolchoada. O chiado cessa devagar, deixando apenas a fumaça acolhedora.",
			"arcade_s3_chaleira",
			["D4", "Cs4", "D4", "Ds4", "D4", "Cs4", "D4"],
			"violin",
			2,
			0,
			25.0,
			"kettle_whistle",
			"Siga o apito contínuo e aveludado do vapor subindo da chaleira.",
			0.0, 0.95, 0.25, 0.35,
			true, true, true,
			"Canção Triste Op. 40 nº 2",
			"P. I. Tchaikovsky (1840–1893)",
			[{"type": "cat", "grid": Vector2i(4, 7), "name": "Mimi"}]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 4 (O CONCERTO E A MEMÓRIA) ---
		# S4.1 Concerto em Lá Menor (Vivaldi): O Vento Espalhou as Partituras
		_make(
			"arcade_suzuki_4_1",
			104, 1,
			"O Vento Espalhou as Partituras",
			"A rajada de vento abriu a porta da varanda e espalhou todas as folhas da minha sonata no chão! Preciso recolher cada página seguindo o sussurro do papel.",
			"Todas as folhas recolhidas e arrumadas em ordem sobre o piano. Nenhuma nota se perdeu na ventania.",
			"arcade_s4_vento",
			["D4", "Ds4", "D4", "Cs4", "D4", "D4", "Cs4"],
			"violin",
			2,
			0,
			30.0,
			"paper_rustle",
			"Siga o farfalhar suave das folhas de partitura deslizando pelo assoalho.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Concerto em Lá Menor: Allegro",
			"Antonio Vivaldi (1711)",
			[{"type": "canary", "grid": Vector2i(3, 4), "name": "Pitoquinho"}]
		),

		# S4.2 Concerto para Dois Violinos (Bach): O Concerto para Dois Amigos
		_make(
			"arcade_suzuki_4_2",
			104, 2,
			"O Concerto para Dois Amigos",
			"Meu velho parceiro de orquestra afinou o violino no outro canto da sala. Quando ele ataca a primeira frase, meu arco responde quase por instinto na mesma pulsação.",
			"O acorde final ressoa em perfeita harmonia. Dois instrumentos, um único coração afinado pelo tempo.",
			"arcade_s4_duo",
			["D4", "D4", "D4", "Ds4", "D4", "D4", "Ds4"],
			"violin",
			2,
			0,
			30.0,
			"cello_drone",
			"Siga a harmonia contínua do violino afinando no centro do salão.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Concerto para Dois Violinos em Ré Menor",
			"J. S. Bach (1730)",
			[{"type": "cat", "grid": Vector2i(6, 4), "name": "Mimi"}]
		),

		# S4.3 Concerto em Sol Maior (Telemann): O Pátio das Sebes e Laranjeiras
		_make(
			"arcade_suzuki_4_3",
			104, 3,
			"O Pátio das Sebes e Laranjeiras",
			"O vento da tarde agita as folhas das laranjeiras no jardim interno. Sigo o tilintar dos pequenos sinos de latão pendurados na pérgola enquanto desvio dos vasos de cerâmica.",
			"O perfume cítrico das folhas machucadas pelo vento me envolve. O jardim se desenha como uma partitura aberta.",
			"arcade_s4_patio",
			["D4", "D4", "Ds4", "D4", "D4", "Cs4", "D4"],
			"violin",
			2,
			0,
			30.0,
			"wind_chimes",
			"Siga o retinir cristalino e aleatório dos sinos de vento na pérgola.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Concerto em Sol Maior: Allegro",
			"Georg Philipp Telemann (1681–1767)",
			[{"type": "dog", "grid": Vector2i(5, 7), "name": "Thor"}]
		),

		# S4.4 Movimento Perpétuo (Bohm): O Tear da Tecelã
		_make(
			"arcade_suzuki_4_4",
			104, 4,
			"O Tear da Tecelã",
			"O vaivém perpétuo da lançadeira no tear de madeira dita uma cadência hipnótica. Passo a passo, o som de linha esticada e batida de pente me guia pelo ateliê de tecidos.",
			"Toquei a trama macia do linho recém-tecido no tear. O ritmo incessante descansou sob minhas mãos.",
			"arcade_s4_tear",
			["D4", "Ds4", "D4", "D4", "Cs4", "D4", "Ds4"],
			"violin",
			2,
			0,
			30.0,
			"loom_shuttle",
			"Siga o estalo ritmado da lançadeira de madeira cruzando a urdidura do tear.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Movimento Perpétuo (Perpetual Motion)",
			"Carl Bohm (1844–1920)",
			[{"type": "canary", "grid": Vector2i(6, 6), "name": "Pitoquinho"}]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 5 (DANÇAS E ROMARIAS) ---
		# S5.1 Dança Campestre (Weber): A Barraca de Flores da Feira
		_make(
			"arcade_suzuki_5_1",
			105, 1,
			"A Barraca de Flores da Feira",
			"O sábado de feira é uma festa de aromas. Sigo o perfume de eucalipto e terra molhada até a barraca de flores para escolher um ramo de margaridas.",
			"O ramo de flores frescas repousa em meus braços. As folhas úmidas tocam meu rosto como uma brisa suave.",
			"arcade_s5_flores",
			["D4", "Cs4", "D4", "D4", "Ds4", "D4", "Cs4"],
			"violin",
			2,
			0,
			30.0,
			"fountain_birds",
			"Siga o borrifador de água e o cantar dos passarinhos perto das flores.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Dança Campestre (Country Dance)",
			"Carl Maria von Weber",
			[{"type": "pigeon", "grid": Vector2i(4, 4), "name": "Pipo"}, {"type": "dog", "grid": Vector2i(6, 6), "name": "Thor"}]
		),

		# S5.2 Dança Alemã (Dittersdorf): O Fole da Sanfona na Taberna
		_make(
			"arcade_suzuki_5_2",
			105, 2,
			"O Fole da Sanfona na Taberna",
			"Perto da pracinha, os acordes alegres de um acordeão ecoam pela porta aberta da estalagem. O ar cheira a madeira encerada e pão fresco.",
			"O acorde final da dança foi celebrado com risos e palmas. A música de rua é a melhor bússola do viajante.",
			"arcade_s5_sanfona",
			["D4", "D4", "Cs4", "D4", "Ds4", "D4", "Cs4"],
			"violin",
			2,
			0,
			30.0,
			"accordion_drone",
			"Siga a respiração viva do fole e o acorde estridente do acordeão.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Dança Alemã (German Dance)",
			"Carl Ditters von Dittersdorf (1739–1799)",
			[{"type": "dog", "grid": Vector2i(6, 6), "name": "Thor"}]
		),

		# S5.3 Gavotte en Rondeau (Bach): O Baile das Castanholas
		_make(
			"arcade_suzuki_5_3",
			105, 3,
			"O Baile das Castanholas",
			"O compasso vivo de uma gavotte salta entre as arcadas do pátio de paralelepípedos. O estalar seco de castanholas de madeira me chama ao centro do círculo de dança.",
			"O último estalido ecoou sob as vigas de carvalho. Meus pés encontraram o centro exato da festa.",
			"arcade_s5_castanholas",
			["D4", "Ds4", "D4", "Cs4", "D4", "D4", "Cs4"],
			"violin",
			2,
			0,
			30.0,
			"castanets_click",
			"Siga o estalar brilhante e rápido das castanholas de jacarandá.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Gavotte en Rondeau (Partita nº 3)",
			"J. S. Bach (1685–1750)",
			[{"type": "pigeon", "grid": Vector2i(5, 6), "name": "Pipo"}]
		),

		# S5.4 Giga em Ré Maior (Bach): O Ancoradouro dos Veleiros
		_make(
			"arcade_suzuki_5_4",
			105, 4,
			"O Ancoradouro dos Veleiros",
			"O sino de bronze do píer avisa quando a balsa atraca. As tábuas de pinho estalam sob os passos enquanto o marulho bate calmo contra os mourões de amarra.",
			"O cabo de amarração foi laçado no cabeço de ferro. O vento salgado sopra com a promessa de novas travessias.",
			"arcade_s5_ancoradouro",
			["D4", "D4", "Ds4", "D4", "Cs4", "D4", "D4"],
			"violin",
			2,
			0,
			30.0,
			"dock_bell",
			"Siga as batidas solenes do sino de bronze e o rumor da maré contra o cais.",
			0.0, 0.95, 0.30, 0.40,
			true, true, true,
			"Giga da Suíte em Ré Maior",
			"J. S. Bach (1723)",
			[{"type": "canary", "grid": Vector2i(5, 4), "name": "Pitoquinho"}]
		),

		# --- MODO ARCADE: CADERNO SUZUKI VOLUME 6 (ECOS E CATEDRAIS) ---
		# S6.1 La Folia (Corelli): O Eco na Igreja Matriz
		_make(
			"arcade_suzuki_6_1",
			106, 1,
			"O Eco na Igreja Matriz",
			"A nave da igreja tem uma acústica sagrada. Cada estalo da bengala ressoa nas abóbadas de pedra, desenhando o tamanho do salão nos meus ouvidos.",
			"Cheguei ao altar de pedra sob o eco solene da abóbada. A arquitetura inteira vive dentro da minha escuta.",
			"arcade_s6_igreja",
			["D4", "D4", "Cs4", "D4", "Ds4", "D4"],
			"violin",
			3,
			0,
			35.0,
			"church_bell",
			"Siga a ressonância profunda do sino e o eco na pedra fria.",
			0.0, 0.95, 0.35, 0.50,
			true, true, true,
			"La Folia",
			"Arcangelo Corelli (1700)",
			[{"type": "pigeon", "grid": Vector2i(5, 5), "name": "Pipo"}]
		),

		# S6.2 Sonata em Sol Menor (Eccles): O Som dos Tubos de Órgão
		_make(
			"arcade_suzuki_6_2",
			106, 2,
			"O Som dos Tubos de Órgão",
			"O organista aquece os foles na galeria superior. As notas graves dos tubos de chumbo fazem o piso de mármore vibrar diretamente na sola dos meus sapatos.",
			"O pedal grave do órgão sustentou o silêncio que se seguiu. A igreja inteira vibrou como uma imensa caixa acústica.",
			"arcade_s6_orgao",
			["D4", "Cs4", "D4", "D4", "Ds4", "D4", "Cs4"],
			"violin",
			3,
			0,
			35.0,
			"organ_pipe",
			"Siga a vibração telúrica e grave dos tubos do órgão de foles.",
			0.0, 0.95, 0.35, 0.50,
			true, true, true,
			"Sonata em Sol Menor: Grave",
			"Henry Eccles (1670–1742)",
			[{"type": "pigeon", "grid": Vector2i(5, 6), "name": "Pipo"}]
		),

		# S6.3 Tambourin (Rameau): O Ritmo do Tamborim da Festa
		_make(
			"arcade_suzuki_6_3",
			106, 3,
			"O Ritmo do Tamborim da Festa",
			"O som saltitante do tamborim com guizos conduz os dançarinos pelo claustro do mosteiro. O eco alegre salta de arco em arco sobre as lajes seculares.",
			"O rufar dos guizos pousou suave. A alegria antiga da melodia ficou gravada em cada laje.",
			"arcade_s6_tamborim",
			["D4", "D4", "Ds4", "D4", "Cs4", "D4", "D4"],
			"violin",
			3,
			0,
			35.0,
			"tambourine_shake",
			"Siga o chacoalhar vivo dos guizos de latão do tamborim.",
			0.0, 0.95, 0.35, 0.50,
			true, true, true,
			"Tambourin",
			"Jean-Philippe Rameau (1683–1764)",
			[{"type": "cat", "grid": Vector2i(4, 4), "name": "Mimi"}]
		),

		# S6.4 Chaconne em Sol Menor (Vitali): A Chaconne da Catedral Secular
		_make(
			"arcade_suzuki_6_4",
			106, 4,
			"A Chaconne da Catedral Secular",
			"No ápice da catedral, a acústica transforma cada fricção da corda num monumento invisível. Sigo a reverberação de dez segundos pelas colunas majestosas até o coro alto.",
			"O último acorde da Chaconne ressoou pelo infinito da nave de pedra. Ver com os ouvidos é a suprema afinidade com o mundo.",
			"arcade_s6_catedral",
			["D4", "Ds4", "D4", "Cs4", "D4", "D4", "Cs4"],
			"violin",
			3,
			0,
			35.0,
			"cathedral_echo",
			"Siga o eco imponente e a longa reverberação ressoando pelo topo da abóbada.",
			0.0, 0.95, 0.35, 0.50,
			true, true, true,
			"Chaconne em Sol Menor",
			"Tomaso Antonio Vitali (1663–1745)",
			[{"type": "canary", "grid": Vector2i(4, 4), "name": "Pitoquinho"}, {"type": "pigeon", "grid": Vector2i(6, 6), "name": "Pipo"}]
		),
	]

func _nova_historia() -> Array:
	var out: Array = []
	for cena: Dictionary in NovaHistoria.CENAS:
		var notas := NovaHistoria.notas(cena)
		var lvl = _make(cena["id"], NovaHistoria.CAPITULO, out.size() + 1, cena["titulo"],
				cena["abertura"], cena["fechamento"], NovaHistoria.map_id(cena),
				notas.map(func(n): return n["nota"]))
		for n: Dictionary in notas:
			lvl.note_octaves.append(n["oitava"])
			lvl.note_durations.append(n["batidas"])
		lvl.bpm = cena["bpm"]
		lvl.song_title = cena["musica"]
		lvl.composer = "BlindTuner"
		lvl.dialogue_before = cena.get("antes", []).duplicate(true)
		# O chamado mostra só a cor; nome e Hz não aparecem.
		lvl.default_cue_level = 2
		lvl.remove_control_colors = not cena.get("cores", false)
		out.append(lvl)
	return out

func _make(
	p_id: String,
	p_chapter: int,
	p_level_num: int,
	p_title: String,
	p_intro: String,
	p_outro: String,
	p_map_id: String,
	p_notes: Array,
	p_instrument: String = "piano",
	p_cue_lvl: int = 0,
	p_input_mode: int = 0,
	p_target_time: float = 30.0,
	p_beacon_sound_id: String = "",
	p_beacon_hint: String = "",
	p_vision_blur: float = 0.0,
	p_vision_vignette: float = 1.2,
	p_vision_darkness: float = 0.0,
	p_vision_desat: float = 0.0,
	p_show_floor: bool = true,
	p_show_visual_cues: bool = true,
	p_show_obstacle_outlines: bool = true,
	p_song_title: String = "",
	p_composer: String = "",
	p_mobs: Array = [],
	p_remove_control_colors: bool = false,
	p_bpm: float = 90.0,
	p_note_durations: Array = [],
	p_note_rests: Array = []
) -> Resource:
	var lvl = LevelDataScript.new()
	lvl.id = p_id
	lvl.chapter = p_chapter
	lvl.level_number = p_level_num
	lvl.title = p_title
	lvl.story_intro = p_intro
	lvl.story_outro = p_outro
	lvl.map_id = p_map_id
	var typed_notes: Array[String] = []
	for n in p_notes:
		typed_notes.append(str(n))
	lvl.notes = typed_notes
	lvl.bpm = p_bpm
	var typed_durs: Array[float] = []
	for d in p_note_durations:
		typed_durs.append(float(d))
	lvl.note_durations = typed_durs
	var typed_rests: Array[float] = []
	for r in p_note_rests:
		typed_rests.append(float(r))
	lvl.note_rests = typed_rests
	lvl.instrument = p_instrument
	lvl.default_cue_level = p_cue_lvl
	lvl.default_input_mode = p_input_mode
	lvl.target_time_sec = p_target_time
	lvl.max_trips_for_three_stars = 0
	lvl.beacon_sound_id = p_beacon_sound_id
	lvl.beacon_hint = p_beacon_hint
	lvl.vision_blur = p_vision_blur
	lvl.vision_vignette = p_vision_vignette
	lvl.vision_darkness = p_vision_darkness
	lvl.vision_desaturation = p_vision_desat
	lvl.show_floor = p_show_floor
	lvl.show_visual_cues = p_show_visual_cues
	lvl.show_obstacle_outlines = p_show_obstacle_outlines
	lvl.song_title = p_song_title
	lvl.composer = p_composer
	lvl.mobs_data = p_mobs
	lvl.remove_control_colors = p_remove_control_colors
	return lvl

func by_id(p_id: String) -> Resource:
	for lvl in ALL:
		if lvl.id == p_id:
			return lvl
	return null

func by_chapter(chapter_num: int) -> Array:
	var res: Array = []
	for lvl in ALL:
		if lvl.chapter == chapter_num:
			res.append(lvl)
	return res

func get_first_level() -> Resource:
	return ALL[0] if not ALL.is_empty() else null

func get_next_level(current_id: String) -> Resource:
	for i in range(ALL.size()):
		if ALL[i].id == current_id:
			if i + 1 < ALL.size():
				var curr_lvl = ALL[i]
				var next_lvl = ALL[i + 1]
				# O fim do Capítulo 3 (Campanha da História) encerra a narrativa principal
				if curr_lvl.chapter <= 3 and next_lvl.chapter > 3:
					return null
				# A história nova não emenda com os cadernos.
				if (curr_lvl.chapter == NovaHistoria.CAPITULO) != (next_lvl.chapter == NovaHistoria.CAPITULO):
					return null
				return next_lvl
			return null
	return null

func get_chapter_info(chapter_num: int) -> Dictionary:
	return CHAPTER_INFO.get(chapter_num, {
		"title": "Capítulo %d" % chapter_num,
		"subtitle": "",
		"description": "",
		"status": "unknown",
		"teasers": []
	})

