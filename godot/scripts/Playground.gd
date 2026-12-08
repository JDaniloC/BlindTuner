extends Node2D
## Cena raiz. Chão/paredes procedurais + loop de jogo (Conductor + GameHUD).

const COLOR_SCREEN_SCENE := preload("res://scenes/ColorSchemeScreen.tscn")
const PAUSE_MODAL_SCENE := preload("res://scenes/PauseModal.tscn")
const VICTORY_MODAL_SCENE := preload("res://scenes/VictoryModal.tscn")
const STORY_INTRO_MODAL_SCENE := preload("res://scenes/StoryIntroModal.tscn")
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

var _color_screen: Control = null
var _pause_modal: Control = null
var _victory_modal: Control = null
var _story_intro_modal: Control = null
var _goal_beacon: Node2D = null
var _goal_diamond_marker: Polygon2D = null
var _vision_overlay: CanvasLayer = null
var _mobs: Array = []
@export var use_procedural_furniture: bool = false

@onready var _character: Node2D = $Character
@onready var _joystick: Control = $UI/DirectionJoystick
@onready var _character_portrait: Control = $UI/CharacterPortrait
@onready var _note_panel: PanelContainer = $UI/NotePanel
@onready var _floor_node: Node2D = $Floor
@onready var _walls_node: Node2D = $Walls
@onready var _camera: Camera2D = $Camera2D
@onready var _screen_flash: ColorRect = $UI/ScreenFlash
@onready var _conductor: Node = $Conductor
@onready var _hud: Control = $UI/GameHUD
@onready var _special_actions: Control = $UI/SpecialActionPanel
@onready var _piano_input: Control = $UI/PianoInput
@onready var _pitch_scroll_input: Control = $UI/PitchScrollInput
@onready var _goal_node: Node2D = $Goal
var _current_map_id: String = ""
## Melodia para a qual o corredor da sala atual foi montado (vazia: sala sem corredor).
var _built_notes: Array = []
## Casas ocupadas pelo corredor (não inclui as paredes do mapa nem a borda).
var _corridor_cells: Array[Vector2i] = []
var _last_triggered_note: String = ""
var _joystick_default_filter: int
var _special_actions_default_filter: int
var _piano_input_default_filter: int
var _pitch_scroll_input_default_filter: int

const TILE_WIDTH := 64
const TILE_HEIGHT := 32
const WALL_HEIGHT := 32
## Obstáculo do corredor é baixo: cercando Arthur, um bloco alto o esconderia.
const OBSTACLE_HEIGHT := 10
## Pulso sem informação de nota, para os níveis "só som".
const NEUTRAL_PULSE_COLOR := Color(0.75, 0.94, 1.0)
## Pausa para o jogador entender que o tempo acabou antes de a cena recomeçar.
const TIME_UP_RESTART_SEC := 2.0
## Relógio provisório (o desenho em cartolina da HUD ainda é pendência).
var _clock_label: Label = null
var _time_up_generation: int = 0

const SHAKE_INTENSITY := 8.0
const SHAKE_DURATION := 0.25
const FLASH_PEAK_ALPHA := 0.45
const FLASH_DURATION := 0.18
# Atrasa o SFX de colisão para não mascarar a nota tocada pelo jogador.
# A nota dura NOTE_DURATION_SEC=0.6s; 0.5s deixa o pitch ser percebido antes do "erro".
const COLLISION_SFX_DELAY := 0.5

## Deslocamento vertical da câmera para centralizar a visão do personagem na janela
## útil da sala isométrica (entre a barra superior Y=252 e os controles da base Y=889).
## Em zoom 1.6x, 42px no mundo correspondem a ~67px na tela (640 - 67 = 573px,
## o centro exato da janela desobstruída).
const CAMERA_VIEWPORT_OFFSET_Y := 42.0

var _wall_tiles: Dictionary = {}
var _pipeline_manifest: Dictionary = {}
var _floor_wood_pools: Dictionary = {}


func _ensure_pipeline_data() -> void:
	if _pipeline_manifest.is_empty():
		_pipeline_manifest = PipelineAssets.load_manifest()
		_floor_wood_pools = PipelineAssets.floor_pools_from_manifest(_pipeline_manifest)
