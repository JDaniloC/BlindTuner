extends Node2D
## Cena raiz. Chão/paredes procedurais + loop de jogo (Conductor + GameHUD).

const PAUSE_MODAL_SCENE := preload("res://scenes/PauseModal.tscn")
const VICTORY_MODAL_SCENE := preload("res://scenes/VictoryModal.tscn")
const CenaScript := preload("res://scripts/Cena.gd")
const STORY_INTRO_MODAL_SCENE := preload("res://scenes/StoryIntroModal.tscn")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const DIALOGUE_MODAL_SCENE := preload("res://scenes/DialogueModal.tscn")
const GOAL_AUDIO_BEACON_SCENE := preload("res://scenes/GoalAudioBeacon.tscn")
const VISION_OVERLAY_SCENE := preload("res://scenes/VisionImpairmentOverlay.tscn")
const TactileRippleScript := preload("res://scripts/TactileRipple.gd")
const AcousticFocusGuideScript := preload("res://scripts/AcousticFocusGuide.gd")
const AmbientAtmosphere2DScript := preload("res://scripts/AmbientAtmosphere2D.gd")
const CharacterPortraitScript := preload("res://scripts/CharacterPortrait.gd")
const CaneAcousticPulseScript := preload("res://scripts/CaneAcousticPulse.gd")
const ProceduralFurniture25DScript := preload("res://scripts/ProceduralFurniture25D.gd")
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")
const SinglePathScript := preload("res://scripts/SinglePath.gd")
const Cadernos := preload("res://scripts/Cadernos.gd")
const CorridorSceneryScript := preload("res://scripts/CorridorScenery.gd")
const CorridorLightScript := preload("res://scripts/CorridorLight.gd")
const CameraFramingScript := preload("res://scripts/CameraFraming.gd")
const HudLayoutScript := preload("res://scripts/HudLayout.gd")
const SceneryLookScript := preload("res://scripts/SceneryLook.gd")
const BackWallScript := preload("res://scripts/BackWall.gd")
const Vibracao := preload("res://scripts/Vibracao.gd")
const ApoioScript := preload("res://scripts/ApoioNaPartida.gd")
const AulaScript := preload("res://scripts/Aula.gd")
const Laboratorio := preload("res://scripts/Laboratorio.gd")
const Instrumentos := preload("res://scripts/Instrumentos.gd")
const FolhaDeInstrumento := preload("res://scripts/FolhaDeInstrumento.gd")
const AvisoDeControle := preload("res://scripts/AvisoDeControle.gd")
const MapaLivreScript := preload("res://scripts/MapaLivre.gd")
const MapaLivreDesenhoScript := preload("res://scripts/MapaLivreDesenho.gd")
const BaseMobScript := preload("res://scripts/mobs/BaseMob.gd")
const CatMobScript := preload("res://scripts/mobs/CatMob.gd")
const DogMobScript := preload("res://scripts/mobs/DogMob.gd")
const PigeonMobScript := preload("res://scripts/mobs/PigeonMob.gd")
const CanaryMobScript := preload("res://scripts/mobs/CanaryMob.gd")
const PedestrianMobScript := preload("res://scripts/mobs/PedestrianMob.gd")
const PostmanMobScript := preload("res://scripts/mobs/PostmanMob.gd")
const BakerMobScript := preload("res://scripts/mobs/BakerMob.gd")
const FLOOR_WOOD_OAK_A := preload("res://assets/sprites/tilemap/floor_wood_oak_a.png")
const FLOOR_WOOD_OAK_B := preload("res://assets/sprites/tilemap/floor_wood_oak_b.png")
const FLOOR_WOOD_ATLAS := preload("res://assets/sprites/pipeline/tilemap/floor_wood_atlas_64x32.png")
const WALL_WOOD_QUARTO := preload("res://assets/sprites/tilemap/wall_wood_quarto.png")
const RADIO_PROP := preload("res://assets/sprites/pipeline/furniture/radio_21x22.png")
const BED_PROP := preload("res://assets/sprites/pipeline/furniture/bed_single_79x66.png")
const NIGHTSTAND_PROP := preload("res://assets/sprites/furniture/nightstand_lamp_48x64.png")
const SLIPPERS_PROP := preload("res://assets/sprites/obstacles/slippers_floor_36x32.png")
const SINK_PROP := preload("res://assets/sprites/furniture/sink_bathroom_48x48.png")
const TOILET_PROP := preload("res://assets/sprites/furniture/toilet_retro_32x48.png")
const BATHTUB_PROP := preload("res://assets/sprites/furniture/bathtub_retro_80x64.png")
const BATH_MAT_PROP := preload("res://assets/sprites/obstacles/bath_mat_48x32.png")
const CLOCK_PROP := preload("res://assets/sprites/furniture/clock_grandfather_32x80.png")
const COFFEE_TABLE_PROP := preload("res://assets/sprites/furniture/coffee_table_64x48.png")
const ARMCHAIR_PROP := preload("res://assets/sprites/pipeline/furniture/armchair_49x58.png")
const DRESSER_PROP := preload("res://assets/sprites/pipeline/furniture/dresser_48x54.png")
const WARDROBE_PROP := preload("res://assets/sprites/pipeline/furniture/wardrobe_48x68.png")
const MIRROR_PROP := preload("res://assets/sprites/pipeline/furniture/mirror_37x60.png")
const COAT_RACK_PROP := preload("res://assets/sprites/pipeline/furniture/coat_rack_30x60.png")
const BLANKET_PROP := preload("res://assets/sprites/pipeline/furniture/blanket_folded_36x26.png")
const RUG_FOLDED_PROP := preload("res://assets/sprites/obstacles/rug_folded_80x44.png")
## Objetos de música dos cadernos que vêm do pipeline: [id no manifest, textura].
const OBJETOS_DOS_CADERNOS := {
	"caderno_comoda": ["dresser", DRESSER_PROP],
	"caderno_poltrona": ["armchair", ARMCHAIR_PROP],
	"caderno_bau": ["bau_antigo", preload("res://assets/sprites/pipeline/furniture/bau_antigo_40x38.png")],
}
## Nos cadernos, o quanto o objeto do objetivo se vê quando fica por cima de Arthur, e o corpo
## dele na tela, medido dos pés.
const ALFA_SOBRE_ARTHUR := 0.35
const CORPO_DE_ARTHUR := Rect2(-12, -52, 24, 52)

var _pause_modal: Control = null
var _cutscene: CenaScript = null  ## a cena animada, antes da música ou depois de vencer
var _abertura: Resource = null  ## a fase cuja cena de abertura está na tela
var _victory_modal: Control = null
var _story_intro_modal: Control = null
var _dialogue_modal: Control = null  # falas "depois"; as de antes ficam no bilhete
var _goal_beacon: Node2D = null
var _goal_diamond_marker: Polygon2D = null
var _vision_overlay: CanvasLayer = null
var _mobs: Array = []
@export var use_procedural_furniture: bool = false

@onready var _character: Node2D = $Character
@onready var _joystick: Control = $UI/DirectionJoystick
@onready var _character_portrait: Control = $UI/CharacterPortrait
@onready var _note_panel: PanelContainer = $UI/NotePanel
@onready var _replay_button: Button = $UI/ReplayButton
@onready var _floor_node: Node2D = $Floor
@onready var _walls_node: Node2D = $Walls
@onready var _camera: Camera2D = $Camera2D
@onready var _screen_flash: ColorRect = $UI/ScreenFlash
@onready var _conductor: Node = $Conductor
@onready var _hud: Control = $UI/GameHUD
@onready var _special_actions: Control = $UI/SpecialActionPanel
@onready var _piano_input: Control = $UI/PianoInput
@onready var _pitch_scroll_input: Control = $UI/PitchScrollInput
@onready var _slice_echo: Control = $UI/SliceEcho
## Medidor, ajuda e teste da confiança (ver ApoioNaPartida.gd).
var _apoio: ApoioScript
## As aulas da infância, no lugar da música (ver Aula.gd).
var _aula: AulaScript
@onready var _goal_node: Node2D = $Goal
var _current_map_id: String = ""
## No mapa grande, o último cômodo pisado: é ele que a câmera enquadra.
var _camera_room: String = "quarto"
## Melodia para a qual o corredor da sala atual foi montado (vazia: sala sem corredor).
var _built_notes: Array = []
## Casas ocupadas pelo corredor (não inclui as paredes do mapa nem a borda).
var _corridor_cells: Array[Vector2i] = []
## Casas com móvel da sala: no corredor, o móvel já é o obstáculo.
var _furniture_cells: Dictionary = {}
var _last_triggered_note: String = ""
var _joystick_default_filter: int
var _special_actions_default_filter: int
var _piano_input_default_filter: int
var _pitch_scroll_input_default_filter: int

const TILE_WIDTH := 64
const TILE_HEIGHT := 32
const WALL_HEIGHT := 32
const OPEN_AIR_HEADROOM := 48.0  # folga acima de um lugar sem parede alta: a altura de uma pessoa
const SEEN_MARGIN := Vector2(40.0, 64.0)  # o mínimo entre Arthur e a borda do quadro
## Na Prática, quanto o chão pode descer na tela sem entrar nas ações da roda (ver _quadro_da_sala).
const CHAO_DESCE := 40.0
## Cubo de reserva do corredor, para objeto sem arte. Baixo: cercando Arthur, um bloco
## alto o esconderia.
const OBSTACLE_HEIGHT := 10
const OBSTACLE_SHADOW_Z := -95  # a mesma altura das sombras dos móveis
## Bueiro: o perigo que se salta. Fica no chão, acima do piso (-100) e das costuras (-99)
## e abaixo de Arthur.
const HOLE_SPRITE_PATH := "res://assets/sprites/pipeline/obstacles/obst_bueiro_58x32.png"
const HOLE_Z := -98
## Pixel do PNG que cai no centro da casa: o meio da boca. A tampa puxada para o lado
## faz o centro da imagem e o pivô do manifest ficarem fora dela.
const HOLE_MOUTH := Vector2(22, 18)
const HOLE_RADII := Vector2(22.0, 11.0)  # eco da bengala e boca de reserva, sem a arte
## A tampa cai na casa logo atrás e à direita da boca, na tela. Ela fica fechada e sem
## objeto: sem a tampa à vista, o anel parece uma bacia.
const HOLE_LID := Vector2i(0, -1)
## Pulso sem informação de nota, para os níveis "só som".
const NEUTRAL_PULSE_COLOR := Color(0.75, 0.94, 1.0)
## Pausa para o jogador entender que o tempo acabou antes de a cena recomeçar.
const TIME_UP_RESTART_SEC := 2.0
## Relógio provisório (o desenho em cartolina da HUD ainda é pendência).
var _clock_label: Label = null
## Esperas que a pausa precisa segurar: o recomeço depois de "O trem partiu" e a contagem de
## retomada, que solta o jogo no fim.
var _time_up_restart: Tween = null
var _resume_countdown: Tween = null
## A folha da escolha de instrumento, aberta pela linha da Prática Livre.
var _folha_instrumento: Control = null
## A pergunta sobre o controle da cena, entre o bilhete e a melodia.
var _aviso_de_controle: Control = null

const SHAKE_INTENSITY := 8.0
const SHAKE_DURATION := 0.25
const FLASH_PEAK_ALPHA := 0.45
const FLASH_DURATION := 0.18
# Atrasa o SFX de colisão para não mascarar a nota tocada pelo jogador.
# A nota dura NOTE_DURATION_SEC=0.6s; 0.5s deixa o pitch ser percebido antes do "erro".
const COLLISION_SFX_DELAY := 0.5

## Os retângulos das peças do HUD e do tabuleiro (ver HudLayout), na tela de agora.
var _layout: Dictionary = {}

var _wall_tiles: Dictionary = {}
var _hazard_tiles: Dictionary = {}  # bueiros: não se pisa, salta-se por cima
var _pipeline_manifest: Dictionary = {}
var _floor_wood_pools: Dictionary = {}


func _ensure_pipeline_data() -> void:
	if _pipeline_manifest.is_empty():
		_pipeline_manifest = PipelineAssets.load_manifest()
		_floor_wood_pools = PipelineAssets.floor_pools_from_manifest(_pipeline_manifest)
