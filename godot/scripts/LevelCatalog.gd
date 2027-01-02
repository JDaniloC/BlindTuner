extends Node
## Autoload / Catálogo oficial de níveis do BlindTuner.
## Agrupa todos os níveis da campanha narrativa e didática.

const LevelDataScript := preload("res://scripts/LevelData.gd")
const Roteiro := preload("res://scripts/Roteiro.gd")
const NovaHistoria := preload("res://scripts/NovaHistoria.gd")
const Cadernos := preload("res://scripts/Cadernos.gd")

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
		"title": "História",
		"subtitle": "A primeira aula, anos depois, do outro lado.",
		"description": "A história: poucas notas, várias oitavas e controles sem cor.",
		"status": "available"
	},
	101: {
		"title": "Caderno 1: Primeiros Passos",
		"subtitle": "Pequenas canções para encontrar objetos queridos e arrumar a casa.",
		"description": "Estudos melódicos do primeiro caderno contextualizados na rotina do lar. Pistas auditivas de vento, relógios e regadores.",
		"status": "available"
	},
	102: {
		"title": "Caderno 2: A Casa em Movimento",
		"subtitle": "O ritmo da valsa e os passos ligeiros acompanhando nossos companheiros.",
		"description": "Estudos melódicos do segundo caderno com dinâmicas mais vivas, o gato brincalhão e o roçar cadenciado da vassoura.",
		"status": "available"
	},
	103: {
		"title": "Caderno 3: Destreza e Encontros",
		"subtitle": "A bicicleta do carteiro e o calor reconfortante do chá na cozinha.",
		"description": "Estudos melódicos do terceiro caderno. Ritmo sincopado gracioso e a calma do violoncelo em travessias cotidianas.",
		"status": "available"
	}
}

# Array[LevelData] omitido de propósito: GUT requer compatibilidade com preload sem class_name.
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

	] + _cadernos()

## Os volumes 1 a 3, uma fase por parte de cada música (Cadernos.gd).
func _cadernos() -> Array:
	var out: Array = []
	for f: Dictionary in Cadernos.fases():
		var casa: Dictionary = f["casa"]
		var visao: Array = Cadernos.VISAO[f["volume"]]
		var lvl = _make(f["id"], 100 + f["volume"], f["numero"],
				"%s, parte %d de %d" % [casa["titulo"], f["parte"], f["partes"]],
				f["abertura"], f["fechamento"], Cadernos.id_do_mapa(f["id"]),
				f["notas"].map(func(n): return n["nota"]), "violin", casa["pistas"], 0, 25.0,
				casa["farol"], casa["dica"], visao[0], visao[1], visao[2], visao[3],
				true, true, true, f["musica"], f["compositor"],
				Cadernos.bichos(Cadernos.sala(f["notas"]), casa["bichos"]), false, f["bpm"])
		for n: Dictionary in f["notas"]:
			lvl.note_octaves.append(n["oitava"])
			lvl.note_durations.append(n["batidas"])
			lvl.note_rests.append(n["pausa"])
		lvl.piece_id = f["peca"]
		lvl.piece_title = casa["titulo"]
		lvl.part = f["parte"]
		lvl.parts = f["partes"]
		out.append(lvl)
	return out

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
		lvl.instrument = cena.get("instrumento", lvl.instrument)
		lvl.suggested_input_mode = cena.get("controle", lvl.suggested_input_mode)
		lvl.dialogue_before = cena.get("antes", []).duplicate(true)
		lvl.cutscene = cena.get("cena", "")
		lvl.cutscene_before = cena.get("cena_antes", "")
		lvl.trecho = NovaHistoria.TRECHOS.get(str(cena["fase"]).left(3), "")
		lvl.aula = cena.get("aula", []).duplicate(true)
		lvl.aula_retorno = cena.get("retorno", {}).duplicate()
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

## A campanha principal, em ordem: o que a Capa conta e o que "Continuar" segue.
func campanha() -> Array:
	return by_chapter(NovaHistoria.CAPITULO)

func get_first_level() -> Resource:
	var historia := campanha()
	return historia[0] if not historia.is_empty() else null

func get_next_level(current_id: String) -> Resource:
	for i in range(ALL.size()):
		if ALL[i].id == current_id:
			if i + 1 < ALL.size():
				var curr_lvl = ALL[i]
				var next_lvl = ALL[i + 1]
				# O fim do Capítulo 3 encerra a primeira versão da história.
				if curr_lvl.chapter <= 3 and next_lvl.chapter > 3:
					return null
				# A história não emenda com os cadernos.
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