var _shake_remaining := 0.0
var _flash_tween: Tween

func _ready() -> void:
	$UI.layer = 10
	_joystick_default_filter = _joystick.mouse_filter
	_special_actions_default_filter = _special_actions.mouse_filter
	_piano_input_default_filter = _piano_input.mouse_filter
	_pitch_scroll_input_default_filter = _pitch_scroll_input.mouse_filter
	# Sala inicial = primeiro mapa (quarto). Será re-buildada se o usuário
	# selecionar outro preset com map_id diferente.
	var first_map = MapPresets.ALL[0]
	_current_map_id = first_map.id
	_build_room()
	_character.grid_position = first_map.start_grid
	_character.blocked_tiles = _wall_tiles
	_character.position = _character.grid_to_world(first_map.start_grid)
	_camera.position = _character.position + Vector2(0.0, CAMERA_VIEWPORT_OFFSET_Y)
	_character.blocked.connect(_on_character_blocked)
	_character.moved.connect(_on_character_moved)
	_character.trip_state_changed.connect(_on_character_trip_state_changed)
	_character.armed_state_changed.connect(_special_actions.on_armed_state_changed)
	_character.armed_state_changed.connect(_piano_input.on_armed_state_changed)
	_character.tactile_pulse_requested.connect(_on_tactile_pulse_requested)
	_character.listening_focus_requested.connect(_on_listening_focus_requested)
	_character.cane_tapped.connect(_on_cane_tapped)
	CueSettings.vision_effects_changed.connect(_on_vision_effects_changed)
	_joystick.note_triggered.connect(_on_note_triggered)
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
	_build_clock_label()
	_hud.start_requested.connect(_on_start_requested)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.color_settings_requested.connect(_on_color_settings_requested)
	_hud.pause_requested.connect(_on_pause_requested)
	_note_panel.replay_cue_requested.connect(_on_replay_cue_requested)
	# O NotePanel estava fixado em offset_top=140 no .tscn, e a barra do topo
	# passou de ~134 para 150px quando "Cores" ganhou uma segunda linha: o painel
	# opaco do HUD (irmão posterior na CanvasLayer) passou a desenhar 10px por
	# cima do chip de pista. Posicionar pela altura MEDIDA da barra também
	# sobrevive a um aumento de fonte por acessibilidade.
	_hud.top_bar_resized.connect(_place_note_panel_below_hud)
	_place_note_panel_below_hud()
	# Garante a invariante de _apply_input_mode() (só um grupo visível+clicável)
	# desde o frame zero, em vez de depender "por coincidência" dos defaults do
	# .tscn até a 1ª chamada de _begin_preset().
	_apply_input_mode()

	_vision_overlay = VISION_OVERLAY_SCENE.instantiate()
	_vision_overlay.layer = 1
	add_child(_vision_overlay)

	# Se for nível da campanha, inicia automaticamente com HUD limpo e dificuldade do nível!
	if not LevelManager.is_sandbox:
		var lvl = LevelManager.get_current_level()
		if lvl != null:
			_hud.set_campaign_mode(lvl.title)
			_vision_overlay.setup_from_level_data(lvl)
			_begin_preset(lvl.id, lvl.default_cue_level, lvl.default_input_mode, false)
			_show_story_intro_modal(lvl)
	else:
		_hud.set_sandbox_mode()
		# A pista mora num autoload: sem isto o modo livre herda a da última cena (no
		# "só som", um botão de ouvir sem nada para repetir) e discorda da lista do
		# HUD, que nasce em 0.
		CueSettings.set_level(0)
		_vision_overlay.set_parameters(0.0, 1.2, 0.0, 0.0)

func _show_story_intro_modal(lvl_data) -> void:
	if _story_intro_modal != null and is_instance_valid(_story_intro_modal):
		_story_intro_modal.queue_free()
	_story_intro_modal = STORY_INTRO_MODAL_SCENE.instantiate()
	$UI.add_child(_story_intro_modal)
	_story_intro_modal.setup(lvl_data)
	_story_intro_modal.started.connect(func():
		_story_intro_modal = null
		if _conductor != null:
			_conductor.start()
	)