var _shake_remaining := 0.0
var _flash_tween: Tween

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	$UI.layer = 10
	_joystick_default_filter = _joystick.mouse_filter
	_special_actions_default_filter = _special_actions.mouse_filter
	_piano_input_default_filter = _piano_input.mouse_filter
	_pitch_scroll_input_default_filter = _pitch_scroll_input.mouse_filter
	# Sala inicial: na Prática Livre, o mapa grande da primeira sequência. Será
	# re-buildada se o usuário selecionar outro preset com map_id diferente.
	var first_map = MapPresets.by_id(SequencePresets.ALL[0].map_id) if LevelManager.is_sandbox \
			else MapPresets.ALL[0]
	_current_map_id = first_map.id
	_build_room()
	_character.grid_position = first_map.start_grid
	_character.blocked_tiles = _wall_tiles
	_character.hazard_tiles = _hazard_tiles
	_character.position = _character.grid_to_world(first_map.start_grid)
	_build_clock_label()
	_apoio = ApoioScript.new()
	add_child(_apoio)
	_apoio.montar(self)
	_aula = AulaScript.new()
	add_child(_aula)
	_aula.montar(self)
	_aula.concluida.connect(_on_sequence_complete)
	_apply_layout()
	_camera.position = _camera_target()
	get_viewport().size_changed.connect(_on_screen_resized)
	_character.blocked.connect(_on_character_blocked)
	_character.moved.connect(_on_character_moved)
	_character.trip_state_changed.connect(_on_character_trip_state_changed)
	_character.armed_state_changed.connect(_special_actions.on_armed_state_changed)
	_character.armed_state_changed.connect(_piano_input.on_armed_state_changed)
	_character.armed_state_changed.connect(_on_armed_state_changed)
	_character.tactile_pulse_requested.connect(_on_tactile_pulse_requested)
	_character.listening_focus_requested.connect(_on_listening_focus_requested)
	_character.cane_tapped.connect(_on_cane_tapped)
	_character.jump_beat.connect(_on_jump_beat)
	CueSettings.vision_effects_changed.connect(_on_vision_effects_changed)
	_joystick.note_triggered.connect(_on_note_triggered)
	_joystick.slice_hovered.connect(_on_slice_hovered)
	_special_actions.note_triggered.connect(_on_note_triggered)
	_piano_input.note_triggered.connect(_on_note_triggered)
	_pitch_scroll_input.note_triggered.connect(_on_note_triggered)
	if _pitch_scroll_input.has_signal("pitch_swept"):
		_pitch_scroll_input.pitch_swept.connect(_character.set_tuning_sweep_frequency)
	if _pitch_scroll_input.has_signal("pitch_sweep_ended"):
		_pitch_scroll_input.pitch_sweep_ended.connect(_character.clear_tuning_sweep)
	_conductor.preview_note.connect(_on_preview_note)
	_conductor.call_cue.connect(_on_call_cue)
	_conductor.replay_note.connect(_on_replay_note)
	_conductor.note_resolved.connect(_on_note_resolved)
	_conductor.phase_changed.connect(_on_phase_changed)
	_conductor.sequence_complete.connect(_on_sequence_complete)
	_conductor.time_expired.connect(_on_time_expired)
	_hud.start_requested.connect(_on_start_requested)
	_hud.control_chosen.connect(_on_control_chosen)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.pause_requested.connect(_on_pause_requested)
	_hud.instrument_requested.connect(abrir_escolha)
	_replay_button.pressed.connect(_on_replay_cue_requested)
	# Garante a invariante de _apply_input_mode() (só um grupo visível+clicável)
	# desde o frame zero, em vez de depender "por coincidência" dos defaults do
	# .tscn até a 1ª chamada de _begin_preset().
	_apply_input_mode()
	InputModeSettings.mode_changed.connect(_on_input_mode_changed)

	_vision_overlay = VISION_OVERLAY_SCENE.instantiate()
	_vision_overlay.layer = 1
	add_child(_vision_overlay)

	# Se for nível da campanha, inicia automaticamente com HUD limpo e dificuldade do nível!
	if not LevelManager.is_sandbox:
		var lvl = LevelManager.get_current_level()
		if lvl != null:
			_hud.set_campaign_mode()
			_vision_overlay.setup_from_level_data(lvl)
			_begin_preset(lvl.id, lvl.default_cue_level, _modo_inicial(lvl), false)
			_show_story_intro_modal(lvl)
	else:
		_hud.set_sandbox_mode()
		_note_panel.set_free_play(true)
		AudioManager.set_instrument(Instrumentos.para(null))
		# A pista mora num autoload: sem isto o modo livre herda a da última cena (no
		# "só som", um botão de ouvir sem nada para repetir) e discorda da lista do
		# HUD, que nasce em 0.
		CueSettings.set_level(0)
		_vision_overlay.set_parameters(0.0, 1.2, 0.0, 0.0)

## O instrumento é da partida: os menus voltam ao piano. E o controle de uma cena só fica nela.
func _exit_tree() -> void:
	AudioManager.set_instrument("piano")
	InputModeSettings.mode_changed.disconnect(_on_input_mode_changed)
	InputModeSettings.set_mode(InputModeSettings.preferido())

## A cena começa no controle que o jogador escolheu; se ela não o aceita, no dela.
func _modo_inicial(lvl) -> int:
	var modo: int = InputModeSettings.preferido()
	return modo if modo in lvl.allowed_input_modes else lvl.default_input_mode

## A folha da escolha, na Prática Livre. A partida espera enquanto ela está aberta; a troca vale
## para as notas seguintes, sem recomeçar nada.
func abrir_escolha() -> void:
	if _folha_instrumento != null or (_pause_modal != null and is_instance_valid(_pause_modal)):
		return
	_conductor._timer.paused = true
	# Aberta durante o "Retomando": a contagem não pode soltar o jogo atrás da folha; fechá-la solta.
	if _resume_countdown != null:
		_resume_countdown.kill()
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.stop()
	_folha_instrumento = FolhaDeInstrumento.new(Instrumentos.para(null))
	_folha_instrumento.escolhido.connect(func(id: String):
		AudioManager.set_instrument(id)
		_hud.atualizar_instrumento()
	)
	_folha_instrumento.fechada.connect(_on_escolha_fechada)
	$UI.add_child(_folha_instrumento)

func _on_escolha_fechada() -> void:
	_folha_instrumento = null
	_conductor._timer.paused = false
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.start()
	_hud.focar_instrumento()

func _show_story_intro_modal(lvl_data) -> void:
	if _story_intro_modal != null and is_instance_valid(_story_intro_modal):
		_story_intro_modal.queue_free()
	_story_intro_modal = STORY_INTRO_MODAL_SCENE.instantiate()
	$UI.add_child(_story_intro_modal)
	_story_intro_modal.setup(lvl_data)
	_story_intro_modal.started.connect(func():
		_story_intro_modal = null
		if _controle_a_sugerir(lvl_data) < 0:
			_comecar_cena(lvl_data)
		else:
			_perguntar_o_controle(lvl_data)
	)
	_story_intro_modal.pause_requested.connect(_on_pause_requested)
	# Bilhete e falas são narrados: o farol baixa. A fase da melodia o regula depois.
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.set_ducking(true)

## A fase começa: se ela tem uma cena de abertura, a música espera por ela.
func _comecar_cena(lvl_data) -> void:
	if CenaScript.existe(lvl_data.cutscene_before):
		_mostrar_abertura(lvl_data)
	else:
		_comecar_musica(lvl_data)

## A cena animada entre o bilhete e a música. O farol se cala até ela acabar.
func _mostrar_abertura(lvl_data) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.stop()
	_show_cutscene(lvl_data.cutscene_before, func():
		_abertura = null
		if _goal_beacon != null and is_instance_valid(_goal_beacon):
			_goal_beacon.start()
		_comecar_musica(lvl_data)
	)
	_abertura = lvl_data

## O título entra na pílula e a música começa. Só a campanha numera as memórias.
func _comecar_musica(lvl_data) -> void:
	var memory := "Memória %d.%d" % [lvl_data.chapter, lvl_data.level_number] \
			if lvl_data.chapter <= 4 else ""
	_note_panel.show_title(memory, lvl_data.title)
	if not lvl_data.aula.is_empty():
		_aula.comecar(lvl_data)
	elif _conductor != null:
		# O pause do Timer sobrevive a start(): aqui nada mais o segura.
		_conductor._timer.paused = false
		_conductor.start()

## O controle que a cena sugere e ainda vale a pena perguntar, ou -1.
func _controle_a_sugerir(lvl_data) -> int:
	var sugerido: int = lvl_data.suggested_input_mode
	if sugerido == InputModeSettings.mode or sugerido in InputModeSettings.recusados \
			or not sugerido in lvl_data.allowed_input_modes:
		return -1
	return sugerido

## Entre o bilhete e a melodia: a cena espera a resposta. Usar o sugerido vale só nela.
func _perguntar_o_controle(lvl_data) -> void:
	var sugerido := _controle_a_sugerir(lvl_data)
	# A contagem do "Retomando" do bilhete não corre por baixo da pergunta.
	if _resume_countdown != null:
		_resume_countdown.kill()
	_aviso_de_controle = AvisoDeControle.new(InputModeSettings.mode, sugerido)
	_aviso_de_controle.respondido.connect(func(usar: bool):
		_aviso_de_controle = null
		if usar:
			InputModeSettings.set_mode(sugerido)
		else:
			InputModeSettings.recusados.append(sugerido)
		_comecar_cena(lvl_data)
	)
	_aviso_de_controle.voltar.connect(_voltar_a_origem)
	$UI.add_child(_aviso_de_controle)

## A Pausa saiu de cima da pergunta: a cena ainda não começou, não há contagem. Se por ela se
## passou ao controle sugerido, a pergunta está respondida.
func _retomar_o_aviso() -> void:
	if InputModeSettings.mode == _aviso_de_controle.sugerido:
		_aviso_de_controle.responder(true)
	else:
		_aviso_de_controle.retomar(InputModeSettings.mode)

## Falas na tela agora (as de antes ou as de depois da cena), ou null.
func _current_dialogue() -> Control:
	if _story_intro_modal != null and is_instance_valid(_story_intro_modal) \
			and _story_intro_modal.dialogue != null:
		return _story_intro_modal.dialogue
	return _dialogue_modal

## Falas de depois da cena; a tela de vitória vem quando acabam.
func _show_dialogue_after(lines: Array, on_finished: Callable) -> void:
	_close_dialogue_after()
	_dialogue_modal = DIALOGUE_MODAL_SCENE.instantiate()
	_dialogue_modal.setup(lines)
	_dialogue_modal.finished.connect(func():
		_dialogue_modal = null
		on_finished.call()
	)
	_dialogue_modal.pause_requested.connect(_on_pause_requested)
	$UI.add_child(_dialogue_modal)

## O som guia do objetivo, ligado ou calado.
func _farol(ligado: bool) -> void:
	if _goal_beacon == null or not is_instance_valid(_goal_beacon):
		return
	if ligado:
		_goal_beacon.start()
	else:
		_goal_beacon.stop()

func _close_dialogue_after() -> void:
	if _dialogue_modal != null and is_instance_valid(_dialogue_modal):
		_dialogue_modal.queue_free()
	_dialogue_modal = null

func _on_start_requested(preset_id: String, cue_level: int, input_mode: int) -> void:
	_begin_preset(preset_id, cue_level, input_mode)

## O segmento da Prática: o controle escolhido ali fica gravado.
func _on_control_chosen(mode: int) -> void:
	if mode != InputModeSettings.mode:
		InputModeSettings.escolher(mode)

## O controle trocado (no segmento da Prática, ou nos Ajustes pela Pausa) vale na hora, sem
## começar nada: a melodia, o índice e a pílula ficam como estão, o esmaecer da fase já vale
## nos quatro controles e a câmera segue o tabuleiro novo sozinha. Correr e Pular armados
## soltam-se na troca: é uma decisão conservadora, não uma necessidade (o Piano, e até o braço,
## também chegam a Lá# e Si e armam), para o controle novo começar sem ação pendente do antigo.
func _on_input_mode_changed(_mode: int) -> void:
	_character.disarm()
	_apply_input_mode()
	_aula.ao_mudar_o_controle()

func _on_restart_requested() -> void:
	# Na cena de abertura a fase nem começou: ela volta ao primeiro quadro.
	if _cutscene != null and _abertura != null:
		_mostrar_abertura(_abertura)
		return
	# Com o bilhete ou as falas de antes na tela a cena nem começou: o bilhete fica, as
	# falas voltam à primeira e a melodia não toca por trás.
	if _story_intro_modal != null and is_instance_valid(_story_intro_modal):
		if _story_intro_modal.dialogue != null:
			_story_intro_modal.dialogue.restart()
		if _goal_beacon != null and is_instance_valid(_goal_beacon):
			_goal_beacon.start()
		return
	if _aviso_de_controle != null:
		_retomar_o_aviso()
		return
	if _conductor._preset != null:
		_begin_preset(_conductor._preset.id, CueSettings.cue_level, InputModeSettings.mode)

## `trecho`: a fase reduzida às notas do treino (ver ApoioNaPartida); a sala continua a mesma.
func _begin_preset(preset_id: String, cue_level: int, input_mode: int = InputModeSettings.Mode.JOYSTICK, start_conductor: bool = true, trecho: Resource = null) -> void:
	var preset = LevelCatalog.by_id(preset_id)
	if preset == null:
		preset = SequencePresets.by_id(preset_id)
	if preset == null:
		return
	preset = Laboratorio.variante(preset)  # Ajustes > Laboratório; fora dele, o próprio nível
	if trecho != null:
		preset = trecho
	if _vision_overlay != null:
		_vision_overlay.setup_from_level_data(preset)
	var map = MapPresets.by_id(preset.map_id)
	if _time_up_restart != null:
		_time_up_restart.kill()  # começar de novo cancela um recomeço pendente
		_time_up_restart = null
	_close_dialogue_after()
	_close_cutscene()
	CueSettings.set_level(cue_level)
	InputModeSettings.set_mode(input_mode)
	_apply_input_mode()
	_hud.hide_stats()
	if _character_portrait != null:
		_character_portrait.reset()
	_note_panel.reset()
	_aula.preparar()
	_apoio.preparar(preset, trecho != null)
	_conductor.load_preset(preset)
	_apoio.atualizar()
	_apply_layout()  # com ou sem relógio o tabuleiro começa em alturas diferentes
	# Na história o instrumento é o da cena; nos cadernos e na Prática, o que se escolheu.
	AudioManager.set_instrument(Instrumentos.para(preset))
	if _current_map_id != map.id:
		_current_map_id = map.id
		_build_room()
	else:
		if _built_notes != preset.notes and trecho == null:
			_spawn_single_path_obstacles(map, SceneryThemes.by_id(map.theme_id))
		_spawn_mobs()
		if _goal_beacon != null and is_instance_valid(_goal_beacon):
			var beacon_s = preset.get("beacon_sound_id")
			if beacon_s != null and not str(beacon_s).is_empty():
				_goal_beacon.setup(str(beacon_s))
				_goal_beacon.start()
	_apply_level_visual_cues(preset)
	_character._last_direction = _facing_into_room(map)
	_character.reset()
	_character.grid_position = map.start_grid
	_character.blocked_tiles = _wall_tiles
	_character.hazard_tiles = _hazard_tiles
	_character.position = _character.grid_to_world(map.start_grid)
	_camera.position = _camera_target()
	_note_panel.set_progress(0, preset.notes.size())
	if start_conductor:
		var passos = preset.get("aula")
		if passos != null and not passos.is_empty():
			_aula.comecar(preset)
		else:
			_conductor.start()

