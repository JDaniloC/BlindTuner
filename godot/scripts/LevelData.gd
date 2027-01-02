extends Resource
class_name LevelData
## Modelo de dados para um nível da campanha do BlindTuner.
## Agrupa mapa, melodia, instrumento, dicas visuais e contexto narrativo.

@export var id: String = ""
@export var chapter: int = 1
@export var level_number: int = 1
@export var title: String = ""
## Cadernos em partes: a peça da fase, o título da música e a posição dela nas partes.
## `parts` 0: a fase é a música inteira. Ver Cadernos.gd.
@export var piece_id: String = ""
@export var piece_title: String = ""
@export var part: int = 0
@export var parts: int = 0
@export_multiline var story_intro: String = ""
@export_multiline var story_outro: String = ""
## Falas antes e depois da cena: [{ "quem": String, "texto": String }]. Ver Roteiro.gd.
@export var dialogue_before: Array = []
@export var dialogue_after: Array = []
@export var cutscene: String = ""  # cena animada depois de vencer (ver Cena.CENAS)
@export var cutscene_before: String = ""  # cena animada entre o bilhete e a música
## A aula da infância: falas e toques no lugar da música (ver Aula.gd); vazia nas outras fases.
## Na história, o nome do trecho do roteiro em que a cena está.
@export var trecho: String = ""
@export var aula: Array = []
## O que a aula diz a cada toque: {"erro", "acerto", "melhor"}.
@export var aula_retorno: Dictionary = {}
@export var beacon_sound_id: String = "" # "radio" | "music_box" | "drip" | "clock"
@export var beacon_hint: String = ""     # Ex: "Siga o som do rádio sobre a cômoda."
@export var song_title: String = ""      # Peça em domínio público (ex: "Ode à Alegria")
@export var composer: String = ""        # Compositor e ano (ex: "Ludwig van Beethoven (1824)")

@export var map_id: String = ""
@export var notes: Array = []
## Oitava em que cada nota SOA (a da partitura). Vazio: tudo na 4ª. O nome, a direção e o
## acerto continuam olhando só `notes`.
@export var note_octaves: Array[int] = []
## Cenas da campanha: o Si seguido de uma nota de movimento salta um bueiro (SinglePath).
@export var jumps_over_holes: bool = false
@export var bpm: float = 90.0
@export var note_durations: Array[float] = [] # Duração de cada nota em batidas (ex: 0.5=colcheia, 1.0=semínima, 2.0=mínima)
@export var note_rests: Array[float] = []     # Pausa/silêncio em batidas após cada nota antes do próximo passo
@export var instrument: String = "piano" # um de AudioManager.VALID_INSTRUMENTS
@export var default_cue_level: int = 0   # 0: tudo, 1: freq+cor, 2: só cor, 3: só som
@export var default_input_mode: int = 0  # 0: Joystick, 1: Piano, 2: Scroll
@export var allowed_input_modes: Array[int] = [0, 1, 2]
## O controle que combina com a cena; o jogador é convidado a usá-lo só nela. -1: nenhum.
@export var suggested_input_mode: int = -1

@export var target_time_sec: float = 30.0
## Relógio do Ato III: segundos para completar a vez do jogador. 0 = sem relógio.
## (target_time_sec é outra coisa: a meta das estrelas, que não encerra nada.)
@export var time_limit_sec: float = 0.0
@export var max_trips_for_three_stars: int = 0

@export var vision_blur: float = 0.0
@export var vision_vignette: float = 1.0
@export var vision_darkness: float = 0.0
@export var vision_desaturation: float = 0.0

## Visão por ato (docs/story.md). "cone": só um recorte à frente de Arthur.
## "blackout": 0% do cenário, e vence show_floor; sobram os pulsos sonoros e a HUD.
@export_enum("full", "cone", "blackout") var vision_mode: String = "full"
@export var cone_angle_deg: float = 60.0
@export var cone_motion_boost_deg: float = 0.0 # abre o cone enquanto Arthur anda
@export var cone_softness: float = 0.18        # largura da borda, em radianos

@export var show_floor: bool = true
@export var show_visual_cues: bool = true
@export var show_obstacle_outlines: bool = true
@export var remove_control_colors: bool = false
## Controles sem o nome das notas (docs/story.md, coluna HUD). Cor, seta e ícone ficam.
@export var remove_control_names: bool = false
@export var mobs_data: Array = [] # Array de Dictionary: [{ "type": "cat"|"dog"|"pigeon", "grid": Vector2i, "name": String }]

func is_valid() -> bool:
	if id.is_empty() or title.is_empty() or map_id.is_empty():
		return false
	if notes.is_empty():
		return false
	if chapter < 1 or level_number < 1:
		return false
	return true

func total_steps() -> int:
	return notes.size()

## O número como o jogador o vê: "13" na história, "C1.3" nos cadernos (capítulos 101 a 103) e
## "1.3" na primeira versão.
func number_label() -> String:
	if chapter >= 100:
		return "C%d.%d" % [chapter - 100, level_number]
	# A história (capítulo 4) conta as cenas em sequência, sem o número do capítulo.
	if chapter == 4:
		return str(level_number)
	return "%d.%d" % [chapter, level_number]

## Como a cena aparece nos menus: "1.3 O Cancelamento"; nos cadernos, "C1.3 ...".
func numbered_title() -> String:
	return "%s %s" % [number_label(), title]

## Como se pede uma fase em poucas palavras: "1.3"; uma parte, "C1.3, parte 2".
func short_label() -> String:
	return number_label() if parts == 0 else "%s, parte %d" % [number_label(), part]

func get_note_duration_beats(idx: int) -> float:
	if idx >= 0 and idx < note_durations.size():
		return note_durations[idx]
	return 1.0

func get_note_rest_beats(idx: int) -> float:
	if idx >= 0 and idx < note_rests.size():
		return note_rests[idx]
	return 0.0

func octave_of(index: int) -> int:
	return note_octaves[index] if index >= 0 and index < note_octaves.size() else 4