## Folga entre a barra do topo e o NotePanel. Preserva a altura autorada no
## .tscn, só desloca o painel para baixo do HUD.
const NOTE_PANEL_GAP := 8.0

func _place_note_panel_below_hud() -> void:
	var top_y: float = _hud.top_bar_height() + NOTE_PANEL_GAP
	var altura := _note_panel.offset_bottom - _note_panel.offset_top
	_note_panel.offset_top = top_y
	_note_panel.offset_bottom = top_y + altura
	if _character_portrait != null:
		var port_altura := _character_portrait.offset_bottom - _character_portrait.offset_top
		_character_portrait.offset_top = top_y
		_character_portrait.offset_bottom = top_y + port_altura

func _on_start_requested(preset_id: String, cue_level: int, input_mode: int) -> void:
	_begin_preset(preset_id, cue_level, input_mode)

## Abre a tela de paleta por cima do jogo. Uma instância por vez -- abrir duas
## deixaria dois seletores disputando o mesmo esquema ativo.
func _on_color_settings_requested() -> void:
	if _color_screen != null and is_instance_valid(_color_screen):
		return
	_color_screen = COLOR_SCREEN_SCENE.instantiate()
	$UI.add_child(_color_screen)

func _on_restart_requested() -> void:
	if _conductor._preset != null:
		_begin_preset(_conductor._preset.id, CueSettings.cue_level, InputModeSettings.mode)

func _begin_preset(preset_id: String, cue_level: int, input_mode: int = InputModeSettings.Mode.JOYSTICK, start_conductor: bool = true) -> void:
	var preset = LevelCatalog.by_id(preset_id)
	if preset == null:
		preset = SequencePresets.by_id(preset_id)
	if preset == null:
		return
	if _vision_overlay != null:
		_vision_overlay.setup_from_level_data(preset)
	var map = MapPresets.by_id(preset.map_id)
	_time_up_generation += 1  # começar de novo cancela um recomeço pendente
	CueSettings.set_level(cue_level)
	InputModeSettings.set_mode(input_mode)
	_apply_input_mode()
	_hud.hide_stats()
	if _character_portrait != null:
		_character_portrait.reset()
	_note_panel.clear_guide()
	_conductor.load_preset(preset)
	if _current_map_id != map.id:
		_current_map_id = map.id
		_build_room()
	else:
		if _built_notes != preset.notes:
			_spawn_single_path_obstacles(map, SceneryThemes.by_id(map.theme_id))
		_spawn_mobs()
		if _goal_beacon != null and is_instance_valid(_goal_beacon):
			var beacon_s = str(preset.get("beacon_sound_id"))
			if not beacon_s.is_empty():
				_goal_beacon.setup(beacon_s)
				_goal_beacon.start()
	_apply_level_visual_cues(preset)
	_character._last_direction = _facing_into_room(map)
	_character.reset()
	_character.grid_position = map.start_grid
	_character.blocked_tiles = _wall_tiles
	_character.position = _character.grid_to_world(map.start_grid)
	_camera.position = _character.position + Vector2(0.0, CAMERA_VIEWPORT_OFFSET_Y)
	if start_conductor:
		_conductor.start()
	_hud.set_progress(0, preset.notes.size())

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
	_set_control_cues_level_allowed(not remove_colors)
	var remove_names: bool = bool(preset.get("remove_control_names")) if preset.get("remove_control_names") != null else false
	_set_control_names_level_allowed(not remove_names)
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
	_clock_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_clock_label.offset_top = 310
	_clock_label.offset_bottom = 390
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
	_clock_label.text = "O trem partiu" if seconds <= 0 else "%d:%02d" % [seconds / 60, seconds % 60]

func _on_time_expired() -> void:
	_update_clock_label()
	_flash_screen()
	AccessibleAnnouncer.announce("focus", "O trem partiu. A cena vai recomeçar.")
	_time_up_generation += 1
	var generation := _time_up_generation
	get_tree().create_timer(TIME_UP_RESTART_SEC).timeout.connect(func():
		if generation == _time_up_generation:
			_on_restart_requested()
	)