func _apply_level_visual_cues(preset: Resource) -> void:
	if preset == null:
		return
	var show_fl: bool = bool(preset.get("show_floor")) if preset.get("show_floor") != null else true
	_floor_node.visible = show_fl

	var show_cues: bool = bool(preset.get("show_visual_cues")) if preset.get("show_visual_cues") != null else true
	if _goal_diamond_marker != null and is_instance_valid(_goal_diamond_marker):
		_goal_diamond_marker.visible = show_cues
	if _goal_beacon != null and is_instance_valid(_goal_beacon) and _goal_beacon.has_method("set_visual_enabled"):
		_goal_beacon.set_visual_enabled(show_cues)

	var remove_colors: bool = bool(preset.get("remove_control_colors")) if preset.get("remove_control_colors") != null else false
	_set_control_cues_level_allowed(not remove_colors or _aula.cores_ligadas)
	var remove_names: bool = bool(preset.get("remove_control_names")) if preset.get("remove_control_names") != null else false
	_set_control_names_level_allowed(not remove_names)
	# Cone (Ato II) ou apagão (Ato III): a barra e a faixa da nota escurecem junto.
	var night: bool = preset.get("vision_mode") in ["cone", "blackout"] \
			and CueSettings.vision_effects_enabled
	_hud.set_night(night)
	_note_panel.set_night(night)
	_apoio.set_night(night)
	_replay_button.set_night(night)
	_special_actions.set_night(night)
	_joystick.set_night(night)
	_slice_echo.set_night(night)
	if _character_portrait != null:
		_character_portrait.set_night(night)
	var dark := _is_blackout()
	for node: CanvasItem in [_walls_node, _goal_node, _character]:
		node.visible = not dark
	for mob in _mobs:
		if mob != null and is_instance_valid(mob):
			mob.visible = not dark
	if dark:
		_floor_node.visible = false
		RenderingServer.set_default_clear_color(Color.BLACK)
	else:
		RenderingServer.set_default_clear_color(AmbientAtmosphere2DScript._backdrop_color_for(_current_map_id))

func _build_clock_label() -> void:
	_clock_label = Label.new()
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_label.add_theme_font_size_override("font_size", 56)
	_clock_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85))
	_clock_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock_label.add_theme_constant_override("outline_size", 10)
	_clock_label.visible = false
	$UI.add_child(_clock_label)
	# Atrás dos modais, que entram depois como irmãos na mesma camada.
	$UI.move_child(_clock_label, 0)

func _update_clock_label() -> void:
	if _clock_label == null:
		return
	_clock_label.visible = _conductor.time_limit_sec() > 0.0
	if not _clock_label.visible:
		return
	var seconds := ceili(_conductor.time_left_sec)
	_clock_label.text = "O trem partiu" if seconds <= 0 else _minutes(seconds)

func _minutes(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]

func _on_time_expired() -> void:
	# O Conductor encerra a rodada em DONE, mas a cena não foi concluída.
	_note_panel.show_time_up()
	_update_clock_label()
	_flash_screen()
	AccessibleAnnouncer.announce("focus", "Tempo esgotado. O trem partiu. A cena vai recomeçar.")
	_time_up_restart = create_tween()
	_time_up_restart.tween_interval(TIME_UP_RESTART_SEC)
	_time_up_restart.tween_callback(_on_restart_requested)

## Arthur começa virado para dentro do cômodo: é o que o cone mostra primeiro.
## Virá-lo para o primeiro passo entregaria a resposta.
func _facing_into_room(map) -> Vector2i:
	var meio: Vector2i = map.size / 2
	if MapaLivreScript.e_livre(map.id):
		var area: Rect2i = MapaLivreScript.comodo(MapaLivreScript.comodo_de(map.start_grid)).casas
		meio = area.position + area.size / 2
	var to_center: Vector2i = meio - map.start_grid
	var dir := Vector2i(signi(to_center.x), signi(to_center.y))
	return dir if dir != Vector2i.ZERO else Vector2i(0, 1)

## 0% de visão do cenário. A chave de acessibilidade dos efeitos visuais suspende.
func _is_blackout() -> bool:
	var preset = _conductor._preset if _conductor != null else null
	return preset != null and preset.get("vision_mode") == "blackout" \
			and CueSettings.vision_effects_enabled

func _on_vision_effects_changed(_enabled: bool) -> void:
	if _conductor != null and _conductor._preset != null:
		_apply_level_visual_cues(_conductor._preset)

func _set_control_cues_level_allowed(allowed: bool) -> void:
	if _joystick != null and _joystick.has_method("set_level_cues_allowed"):
		_joystick.set_level_cues_allowed(allowed)
	if _piano_input != null and _piano_input.has_method("set_level_cues_allowed"):
		_piano_input.set_level_cues_allowed(allowed)
	if _pitch_scroll_input != null and _pitch_scroll_input.has_method("set_level_cues_allowed"):
		_pitch_scroll_input.set_level_cues_allowed(allowed)
	if _special_actions != null and _special_actions.has_method("set_level_cues_allowed"):
		_special_actions.set_level_cues_allowed(allowed)

## O braço de afinação fica de fora: ele só tem fitas de cor, não escreve nomes.
func _set_control_names_level_allowed(allowed: bool) -> void:
	for control in [_joystick, _piano_input, _special_actions]:
		if control != null and control.has_method("set_level_names_allowed"):
			control.set_level_names_allowed(allowed)

func _apply_input_mode() -> void:
	var joystick_active := InputModeSettings.mode == InputModeSettings.Mode.JOYSTICK
	_joystick.visible = joystick_active
	_joystick.mouse_filter = _joystick_default_filter if joystick_active else Control.MOUSE_FILTER_IGNORE
	_special_actions.visible = joystick_active
	_special_actions.mouse_filter = _special_actions_default_filter if joystick_active else Control.MOUSE_FILTER_IGNORE

	var piano_active := InputModeSettings.mode == InputModeSettings.Mode.PIANO
	_piano_input.visible = piano_active
	_piano_input.mouse_filter = _piano_input_default_filter if piano_active else Control.MOUSE_FILTER_IGNORE

	var pitch_scroll_active := InputModeSettings.mode == InputModeSettings.Mode.PITCH_SCROLL
	_pitch_scroll_input.visible = pitch_scroll_active
	_pitch_scroll_input.mouse_filter = _pitch_scroll_input_default_filter if pitch_scroll_active else Control.MOUSE_FILTER_IGNORE
	if not pitch_scroll_active:
		# Sair do modo Scroll de Afinação com o tom ainda soando (dedo levantado
		# fora do slider, ou troca de modo via HUD a meio-arrasto) não deve deixar
		# o tom contínuo tocando pra sempre. stop_continuous_pitch() já é no-op
		# seguro se nada estiver tocando.
		AudioManager.stop_continuous_pitch()
	_apply_layout()
	_apoio.posicionar_a_dica()

## A faixa livre da tela, em que a sala é enquadrada. Os cenários se guiam por ela.
func board_rect() -> Rect2:
	return _layout.board

## Escreve em cada controle o retângulo exato do HudLayout.
func _apply_layout() -> void:
	var insets := _safe_insets()
	_layout = HudLayoutScript.compute(get_viewport_rect().size, insets.x, insets.y,
		InputModeSettings.mode, _conductor.time_limit_sec() > 0.0, LevelManager.is_sandbox,
		_apoio.ajuda())
	_apoio.dispor(_layout)
	_place(_joystick, _layout.wheel)
	_place(_special_actions, _layout.actions)
	_place(_slice_echo, _layout.echo)
	_place(_piano_input, _layout.piano)
	_place(_pitch_scroll_input, _layout.pitch)
	_place(_clock_label, _layout.clock)
	_place(_note_panel, _layout.pill)
	_place(_replay_button, _layout.replay)
	_hud.place(_layout.pause, _layout.practice_bar, _layout.practice_vao, _layout.practice_compact)
	_place(_character_portrait, _layout.medallion)
	_update_clock_label()

## O que o aparelho reserva em cima (x) e embaixo (y). Só no celular: no computador a área
## segura é a do monitor, e não a da janela do jogo.
func _safe_insets() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	return HudLayoutScript.insets_from(DisplayServer.get_display_safe_area(),
		DisplayServer.window_get_size(), get_viewport_rect().size)

## Posição e tamanho escritos por inteiro: em filho direto do CanvasLayer o
## custom_minimum_size não garante que a área de toque cubra o desenho.
func _place(control: Control, rect: Rect2) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.position = rect.position
	control.size = rect.size

## A tela mudou de tamanho: refaz o layout e leva a câmera direto, sem deslizar.
func _on_screen_resized() -> void:
	_apply_layout()
	_camera.position = _camera_target()

func _octave_at(index: int) -> int:
	var preset = _conductor._preset if _conductor != null else null
	return preset.octave_of(index) if preset != null and preset.has_method("octave_of") else 4

func _on_preview_note(note_key: String, _index: int) -> void:
	# PREVIEW: só ouvir, personagem não se move.
	var dur_sec: float = _conductor.get_replay_note_duration_sec(_index) if _conductor != null else AudioManager.NOTE_DURATION_SEC
	var octave := _octave_at(_index)
	AudioManager.play_note(note_key, dur_sec, octave)
	_note_panel.display_note(note_key, octave)
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if _character_portrait != null:
		_character_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, minf(dur_sec, 0.7))

func _on_call_cue(note_key: String, index: int) -> void:
	# Toca o alvo + mostra a pista (conforme CueSettings, via NotePanel).
	var octave := _octave_at(index)
	_pitch_scroll_input.sound_octave = octave
	AudioManager.play_note(note_key, AudioManager.NOTE_DURATION_SEC, octave)
	_note_panel.display_note(note_key, octave)
	# De 1 até o total: o número é o da nota que se pede.
	_note_panel.set_progress(index + 1, _conductor._preset.notes.size())
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if _character_portrait != null:
		_character_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, 0.8)

func _on_replay_note(note_key: String, index: int) -> void:
	# REPLAY: o personagem "toca" e (se movement) anda o caminho canônico do preset.
	var dur_sec: float = _conductor.get_replay_note_duration_sec(index) if _conductor != null else AudioManager.NOTE_DURATION_SEC
	AudioManager.play_note(note_key, dur_sec, _octave_at(index))
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if not NoteMapping.is_rest(note_key):
		# A nota e a contagem estão na mesma pílula: andam juntas.
		_note_panel.display_note(note_key, _octave_at(index))
		if NoteMapping.is_action_note(note_key):
			_perform_action(note_key)
		else:
			# O passo termina antes da nota seguinte; senão Arthur corta as quinas.
			_step_character(note_key, index, _conductor.get_replay_step_sec(index) * 0.9)
	# Esta nota já foi tocada: depois da última, o contador fica cheio.
	_note_panel.set_progress(index + 1, _conductor._preset.notes.size())

func _on_phase_changed(phase: int) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		var is_ducked: bool = (phase == _conductor.Phase.PREVIEW or phase == _conductor.Phase.CALL)
		_goal_beacon.set_ducking(is_ducked)
	# Na repetição a melodia toca sozinha: bicho, gente e objetivo não falam por cima.
	for mob in _mobs:
		if mob != null and is_instance_valid(mob):
			mob.muted = phase == _conductor.Phase.REPLAY
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.muted = phase == _conductor.Phase.REPLAY
	# Ao entrar no REPLAY, reposiciona o personagem no início do preset.
	if phase == _conductor.Phase.REPLAY:
		var preset = _conductor._preset
		var sg: Vector2i = MapPresets.by_id(preset.map_id).start_grid
		# A última nota certa ainda está andando: sem parar o passo, o tween
		# arrasta Arthur do início até o objetivo antes de a repetição começar.
		_character.reset()
		_character.grid_position = sg
		_character.position = _character.grid_to_world(sg)
	# Modulação visual dos controles por fase (dim em PREVIEW/REPLAY)
	if phase == _conductor.Phase.PREVIEW or phase == _conductor.Phase.REPLAY:
		_set_controls_alpha(0.65)
	elif phase == _conductor.Phase.CALL or phase == _conductor.Phase.IDLE:
		_set_controls_alpha(1.0)
	_note_panel.set_phase(phase)
	_joystick.set_turn(phase)

func _on_character_trip_state_changed(is_tripping: bool) -> void:
	var alpha: float = 0.55 if is_tripping else 1.0
	_set_controls_alpha(alpha)
	if not is_tripping:
		_rearm_pending_jump()

## A pílula só pede a direção de um salto onde a direção salta: nos cadernos o Si é uma
## nota da melodia, e a seguinte só anda. Andando livre, o salto sempre vale.
func _on_armed_state_changed(running: bool, jumping: bool) -> void:
	var jump_counts: bool = _conductor.phase == _conductor.Phase.IDLE \
			or SinglePathScript.jumps_in(_conductor._preset)
	_note_panel.on_armed_state_changed(running, jumping and jump_counts)

## Um erro entre o Si e a direção apaga o salto, mas a melodia segue esperando a direção:
## ao se recompor, Arthur volta a agachar e o botão Pular reacende. Não conta como nota.
func _rearm_pending_jump() -> void:
	if _conductor == null or _conductor.phase != _conductor.Phase.CALL or _apoio.treinando:
		return
	var preset = _conductor._preset
	if SinglePathScript.is_jump(preset.notes, _conductor._index, SinglePathScript.jumps_in(preset)):
		_character.rearm_jump()