## Arthur começa virado para dentro do cômodo: é o que o cone mostra primeiro.
## Virá-lo para o primeiro passo entregaria a resposta.
func _facing_into_room(map) -> Vector2i:
	var to_center: Vector2i = map.size / 2 - map.start_grid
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

func _on_preview_note(note_key: String, _index: int) -> void:
	# PREVIEW: só ouvir, personagem não se move.
	var dur_sec: float = _conductor.get_replay_note_duration_sec(_index) if _conductor != null else AudioManager.NOTE_DURATION_SEC
	AudioManager.play_note(note_key, dur_sec)
	_note_panel.display_note(note_key)
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if _character_portrait != null:
		_character_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, minf(dur_sec, 0.7))

func _on_call_cue(note_key: String, index: int) -> void:
	# Toca o alvo + mostra a pista (conforme CueSettings, via NotePanel).
	AudioManager.play_note(note_key)
	_note_panel.display_note(note_key)
	_hud.set_progress(index, _conductor._preset.notes.size())
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if _character_portrait != null:
		_character_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, 0.8)

func _on_replay_note(note_key: String, index: int) -> void:
	# REPLAY: o personagem "toca" e (se movement) anda o caminho canônico do preset.
	var dur_sec: float = _conductor.get_replay_note_duration_sec(index) if _conductor != null else AudioManager.NOTE_DURATION_SEC
	AudioManager.play_note(note_key, dur_sec)
	if _character != null:
		trigger_synesthesia_acoustic_wave(_character.position, note_key)
	if NoteMapping.is_rest(note_key):
		pass
	elif NoteMapping.is_action_note(note_key):
		_character.handle_action(note_key)
	else:
		_character._try_walk(NoteMapping.direction_for(note_key))
	_hud.set_progress(index, _conductor._preset.notes.size())

func _on_phase_changed(phase: int) -> void:
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		var is_ducked: bool = (phase == _conductor.Phase.PREVIEW or phase == _conductor.Phase.CALL)
		_goal_beacon.set_ducking(is_ducked)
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
	if _hud != null:
		_hud.set_phase(phase)

func _on_character_trip_state_changed(is_tripping: bool) -> void:
	var alpha: float = 0.55 if is_tripping else 1.0
	_set_controls_alpha(alpha)

func _set_controls_alpha(alpha: float) -> void:
	if _joystick != null:
		_joystick.modulate.a = alpha
	if _special_actions != null:
		_special_actions.modulate.a = alpha
	if _piano_input != null:
		_piano_input.modulate.a = alpha
	if _pitch_scroll_input != null:
		_pitch_scroll_input.modulate.a = alpha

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
	if _character != null and _character.is_tripping():
		AudioManager.play_trip_blocked_sfx()
		if OS.has_feature("mobile"):
			Input.vibrate_handheld(25)
		return
	_last_triggered_note = note_key
	match _conductor.phase:
		_conductor.Phase.IDLE:
			# Modo livre: anda de verdade (Character.handle_note trata
			# nota de movimento, double-tap e colisão de parede) + toca a nota.
			AudioManager.play_note(note_key)
			_note_panel.display_note(note_key)
			_character.handle_note(note_key)
			if _character != null:
				trigger_synesthesia_acoustic_wave(_character.position, note_key)
		_conductor.Phase.CALL:
			AudioManager.play_note(note_key)
			_note_panel.display_note(note_key)
			if _character != null:
				trigger_synesthesia_acoustic_wave(_character.position, note_key)
			_conductor.submit_note(note_key)
		_:
			# PREVIEW/REPLAY/DONE: feedback sonoro imediato sem dead click silencioso
			AudioManager.play_trip_blocked_sfx()