func _set_controls_alpha(alpha: float) -> void:
	if _joystick != null:
		_joystick.modulate.a = alpha
	if _special_actions != null:
		_special_actions.modulate.a = alpha
	if _piano_input != null:
		_piano_input.modulate.a = alpha
	if _pitch_scroll_input != null:
		_pitch_scroll_input.modulate.a = alpha
	if _replay_button != null:
		_replay_button.modulate.a = alpha

## Emite um pulso de ecolocalização musical e sinestesia no piso e ressoa nos móveis próximos.
func trigger_synesthesia_acoustic_wave(center_world: Vector2, note_key: String) -> void:
	if not NoteMapping.NOTES.has(note_key):
		return
	# "Só som": pintar a cor da nota pedida entregaria a resposta a quem só casa cores.
	var col: Color = NoteMapping.color_for(note_key) if CueSettings.shows_color() else NEUTRAL_PULSE_COLOR
	var pulse := CaneAcousticPulseScript.new()
	pulse.setup(center_world, col)
	add_child(pulse)
	
	# Faz os móveis próximos ressoarem suavemente na cor da frequência musical
	for child in _walls_node.get_children():
		for sub in child.get_children():
			if sub is ProceduralFurniture25DScript:
				sub.trigger_harmonic_glow(col)
	for child in _goal_node.get_children():
		for sub in child.get_children():
			if sub is ProceduralFurniture25DScript:
				sub.trigger_harmonic_glow(col)

func _on_note_triggered(note_key: String) -> void:
	if _cutscene != null:
		return  # por trás da cena, a tecla não toca nem anda
	if _character != null and _character.is_tripping():
		AudioManager.play_trip_blocked_sfx()
		if OS.has_feature("mobile"):
			Vibracao.vibrar(25)
		return
	if _conductor.ouvindo_a_frase:
		AudioManager.play_trip_blocked_sfx()
		return
	_last_triggered_note = note_key
	if _aula.ativa:
		_aula.tocar(note_key)
		return
	match _conductor.phase:
		_conductor.Phase.IDLE:
			# Modo livre: anda de verdade (Character.handle_note trata
			# nota de movimento, double-tap e colisão de parede) + toca a nota.
			_pitch_scroll_input.sound_octave = 4
			_pitch_scroll_input.acender(note_key, AudioManager.play_note(note_key))
			_note_panel.display_note(note_key)
			_character.handle_note(note_key)
			if _character != null:
				trigger_synesthesia_acoustic_wave(_character.position, note_key)
		_conductor.Phase.CALL:
			# A resposta soa na oitava do que foi pedido.
			var octave := _octave_at(_conductor._index)
			# No braço sem cor, a marca da nota tocada se pinta enquanto ela soa.
			_pitch_scroll_input.acender(note_key,
					AudioManager.play_note(note_key, AudioManager.NOTE_DURATION_SEC, octave))
			_note_panel.display_note(note_key, octave)
			if _character != null:
				trigger_synesthesia_acoustic_wave(_character.position, note_key)
			_conductor.submit_note(note_key)
		_:
			# PREVIEW/REPLAY/DONE: feedback sonoro imediato sem dead click silencioso
			AudioManager.play_trip_blocked_sfx()

## O eco mostra o mesmo que a fatia sob o dedo.
func _on_slice_hovered(note_key: String) -> void:
	_slice_echo.show_slice(note_key, _joystick.shows_colors(), _joystick.shows_names())

func _on_replay_cue_requested() -> void:
	if _aula.ativa:
		_aula.repetir()
		return
	if _conductor != null and _conductor.phase == _conductor.Phase.CALL:
		_conductor.replay_current_cue()

func _on_note_resolved(hit: bool, index: int) -> void:
	if _character_portrait != null:
		if hit:
			_character_portrait.on_note_hit()
		else:
			_character_portrait.on_note_miss()
	var note_key: String = _conductor._preset.notes[index]
	if hit:
		_note_panel.clear_guide()
		# Conta já a seguinte: quem toca antes da pista a cancela, e o número ficava parado.
		var total: int = _conductor._preset.notes.size()
		_note_panel.set_progress(mini(index + 2, total), total)
		# Pelo mesmo motivo, o deslizar do braço já soa na oitava da seguinte.
		_pitch_scroll_input.sound_octave = _octave_at(mini(index + 1, total - 1))
	else:
		_note_panel.display_miss(_last_triggered_note, note_key, _conductor.confianca.diz_o_sentido())
	if not hit:
		_punish_miss()
		return
	if _apoio.treinando:
		return  # no treino só se ouve e se repete: nada anda
	if NoteMapping.is_action_note(note_key):
		_perform_action(note_key)
		return
	_step_character(note_key, index)

## A nota de ação da melodia: o gesto. Só no Laboratório ("Só soam") ela apenas soa nos
## cadernos, e então não há gesto nem corrida ou salto armados.
func _perform_action(note_key: String) -> void:
	if Laboratorio.acoes_so_soam(_conductor._preset):
		return
	_character.handle_action(note_key)

## Anda a nota certa, na vez do jogador e na demonstração. O salto e a corrida vêm da
## melodia da cena e não da flag de armado, que um erro entre a ação e a direção apaga.
## Preset validado contra paredes e bueiros: não deveria tropeçar. Se tropeçar (preset
## com bug), o Conductor já avançou _index — dessincronia visual.
func _step_character(note_key: String, index: int, max_sec := INF) -> void:
	var preset = _conductor._preset
	var dir := NoteMapping.direction_for(note_key)
	if SinglePathScript.is_jump(preset.notes, index, SinglePathScript.jumps_in(preset)):
		_character.leap(dir)
		return
	_character.disarm()  # um Si que a melodia não usou para saltar não fica armado
	if index > 0 and NoteMapping.action_id_for(preset.notes[index - 1]) == "correr":
		# O passo logo depois do Lá# é a corrida ARMADA (o disarm acima já apagou a flag): recua
		# antes de sair. A antecipação só come a sobra de max_sec, então o passo continua cabendo.
		_character._try_run(dir, max_sec, true)
	else:
		_character._try_walk(dir, max_sec)

## Errar é físico: Arthur vai para onde o jogador mandou, nunca para onde era certo
## (isso entregaria a resposta). Nota de ação não tem direção: vale a que ele encara.
func _punish_miss() -> void:
	var dir: Vector2i = _character._last_direction
	if NoteMapping.is_movement_note(_last_triggered_note):
		dir = NoteMapping.direction_for(_last_triggered_note)
	_character._enter_trip(dir, _character.TripReason.NOTE_MISS)

func _goal_reached() -> bool:
	var map = MapPresets.by_id(_current_map_id)
	return _character.grid_position == map.goal_grid

func _on_sequence_complete(stats: Dictionary) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.stop()
	if _character_portrait != null:
		_character_portrait.on_victory()
	if _apoio.treinando:
		_apoio.treino_concluido()
		return
	if not _goal_reached():
		push_warning("BlindTuner: sequence completed at %s but goal is %s (map=%s)" % [_character.grid_position, MapPresets.by_id(_current_map_id).goal_grid, _current_map_id])

	# Prática Livre não é campanha: a música tocada ali não dá estrela, não libera
	# cena e o resultado fica no painel do HUD.
	var current_lvl = LevelManager.get_current_level()
	if current_lvl == null or LevelManager.is_sandbox:
		_hud.show_stats(stats)
		return
	# Grava antes das falas: quem sai no meio delas não perde a cena.
	var summary = LevelManager.complete_level(stats)
	var show_result := func():
		_show_victory_modal(current_lvl, summary)
	var after_the_cutscene := func():
		if current_lvl.dialogue_after.is_empty():
			show_result.call()
		else:
			_show_dialogue_after(current_lvl.dialogue_after, show_result)
	if CenaScript.existe(current_lvl.cutscene):
		_show_cutscene(current_lvl.cutscene, after_the_cutscene)
	else:
		after_the_cutscene.call()

## A cena animada da fase vencida; as falas de depois e a vitória vêm quando ela acaba.
func _show_cutscene(id: String, on_finished: Callable) -> void:
	_close_cutscene()
	_cutscene = CenaScript.new()
	_cutscene.setup(id)
	_cutscene.finished.connect(func():
		_cutscene = null
		on_finished.call()
	)
	$UI.add_child(_cutscene)

func _close_cutscene() -> void:
	if _cutscene != null and is_instance_valid(_cutscene):
		_cutscene.queue_free()
	_cutscene = null
	_abertura = null

func _show_victory_modal(lvl_data, summary: Dictionary) -> void:
	if _victory_modal != null and is_instance_valid(_victory_modal):
		_victory_modal.queue_free()
	_victory_modal = VICTORY_MODAL_SCENE.instantiate()
	$UI.add_child(_victory_modal)
	_victory_modal.display_result(lvl_data, summary)
	_victory_modal.next_level_requested.connect(func():
		var next_id: String = str(summary.get("next_level_id", ""))
		if not next_id.is_empty():
			SceneManager.start_level(next_id)
		else:
			SceneManager.go_to_level_select()
	)
	# "Tocar de novo" volta ao bilhete da cena; o recomeço no lugar é o da Pausa.
	_victory_modal.restart_requested.connect(func():
		SceneManager.start_level(lvl_data.id)
	)
	_victory_modal.level_select_requested.connect(func():
		SceneManager.go_to_level_select()
	)

func _unhandled_input(event: InputEvent) -> void:
	# No bilhete o Esc (que também é a ação "pause") e o B voltam; P e Start pausam.
	if _card_on_screen() and FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _pause_modal == null or not is_instance_valid(_pause_modal):
			get_viewport().set_input_as_handled()
			_on_pause_requested()

## O bilhete está na tela, sem as falas nem a Pausa por cima: a cena ainda nem começou.
func _card_on_screen() -> bool:
	return _story_intro_modal != null and is_instance_valid(_story_intro_modal) \
		and _story_intro_modal.dialogue == null \
		and not (_pause_modal != null and is_instance_valid(_pause_modal))

## Voltar: do bilhete, para a tela de onde a cena foi aberta; nas falas e na partida, pausa.
## A pergunta sobre o controle trata o seu próprio Voltar, do mesmo jeito que o bilhete.
func handle_go_back() -> void:
	if _card_on_screen():
		_voltar_a_origem()
	else:
		_on_pause_requested()

func _voltar_a_origem() -> void:
	SceneManager.change_scene(SceneManager.level_origin)

## O jogo saiu da tela (ligação, notificação, troca de app). Só pausa o que está
## andando, e voltar ao app não retoma sozinho.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _is_something_running():
			_on_pause_requested(true)

func _is_something_running() -> bool:
	if _cutscene != null:
		return true
	if _conductor == null:
		return false
	var phases := [_conductor.Phase.PREVIEW, _conductor.Phase.CALL, _conductor.Phase.REPLAY]
	return _conductor.phase in phases or (_time_up_restart != null and _time_up_restart.is_valid())

## Onde a pausa pegou. Nas cenas com relógio, o tempo que ficou parado; nas outras, a nota,
## que só entra depois da primeira pedida. No bilhete e nas falas, só a cena.
func _pause_subtitle() -> String:
	var lvl = LevelManager.get_current_level()
	if LevelManager.is_sandbox or lvl == null:
		return "Prática livre"
	var clock := _stopped_clock()
	if clock > 0:
		return "%s · parado em %s" % [lvl.numbered_title(), _minutes(clock)]
	if _is_outside_the_scene() or _note_panel.note_index <= 0:
		return lvl.numbered_title()
	return "%s · nota %d de %d" % [lvl.numbered_title(), _note_panel.note_index,
		_conductor._preset.notes.size()]

## No bilhete, na pergunta sobre o controle ou nas falas de depois.
func _is_outside_the_scene() -> bool:
	var before_the_scene := _aviso_de_controle != null \
			or (_story_intro_modal != null and is_instance_valid(_story_intro_modal))
	return before_the_scene or _dialogue_modal != null or _cutscene != null

## Os segundos do mostrador que a pausa parou; 0 sem relógio, fora da cena, na prática livre e
## depois de o trem partir.
func _stopped_clock() -> int:
	if LevelManager.is_sandbox or _is_outside_the_scene() or _conductor.time_limit_sec() <= 0.0:
		return 0
	return ceili(_conductor.time_left_sec)

## `automatica`: o jogo saiu da tela, e a Pausa diz que foi por isso.
func _on_pause_requested(automatica := false) -> void:
	if _pause_modal != null and is_instance_valid(_pause_modal):
		return
	# O jogo saiu da tela com a folha aberta: ela fecha calada, e a Pausa fala.
	if _folha_instrumento != null:
		_folha_instrumento.fechar(false)
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.stop()
	if _conductor != null and _conductor._timer != null:
		_conductor._timer.paused = true
	# Pausar de novo antes do fim da contagem: ela não pode soltar o jogo atrás do menu.
	if _resume_countdown != null:
		_resume_countdown.kill()
	if _time_up_restart != null:
		_time_up_restart.pause()
	_apoio.pausar(true)
	_aula.pausar(true)
	_set_card_paused(true)
	var dialogue := _current_dialogue()
	if dialogue != null:
		dialogue.paused = true
	if _cutscene != null:
		_cutscene.paused = true
	_pause_modal = PAUSE_MODAL_SCENE.instantiate()
	# No meio de uma aula, falas e cena ainda não são vitória: nada foi gravado.
	_pause_modal.progress_saved = not _aula.ativa \
			and (_dialogue_modal != null or (_cutscene != null and _abertura == null))
	_pause_modal.subtitulo = _pause_subtitle()
	_pause_modal.relogio = _stopped_clock()
	_pause_modal.automatica = automatica
	$UI.add_child(_pause_modal)
	_pause_modal.resume_requested.connect(_on_resume_from_pause)
	_pause_modal.restart_requested.connect(_on_restart_from_pause)
	_pause_modal.level_select_requested.connect(_on_level_select_from_pause)