func _on_replay_cue_requested() -> void:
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
	else:
		_note_panel.display_miss(_last_triggered_note, note_key)
	if not hit:
		_punish_miss()
		return
	if NoteMapping.is_action_note(note_key):
		_character.handle_action(note_key)
		return
	# Preset validado contra _wall_tiles; _try_walk não deveria tropeçar.
	# Se tropeçar (preset com bug), Conductor já avançou _index — dessincronia visual.
	_character._try_walk(NoteMapping.direction_for(note_key))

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
	if not _goal_reached():
		push_warning("BlindTuner: sequence completed at %s but goal is %s (map=%s)" % [_character.grid_position, MapPresets.by_id(_current_map_id).goal_grid, _current_map_id])
	_hud.show_stats(stats)

	# Prática Livre não é campanha: a música tocada ali não dá estrela, não libera
	# cena e o resultado fica no painel do HUD.
	var current_lvl = LevelManager.get_current_level()
	if current_lvl != null and not LevelManager.is_sandbox:
		var summary = LevelManager.complete_level(stats)
		_show_victory_modal(current_lvl, summary)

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
	_victory_modal.restart_requested.connect(func():
		_victory_modal.queue_free()
		_victory_modal = null
		_on_restart_requested()
	)
	_victory_modal.level_select_requested.connect(func():
		SceneManager.go_to_level_select()
	)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _pause_modal == null or not is_instance_valid(_pause_modal):
			get_viewport().set_input_as_handled()
			_on_pause_requested()

func _on_pause_requested() -> void:
	if _pause_modal != null and is_instance_valid(_pause_modal):
		return
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.stop()
	if _conductor != null and _conductor._timer != null:
		_conductor._timer.paused = true
	_pause_modal = PAUSE_MODAL_SCENE.instantiate()
	$UI.add_child(_pause_modal)
	_pause_modal.resume_requested.connect(_on_resume_from_pause)
	_pause_modal.restart_requested.connect(_on_restart_from_pause)
	_pause_modal.level_select_requested.connect(_on_level_select_from_pause)

func _on_resume_from_pause() -> void:
	if _pause_modal != null:
		_pause_modal.queue_free()
		_pause_modal = null
	if _goal_beacon != null and is_instance_valid(_goal_beacon):
		_goal_beacon.start()
	AccessibleAnnouncer.announce("countdown_tick", "Retomando.")
	if _conductor != null and _conductor._timer != null:
		var tw := create_tween()
		tw.tween_interval(0.3)
		tw.tween_callback(func(): AccessibleAnnouncer.play_earcon("countdown_tick"))
		tw.tween_interval(0.3)
		tw.tween_callback(func(): AccessibleAnnouncer.play_earcon("countdown_go"))
		tw.tween_interval(0.2)
		tw.tween_callback(func():
			if _conductor != null and _conductor._timer != null:
				_conductor._timer.paused = false
		)

func _on_restart_from_pause() -> void:
	if _pause_modal != null:
		_pause_modal.queue_free()
		_pause_modal = null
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
	var room_center: Vector2 = _character.grid_to_world(Vector2i(map.size.x / 2, map.size.y / 2))
	var room_extent := Vector2(float(map.size.x + map.size.y) * TILE_WIDTH * 0.28, float(map.size.x + map.size.y) * TILE_HEIGHT * 0.28)
	var atmo = AmbientAtmosphere2DScript.new()
	atmo.name = "AmbientAtmosphere2D"
	_floor_node.add_child(atmo)
	atmo.setup(_current_map_id, room_center, room_extent)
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
		if not _is_front_border(tile, map.size):
			_spawn_wall_visual(tile, theme)
	_spawn_single_path_obstacles(map, theme)
	_spawn_goal_marker(map.goal_grid, theme)
	if _current_map_id == "quarto" or _current_map_id == "quarto_lullaby":
		_spawn_quarto_furniture()
	elif _current_map_id == "banheiro":
		_spawn_banheiro_furniture()
	elif _current_map_id == "sala":
		_spawn_sala_furniture()
	else:
		_spawn_thematic_scenery_furniture()
	if _conductor._preset != null:
		_apply_level_visual_cues(_conductor._preset)
	_spawn_mobs()

## Fecha tudo ao redor do caminho da melodia carregada. Bloco provisório, na cor do
## tema, até os móveis desenhados. Onde há um bicho, ele já é o obstáculo.
func _spawn_single_path_obstacles(map, theme) -> void:
	_clear_corridor()
	var preset = _conductor._preset
	_built_notes = preset.notes.duplicate() if preset != null else []
	if preset == null:
		return
	var occupied := {}
	var mobs = preset.get("mobs_data")
	if mobs is Array:
		for entry in mobs:
			occupied[entry.get("grid", Vector2i.ZERO)] = true
	for tile: Vector2i in SinglePathScript.obstacles(map, preset.notes):
		_wall_tiles[tile] = true
		_corridor_cells.append(tile)
		if occupied.has(tile):
			continue
		var center: Vector2 = _character.grid_to_world(tile)
		var node := Node2D.new()
		node.set_meta("obstacle_cell", tile)
		node.position = center
		node.z_index = int(center.y)
		var w := TILE_WIDTH * 0.35
		var h := TILE_HEIGHT * 0.35
		var up := Vector2(0, -OBSTACLE_HEIGHT)
		_add_face(node, [Vector2(-w, 0) + up, Vector2(0, h) + up, Vector2(0, h), Vector2(-w, 0)], theme.wall_front)
		_add_face(node, [Vector2(0, h) + up, Vector2(w, 0) + up, Vector2(w, 0), Vector2(0, h)], theme.wall_front.darkened(0.18))
		_add_face(node, [Vector2(0, -h) + up, Vector2(w, 0) + up, Vector2(0, h) + up, Vector2(-w, 0) + up], theme.wall_top)
		_walls_node.add_child(node)

func _clear_corridor() -> void:
	for cell in _corridor_cells:
		_wall_tiles.erase(cell)
	_corridor_cells.clear()
	for node in _walls_node.get_children():
		if node.has_meta("obstacle_cell"):
			node.queue_free()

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

func _spawn_mobs() -> void:
	for m in _mobs:
		if m != null and is_instance_valid(m):
			m.queue_free()
	_mobs.clear()
	var lvl = _conductor._preset if _conductor != null and _conductor._preset != null else null
	if lvl == null and not LevelManager.is_sandbox:
		lvl = LevelManager.get_current_level()
	if lvl == null:
		return
	var m_data = lvl.get("mobs_data")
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

func _spawn_floor_tile(tile: Vector2i, theme, map_size: Vector2i = Vector2i.ZERO) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	var checker := (tile.x + tile.y) % 2 == 0
	if _current_map_id == "quarto" or _current_map_id == "quarto_lullaby":
		_ensure_pipeline_data()
		var cell := PipelineAssets.floor_variant_for(tile.x, tile.y, _floor_wood_pools)
		var sprite := Sprite2D.new()
		sprite.texture = FLOOR_WOOD_ATLAS
		sprite.region_enabled = true
		sprite.region_rect = Rect2(cell.x * TILE_WIDTH, cell.y * TILE_HEIGHT, TILE_WIDTH, TILE_HEIGHT)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = center
		sprite.z_index = -100
		_floor_node.add_child(sprite)
	else:
		var poly := Polygon2D.new()
		poly.polygon = _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
		poly.color = theme.floor_a if checker else theme.floor_b
		poly.position = center
		poly.z_index = -100
		_floor_node.add_child(poly)
		# Costura sutil de ladrilho para dar leitura de grade isométrica 2:1
		var seam := Line2D.new()
		var dpts := _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
		seam.points = PackedVector2Array([dpts[0], dpts[1], dpts[2]])
		seam.width = 1.0
		seam.default_color = theme.floor_b.darkened(0.14)
		seam.position = center
		seam.z_index = -99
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
	return sprite

func _spawn_quarto_furniture() -> void:
	if _current_map_id == "quarto_lullaby":
		# Cama 2x1 no destino (2, 7) e (3, 7)
		var bed := _spawn_pipeline_prop(_walls_node, "bed_single", BED_PROP, Vector2i(2, 7), 34.0, 17.0)
		_attach_procedural_furniture(bed, "bed", Vector2.ZERO)

		# Cômoda ao lado da cama em (2, 6)
		var dresser := _spawn_pipeline_prop(_walls_node, "dresser", DRESSER_PROP, Vector2i(2, 6), 20.0, 10.0)
		_attach_procedural_furniture(dresser, "nightstand", Vector2.ZERO)

		# Chinelos aos pés da cama em (3, 6)
		var slippers := Sprite2D.new()
		slippers.texture = SLIPPERS_PROP
		slippers.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slippers.scale = Vector2(0.55, 0.55)
		slippers.position = _character.grid_to_world(Vector2i(3, 6)) + Vector2(6, -6)
		slippers.z_index = int(_character.grid_to_world(Vector2i(3, 6)).y) - 2
		_floor_node.add_child(slippers)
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