## O bilhete (ou a pergunta sobre o controle) fica parado atrás da Pausa, e só volta a
## responder quando ela sai.
func _set_card_paused(paused: bool) -> void:
	if _story_intro_modal != null and is_instance_valid(_story_intro_modal):
		_story_intro_modal.paused = paused
	if _aviso_de_controle != null:
		_aviso_de_controle.paused = paused

func _on_resume_from_pause() -> void:
	if _pause_modal != null:
		_pause_modal.queue_free()
		_pause_modal = null
	_apoio.pausar(false)
	_aula.pausar(false)
	_set_card_paused(false)
	# Nas falas de depois e na cena animada a fase acabou e o farol já se calou. Nas falas do meio
	# de uma aula, não: a fase segue.
	if _cutscene == null and (_dialogue_modal == null or _aula.ativa):
		_farol(true)
	if _time_up_restart != null:
		_time_up_restart.play()
	var dialogue := _current_dialogue()
	if dialogue != null:
		# Nada está andando: sem contagem regressiva, só repete a fala.
		if _conductor != null and _conductor._timer != null:
			_conductor._timer.paused = false
		dialogue.paused = false
		dialogue.repeat()
		return
	if _cutscene != null:
		# Nada a contar: a melodia da fase já acabou, a cena só continua de onde parou.
		if _conductor != null and _conductor._timer != null:
			_conductor._timer.paused = false
		_cutscene.paused = false
		return
	if _aviso_de_controle != null:
		_retomar_o_aviso()
		return
	AccessibleAnnouncer.announce("countdown_tick", "Retomando.")
	if _conductor != null and _conductor._timer != null:
		_resume_countdown = create_tween()
		_resume_countdown.tween_interval(0.3)
		_resume_countdown.tween_callback(func(): AccessibleAnnouncer.play_earcon("countdown_tick"))
		_resume_countdown.tween_interval(0.3)
		_resume_countdown.tween_callback(func(): AccessibleAnnouncer.play_earcon("countdown_go"))
		_resume_countdown.tween_interval(0.2)
		_resume_countdown.tween_callback(func():
			if _conductor != null and _conductor._timer != null:
				_conductor._timer.paused = false
		)

func _on_restart_from_pause() -> void:
	if _pause_modal != null:
		_pause_modal.queue_free()
		_pause_modal = null
	_set_card_paused(false)
	# O pause do Timer sobrevive a stop()/start(): sem soltar aqui, a cena
	# recomeçada fica parada em "Ouça".
	if _conductor != null and _conductor._timer != null:
		_conductor._timer.paused = false
	_on_restart_requested()

func _on_level_select_from_pause() -> void:
	if _pause_modal != null:
		_pause_modal.queue_free()
		_pause_modal = null
	SceneManager.go_to_level_select()

func _build_room() -> void:
	_clear_room()
	RenderingServer.set_default_clear_color(AmbientAtmosphere2DScript._backdrop_color_for(_current_map_id))
	var map = MapPresets.by_id(_current_map_id)
	var theme = SceneryThemes.by_id(map.theme_id)
	var livre := MapaLivreScript.e_livre(_current_map_id)
	var room_center: Vector2 = _character.grid_to_world(Vector2i(map.size.x / 2, map.size.y / 2))
	var room_extent := Vector2(float(map.size.x + map.size.y) * TILE_WIDTH * 0.28, float(map.size.x + map.size.y) * TILE_HEIGHT * 0.28)
	var atmo = AmbientAtmosphere2DScript.new()
	atmo.name = "AmbientAtmosphere2D"
	_floor_node.add_child(atmo)
	# No mapa grande, um clarão só no meio cairia como mancha num cômodo qualquer.
	atmo.setup(Cadernos.cenario_do_mapa(_current_map_id), room_center, room_extent, not livre)
	# O mapa grande se desenha sozinho (MapaLivreDesenho): cada lugar tem o seu material.
	if not livre:
		# Quarto em corte: a borda da frente não ganha piso nem parede (ver _is_front_border).
		for x in range(map.size.x - 1):
			for y in range(map.size.y - 1):
				_spawn_floor_tile(Vector2i(x, y), theme, map.size)
	var all_walls: Array[Vector2i] = _border_walls(map.size)
	# Manual append em vez de `+` concat porque GDScript 4 perde Array[Vector2i] no concat.
	for w in map.walls:
		all_walls.append(w)
	for tile in all_walls:
		_wall_tiles[tile] = true
		if not livre and not _is_front_border(tile, map.size):
			_spawn_wall_visual(tile, theme)
	if livre:
		_ensure_pipeline_data()
		MapaLivreDesenhoScript.montar(_floor_node, _walls_node, _character.grid_to_world,
				_pipeline_manifest, _floor_wood_pools)
	_spawn_goal_marker(map.goal_grid, theme)
	if _current_map_id == "quarto" or _current_map_id == "quarto_lullaby":
		_spawn_quarto_furniture()
	elif _current_map_id == "banheiro":
		_spawn_banheiro_furniture()
	elif _current_map_id == "sala":
		_spawn_sala_furniture()
	elif not livre:
		_spawn_thematic_scenery_furniture()
	# Depois dos móveis: o corredor não põe um objeto em cima deles.
	_spawn_single_path_obstacles(map, theme)
	if _conductor._preset != null:
		_apply_level_visual_cues(_conductor._preset)
	_spawn_mobs()

## Fecha tudo ao redor do caminho da melodia carregada, com os objetos do cenário
## (CorridorScenery). Onde há um bicho ou um móvel, ele já é o obstáculo.
func _spawn_single_path_obstacles(map, theme) -> void:
	_clear_corridor()
	var preset = _conductor._preset
	_built_notes = preset.notes.duplicate() if preset != null else []
	if preset == null:
		return
	# No mapa grande os cômodos ficam arrumados: a sequência é só marcada no chão.
	if MapaLivreScript.e_livre(_current_map_id):
		MapaLivreDesenhoScript.marcar_caminho(_floor_node, SinglePathScript.path_cells(
				map.start_grid, preset.notes, SinglePathScript.jumps_in(preset)), _character.grid_to_world)
		return
	var occupied := {}
	var mobs = preset.get("mobs_data")
	if mobs is Array:
		for entry in mobs:
			occupied[entry.get("grid", Vector2i.ZERO)] = true
	var jumps: bool = SinglePathScript.jumps_in(preset)
	var holes := {}
	var lids := {}
	for tile: Vector2i in SinglePathScript.holes(map.start_grid, preset.notes, jumps):
		holes[tile] = true
		lids[tile + HOLE_LID] = true
		_hazard_tiles[tile] = true
		_spawn_hole(tile)
	var empty: Array[Vector2i] = []  # casas fechadas que pedem um objeto
	for tile: Vector2i in SinglePathScript.obstacles(map, preset.notes, jumps):
		_wall_tiles[tile] = true
		_corridor_cells.append(tile)
		if not occupied.has(tile) and not _furniture_cells.has(tile) and not lids.has(tile):
			empty.append(tile)
	# Onde Arthur pisa e onde há bicho: nada alto pode ficar na frente.
	var watched := occupied.duplicate()
	for tile: Vector2i in SinglePathScript.path_cells(map.start_grid, preset.notes, jumps):
		watched[tile] = true
	_ensure_pipeline_data()
	var heights := {}
	for id: String in CorridorSceneryScript.ids_for(map):
		heights[id] = PipelineAssets.prop_info(id, _pipeline_manifest).pivot.y
	var chosen := CorridorSceneryScript.choose(empty, watched, holes, heights)
	var livres := empty.duplicate()
	for marco: String in preload("res://scripts/Marcos.gd").DA_FASE.get(str(preset.get("id")), []):
		var path: Array = SinglePathScript.path_cells(map.start_grid, preset.notes, jumps)
		var info := PipelineAssets.prop_info(marco, _pipeline_manifest)
		var marcos := preload("res://scripts/Marcos.gd")
		if info.size.x > marcos.LARGO_PX:
			# Largo: vale qualquer casa do cômodo, inclusive fora do corredor, que não tape o caminho.
			var size := Vector2(info.size.x, info.pivot.y)
			var abertas: Array = []
			for x in map.size.x:
				for y in map.size.y:
					var cell := Vector2i(x, y)
					if not (watched.has(cell) or holes.has(cell) or _furniture_cells.has(cell) or marcos.tapa(cell, watched, size)):
						abertas.append(cell)
			var longe: Variant = marcos.casa(abertas, path.back(), watched, holes, false)
			if longe != null:
				if empty.has(longe):
					chosen[longe] = marco
					livres.erase(longe)
				else:
					_wall_tiles[longe] = true
					_corridor_cells.append(longe)
					_spawn_obstacle(longe, marco, theme)
			continue
		var tall: bool = info.pivot.y > CorridorSceneryScript.LOW_PX
		var casa: Variant = marcos.casa(livres, path.back(), watched, holes, tall)
		if casa != null:
			chosen[casa] = marco
			livres.erase(casa)
	for tile in empty:
		_spawn_obstacle(tile, chosen[tile], theme)
	var lit: Array = SinglePathScript.path_cells(map.start_grid, preset.notes, jumps)
	lit.append_array(holes.keys())
	_light_the_path(lit, preset.get("chapter"))

func _spawn_obstacle(tile: Vector2i, prop_id: String, theme) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	var node := Node2D.new()
	node.set_meta("obstacle_cell", tile)
	node.set_meta("obstacle_prop", prop_id)
	node.position = center
	node.z_index = int(center.y)
	var info := PipelineAssets.prop_info(prop_id, _pipeline_manifest)
	var texture: Texture2D = null
	if info.size != Vector2i.ZERO:
		texture = PipelineAssets.load_texture(info.path)
	if texture == null:
		_add_cube(node, theme)
	else:
		var radius := minf(info.size.x * 0.45, 18.0)
		var shadow := PipelineAssets.make_contact_shadow(
			Vector2(0, 1), radius, radius * 0.5, OBSTACLE_SHADOW_Z)
		shadow.z_as_relative = false
		node.add_child(shadow)  # filha do objeto: sai junto com o corredor
		node.add_child(PipelineAssets.make_prop_sprite(texture, info.pivot, Vector2.ZERO, 0))
	_walls_node.add_child(node)

func _add_cube(node: Node2D, theme) -> void:
	var w := TILE_WIDTH * 0.35
	var h := TILE_HEIGHT * 0.35
	var up := Vector2(0, -OBSTACLE_HEIGHT)
	_add_face(node, [Vector2(-w, 0) + up, Vector2(0, h) + up, Vector2(0, h), Vector2(-w, 0)], theme.wall_front)
	_add_face(node, [Vector2(0, h) + up, Vector2(w, 0) + up, Vector2(w, 0), Vector2(0, h)], theme.wall_front.darkened(0.18))
	_add_face(node, [Vector2(0, -h) + up, Vector2(w, 0) + up, Vector2(0, h) + up, Vector2(-w, 0) + up], theme.wall_top)

func _clear_corridor() -> void:
	for cell in _corridor_cells:
		_wall_tiles.erase(cell)
	_corridor_cells.clear()
	for node in _walls_node.get_children():
		if node.has_meta("obstacle_cell"):
			node.queue_free()
	_hazard_tiles.clear()
	for node in _floor_node.get_children():
		if node.has_meta("hole_cell") or node.has_meta("trail_cell"):
			node.queue_free()
		elif node.has_meta("floor_cell"):
			node.modulate = Color.WHITE

## Sem a arte do bueiro, uma boca escura com a borda de ferro.
func _spawn_hole(tile: Vector2i) -> void:
	var node := Node2D.new()
	node.set_meta("hole_cell", tile)
	node.position = _character.grid_to_world(tile)
	node.z_index = HOLE_Z
	var texture := PipelineAssets.load_texture(HOLE_SPRITE_PATH)
	if texture != null:
		node.add_child(PipelineAssets.make_prop_sprite(texture, HOLE_MOUTH, Vector2.ZERO, 0))
	else:
		_add_face(node, _ellipse(HOLE_RADII + Vector2(3.0, 1.5)), Color(0.45, 0.43, 0.40))
		_add_face(node, _ellipse(HOLE_RADII), Color(0.04, 0.03, 0.04))
	_floor_node.add_child(node)