func _spawn_sala_furniture() -> void:
	# Poltrona aconchegante em (1, 4)
	_spawn_armchair(Vector2i(1, 4))
	# Mesa de centro com livro e chá em (4, 6)
	_spawn_coffee_table(Vector2i(4, 6))
	# Estante / cômoda em (10, 3)
	_spawn_dresser(Vector2i(10, 3))
	# Tapete com ponta dobrada (obstáculo de tropeço) em (5, 7)
	_spawn_rug(Vector2i(5, 7))

func _spawn_wall_visual(tile: Vector2i, theme) -> void:
	if _current_map_id == "quarto_lullaby":
		if tile in [Vector2i(2, 7), Vector2i(3, 7), Vector2i(2, 6)]:
			return
		var center: Vector2 = _character.grid_to_world(tile)
		var wall_sprite := Sprite2D.new()
		wall_sprite.texture = WALL_WOOD_QUARTO
		wall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wall_sprite.position = center + Vector2(0, -20)
		wall_sprite.z_index = int(center.y)
		_walls_node.add_child(wall_sprite)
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
	if _current_map_id == "arcade_s1_vento" and tile in [Vector2i(3, 4), Vector2i(5, 3)]:
		return
	if _current_map_id == "arcade_s1_oculos" and tile in [Vector2i(4, 4)]:
		return
	if _current_map_id == "arcade_s1_louca" and tile in [Vector2i(4, 3)]:
		return
	if _current_map_id == "arcade_s2_gato" and tile in [Vector2i(4, 4), Vector2i(2, 6)]:
		return
	if _current_map_id == "arcade_s2_valsa" and tile in [Vector2i(3, 4)]:
		return
	if _current_map_id == "arcade_s2_chaves" and tile in [Vector2i(3, 5)]:
		return
	if _current_map_id == "estudio_conservatorio" and tile in [Vector2i(5, 7)]:
		return
	var center: Vector2 = _character.grid_to_world(tile)
	var node := Node2D.new()
	node.position = center
	node.z_index = int(center.y)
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
	_spawn_contact_shadow(_goal_node, center + Vector2(0, 2), 20.0, 10.0, int(center.y) - 1)
	if _current_map_id == "quarto":
		_ensure_pipeline_data()
		var dresser_info := PipelineAssets.prop_info("dresser", _pipeline_manifest)
		var dresser := PipelineAssets.make_prop_sprite(DRESSER_PROP, dresser_info.pivot, center, int(center.y))
		_goal_node.add_child(dresser)
		var radio_info := PipelineAssets.prop_info("radio", _pipeline_manifest)
		var radio := PipelineAssets.make_prop_sprite(RADIO_PROP, radio_info.pivot, center + Vector2(0, -30), int(center.y) + 1)
		_attach_procedural_furniture(radio, "radio", Vector2(0, 30))
		_goal_node.add_child(radio)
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
	elif _current_map_id == "sala":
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
	match _current_map_id:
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
		"arcade_s4_duo":
			prop_path = "res://assets/sprites/props/cello_stand_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s4_patio":
			prop_path = "res://assets/sprites/props/wind_chimes_stand_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s4_tear":
			prop_path = "res://assets/sprites/props/yarn_basket_40x36.png"
			offset = Vector2(0, -10)
		"arcade_s5_flores":
			prop_path = "res://assets/sprites/props/fountain_stone_64x64.png"
			offset = Vector2(0, -24)
		"arcade_s5_sanfona":
			prop_path = "res://assets/sprites/props/bakery_counter_64x48.png"
			offset = Vector2(0, -16)
		"arcade_s5_castanholas":
			prop_path = "res://assets/sprites/props/hallway_stand_48x64.png"
			offset = Vector2(0, -20)
		"arcade_s5_ancoradouro":
			prop_path = "res://assets/sprites/props/station_lantern_40x64.png"
			offset = Vector2(0, -22)
		"arcade_s6_igreja":
			prop_path = "res://assets/sprites/props/church_portal_64x80.png"
			offset = Vector2(0, -30)
		"arcade_s6_orgao":
			prop_path = "res://assets/sprites/props/church_portal_64x80.png"
			offset = Vector2(0, -30)
		"arcade_s6_tamborim":
			prop_path = "res://assets/sprites/props/fountain_stone_64x64.png"
			offset = Vector2(0, -24)
		"arcade_s6_catedral":
			prop_path = "res://assets/sprites/props/church_portal_64x80.png"
			offset = Vector2(0, -30)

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
		"arcade_s1_vento":
			_spawn_armchair(Vector2i(3, 4))
			_spawn_coffee_table(Vector2i(5, 3))
		"arcade_s1_oculos":
			_spawn_armchair(Vector2i(4, 4))
		"arcade_s1_louca":
			_spawn_dresser(Vector2i(4, 3))
		"arcade_s2_gato":
			_spawn_coffee_table(Vector2i(4, 4))
			_spawn_rug(Vector2i(2, 6))
		"arcade_s2_valsa":
			_spawn_armchair(Vector2i(3, 4))
		"arcade_s2_chaves":
			_spawn_dresser(Vector2i(3, 5))
		"arcade_s3_carteiro":
			_spawn_armchair(Vector2i(3, 5))
		"arcade_s3_cha":
			_spawn_dresser(Vector2i(2, 7))
		"arcade_s4_vento":
			_spawn_coffee_table(Vector2i(4, 5))
		"arcade_s4_duo":
			_spawn_armchair(Vector2i(3, 4))
		"arcade_s5_flores":
			_spawn_coffee_table(Vector2i(4, 3))
		"arcade_s6_igreja":
			_spawn_armchair(Vector2i(3, 5))
		"estudio_conservatorio":
			_spawn_armchair(Vector2i(5, 7))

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