## Sem repetir o primeiro ponto: um Polygon2D assim não triangula e some sem erro.
func _ellipse(radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(24):
		points.append(Vector2.from_angle(TAU * float(i) / 24.0) * radii)
	return points

func _add_face(parent: Node2D, points: Array, color: Color) -> void:
	var face := Polygon2D.new()
	face.polygon = PackedVector2Array(points)
	face.color = color
	parent.add_child(face)

func _clear_room() -> void:
	_goal_diamond_marker = null
	for n in [_floor_node, _walls_node, _goal_node]:
		for c in n.get_children():
			c.queue_free()
	for m in _mobs:
		if m != null and is_instance_valid(m):
			m.queue_free()
	_mobs.clear()
	_wall_tiles.clear()
	_hazard_tiles.clear()
	_furniture_cells.clear()

func _spawn_mobs() -> void:
	for m in _mobs:
		if m != null and is_instance_valid(m):
			m.queue_free()
	_mobs.clear()
	var m_data: Variant = null
	if MapaLivreScript.e_livre(_current_map_id):
		m_data = MapaLivreScript.MORADORES  # moram no mapa, com ou sem sequência
	else:
		var lvl = _conductor._preset if _conductor != null and _conductor._preset != null else null
		if lvl == null and not LevelManager.is_sandbox:
			lvl = LevelManager.get_current_level()
		if lvl != null:
			m_data = lvl.get("mobs_data")
	if m_data == null or not (m_data is Array):
		return
	for entry in m_data:
		var type = str(entry.get("type", ""))
		var grid: Vector2i = entry.get("grid", Vector2i.ZERO)
		var m_name = str(entry.get("name", ""))
		var mob_node = null
		match type:
			"cat":
				mob_node = CatMobScript.new()
			"dog":
				mob_node = DogMobScript.new()
			"pigeon":
				mob_node = PigeonMobScript.new()
			"canary":
				mob_node = CanaryMobScript.new()
			"pedestrian":
				mob_node = PedestrianMobScript.new()
			"postman":
				mob_node = PostmanMobScript.new()
			"baker":
				mob_node = BakerMobScript.new()
			_:
				mob_node = CatMobScript.new()
		mob_node.setup(grid, m_name)
		mob_node.scale = Vector2.ONE * float(entry.get("escala", 1.0))  # o nó todo, com a sombra
		add_child(mob_node)
		_mobs.append(mob_node)

## Bordas voltadas para a câmera (embaixo à esquerda e embaixo à direita na tela):
## bloqueiam como parede, mas não são desenhadas para não cobrir o personagem.
func _is_front_border(tile: Vector2i, map_size: Vector2i) -> bool:
	return tile.x == map_size.x - 1 or tile.y == map_size.y - 1

func _border_walls(s: Vector2i) -> Array[Vector2i]:
	var arr: Array[Vector2i] = []
	for x in range(s.x):
		arr.append(Vector2i(x, 0))
		arr.append(Vector2i(x, s.y - 1))
	for y in range(s.y):
		arr.append(Vector2i(0, y))
		arr.append(Vector2i(s.x - 1, y))
	return arr

func _spawn_contact_shadow(parent: Node2D, world_pos: Vector2, rx: float, ry: float, z_idx: int) -> Polygon2D:
	var sh := Polygon2D.new()
	var pts: Array[Vector2] = []
	for i in range(20):
		var a := TAU * float(i) / 20.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	sh.polygon = PackedVector2Array(pts)
	sh.color = Color(0.05, 0.03, 0.02, 0.30)
	sh.position = world_pos
	sh.z_index = z_idx
	parent.add_child(sh)
	return sh

## O retângulo do mundo que a sala desenha: piso, laje e a parede do fundo.
func _room_rect() -> Rect2:
	var map = MapPresets.by_id(_current_map_id)
	var first := Vector2i.ZERO
	var last := Vector2i(map.size.x - 2, map.size.y - 2)
	var headroom: float = BackWallScript.HEIGHT
	if MapaLivreScript.e_livre(_current_map_id):
		# No mapa grande o quadro é o cômodo onde Arthur está; numa porta, o de antes.
		var onde := MapaLivreScript.comodo_de(_character.grid_position)
		if not onde.is_empty():
			_camera_room = onde
		var comodo := MapaLivreScript.comodo(_camera_room)
		first = comodo.casas.position
		last = comodo.casas.end - Vector2i.ONE
		if not comodo.fundo:
			headroom = OPEN_AIR_HEADROOM
	var half := Vector2(TILE_WIDTH, TILE_HEIGHT) * 0.5
	var top: float = _character.grid_to_world(first).y - half.y - headroom
	var bottom: float = _character.grid_to_world(last).y + half.y
	var left: float = _character.grid_to_world(Vector2i(first.x, last.y)).x - half.x
	var right: float = _character.grid_to_world(Vector2i(last.x, first.y)).x + half.x
	return Rect2(left, top, right - left, bottom - top)

## Onde o cômodo é enquadrado, na tela. No geral, no tabuleiro. Na Prática Livre das telas altas a
## linha do instrumento tira 104 px do alto dele: nos cômodos com parede, o quadro de antes dela é
## mantido, só um pouco mais baixo. Assim o chão desce o que dá sem entrar nos controles e o resto é
## parede que passa por trás da faixa. No braço sobra altura, e nas telas baixas a faixa não tem a
## linha: nos dois o tabuleiro serve.
func _quadro_da_sala(board: Rect2) -> Rect2:
	if not LevelManager.is_sandbox or _layout.practice_compact \
			or InputModeSettings.mode == InputModeSettings.Mode.PITCH_SCROLL \
			or not MapaLivreScript.e_livre(_current_map_id) \
			or not MapaLivreScript.comodo(_camera_room).fundo:
		return board
	var linha := HudLayoutScript.TARGET + HudLayoutScript.PRACTICE_VAO
	# Com o teclado o "Ouvir de novo" começa na beira do tabuleiro: nada desce.
	var desce := 0.0 if InputModeSettings.mode == InputModeSettings.Mode.PIANO else CHAO_DESCE
	return Rect2(board.position - Vector2(0, linha - desce), board.size + Vector2(0, linha))

## A sala é enquadrada num quadro que não fica no meio da tela: a câmera se desloca o mesmo tanto
## para o lado contrário.
func _camera_target() -> Vector2:
	var zoom := _camera.zoom
	var board := board_rect()
	var sala := _room_rect()  # antes do quadro: é ela que diz em que cômodo Arthur está
	var quadro := _quadro_da_sala(board)
	var focus := CameraFramingScript.target(_character.position, sala, quadro.size / zoom)
	focus += (board.get_center() - quadro.get_center()) / zoom  # visto do meio do tabuleiro
	if MapaLivreScript.e_livre(_current_map_id):
		# Numa passagem comprida o cômodo enquadrado fica para trás: Arthur não sai do tabuleiro.
		var folga: Vector2 = board.size / zoom * 0.5 - SEEN_MARGIN
		focus = focus.clamp(_character.position - folga, _character.position + folga)
	return focus + (get_viewport_rect().size * 0.5 - board.get_center()) / zoom

## Acende o caminho e escurece o resto do piso.
func _light_the_path(path: Array, chapter) -> void:
	var lit := {}
	for cell: Vector2i in path:
		lit[cell] = true
	var factor := CorridorLightScript.factor_for(chapter if chapter != null else 0)
	var dim := Color(factor, factor, factor)
	for node in _floor_node.get_children():
		if node.has_meta("floor_cell"):
			node.modulate = Color.WHITE if lit.has(node.get_meta("floor_cell")) else dim

func _spawn_floor_tile(tile: Vector2i, theme, map_size: Vector2i = Vector2i.ZERO) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	if _current_map_id in ["quarto", "quarto_lullaby", "casa_estudio"]:
		_ensure_pipeline_data()
		var cell := PipelineAssets.floor_variant_for(tile.x, tile.y, _floor_wood_pools)
		var sprite := Sprite2D.new()
		sprite.texture = FLOOR_WOOD_ATLAS
		sprite.region_enabled = true
		sprite.region_rect = Rect2(cell.x * TILE_WIDTH, cell.y * TILE_HEIGHT, TILE_WIDTH, TILE_HEIGHT)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = center
		sprite.z_index = -100
		sprite.set_meta("floor_cell", tile)
		_floor_node.add_child(sprite)
	else:
		var base: Color = SceneryLookScript.floor_color(_current_map_id, theme.floor_a)
		# Um material só, com uma variação leve e fixa por casa (sem xadrez).
		var grain := float(((tile.x * 73856093) ^ (tile.y * 19349663)) & 3)
		var poly := Polygon2D.new()
		poly.polygon = _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
		poly.color = base.darkened(grain * 0.012)
		poly.position = center
		poly.z_index = -100
		poly.set_meta("floor_cell", tile)
		_floor_node.add_child(poly)
		# Costura sutil de ladrilho para dar leitura de grade isométrica 2:1
		var seam := Line2D.new()
		var dpts := _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
		seam.points = PackedVector2Array([dpts[0], dpts[1], dpts[2]])
		seam.width = 1.0
		seam.default_color = base.darkened(0.14)
		seam.position = center
		seam.z_index = -99
		seam.set_meta("floor_cell", tile)
		_floor_node.add_child(seam)

	# Espessura 3D de laje (diorama) nas bordas frontais externas da sala
	if map_size != Vector2i.ZERO:
		var hw := TILE_WIDTH * 0.5
		var hh := TILE_HEIGHT * 0.5
		var slab_h := 10.0
		if tile.y == map_size.y - 2:
			var slab_sw := Polygon2D.new()
			slab_sw.polygon = PackedVector2Array([
				Vector2(-hw, 0.0),
				Vector2(0.0, hh),
				Vector2(0.0, hh + slab_h),
				Vector2(-hw, slab_h),
			])
			slab_sw.color = theme.floor_b.darkened(0.32)
			slab_sw.position = center
			slab_sw.z_index = -101
			_floor_node.add_child(slab_sw)
		if tile.x == map_size.x - 2:
			var slab_se := Polygon2D.new()
			slab_se.polygon = PackedVector2Array([
				Vector2(0.0, hh),
				Vector2(hw, 0.0),
				Vector2(hw, slab_h),
				Vector2(0.0, hh + slab_h),
			])
			slab_se.color = theme.floor_b.darkened(0.46)
			slab_se.position = center
			slab_se.z_index = -101
			_floor_node.add_child(slab_se)

func _attach_procedural_furniture(host_sprite: Sprite2D, p_type: String, local_offset: Vector2 = Vector2.ZERO) -> void:
	host_sprite.self_modulate.a = 0.0 if use_procedural_furniture else 1.0
	var proc := ProceduralFurniture25DScript.new()
	proc.setup(p_type)
	proc.position = local_offset
	proc.visible = use_procedural_furniture
	host_sprite.add_child(proc)

func _spawn_pipeline_prop(parent: Node2D, prop_id: String, texture: Texture2D, origin: Vector2i, shadow_rx: float = 20.0, shadow_ry: float = 10.0) -> Sprite2D:
	_ensure_pipeline_data()
	var info := PipelineAssets.prop_info(prop_id, _pipeline_manifest)
	var world_center := PipelineAssets.footprint_world_center(origin, info.footprint, _character.grid_to_world)
	var z_idx := PipelineAssets.footprint_z_index(origin, info.footprint, _character.grid_to_world)
	_spawn_contact_shadow(_floor_node, world_center + Vector2(0, 1), shadow_rx, shadow_ry, -95)
	var sprite := PipelineAssets.make_prop_sprite(texture, info.pivot, world_center, z_idx)
	sprite.name = "Prop_" + prop_id
	parent.add_child(sprite)
	for x in range(info.footprint.x):
		for y in range(info.footprint.y):
			_furniture_cells[origin + Vector2i(x, y)] = true
	return sprite

func _spawn_quarto_furniture() -> void:
	if _current_map_id == "quarto_lullaby":
		# Cama 2x1 no canto, em (1, 7) e (2, 7), longe do caminho da 1.2
		var bed := _spawn_pipeline_prop(_walls_node, "bed_single", BED_PROP, Vector2i(1, 7), 34.0, 17.0)
		_attach_procedural_furniture(bed, "bed", Vector2.ZERO)

		# Cômoda ao lado da cama em (1, 6)
		var dresser := _spawn_pipeline_prop(_walls_node, "dresser", DRESSER_PROP, Vector2i(1, 6), 20.0, 10.0)
		_attach_procedural_furniture(dresser, "nightstand", Vector2.ZERO)

		# Chinelos aos pés da cama em (3, 7)
		var slippers := Sprite2D.new()
		slippers.texture = SLIPPERS_PROP
		slippers.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slippers.scale = Vector2(0.55, 0.55)
		slippers.position = _character.grid_to_world(Vector2i(3, 7)) + Vector2(6, -6)
		slippers.z_index = int(_character.grid_to_world(Vector2i(3, 7)).y) - 2
		_floor_node.add_child(slippers)
		_furniture_cells[Vector2i(3, 7)] = true
		return

	# Móveis do quarto nos 8 tiles já bloqueados por _quarto_walls()
	_spawn_pipeline_prop(_walls_node, "coat_rack", COAT_RACK_PROP, Vector2i(1, 1), 14.0, 7.0)
	_spawn_pipeline_prop(_walls_node, "wardrobe", WARDROBE_PROP, Vector2i(2, 1), 22.0, 11.0)
	_spawn_pipeline_prop(_walls_node, "dresser", DRESSER_PROP, Vector2i(3, 1), 20.0, 10.0)
	_spawn_pipeline_prop(_walls_node, "armchair", ARMCHAIR_PROP, Vector2i(3, 2), 20.0, 10.0)
	_spawn_pipeline_prop(_walls_node, "mirror", MIRROR_PROP, Vector2i(1, 2), 16.0, 8.0)
	_spawn_pipeline_prop(_walls_node, "blanket_folded", BLANKET_PROP, Vector2i(2, 2), 16.0, 8.0)
	var bed := _spawn_pipeline_prop(_walls_node, "bed_single", BED_PROP, Vector2i(1, 3), 34.0, 17.0)
	_attach_procedural_furniture(bed, "bed", Vector2.ZERO)

	# Chinelos aos pés da cama em (2, 4) com escala proporcional aos pés do velhinho
	var slippers := Sprite2D.new()
	slippers.texture = SLIPPERS_PROP
	slippers.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slippers.scale = Vector2(0.55, 0.55)
	slippers.position = _character.grid_to_world(Vector2i(2, 4)) + Vector2(6, -6)
	slippers.z_index = int(_character.grid_to_world(Vector2i(2, 4)).y) - 2
	_floor_node.add_child(slippers)
	_furniture_cells[Vector2i(2, 4)] = true

func _spawn_banheiro_furniture() -> void:
	# Vaso Sanitário em (7, 1)
	var t_pos: Vector2 = _character.grid_to_world(Vector2i(7, 1))
	_spawn_contact_shadow(_floor_node, t_pos + Vector2(0, 2), 16.0, 8.0, -95)
	var toilet := Sprite2D.new()
	toilet.texture = TOILET_PROP
	toilet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	toilet.position = t_pos + Vector2(0, -10)
	toilet.z_index = int(t_pos.y)
	_walls_node.add_child(toilet)

	# Banheira clássica ocupando área (1, 1)..(2, 2)
	var tub_center: Vector2 = (_character.grid_to_world(Vector2i(1, 1)) + _character.grid_to_world(Vector2i(2, 2))) * 0.5
	_spawn_contact_shadow(_floor_node, tub_center + Vector2(0, 4), 34.0, 17.0, -95)
	var tub := Sprite2D.new()
	tub.texture = BATHTUB_PROP
	tub.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tub.position = tub_center + Vector2(0, -10)
	tub.z_index = int(_character.grid_to_world(Vector2i(2, 2)).y)
	_walls_node.add_child(tub)

	# Tapete antiderrapante em (6, 4)
	var mat := Sprite2D.new()
	mat.texture = BATH_MAT_PROP
	mat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mat.position = _character.grid_to_world(Vector2i(6, 4))
	mat.z_index = int(_character.grid_to_world(Vector2i(6, 4)).y) - 2
	_floor_node.add_child(mat)
	for cell in [Vector2i(7, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(6, 4)]:
		_furniture_cells[cell] = true

func _spawn_sala_furniture() -> void:
	# Poltrona aconchegante em (1, 4)
	_spawn_armchair(Vector2i(1, 4))
	# Mesa de centro com livro e chá em (4, 6)
	_spawn_coffee_table(Vector2i(4, 6))
	# Estante / cômoda em (10, 3)
	_spawn_dresser(Vector2i(10, 3))
	# Tapete com ponta dobrada (obstáculo de tropeço) em (5, 7)
	_spawn_rug(Vector2i(5, 7))

func _spawn_back_wall(tile: Vector2i, theme) -> void:
	var colors: Array = SceneryLookScript.wall_colors(_current_map_id, theme)
	var opening: String = SceneryLookScript.opening(_current_map_id, tile)
	var node := Node2D.new()
	node.position = _character.grid_to_world(tile)
	node.z_index = int(node.position.y)
	node.set_meta("wall_cell", tile)
	node.set_meta("wall_height", BackWallScript.HEIGHT)
	BackWallScript.draw(node, "y" if tile.y == 0 else "x", colors, opening)
	_walls_node.add_child(node)

func _spawn_wall_visual(tile: Vector2i, theme) -> void:
	# As paredes do fundo se encontram no vértice do canto: a casa (0, 0) fica de fora.
	if tile == Vector2i.ZERO:
		return
	if tile.x == 0 or tile.y == 0:
		_spawn_back_wall(tile, theme)
		return
	if _current_map_id == "quarto":
		# Cama e criado-mudo são desenhados com seus sprites em _spawn_quarto_furniture
		if tile in [Vector2i(1,1), Vector2i(2,1), Vector2i(1,2), Vector2i(2,2), Vector2i(1,3), Vector2i(2,3), Vector2i(3,1), Vector2i(3,2)]:
			return
		var center: Vector2 = _character.grid_to_world(tile)
		var wall_sprite := Sprite2D.new()
		wall_sprite.texture = WALL_WOOD_QUARTO
		wall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wall_sprite.position = center + Vector2(0, -20)
		wall_sprite.z_index = int(center.y)
		_walls_node.add_child(wall_sprite)
		return
	if _current_map_id == "banheiro":
		if tile in [Vector2i(1,1), Vector2i(2,1), Vector2i(1,2), Vector2i(7,1), Vector2i(7,2), Vector2i(8,1), Vector2i(3,1)]:
			return
	if _current_map_id == "sala":
		if tile in [Vector2i(1,1), Vector2i(1,4), Vector2i(4,6), Vector2i(10,2), Vector2i(10,3), Vector2i(10,4), Vector2i(10,5), Vector2i(3,8), Vector2i(4,8), Vector2i(5,8)]:
			return
	var center: Vector2 = _character.grid_to_world(tile)
	var node := Node2D.new()
	node.position = center
	node.z_index = int(center.y)
	node.set_meta("wall_cell", tile)
	node.set_meta("wall_height", WALL_HEIGHT)
	var hw := TILE_WIDTH * 0.5
	var hh := TILE_HEIGHT * 0.5
	var skirt_h := 5.0

	# Face Sul-Oeste (esquerda — iluminada, 100% de wall_front)
	var left_face := Polygon2D.new()
	left_face.polygon = PackedVector2Array([
		Vector2(-hw, -WALL_HEIGHT),
		Vector2(0.0, hh - WALL_HEIGHT),
		Vector2(0.0, hh),
		Vector2(-hw, 0.0),
	])
	left_face.color = theme.wall_front
	node.add_child(left_face)

	# Rodapé Sul-Oeste
	var skirt_l := Polygon2D.new()
	skirt_l.polygon = PackedVector2Array([
		Vector2(-hw, -skirt_h),
		Vector2(0.0, hh - skirt_h),
		Vector2(0.0, hh),
		Vector2(-hw, 0.0),
	])
	skirt_l.color = theme.wall_outline.lightened(0.14)
	node.add_child(skirt_l)

	# Face Sul-Leste (direita — em sombra, escurecida em 18%)
	var right_face := Polygon2D.new()
	right_face.polygon = PackedVector2Array([
		Vector2(0.0, hh - WALL_HEIGHT),
		Vector2(hw, -WALL_HEIGHT),
		Vector2(hw, 0.0),
		Vector2(0.0, hh),
	])
	right_face.color = theme.wall_front.darkened(0.18)
	node.add_child(right_face)

	# Rodapé Sul-Leste
	var skirt_r := Polygon2D.new()
	skirt_r.polygon = PackedVector2Array([
		Vector2(0.0, hh - skirt_h),
		Vector2(hw, -skirt_h),
		Vector2(hw, 0.0),
		Vector2(0.0, hh),
	])
	skirt_r.color = theme.wall_outline
	node.add_child(skirt_r)

	# Topo isométrico (losango elevado por WALL_HEIGHT)
	var top := Polygon2D.new()
	top.polygon = _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
	top.color = theme.wall_top
	top.position = Vector2(0, -WALL_HEIGHT)
	node.add_child(top)

	# Highlight interno na aresta frontal superior (1px claro)
	var crest := Line2D.new()
	crest.points = PackedVector2Array([
		Vector2(-hw + 1.0, -WALL_HEIGHT),
		Vector2(0.0, hh - WALL_HEIGHT - 0.5),
		Vector2(hw - 1.0, -WALL_HEIGHT),
	])
	crest.width = 1.0
	crest.default_color = theme.wall_top.lightened(0.16)
	node.add_child(crest)

	# Contorno do topo e da quina vertical
	var outline := Line2D.new()
	var pts := _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
	var pts_closed: Array[Vector2] = []
	for p in pts:
		pts_closed.append(p)
	pts_closed.append(pts[0])
	outline.points = PackedVector2Array(pts_closed)
	outline.width = 1.0
	outline.default_color = theme.wall_outline
	outline.position = Vector2(0, -WALL_HEIGHT)
	node.add_child(outline)
	_walls_node.add_child(node)

func _spawn_goal_marker(tile: Vector2i, theme) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	var poly := Polygon2D.new()
	poly.polygon = _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
	poly.color = theme.goal_marker_color
	poly.position = center
	poly.z_index = int(center.y) - 2
	_goal_node.add_child(poly)
	_goal_diamond_marker = poly
	var tw := poly.create_tween().set_loops()
	tw.tween_property(poly, "modulate:a", 0.5, 1.0)
	tw.tween_property(poly, "modulate:a", 1.0, 1.0)
	_spawn_goal_prop(center)
	_spawn_goal_audio_beacon(center)
	_goal_beacon.goal_grid = tile

func _load_prop_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res != null:
			return res
	var global_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(global_path)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null

func _spawn_goal_prop(center: Vector2) -> void:
	# No mapa grande o objetivo é o losango e o som: os objetos já estão no cômodo.
	if MapaLivreScript.e_livre(_current_map_id):
		return
	_spawn_contact_shadow(_goal_node, center + Vector2(0, 2), 20.0, 10.0, int(center.y) - 1)
	if _current_map_id in ["quarto", "casa_estudio"]:
		_ensure_pipeline_data()
		var dresser_info := PipelineAssets.prop_info("dresser", _pipeline_manifest)
		var dresser := PipelineAssets.make_prop_sprite(DRESSER_PROP, dresser_info.pivot, center, int(center.y))
		_goal_node.add_child(dresser)
		var radio_info := PipelineAssets.prop_info("radio", _pipeline_manifest)
		var radio := PipelineAssets.make_prop_sprite(RADIO_PROP, radio_info.pivot, center + Vector2(0, -30), int(center.y) + 1)
		_attach_procedural_furniture(radio, "radio", Vector2(0, 30))
		_goal_node.add_child(radio)
		return
	elif _current_map_id == "quarto_lullaby":  # 1.2: a gaveta da receita
		_ensure_pipeline_data()
		var drawer_info := PipelineAssets.prop_info("dresser", _pipeline_manifest)
		_goal_node.add_child(PipelineAssets.make_prop_sprite(DRESSER_PROP, drawer_info.pivot, center, int(center.y)))
		return
	elif _current_map_id == "banheiro":
		var sink := Sprite2D.new()
		sink.texture = SINK_PROP
		sink.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sink.position = center + Vector2(0, -14)
		sink.z_index = int(center.y)
		_attach_procedural_furniture(sink, "sink", Vector2(0, 14))
		_goal_node.add_child(sink)
		return
	elif _current_map_id in ["sala", "casa_cozinha"]:
		var clock := Sprite2D.new()
		clock.texture = CLOCK_PROP
		clock.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clock.position = center + Vector2(0, -28)
		clock.z_index = int(center.y)
		_attach_procedural_furniture(clock, "clock", Vector2(0, 28))
		_goal_node.add_child(clock)
		return

	var prop_path: String = ""
	var offset := Vector2.ZERO
	# Nos cadernos o cômodo sai das notas; o objeto é o da música (Cadernos.CASA).
	var cenario := Cadernos.cenario_do_mapa(_current_map_id)
	if OBJETOS_DOS_CADERNOS.has(cenario):
		_ensure_pipeline_data()
		var movel: Array = OBJETOS_DOS_CADERNOS[cenario]
		var info := PipelineAssets.prop_info(movel[0], _pipeline_manifest)
		_goal_node.add_child(PipelineAssets.make_prop_sprite(movel[1], info.pivot, center, int(center.y)))
		return
	match cenario:
		"caderno_abajur":
			prop_path = "res://assets/sprites/furniture/nightstand_lamp_48x64.png"
			offset = Vector2(0, -20)
		"jardim_portao":
			prop_path = "res://assets/sprites/props/iron_gate_48x64.png"
			offset = Vector2(0, -20)
		"padaria_calcada":
			prop_path = "res://assets/sprites/props/bakery_counter_64x48.png"
			offset = Vector2(0, -16)
		"praca_chafariz":
			prop_path = "res://assets/sprites/props/fountain_stone_64x64.png"
			offset = Vector2(0, -24)
		"largo_matriz":
			prop_path = "res://assets/sprites/props/church_portal_64x80.png"
			offset = Vector2(0, -30)
		"arcade_s1_vento":
			prop_path = "res://assets/sprites/props/window_breeze_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s1_oculos":
			prop_path = "res://assets/sprites/props/reading_desk_56x48.png"
			offset = Vector2(0, -16)
		"arcade_s1_planta":
			prop_path = "res://assets/sprites/props/hanging_fern_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s1_louca":
			prop_path = "res://assets/sprites/props/porcelain_cupboard_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s2_gato":
			prop_path = "res://assets/sprites/props/yarn_basket_40x36.png"
			offset = Vector2(0, -10)
		"arcade_s2_valsa":
			prop_path = "res://assets/sprites/props/broom_bucket_36x48.png"
			offset = Vector2(0, -16)
		"arcade_s2_chaves":
			prop_path = "res://assets/sprites/props/hallway_stand_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s2_pendulo":
			prop_path = "res://assets/sprites/furniture/clock_grandfather_32x80.png"
			offset = Vector2(0, -28)
		"praia_mirante":
			prop_path = "res://assets/sprites/props/seaside_bench_56x40.png"
			offset = Vector2(0, -12)
		"estacao_plataforma":
			prop_path = "res://assets/sprites/props/station_lantern_40x64.png"
			offset = Vector2(0, -22)
		"estudio_conservatorio":
			prop_path = "res://assets/sprites/props/cello_stand_48x64.png"
			offset = Vector2(0, -20)
		"teatro_palco":
			prop_path = "res://assets/sprites/props/wind_chimes_stand_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s3_carteiro":
			prop_path = "res://assets/sprites/props/iron_gate_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s3_cha":
			prop_path = "res://assets/sprites/props/porcelain_cupboard_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s3_moedor":
			prop_path = "res://assets/sprites/props/reading_desk_56x48.png"
			offset = Vector2(0, -16)
		"arcade_s3_chaleira":
			prop_path = "res://assets/sprites/props/porcelain_cupboard_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s4_vento":
			prop_path = "res://assets/sprites/props/window_breeze_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s5_sanfona":
			prop_path = "res://assets/sprites/props/bakery_counter_64x48.png"
			offset = Vector2(0, -16)

	if not prop_path.is_empty():
		var tex = _load_prop_texture(prop_path)
		if tex != null:
			var sprite := Sprite2D.new()
			sprite.texture = tex
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.position = center + offset
			sprite.z_index = int(center.y)
			_goal_node.add_child(sprite)

func _spawn_thematic_scenery_furniture() -> void:
	match _current_map_id:
		"estudio_conservatorio":
			_spawn_armchair(Vector2i(1, 2))
		# 1.1 e 1.3: nos cantos, onde nada tapa quem anda
		"casa_estudio":
			_spawn_pipeline_prop(_walls_node, "coat_rack", COAT_RACK_PROP, Vector2i(1, 1), 14.0, 7.0)
			_spawn_pipeline_prop(_walls_node, "wardrobe", WARDROBE_PROP, Vector2i(2, 1), 22.0, 11.0)
			_spawn_pipeline_prop(_walls_node, "bed_single", BED_PROP, Vector2i(7, 2), 34.0, 17.0)
			_spawn_armchair(Vector2i(8, 4))
			_spawn_dresser(Vector2i(9, 4))
			_spawn_pipeline_prop(_walls_node, "mirror", MIRROR_PROP, Vector2i(1, 10), 16.0, 8.0)
			_spawn_pipeline_prop(_walls_node, "blanket_folded", BLANKET_PROP, Vector2i(1, 9), 16.0, 8.0)
		"casa_cozinha":
			_spawn_dresser(Vector2i(1, 2))
			_spawn_coffee_table(Vector2i(6, 3))
			_spawn_armchair(Vector2i(1, 8))
			_spawn_rug(Vector2i(1, 11))

func _spawn_armchair(grid: Vector2i) -> void:
	_spawn_pipeline_prop(_walls_node, "armchair", ARMCHAIR_PROP, grid, 20.0, 10.0)

func _spawn_coffee_table(grid: Vector2i) -> void:
	var pos: Vector2 = _character.grid_to_world(grid)
	_spawn_contact_shadow(_floor_node, pos + Vector2(0, 2), 24.0, 12.0, -95)
	var table := Sprite2D.new()
	table.texture = COFFEE_TABLE_PROP
	table.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	table.position = pos + Vector2(0, -8)
	table.z_index = int(pos.y)
	_walls_node.add_child(table)
	_furniture_cells[grid] = true

func _spawn_dresser(grid: Vector2i) -> void:
	_spawn_pipeline_prop(_walls_node, "dresser", DRESSER_PROP, grid, 20.0, 10.0)

func _spawn_rug(grid: Vector2i) -> void:
	var rug := Sprite2D.new()
	rug.texture = RUG_FOLDED_PROP
	rug.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rug.position = _character.grid_to_world(grid)
	rug.z_index = int(_character.grid_to_world(grid).y) - 2
	_floor_node.add_child(rug)
	_furniture_cells[grid] = true

func _spawn_goal_audio_beacon(pos: Vector2) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.queue_free()
		_goal_beacon = null
	_goal_beacon = GOAL_AUDIO_BEACON_SCENE.instantiate()
	_goal_beacon.position = pos
	var sound_id := "radio"
	var lvl = _conductor._preset if _conductor != null and _conductor._preset != null else null
	if lvl == null and not LevelManager.is_sandbox:
		lvl = LevelManager.get_current_level()
	if MapaLivreScript.e_livre(_current_map_id):
		sound_id = MapaLivreScript.SEQUENCIAS[_current_map_id].som
	elif lvl != null and not str(lvl.get("beacon_sound_id")).is_empty():
		sound_id = str(lvl.get("beacon_sound_id"))
	elif _current_map_id == "quarto_lullaby":
		sound_id = "music_box"
	elif _current_map_id == "banheiro":
		sound_id = "drip"
	elif _current_map_id == "sala":
		sound_id = "clock"
	_goal_beacon.setup(sound_id)
	_goal_node.add_child(_goal_beacon)

func _diamond_polygon(w: int, h: int) -> PackedVector2Array:
	var hw := w * 0.5
	var hh := h * 0.5
	return PackedVector2Array([
		Vector2(0, -hh),
		Vector2(hw,  0),
		Vector2(0,  hh),
		Vector2(-hw, 0),
	])

func _process(delta: float) -> void:
	_update_clock_label()
	var alpha := 1.0 - pow(0.9, delta * 60.0)
	var target_cam_pos := _camera_target()
	_camera.position = _camera.position.lerp(target_cam_pos, alpha)
	if _vision_overlay != null and is_instance_valid(_vision_overlay):
		var screen_pos: Vector2 = _character.get_global_transform_with_canvas().origin
		var vp_size: Vector2 = get_viewport_rect().size
		_vision_overlay.update_character_screen_position(screen_pos, vp_size)
		var ahead: Vector2i = _character.grid_position + _character._last_direction
		_vision_overlay.update_facing(
			_character.grid_to_world(ahead) - _character.grid_to_world(_character.grid_position))
		var is_moving: bool = (_character.state == _character.State.WALK or _character.state == _character.State.RUN or (_character._tween != null and _character._tween.is_valid() and _character._tween.is_running()))
		_vision_overlay.update_motion(is_moving, delta)
	_ver_arthur_pelo_objeto()
	if _shake_remaining > 0.0:
		_shake_remaining = max(0.0, _shake_remaining - delta)
		var t := _shake_remaining / SHAKE_DURATION
		var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * SHAKE_INTENSITY * t
		_camera.offset = offset
	elif _camera.offset != Vector2.ZERO:
		_camera.offset = Vector2.ZERO

## Nos cadernos o caminho sai das notas e passa pelo objetivo, e por trás dele, antes do fim:
## desenhado por cima de Arthur, ou com ele dentro, o objeto fica translúcido.
func _ver_arthur_pelo_objeto() -> void:
	if not _current_map_id.begins_with(Cadernos.PREFIXO_DO_MAPA):
		return
	var corpo := Rect2(_character.position + CORPO_DE_ARTHUR.position, CORPO_DE_ARTHUR.size)
	# Arthur é desenhado um acima da altura dos pés: na casa do objeto, ele fica na frente.
	var pes := int(_character.position.y)
	for objeto in _goal_node.get_children():
		if objeto is Sprite2D:
			var cobre: bool = objeto.z_index >= pes and (objeto.transform * objeto.get_rect()).intersects(corpo)
			objeto.modulate.a = ALFA_SOBRE_ARTHUR if cobre else 1.0

func _on_character_blocked(dir: Vector2i, reason: int) -> void:
	if _character_portrait != null:
		if reason == _character.TripReason.NOTE_MISS:
			_character_portrait.on_note_miss()
		else:
			_character_portrait.on_wall_bump()
	if reason == _character.TripReason.WALL:
		if _conductor != null:
			_conductor.record_wall_bump()
	_shake_remaining = SHAKE_DURATION
	_flash_screen()
	var sfx: Callable = AudioManager.play_collision_sfx
	if reason == _character.TripReason.NOTE_MISS \
			and not _wall_tiles.get(_character.grid_position + dir, false):
		sfx = AudioManager.play_note_miss_sfx  # não há nada ali: só perdeu o pé
	# Delay no SFX: a nota que o jogador tocou (0,6s) precisa ser ouvida antes, senão
	# ele a mascara (AudioManager serializa playback a um único player ativo).
	get_tree().create_timer(COLLISION_SFX_DELAY).timeout.connect(sfx)

func _flash_screen() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_screen_flash, "color:a", FLASH_PEAK_ALPHA, FLASH_DURATION * 0.3)
	_flash_tween.tween_property(_screen_flash, "color:a", 0.0, FLASH_DURATION * 0.7)

func _on_cane_tapped(world_pos: Vector2, note_key: String) -> void:
	var note_color: Color = Color(0.92, 0.85, 0.65, 1.0)
	if not note_key.is_empty() and NoteMapping.NOTES.has(note_key):
		note_color = NoteMapping.color_for(note_key)
	if _character_portrait != null and _character_portrait.has_method("on_cane_tap"):
		_character_portrait.on_cane_tap(note_color)
	if _vision_overlay != null and is_instance_valid(_vision_overlay):
		_vision_overlay.pulse_motion_clarity(0.45)
	for mob in _mobs:
		if mob != null and is_instance_valid(mob):
			mob.on_cane_tap(world_pos, note_key)

## Duração, em ms, do toque de vibração em cada marco do pulo: leve na decolagem, firme na aterrissagem.
const JUMP_TAP_MS := { &"takeoff": 20, &"landing": 40 }

## Decolagem e aterrissagem do pulo: um som e um toque de vibração em cada. Os dois são só reforço
## (o locutor e a tela continuam iguais); a chave "Vibração" dos Ajustes desliga o toque.
func _on_jump_beat(kind: StringName) -> void:
	AudioManager.play_jump_beat_sfx(kind)
	_vibrate_for_jump(kind)

## Devolve se vibrou (falso com a chave desligada ou para um marco desconhecido).
func _vibrate_for_jump(kind: StringName) -> bool:
	if not JUMP_TAP_MS.has(kind):
		return false
	return Vibracao.vibrar(JUMP_TAP_MS[kind])

func _on_character_moved(new_grid_pos: Vector2i) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.on_player_moved(new_grid_pos)
	for mob in _mobs:
		if mob != null and is_instance_valid(mob):
			mob.on_player_moved(new_grid_pos)

func _on_tactile_pulse_requested(world_pos: Vector2, grid_pos: Vector2i, _facing: Vector2i) -> void:
	AudioManager.play_cane_tap_sfx()
	var ripple = TactileRippleScript.new()
	ripple.position = world_pos
	add_child(ripple)
	for mob in _mobs:
		if mob != null and is_instance_valid(mob):
			mob.on_tactile_pulse(world_pos, grid_pos)
	var show_outlines: bool = true
	if _conductor != null and _conductor._preset != null and _conductor._preset.get("show_obstacle_outlines") != null:
		show_outlines = bool(_conductor._preset.get("show_obstacle_outlines"))
	if show_outlines and not _is_blackout():
		_highlight_nearby_obstacles(grid_pos, 3)

func _highlight_nearby_obstacles(center_grid: Vector2i, radius: int) -> void:
	for tile in _wall_tiles.keys():
		if abs(tile.x - center_grid.x) <= radius and abs(tile.y - center_grid.y) <= radius:
			_spawn_obstacle_highlight(tile)
	for tile in _hazard_tiles.keys():
		if abs(tile.x - center_grid.x) <= radius and abs(tile.y - center_grid.y) <= radius:
			_spawn_obstacle_highlight(tile, true)

## `floor_only`: o bueiro não tem altura, o eco contorna a boca, rente ao chão e sob Arthur.
func _spawn_obstacle_highlight(tile: Vector2i, floor_only := false) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	var echo_node := Node2D.new()
	echo_node.set_meta("echo_cell", tile)
	echo_node.position = center
	echo_node.z_index = HOLE_Z + 1 if floor_only else int(center.y) + 50

	var pts := _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
	var pts_closed: Array[Vector2] = []
	for p in pts:
		pts_closed.append(p)
	pts_closed.append(pts[0])

	# Losango da base no piso (no bueiro, o contorno da boca)
	var base_ring := Line2D.new()
	var outline := _ellipse(HOLE_RADII + Vector2(5.0, 2.5))
	outline.append(outline[0])
	base_ring.points = outline if floor_only else PackedVector2Array(pts_closed)
	base_ring.width = 3.0 if floor_only else 2.0
	base_ring.default_color = Color(0.55, 0.96, 1.0, 0.92) if floor_only else Color(0.35, 0.92, 1.0, 0.65)
	echo_node.add_child(base_ring)

	# Na borda da frente (sem parede desenhada) o eco fica só no chão, para não cobrir a visão.
	if not floor_only and not _is_front_border(tile, MapPresets.by_id(_current_map_id).size):
		# Losango do topo elevado (silhueta 2D isométrica da parede/obstáculo)
		var top_ring := Line2D.new()
		top_ring.points = PackedVector2Array(pts_closed)
		top_ring.width = 2.5
		top_ring.default_color = Color(0.55, 0.96, 1.0, 0.92)
		top_ring.position = Vector2(0, -WALL_HEIGHT)
		echo_node.add_child(top_ring)

		# Arestas verticais frontais do prisma 2D (Oeste, Sul, Leste)
		var hw := TILE_WIDTH * 0.5
		var hh := TILE_HEIGHT * 0.5
		for v_pt in [Vector2(-hw, 0.0), Vector2(0.0, hh), Vector2(hw, 0.0)]:
			var pillar := Line2D.new()
			pillar.points = PackedVector2Array([v_pt, v_pt + Vector2(0.0, -WALL_HEIGHT)])
			pillar.width = 1.8
			pillar.default_color = Color(0.45, 0.94, 1.0, 0.75)
			echo_node.add_child(pillar)

	add_child(echo_node)
	var tw := echo_node.create_tween()
	tw.tween_property(echo_node, "modulate:a", 0.0, 2.5)
	tw.tween_callback(echo_node.queue_free)

func _on_listening_focus_requested(world_pos: Vector2) -> void:
	if _character_portrait != null:
		_character_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, 2.5)
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.pulse_now()
	var map = MapPresets.by_id(_current_map_id)
	var goal_world: Vector2 = _character.grid_to_world(map.goal_grid) if map != null else (_goal_beacon.position if _goal_beacon != null else world_pos)
	var show_cues: bool = true
	if _conductor != null and _conductor._preset != null and _conductor._preset.get("show_visual_cues") != null:
		show_cues = bool(_conductor._preset.get("show_visual_cues"))
	if show_cues:
		var guide = AcousticFocusGuideScript.new()
		guide.setup(goal_world, world_pos)
		add_child(guide)
	if _conductor != null and _conductor._timer != null and not _conductor._timer.is_stopped() and not _conductor._timer.paused:
		_conductor._timer.paused = true
		get_tree().create_timer(2.5).timeout.connect(func():
			if _conductor != null and _conductor._timer != null and is_instance_valid(_conductor._timer):
				_conductor._timer.paused = false
		)