func _spawn_dresser(grid: Vector2i) -> void:
	_spawn_pipeline_prop(_walls_node, "dresser", DRESSER_PROP, grid, 20.0, 10.0)

func _spawn_rug(grid: Vector2i) -> void:
	var rug := Sprite2D.new()
	rug.texture = RUG_FOLDED_PROP
	rug.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rug.position = _character.grid_to_world(grid)
	rug.z_index = int(_character.grid_to_world(grid).y) - 2
	_floor_node.add_child(rug)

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
	if lvl != null and not str(lvl.get("beacon_sound_id")).is_empty():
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
	var target_cam_pos := _character.position + Vector2(0.0, CAMERA_VIEWPORT_OFFSET_Y)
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
	if _shake_remaining > 0.0:
		_shake_remaining = max(0.0, _shake_remaining - delta)
		var t := _shake_remaining / SHAKE_DURATION
		var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * SHAKE_INTENSITY * t
		_camera.offset = offset
	elif _camera.offset != Vector2.ZERO:
		_camera.offset = Vector2.ZERO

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

func _on_character_moved(new_grid_pos: Vector2i) -> void:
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

func _spawn_obstacle_highlight(tile: Vector2i) -> void:
	var center: Vector2 = _character.grid_to_world(tile)
	var echo_node := Node2D.new()
	echo_node.position = center
	echo_node.z_index = int(center.y) + 50

	var pts := _diamond_polygon(TILE_WIDTH, TILE_HEIGHT)
	var pts_closed: Array[Vector2] = []
	for p in pts:
		pts_closed.append(p)
	pts_closed.append(pts[0])

	# Losango da base no piso
	var base_ring := Line2D.new()
	base_ring.points = PackedVector2Array(pts_closed)
	base_ring.width = 2.0
	base_ring.default_color = Color(0.35, 0.92, 1.0, 0.65)
	echo_node.add_child(base_ring)

	# Na borda da frente (sem parede desenhada) o eco fica só no chão, para não cobrir a visão.
	if not _is_front_border(tile, MapPresets.by_id(_current_map_id).size):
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
