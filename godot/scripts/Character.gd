extends Node2D
## Personagem isométrico do MVP. Move 1 tile por nota de movimento; bloqueado por paredes; ignora reservadas.

signal moved(new_grid_position: Vector2i)
signal blocked(direction: Vector2i, reason: int)
signal action_performed(action_id: String, grid_position: Vector2i, facing: Vector2i)
## Notifica mudança de _run_next / _jump_next para UI espelhar (botão armado brilha).
signal armed_state_changed(running: bool, jumping: bool)
## Dispara quando o idoso tateia com a bengala, revelando obstáculos e quinas.
signal tactile_pulse_requested(world_pos: Vector2, grid_pos: Vector2i, facing: Vector2i)
## Dispara quando o idoso para para escutar atentamente o farol sonoro.
signal listening_focus_requested(world_pos: Vector2)
## Dispara ao entrar (true) e sair (false) do estado de tropeço para guiar UI e feedback.
signal trip_state_changed(is_tripping: bool)
## Dispara a cada toque da bengala no solo (durante passos ou tatear) com a posição da ponta e a nota emitida.
signal cane_tapped(world_pos: Vector2, note_key: String)
## Marcos do pulo, só para dar som e vibração: &"takeoff" quando os pés saem do chão (a pose do ar já
## entrou) e &"landing" quando tocam (a pose agachada já entrou). Não há marco se ele tropeça nem no
## pulinho do 2º Si, e um recomeço no ar não emite a aterrissagem. Só avisa: não muda tempo nem arco.
signal jump_beat(kind: StringName)

const TILE_WIDTH := 64
const TILE_HEIGHT := 32
## Ajuste de velocidade: cada tile mostra 2 poses, então duração * fps (SHEETS) fica pouco abaixo de 2.
const MOVE_DURATION := 0.40
const RUN_MOVE_DURATION := 0.24  # MOVE_DURATION * 0.6
## Corrida armada: ao soltar a direção ele recua um instante (tomada de impulso) antes de sair.
## O som e o pulso da bengala saem no toque; só o deslocamento espera. 0 desliga a antecipação.
const RUN_WINDUP_SEC := 0.08
const RUN_COIL_BACK_PX := 2
const DOUBLE_TAP_WINDOW_MS := 400
const TRIP_DURATION_SEC := 0.6
const INTERACT_DURATION_SEC := 0.5   # 4 frames / 8 fps
const ATTACK_DURATION_SEC := 0.667   # 8 frames / 12 fps
## O salto de um senhor sobre um buraco: dobra os joelhos, um arco só, aterrissa agachado.
## O preparo é folgado de propósito: o quadro do toque ainda sintetiza a nota e come o começo.
const JUMP_CROUCH_SEC := 0.28
const JUMP_AIR_SEC := 0.48
const JUMP_LAND_SEC := 0.12
const JUMP_ARC_HEIGHT_PX := 20.0     # elevação Y do sprite no pico do arco
## Sombra no chão e no alto do salto: um cinza que ainda escurece o piso e aparece sobre a
## boca preta do bueiro.
const SHADOW_GROUND := Color(0.05, 0.03, 0.02, 0.36)
const SHADOW_AIRBORNE := Color(0.30, 0.28, 0.27, 0.6)
## Dublê do agachamento (ver _bent_sheet): linha do quadro onde começam as canelas e
## quanto o resto do corpo desce.
const CROUCH_KNEE_Y := 49
const CROUCH_DROP_PX := 6
## O pulinho do 2º Si (desarmar o pulo no lugar): dois quiques na pose do pulo, só no y do sprite.
## [quanto sobe, em px; quanto leva para subir, e o mesmo para descer, em s]. Depois de cada quique
## há um toque agachado. 2 x 0,07 + 2 x 0,06 + 2 x 0,05 = 0,36 s. O salto de verdade sobe 20 px.
const UNARM_HOPS := [[9.0, 0.07], [6.0, 0.06]]
const UNARM_HOP_TOUCH_SEC := 0.05
## Com a corrida armada junto: corre até perto da beira da própria casa e salta de lá.
const JUMP_RUN_UP_SEC := 0.2
const JUMP_RUN_UP_TILES := 0.35
const DUST_PUFF_COUNT := 4
const DUST_LAND_PUFF_COUNT := 3  # a poeira que escorrega para a frente quando o passo assenta
const DUST_PUFF_LIFETIME := 0.5
const DUST_PUFF_COLOR := Color(0.85, 0.78, 0.6, 0.7)
const CaneAcousticPulseScript := preload("res://scripts/CaneAcousticPulse.gd")
const ProceduralArthur25DScript := preload("res://scripts/ProceduralArthur25D.gd")
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")

enum State { IDLE, WALK, RUN, TRIP }
## Distingue por que o personagem tropeçou: colisão física de verdade (WALL)
## vs erro de conhecimento durante o CALL (NOTE_MISS). Usado por Playground
## para diferenciar o feedback de tela/áudio sem mudar a anim de tropeço.
enum TripReason { WALL, NOTE_MISS }

@export var grid_position: Vector2i = Vector2i(5, 5)
## Dicionário { Vector2i -> bool } populado pela cena pai (Playground) com tiles bloqueados.
var blocked_tiles: Dictionary = {}
## Casas com perigo no chão (bueiro): não se pisa nem se aterrissa, mas se salta por cima.
var hazard_tiles: Dictionary = {}
## Do agachamento até se levantar na casa de chegada.
var _jumping := false
## Errou no ar: o tropeço espera o chão, mas ele já não aceita nota.
var _trip_pending := false
## Para onde olhava antes de tropeçar (ver rearm_jump).
var _facing_before_trip := Vector2i(0, 1)
## O que chegou durante o salto e espera o chão (grid_position já vale na hora).
var _after_jump: Array[Callable] = []
## A marca do gesto e a do tropeço em curso: o timer de fim só age se a marca ainda é a dele
## (outro gesto, outro tropeço ou o reset a fizeram subir). Duas marcas, e não uma, porque
## tatear() e escutar() não olham is_tripping(): um gesto no meio do tropeço não pode
## deixar a saída do tropeço sem dono.
var _gesture_gen := 0
var _trip_gen := 0
var _tween: Tween
var _arc_tween: Tween
## O pulinho do 2º Si vive no _arc_tween (o mesmo do arco do salto): o que já o corta (reset,
## tropeço, salto) corta também o pulinho. Aqui só se guarda qual dos dois é o tween vivo.
var _hop_tween: Tween
var _sprite_base_y: float = 0.0  # position.y do AnimatedSprite na cena (o arco de pulo parte daqui)
var _sprite_base_offset := Vector2.ZERO  # offset do AnimatedSprite na cena (pivô nos pés)

var state: State = State.IDLE
var _last_direction: Vector2i = Vector2i(0, 1)
var _last_note_key: String = ""
var _last_note_time_ms: int = 0
var _run_next: bool = false   # armado por handle_action(As4); consumido pelo próximo handle_note de movimento
var _jump_next: bool = false  # armado por handle_action(B4); idem, mas salta por cima de 1 casa
## Um tile andando mostra só 2 dos 4 quadros: o passo seguinte começa no pé oposto (0 ou 2).
var _next_walk_frame: int = 0

## Folhas do pipeline de pixel art, 1 linha por direção: idle estático, respiração e caminhada.
const SHEET_PATH := "res://assets/sprites/pipeline/character/arthur_idle_64x320.png"
const BREATH_SHEET_PATH := "res://assets/sprites/pipeline/character/arthur_breath_64x64.png"
## Ritmo da respiração parado: [coluna da folha = px que o corpo desce, segundos].
## Marcada (2 px). Discreta (1 px): [[0, 1.4], [1, 1.2]].
const BREATH_CYCLE := [[0, 1.0], [1, 0.25], [2, 0.9], [1, 0.25]]
const WALK_SHEET_PATH := "res://assets/sprites/pipeline/character/arthur_walk_64x64.png"
const WALK_SHEET_FRAMES := 4
const FRAME_SIZE := Vector2i(64, 64)
## `cols` é a contagem de quadros (as durações do jogo dependem dela). Estados com `walk_sheet`
## ciclam a folha de caminhada (com `lean`, a mesma caminhada inclinada para a frente, montada em
## memória); `idle` segue BREATH_CYCLE (fps 1: duração em segundos); os demais repetem o idle
## parado e se movem por motion_offset().
const SHEETS := {
	"idle":     { "loop": true,  "fps": 1, "breath_sheet": true },
	"walk":     { "cols": 4, "loop": true,  "fps": 4.8, "walk_sheet": true },
	"run":      { "cols": 4, "loop": true,  "fps": 8, "walk_sheet": true, "lean": true },
	"rotate":   { "cols": 4, "loop": false, "fps": 10 },
	"jump":     { "cols": 5, "loop": false, "fps": 10 },
	"interact": { "cols": 4, "loop": false, "fps": 8 },
	"attack":   { "cols": 7, "loop": false, "fps": 12 },
	"trip":     { "cols": 5, "loop": false, "fps": 10 },
	"crouch":   { "cols": 1, "loop": true,  "fps": 1 },  # pulo armado, impulso e chegada
	# Corrida armada: idle, uma ligação e a pose de largada (assenta em 0,2 s e segura parado);
	# e a mesma pose recuada por motion_offset() no instante antes de o passo sair.
	"runprep":  { "cols": 3, "loop": false, "fps": 10 },
	"runset":   { "cols": 1, "loop": true,  "fps": 1 },
}
## Poses geradas por ação: estado -> linha da folha de direções -> [folha de poses, linha].
## Direções sem entrada continuam com o idle parado movido por motion_offset().
const POSE_DIR := "res://assets/sprites/pipeline/character/"
const ACTION_POSE_SHEETS := {
	"attack": {
		"se": [POSE_DIR + "arthur_bengala_poses_diag_64x128.png", 0],
		"e":  [POSE_DIR + "arthur_bengala_poses_e_64x128.png", 1],
		"ne": [POSE_DIR + "arthur_bengala_poses_ne_64x64.png", 0],
		"s":  [POSE_DIR + "arthur_bengala_poses_sn_64x128.png", 0],
		"n":  [POSE_DIR + "arthur_bengala_poses_sn_64x128.png", 1],
	},
	"interact": {
		"se": [POSE_DIR + "arthur_pegar_poses_diag_64x128.png", 0],
		"e":  [POSE_DIR + "arthur_pegar_poses_e_64x128.png", 1],
		"ne": [POSE_DIR + "arthur_pegar_poses_diag_64x128.png", 1],
		"s":  [POSE_DIR + "arthur_pegar_poses_sn_64x128.png", 0],
		"n":  [POSE_DIR + "arthur_pegar_poses_n_64x64.png", 0],
	},
	"trip": {
		"se": [POSE_DIR + "arthur_tropeco_poses_diag_64x128.png", 0],
		"e":  [POSE_DIR + "arthur_tropeco_poses_e_64x128.png", 0],
		"ne": [POSE_DIR + "arthur_tropeco_poses_diag_64x128.png", 1],
		"s":  [POSE_DIR + "arthur_tropeco_poses_sn_64x128.png", 0],
		"n":  [POSE_DIR + "arthur_tropeco_poses_sn_64x128.png", 1],
	},
	"jump": {
		"s":  [POSE_DIR + "arthur_pulo_poses_64x320.png", 0],
		"se": [POSE_DIR + "arthur_pulo_poses_64x320.png", 1],
		"e":  [POSE_DIR + "arthur_pulo_poses_64x320.png", 2],
		"ne": [POSE_DIR + "arthur_pulo_poses_64x320.png", 3],
		"n":  [POSE_DIR + "arthur_pulo_poses_64x320.png", 4],
	},
	"crouch": {
		"s":  [POSE_DIR + "arthur_agacha_poses_64x320.png", 0],
		"se": [POSE_DIR + "arthur_agacha_poses_64x320.png", 1],
		"e":  [POSE_DIR + "arthur_agacha_poses_64x320.png", 2],
		"ne": [POSE_DIR + "arthur_agacha_poses_64x320.png", 3],
		"n":  [POSE_DIR + "arthur_agacha_poses_64x320.png", 4],
	},
	"runprep": {
		"s":  [POSE_DIR + "arthur_largada_poses_64x320.png", 0],
		"se": [POSE_DIR + "arthur_largada_poses_64x320.png", 1],
		"e":  [POSE_DIR + "arthur_largada_poses_64x320.png", 2],
		"ne": [POSE_DIR + "arthur_largada_poses_64x320.png", 3],
		"n":  [POSE_DIR + "arthur_largada_poses_64x320.png", 4],
	},
	"runset": {
		"s":  [POSE_DIR + "arthur_largada_poses_64x320.png", 0],
		"se": [POSE_DIR + "arthur_largada_poses_64x320.png", 1],
		"e":  [POSE_DIR + "arthur_largada_poses_64x320.png", 2],
		"ne": [POSE_DIR + "arthur_largada_poses_64x320.png", 3],
		"n":  [POSE_DIR + "arthur_largada_poses_64x320.png", 4],
	},
}
## Quadros que mostram a pose; os outros são o idle (a preparação e a recomposição).
## O pulo é pose do começo ao fim: quem prepara e recompõe é o agachamento.
## Folha que ainda não existe fica com o idle; o agachamento e a largada, com um dublê montado em
## memória (ver POSE_STAND_INS).
const ACTION_POSE_FRAMES := { "attack": [1, 2, 3, 4, 5], "interact": [1, 2, 3], "trip": [0, 1, 2, 3],
	"jump": [0, 1, 2, 3, 4], "crouch": [0], "runprep": [2], "runset": [0] }
## Estados com pose desenhada que ainda aplicam as tabelas de movimento (o resto fica parado nela).
const POSE_KEEPS_MOTION := ["trip", "runset"]
## Quadros que não são o idle nem a pose: uma ligação de 0,1 s feita sempre em código (dublê "mid").
const LINK_FRAMES := { "runprep": { 1: "mid" } }
## O que ocupa o lugar da pose enquanto a folha desenhada não existe (ver _stand_in). Quando a
## folha carrega, ela vence o dublê no mesmo ponto.
const POSE_STAND_INS := { "crouch": "bent", "runprep": "set", "runset": "set" }
## Tabelas de movimento em px, índice = quadro. y negativo sobe.
## walk e idle não têm entrada: o movimento já está desenhado nos quadros.
## O voo da corrida cai no chão ao assentar (o quadro de contato não sobe).
const MOTION_Y := {
	"run":  [0, -2, 0, -2],
}
const MOTION_SHAKE_X := {
	"trip":   [2, -2, 2, -2, 0],
	"rotate": [2, -2, 2, -2],
}
## Empurrão na direção que o personagem encara (multiplica `d`).
const MOTION_PUSH := {
	"runset":   [-RUN_COIL_BACK_PX],  # o recuo da tomada de impulso, contra a direção
	"interact": [0, 1, 2, 1],
	"attack":   [0, 1, 2, 2, 2, 1, 0],
}
## Dublês da largada e da caminhada inclinada (ver _lean_sheet): linhas do quadro que são cabeça
## e ombros, e a linha a partir da qual nada anda de lado (os pés e a ponta da bengala ficam).
## Por direção: `lean` = px que o alto vai para a direita da imagem (o flip_h espelha o oeste),
## `head` = px que cabeça e ombros descem, `down` = px que o quadro inteiro desce.
const STANCE_HEAD_ROWS := 26
const STANCE_PIVOT_Y := 60
## A pose de largada, sobre a caminhada (coluna 0): tronco à frente, cabeça e ombros afundados.
const STANCE_SET := {
	"s":  { "lean": -2, "head": 3, "down": 2 }, "se": { "lean": 5, "head": 2, "down": 0 },
	"e":  { "lean": 5, "head": 2, "down": 0 },  "ne": { "lean": 5, "head": 2, "down": 0 },
	"n":  { "lean": 2, "head": 3, "down": 0 },
}
## A ligação entre o idle e a pose: metade do caminho, sobre o idle.
const STANCE_MID := {
	"s":  { "lean": -1, "head": 1, "down": 0 }, "se": { "lean": 2, "head": 1, "down": 0 },
	"e":  { "lean": 2, "head": 1, "down": 0 },  "ne": { "lean": 2, "head": 1, "down": 0 },
	"n":  { "lean": 1, "head": 1, "down": 0 },
}
## A caminhada inclinada que vira a corrida. Em s a folha da caminhada fica 2 px acima do idle:
## o `down` a devolve ao chão.
const STANCE_RUN := {
	"s":  { "lean": 0, "head": 2, "down": 2 }, "se": { "lean": 3, "head": 0, "down": 0 },
	"e":  { "lean": 3, "head": 0, "down": 0 }, "ne": { "lean": 3, "head": 0, "down": 0 },
	"n":  { "lean": 0, "head": 2, "down": 0 },
}
## Ponta da bengala por linha da folha, relativa ao pivô dos pés (32,60): pixel mais baixo
## nas cores da bengala (#F5EFE4/#B9414B), medido em SHEET_PATH. Oeste nega x (flip_h).
const CANE_TIP_BY_KEY := {
	"s":  Vector2(-10, 2),
	"se": Vector2(20, -4),
	"e":  Vector2(9, 2),
	"ne": Vector2(13, -4),
	"n":  Vector2(10, -3),
}
## Ponta da bengala estendida na bengalada, para as direções com pose (mesma convenção).
const SWEEP_CANE_TIP_BY_KEY := {
	"s": Vector2(-26.5, -1), "se": Vector2(22.5, -3), "e": Vector2(25, -1),
	"ne": Vector2(25.5, -14), "n": Vector2(27, -3),
}
const DIRECTION_ROWS := ["s", "se", "e", "ne", "n"]
## O vetor de direção vem da grade isométrica (NoteMapping.direction_for),
## onde grid_to_world projeta (x - y, x + y):
## (-1,-1)=N (↑), (0,-1)=NE (↗), (1,-1)=E (→), (1,0)=SE (↘),
## (1,1)=S (↓), (0,1)=SW (↙), (-1,1)=W (←), (-1,0)=NW (↖).
const DIRECTION_TO_KEY := {
	Vector2i( 1,  1): { "key": "s",  "flip": false },
	Vector2i( 1,  0): { "key": "se", "flip": false },
	Vector2i( 1, -1): { "key": "e",  "flip": false },
	Vector2i( 0, -1): { "key": "ne", "flip": false },
	Vector2i(-1, -1): { "key": "n",  "flip": false },
	Vector2i(-1,  0): { "key": "ne", "flip": true },
	Vector2i(-1,  1): { "key": "e",  "flip": true },
	Vector2i( 0,  1): { "key": "se", "flip": true },
}

var _shadow: Polygon2D = null
var _procedural_rig: Node2D = null
@export var use_procedural_25d: bool = false
@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite

func _animation_for(state_name: String, direction: Vector2i) -> Dictionary:
	var entry = DIRECTION_TO_KEY.get(direction, { "key": "s", "flip": false })
	return { "anim": "%s_%s" % [state_name, entry.key], "flip": entry.flip }

## Quem lê as folhas de pose desenhadas. Os testes trocam por um que devolve folhas em memória
## (ou nada) sem gravar imagem.
var _pose_loader: Callable = func(path: String) -> Texture2D: return PipelineAssets.load_texture(path)
## Dublês da largada e da corrida, montados uma vez por processo (a imagem de origem é fixa).
static var _stance_cache: Dictionary = {}

func _build_sprite_frames() -> SpriteFrames:
	var sprite_frames := SpriteFrames.new()
	sprite_frames.remove_animation("default")
	var idle_sheet: Texture2D = load(SHEET_PATH)
	var walk_sheet: Texture2D = load(WALK_SHEET_PATH)
	var breath_sheet: Texture2D = load(BREATH_SHEET_PATH)
	var loaded := {}    # caminho -> folha de pose (ou null): cada uma é lida uma vez só
	var stand_ins := {} # dublês montados sob demanda, só se faltar a folha desenhada
	for row in range(DIRECTION_ROWS.size()):
		var idle := _atlas_frame(idle_sheet, 0, row)
		var walk: Array[AtlasTexture] = []
		for col in range(WALK_SHEET_FRAMES):
			walk.append(_atlas_frame(walk_sheet, col, row))
		for state_name in SHEETS:
			var info = SHEETS[state_name]
			var anim_name = "%s_%s" % [state_name, DIRECTION_ROWS[row]]
			sprite_frames.add_animation(anim_name)
			sprite_frames.set_animation_loop(anim_name, info.loop)
			sprite_frames.set_animation_speed(anim_name, info.fps)
			if info.get("breath_sheet", false):
				for step in BREATH_CYCLE:
					sprite_frames.add_frame(anim_name, _atlas_frame(breath_sheet, step[0], row), step[1])
				continue
			var pose: Array = ACTION_POSE_SHEETS.get(state_name, {}).get(DIRECTION_ROWS[row], [])
			var pose_sheet: Texture2D = null
			if not pose.is_empty():
				if not loaded.has(pose[0]):
					loaded[pose[0]] = _pose_loader.call(pose[0])
				pose_sheet = loaded[pose[0]]
				if pose_sheet == null and POSE_STAND_INS.has(state_name):
					pose_sheet = _stand_in(POSE_STAND_INS[state_name], stand_ins, idle_sheet, walk_sheet)
			var lean_sheet: Texture2D = null
			if info.get("lean", false):
				lean_sheet = _stand_in("run", stand_ins, idle_sheet, walk_sheet)
			var links: Dictionary = LINK_FRAMES.get(state_name, {})
			var pose_frames: Array = ACTION_POSE_FRAMES.get(state_name, [])
			for i in range(info.cols):
				var frame: AtlasTexture
				if lean_sheet != null:
					frame = _atlas_frame(lean_sheet, i, row)
				elif info.get("walk_sheet", false):
					frame = walk[i % WALK_SHEET_FRAMES]
				else:
					frame = idle
				if links.has(i):  # a ligação é sempre em código, com ou sem a folha desenhada
					frame = _atlas_frame(_stand_in(links[i], stand_ins, idle_sheet, walk_sheet), 0, row)
				if pose_sheet != null and i in pose_frames:
					frame = _atlas_frame(pose_sheet, 0, pose[1])
				sprite_frames.add_frame(anim_name, frame)
	return sprite_frames

## O dublê `kind` ("bent", "set", "mid" ou "run"), montado na primeira vez que se pede.
func _stand_in(kind: String, made: Dictionary, idle_sheet: Texture2D, walk_sheet: Texture2D) -> Texture2D:
	if not made.has(kind):
		made[kind] = _bent_sheet(idle_sheet) if kind == "bent" else _stance_sheet(kind, idle_sheet, walk_sheet)
	return made[kind]

static func _stance_sheet(kind: String, idle_sheet: Texture2D, walk_sheet: Texture2D) -> Texture2D:
	if not _stance_cache.has(kind):
		match kind:
			"set":  # só a coluna 0 da caminhada: a pose é um quadro por direção
				_stance_cache[kind] = _lean_sheet(walk_sheet, STANCE_SET, 1)
			"mid":
				_stance_cache[kind] = _lean_sheet(idle_sheet, STANCE_MID)
			"run":
				_stance_cache[kind] = _lean_sheet(walk_sheet, STANCE_RUN)
			_:
				push_error("dublê desconhecido: %s" % kind)
				return null
	return _stance_cache[kind]

## A folha com o tronco inclinado, quadro a quadro: cada linha de pixels do quadro anda de lado um
## número INTEIRO de px, proporcional à altura acima de STANCE_PIVOT_Y (os pés e a ponta da bengala
## não saem do lugar), e a cabeça e os ombros descem `head` px sobre o corpo, que desce `down` px.
## Sem rotação, escala nem skew: o desenho continua na grade de pixels. As linhas de baixo vencem
## as colisões, que é como a cabeça afunda nos ombros.
static func _lean_sheet(sheet: Texture2D, spec: Dictionary, max_cols := 99) -> Texture2D:
	var src := sheet.get_image()
	var cols := mini(floori(src.get_width() / float(FRAME_SIZE.x)), max_cols)
	var out := Image.create(cols * FRAME_SIZE.x, src.get_height(), false, src.get_format())
	for row in range(DIRECTION_ROWS.size()):
		var lean: int = spec[DIRECTION_ROWS[row]].lean
		var head: int = spec[DIRECTION_ROWS[row]].head
		var down: int = spec[DIRECTION_ROWS[row]].down
		for col in range(cols):
			var ox := col * FRAME_SIZE.x
			var oy := row * FRAME_SIZE.y
			for y in range(FRAME_SIZE.y):
				var shift := 0 if y >= STANCE_PIVOT_Y else roundi(lean * (STANCE_PIVOT_Y - y) / float(STANCE_PIVOT_Y))
				var dest_y := y + down + (head if y < STANCE_HEAD_ROWS else 0)
				if dest_y < 0 or dest_y >= FRAME_SIZE.y:
					continue
				out.blit_rect(src, Rect2i(ox + maxi(-shift, 0), oy + y, FRAME_SIZE.x - absi(shift), 1),
					Vector2i(ox + maxi(shift, 0), oy + dest_y))
	return ImageTexture.create_from_image(out)

func _atlas_frame(sheet: Texture2D, col: int, row: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(Vector2(col, row) * Vector2(FRAME_SIZE), FRAME_SIZE)
	return atlas

## Dublê do agachamento enquanto a folha desenhada não chega: o idle com as canelas e os
## pés no lugar e o resto do corpo CROUCH_DROP_PX mais baixo. Uma linha por direção.
func _bent_sheet(idle_sheet: Texture2D) -> Texture2D:
	var standing := idle_sheet.get_image()
	var bent := Image.create(FRAME_SIZE.x, standing.get_height(), false, standing.get_format())
	for row in range(DIRECTION_ROWS.size()):
		var top := row * FRAME_SIZE.y
		bent.blit_rect(standing, Rect2i(0, top, FRAME_SIZE.x, CROUCH_KNEE_Y - CROUCH_DROP_PX),
			Vector2i(0, top + CROUCH_DROP_PX))
		bent.blit_rect(standing, Rect2i(0, top + CROUCH_KNEE_Y, FRAME_SIZE.x, FRAME_SIZE.y - CROUCH_KNEE_Y),
			Vector2i(0, top + CROUCH_KNEE_Y))
	return ImageTexture.create_from_image(bent)

## Deslocamento (px) somado ao offset base do sprite no quadro `frame` de `anim_state`.
## `direction` é o vetor de grade (como em _animation_for); `d` é ele projetado na tela.
static func motion_offset(anim_state: String, frame: int, direction: Vector2i) -> Vector2:
	# com a pose desenhada, o avanço do gesto só faria os pés escorregarem.
	# Ficam o tremor do tropeço e o recuo da largada (POSE_KEEPS_MOTION); o pulo se mostra pelo
	# arco, em position.y.
	var key: String = DIRECTION_TO_KEY.get(direction, {}).get("key", "")
	if not (anim_state in POSE_KEEPS_MOTION) and ACTION_POSE_SHEETS.get(anim_state, {}).has(key):
		return Vector2.ZERO
	var base := Vector2(_motion_value(MOTION_SHAKE_X, anim_state, frame), _motion_value(MOTION_Y, anim_state, frame))
	return base + screen_step(direction) * _motion_value(MOTION_PUSH, anim_state, frame)

## A direção de grade projetada na tela (a isométrica 2:1): o `d` do empurrão e da poeira.
static func screen_step(direction: Vector2i) -> Vector2:
	return Vector2(signi(direction.x - direction.y), signi(direction.x + direction.y))

static func _motion_value(table: Dictionary, key: String, frame: int) -> float:
	var values: Array = table.get(key, [])
	return float(values[frame]) if frame >= 0 and frame < values.size() else 0.0

## Aplica o movimento do quadro atual. Só mexe em `offset`: `position.y` do sprite é do
## arco de pulo (e a sombra de contato é calculada a partir dele).
func _apply_motion() -> void:
	var anim_state := String(_animated_sprite.animation).get_slice("_", 0)
	_animated_sprite.offset = _sprite_base_offset + motion_offset(
		anim_state, _animated_sprite.frame, _last_direction)

## `from_hop`: a troca de pose é do próprio pulinho; qualquer outra o corta (único ponto onde
## andar, correr, pegar, interagir, armar de novo etc. cortam o pulinho sem editar cada um).
func _play_animation(state_name: String, direction: Vector2i, from_hop := false) -> void:
	if not from_hop:
		_cancel_unarm_hop()
	var info = _animation_for(state_name, direction)
	_animated_sprite.flip_h = info.flip
	_animated_sprite.play(info.anim)
	_apply_motion()  # a anim pode não ter mudado (sem sinal), mas o estado sim
	if _procedural_rig != null:
		_procedural_rig.anim_state = "trip" if state_name == "rotate" else state_name
		_procedural_rig.set_direction(direction)

func _ready() -> void:
	position = grid_to_world(grid_position)
	z_index = int(position.y) + 1
	_ensure_contact_shadow()
	_ensure_procedural_rig()
	_animated_sprite.sprite_frames = _build_sprite_frames()
	_sprite_base_y = _animated_sprite.position.y
	_sprite_base_offset = _animated_sprite.offset
	_animated_sprite.frame_changed.connect(_apply_motion)
	_animated_sprite.animation_changed.connect(_apply_motion)
	_animated_sprite.self_modulate.a = 0.0 if use_procedural_25d else 1.0
	_play_animation("idle", _last_direction)
	if _procedural_rig != null:
		_procedural_rig.set_direction(_last_direction, true)
	_ensure_audio_listener()

func _ensure_procedural_rig() -> void:
	if _procedural_rig != null:
		return
	_procedural_rig = ProceduralArthur25DScript.new()
	_procedural_rig.name = "ProceduralArthur25D"
	_procedural_rig.visible = use_procedural_25d
	add_child(_procedural_rig)

func _ensure_contact_shadow() -> void:
	if _shadow != null:
		return
	_shadow = Polygon2D.new()
	_shadow.name = "ContactShadow"
	var pts: Array[Vector2] = []
	for i in range(24):
		var a := TAU * float(i) / 24.0
		pts.append(Vector2(cos(a) * 15.0, sin(a) * 7.5))
	_shadow.polygon = PackedVector2Array(pts)
	_shadow.color = SHADOW_GROUND
	_shadow.position = Vector2(0.0, -1.0)
	add_child(_shadow)
	move_child(_shadow, 0)

func _ensure_audio_listener() -> void:
	var listener := AudioListener2D.new()
	add_child(listener)
	listener.make_current()

func _process(_delta: float) -> void:
	z_index = int(position.y) + 1
	if _shadow != null and _animated_sprite != null:
		var lift := clampf((_sprite_base_y - _animated_sprite.position.y) / JUMP_ARC_HEIGHT_PX, 0.0, 1.0)
		var sc := lerpf(1.0, 0.62, lift)
		_shadow.scale = Vector2(sc, sc)
		_shadow.color = SHADOW_GROUND.lerp(SHADOW_AIRBORNE, lift)
		if _procedural_rig != null:
			_procedural_rig.jump_elevation = maxf(0.0, _sprite_base_y - _animated_sprite.position.y)

## Gira suavemente o Sr. Arthur em 360° conforme a frequência contínua varrida no Scroll de Afinação.
## Utiliza o mapeamento rigoroso de ProceduralArthur25D.angle_for_frequency para garantir
## que a direção apontada na varredura corresponda 100% ao vetor de caminhada da nota ao soltar!
func set_tuning_sweep_frequency(freq_hz: float) -> void:
	if _procedural_rig == null:
		return
	var nearest_key := NoteMapping.nearest_note_for_frequency(freq_hz)
	var nearest_col := NoteMapping.color_for(nearest_key) if NoteMapping.NOTES.has(nearest_key) else Color(0.95, 0.82, 0.45)
	var angle_rad := ProceduralArthur25DScript.angle_for_frequency(freq_hz)
	_procedural_rig.set_continuous_tuning_angle(angle_rad, nearest_col)

func clear_tuning_sweep() -> void:
	if _procedural_rig != null:
		_procedural_rig.clear_continuous_tuning()

## Reseta o estado do personagem para início ou repetição de fase.
func reset() -> void:
	# O fim do gesto e a saída do tropeço que estavam marcados não valem mais.
	_gesture_gen += 1
	_trip_gen += 1
	_land_now()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _animated_sprite != null:
		_reset_sprite_arc()
	_run_next = false
	_jump_next = false
	_next_walk_frame = 0
	state = State.IDLE
	_last_note_key = ""
	_last_note_time_ms = 0
	_play_animation("idle", _last_direction)
	armed_state_changed.emit(false, false)

## Recebe a nota disparada pelo joystick. Trata movimento, ação ou ignora se for reservada.
func handle_note(note_key: String) -> void:
	if is_tripping():
		AudioManager.play_trip_blocked_sfx()
		return
	if NoteMapping.is_action_note(note_key):
		handle_action(note_key)
		return
	if not NoteMapping.is_movement_note(note_key):
		return
	var dir := NoteMapping.direction_for(note_key)
	var now := Time.get_ticks_msec()
	var is_double_tap := (note_key == _last_note_key
						  and now - _last_note_time_ms < DOUBLE_TAP_WINDOW_MS)
	if _jump_next:
		leap(dir)
	elif _run_next:
		_run_next = false
		_try_run(dir, INF, true)  # a corrida armada antecipa; o toque duplo, não
		armed_state_changed.emit(false, false)
	elif is_double_tap:
		_try_run(dir)
	else:
		_try_walk(dir)
	_last_note_key = note_key
	_last_note_time_ms = now

## Consome o que estiver armado e salta (com embalo se a corrida também estava armada).
## O Playground chama direto quando a melodia pede o salto: vale mesmo que um tropeço
## tenha desarmado o Si.
func leap(dir: Vector2i) -> void:
	var was_armed := _run_next or _jump_next
	var run_up := _run_next
	_run_next = false
	_jump_next = false
	_try_jump(dir, run_up)
	if was_armed:
		armed_state_changed.emit(false, false)

## O tropeço desarmou um salto que a melodia ainda espera: volta a agachar, virado como
## estava. Não anuncia nada, a pista da nota vem em seguida.
func rearm_jump() -> void:
	if state != State.IDLE:
		return
	_jump_next = true
	_last_direction = _facing_before_trip
	_play_rest()
	armed_state_changed.emit(_run_next, _jump_next)

## Solta o que estiver armado sem agir (o Si que a melodia não usou para saltar).
func disarm() -> void:
	if not (_run_next or _jump_next):
		return
	_run_next = false
	_jump_next = false
	_return_to_idle_if_static()
	armed_state_changed.emit(false, false)

## Dá para pisar ou aterrissar: sem parede, obstáculo ou bueiro.
func _can_stand(cell: Vector2i) -> bool:
	return not blocked_tiles.get(cell, false) and not hazard_tiles.get(cell, false)

## `max_sec`: teto do passo, para quem tem a próxima nota com hora marcada.
func _try_walk(dir: Vector2i, max_sec := INF) -> void:
	var target := grid_position + dir
	if not _can_stand(target):
		_enter_trip(dir)
		return
	grid_position = target
	moved.emit(grid_position)
	_when_grounded(_show_walk.bind(dir, target, max_sec))

func _show_walk(dir: Vector2i, target: Vector2i, max_sec: float) -> void:
	_last_direction = dir
	state = State.WALK
	_play_animation("walk", dir)
	_animated_sprite.set_frame_and_progress(_next_walk_frame, 0.0)
	_next_walk_frame = 2 - _next_walk_frame
	spawn_cane_acoustic_pulse(_last_note_key)
	AudioManager.play_cane_step_sfx()
	_tween_to(grid_to_world(target), minf(MOVE_DURATION, max_sec))

## Quanto o passo da corrida dura: x = a antecipação (o recuo antes de sair), y = o deslocamento.
## A antecipação só existe na corrida armada e só come a sobra do passo: ela + o deslocamento nunca
## passam de `max_sec` (o toque duplo e o passo sem sobra saem direto).
static func run_step_timing(armed: bool, max_sec := INF) -> Vector2:
	var windup := clampf(max_sec - RUN_MOVE_DURATION, 0.0, RUN_WINDUP_SEC) if armed else 0.0
	return Vector2(windup, maxf(minf(RUN_MOVE_DURATION, max_sec - windup), 0.0))

## `armed`: a corrida veio do Lá# (e não do toque duplo), então ele recua antes de sair.
func _try_run(dir: Vector2i, max_sec := INF, armed := false) -> void:
	var target := grid_position + dir
	if not _can_stand(target):
		_enter_trip(dir)
		return
	grid_position = target
	moved.emit(grid_position)
	_when_grounded(_show_run.bind(dir, target, max_sec, armed))

## O som e o pulso da bengala saem no toque; só o deslocamento espera a antecipação. O passo
## sai rápido e assenta (seno, saída suave), em vez de velocidade constante e parada seca.
func _show_run(dir: Vector2i, target: Vector2i, max_sec: float, armed: bool) -> void:
	_last_direction = dir
	state = State.RUN
	var timing := run_step_timing(armed, max_sec)
	spawn_cane_acoustic_pulse(_last_note_key)
	AudioManager.play_cane_step_sfx()
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if timing.x > 0.0:
		_play_animation("runset", dir)
		_tween.tween_interval(timing.x)
		_tween.tween_callback(_begin_run_burst.bind(dir))
	else:
		_begin_run_burst(dir)
	_tween.tween_property(self, "position", grid_to_world(target), timing.y) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.finished.connect(_on_run_step_finished)

## A arrancada: a corrida começa no pé alternado (o contador é o da caminhada) e a poeira sai
## atrás dos calcanhares.
func _begin_run_burst(dir: Vector2i) -> void:
	if state != State.RUN:  # tropeçou ou recomeçou durante a antecipação
		return
	_play_animation("run", dir)
	_animated_sprite.set_frame_and_progress(_next_walk_frame, 0.0)
	_next_walk_frame = 2 - _next_walk_frame
	_spawn_dust_puffs(DUST_PUFF_COUNT, -screen_step(dir))

## A chegada: a poeira escorrega para a frente e ele volta ao repouso (que é a largada, se a
## corrida estiver armada de novo).
func _on_run_step_finished() -> void:
	if state == State.TRIP:
		return
	_spawn_dust_puffs(DUST_LAND_PUFF_COUNT, screen_step(_last_direction), true)
	_on_tween_finished()

## Retorna a posição no mundo onde a ponta da bengala toca o solo (`sweep`: na bengalada).
func get_cane_tip_world_position(sweep := false) -> Vector2:
	var entry: Dictionary = DIRECTION_TO_KEY.get(_last_direction, { "key": "s", "flip": false })
	var tip: Vector2 = CANE_TIP_BY_KEY[entry.key]
	if sweep:
		tip = SWEEP_CANE_TIP_BY_KEY.get(entry.key, tip)
	if entry.flip:
		tip.x = -tip.x
	return position + tip

## Emite um pulso acústico no solo na posição da ponta da bengala.
func spawn_cane_acoustic_pulse(note_key: String = "") -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var pulse := CaneAcousticPulseScript.new()
	var col := Color(0.75, 0.94, 1.0)
	if not note_key.is_empty() and NoteMapping.NOTES.has(note_key):
		col = NoteMapping.color_for(note_key)
	var tip_pos := get_cane_tip_world_position()
	pulse.setup(tip_pos, col)
	get_parent().add_child(pulse)
	if _procedural_rig != null:
		_procedural_rig.trigger_cane_tap_spark()
	cane_tapped.emit(tip_pos, note_key)

## Salto: passa por cima da casa do meio (chão livre ou bueiro) e cai na segunda.
## Parede no meio, ou chegada ocupada: tropeça sem sair do lugar, e o caminho
## continua sendo um só.
func _try_jump(dir: Vector2i, run_up := false) -> void:
	var over := grid_position + dir
	var landing := over + dir
	if blocked_tiles.get(over, false) or not _can_stand(landing):
		_enter_trip(dir)
		return
	var takeoff := grid_position
	grid_position = landing
	moved.emit(grid_position)
	_when_grounded(_show_jump.bind(dir, takeoff, landing, run_up))

## Impulso (joelhos dobrados, ou a corrida de embalo), um arco só até a chegada e a
## aterrissagem agachada.
func _show_jump(dir: Vector2i, takeoff: Vector2i, landing: Vector2i, run_up: bool) -> void:
	if _tween:
		_tween.kill()
	_jumping = true
	state = State.RUN  # reusa RUN: para quem pergunta se ele está andando, está
	_last_direction = dir
	var from := grid_to_world(takeoff)
	var wait_sec := JUMP_CROUCH_SEC
	if run_up:
		wait_sec = JUMP_RUN_UP_SEC
		from = from.lerp(grid_to_world(takeoff + dir), JUMP_RUN_UP_TILES)
		_play_animation("run", dir)
		_spawn_dust_puffs()
	else:
		_play_animation("crouch", dir)
	_tween = create_tween()
	# Parado se já está na casa; se o salto interrompeu um passo, termina de chegar nela.
	_tween.tween_property(self, "position", from, wait_sec)
	_tween.tween_callback(_play_animation.bind("jump", dir))
	_tween.tween_callback(_emit_jump_beat.bind(&"takeoff"))
	_tween.tween_property(self, "position", grid_to_world(landing), JUMP_AIR_SEC)
	_tween.tween_callback(_touch_down.bind(dir))
	_tween.tween_interval(JUMP_LAND_SEC)
	_tween.tween_callback(_end_jump)
	_start_jump_arc(wait_sec, JUMP_AIR_SEC)

func _touch_down(dir: Vector2i) -> void:
	_reset_sprite_arc()
	_play_animation("crouch", dir)
	jump_beat.emit(&"landing")

func _emit_jump_beat(kind: StringName) -> void:
	jump_beat.emit(kind)

func _end_jump() -> void:
	_jumping = false
	_on_tween_finished()

## Durante o salto o que chegar espera o chão.
func _when_grounded(act: Callable) -> void:
	if _jumping or not _after_jump.is_empty():
		_after_jump.append(act)
	else:
		act.call()

## Roda o que esperou o salto, um deslocamento de cada vez.
func _run_after_jump() -> void:
	while not _jumping and state == State.IDLE and not _after_jump.is_empty():
		_after_jump.pop_front().call()

## Interrompe o salto (recomeço): Arthur já está na casa de grid_position.
func _land_now() -> void:
	if not _jumping and _after_jump.is_empty():
		return
	_jumping = false
	_trip_pending = false
	_after_jump.clear()
	if _tween:
		_tween.kill()
	position = grid_to_world(grid_position)
	_reset_sprite_arc()

func _tween_to(target_world: Vector2, duration: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position", target_world, duration)
	_tween.finished.connect(_on_tween_finished)

func _on_tween_finished() -> void:
	if state == State.TRIP:
		return
	state = State.IDLE
	_play_rest()
	_run_after_jump()

## Parado: agachado se o pulo está armado (que vence a corrida), na largada se a corrida está
## armada; senão, respirando.
func _play_rest() -> void:
	var rest := "crouch" if _jump_next else ("runprep" if _run_next else "idle")
	_play_animation(rest, _last_direction)

func _enter_trip(dir: Vector2i, reason: int = TripReason.WALL) -> void:
	var was_armed := _run_next or _jump_next
	if not is_tripping():
		_facing_before_trip = _last_direction
	_run_next = false   # tropeçar cancela qualquer corrida/salto armado
	_jump_next = false
	if was_armed:
		armed_state_changed.emit(false, false)
	# Errou no meio do salto: o arco termina e o tropeço é na chegada. O som e o tremor
	# da tela vêm na hora do toque.
	if _jumping or not _after_jump.is_empty():
		_trip_pending = true
		_after_jump.append(_show_trip.bind(dir))
	else:
		_show_trip(dir)
	blocked.emit(dir, reason)
	trip_state_changed.emit(true)

func _show_trip(dir: Vector2i) -> void:
	_trip_pending = false
	_reset_sprite_arc()  # cancela qualquer arco em andamento e devolve sprite ao base
	state = State.TRIP
	_last_direction = dir
	_play_animation("trip", dir)
	# Tropeço em cima de tropeço: recomeça, senão o tremor aparece pela metade (ou nada).
	_animated_sprite.set_frame_and_progress(0, 0.0)
	_trip_gen += 1
	get_tree().create_timer(TRIP_DURATION_SEC).timeout.connect(_on_trip_timeout.bind(_trip_gen))

## Só o timer do tropeço em curso encerra o tropeço (o de um tropeço anterior ou de antes
## do reset acorda e não faz nada).
func _on_trip_timeout(gen: int) -> void:
	if gen == _trip_gen:
		_exit_trip()

func _exit_trip() -> void:
	if not is_instance_valid(self):
		return  # Character foi liberado antes do timer disparar
	if state != State.TRIP:
		return
	state = State.IDLE
	_play_animation("idle", _last_direction)
	trip_state_changed.emit(false)

## Tropeçando, ou com o tropeço esperando o chão.
func is_tripping() -> bool:
	return state == State.TRIP or _trip_pending

## Conversão grade → coordenadas de mundo (projeção isométrica padrão 2:1).
func grid_to_world(g: Vector2i) -> Vector2:
	var wx := float(g.x - g.y) * TILE_WIDTH * 0.5
	var wy := float(g.x + g.y) * TILE_HEIGHT * 0.5
	return Vector2(wx, wy)

## Executa uma ação especial (não-movimento). No-op se tropeçando ou se a nota não é ação.
func handle_action(note_key: String) -> void:
	if is_tripping():
		return
	if not NoteMapping.is_action_note(note_key):
		return
	var aid := NoteMapping.action_id_for(note_key)
	match aid:
		"pegar":    _do_pegar()
		"interagir": _do_interagir()
		"correr":  _do_correr()
		"pular":   _do_pular()
		_:         push_warning("handle_action: action_id desconhecido '%s'" % aid)
	action_performed.emit(aid, grid_position, _last_direction)

func _do_pegar() -> void:
	_when_grounded(_show_pegar)

func _show_pegar() -> void:
	# Gesto de "pegar": anim interact (pose desenhada ou avanço curto por offset).
	_play_animation("interact", _last_direction)
	# Gesto sobre o mesmo gesto: play() só retoma de onde estava, então o 2º toque recomeça à mão.
	_animated_sprite.set_frame_and_progress(0, 0.0)
	listening_focus_requested.emit(position)
	_start_gesture_timer(INTERACT_DURATION_SEC)

func _do_interagir() -> void:
	_when_grounded(_show_interagir)

func _show_interagir() -> void:
	# "Varredura com a bengala": anim attack (5 dirs, 7 frames @ 12fps), avanço por offset.
	_play_animation("attack", _last_direction)
	_animated_sprite.set_frame_and_progress(0, 0.0)
	tactile_pulse_requested.emit(get_cane_tip_world_position(true), grid_position, _last_direction)
	_start_gesture_timer(ATTACK_DURATION_SEC)

## A marca sobe quando o gesto é executado (não quando entra na fila), então só o timer do
## último gesto mostrado volta ao repouso.
func _start_gesture_timer(sec: float) -> void:
	_gesture_gen += 1
	get_tree().create_timer(sec).timeout.connect(_on_gesture_timeout.bind(_gesture_gen))

func _on_gesture_timeout(gen: int) -> void:
	if gen == _gesture_gen:
		_return_to_idle_if_static()

## Testar antes de pisar (Confianca.gd): aponta a bengala (ou estende a mão) para o lado, sem
## andar, sem som e sem nenhum efeito de ação. Nota de ação não tem lado: vale o de antes.
func apontar(dir: Vector2i, com_bengala: bool) -> void:
	if state != State.IDLE or is_tripping():
		return
	if dir != Vector2i.ZERO:
		_last_direction = dir
	_play_animation("attack" if com_bengala else "interact", _last_direction)
	_animated_sprite.set_frame_and_progress(0, 0.0)
	_start_gesture_timer(ATTACK_DURATION_SEC if com_bengala else INTERACT_DURATION_SEC)

## Sem confiança, senta-se: a pose agachada, enquanto a sentada não é desenhada.
func sentar() -> void:
	_gesture_gen += 1
	_play_animation("crouch", _last_direction)

func _do_tatear() -> void:
	_do_interagir()

func _do_escutar() -> void:
	_do_pegar()

func tatear() -> void:
	_do_interagir()
	action_performed.emit("interagir", grid_position, _last_direction)

func escutar() -> void:
	_do_pegar()
	action_performed.emit("pegar", grid_position, _last_direction)

func _do_correr() -> void:
	if _run_next:
		_run_next = false
		_return_to_idle_if_static()
		armed_state_changed.emit(_run_next, _jump_next)
		AccessibleAnnouncer.announce("cancel", "Corrida desarmada.")
		return
	# Arma correr: ele espera parado (o botão aceso avisa). Próximo handle_note vira _try_run.
	_run_next = true
	_return_to_idle_if_static()
	armed_state_changed.emit(_run_next, _jump_next)
	AccessibleAnnouncer.announce("confirm", "Corrida armada.")

func _do_pular() -> void:
	if _jump_next:
		_jump_next = false
		_return_to_idle_if_static()
		armed_state_changed.emit(_run_next, _jump_next)
		AccessibleAnnouncer.announce("cancel", "Salto desarmado.")
		_start_unarm_hop()  # só aqui: o disarm() silencioso da melodia não passa por este ramo
		return
	# Arma pular: espera agachado e parado até a direção (ou o tropeço).
	_jump_next = true
	_return_to_idle_if_static()
	armed_state_changed.emit(_run_next, _jump_next)
	AccessibleAnnouncer.announce("confirm", "Salto armado.")

## Volta ao repouso (idle, ou agachado) se o personagem não começou a se mexer.
func _return_to_idle_if_static() -> void:
	if not is_instance_valid(self):
		return
	if state == State.IDLE:
		_play_rest()

## Um arco só (parábola) no sprite, junto com o deslocamento pelo chão: espera o
## impulso, sobe e desce enquanto a posição vai até a casa de chegada.
func _start_jump_arc(wait_sec: float, air_sec: float) -> void:
	_reset_sprite_arc()
	_arc_tween = create_tween().set_trans(Tween.TRANS_QUAD)
	_arc_tween.tween_interval(wait_sec)
	_arc_tween.tween_property(_animated_sprite, "position:y",
		_sprite_base_y - JUMP_ARC_HEIGHT_PX, air_sec * 0.5).set_ease(Tween.EASE_OUT)
	_arc_tween.tween_property(_animated_sprite, "position:y",
		_sprite_base_y, air_sec * 0.5).set_ease(Tween.EASE_IN)

## Cancela qualquer arco em andamento e devolve o sprite ao Y base.
func _reset_sprite_arc() -> void:
	if _arc_tween:
		_arc_tween.kill()
		_arc_tween = null
	_animated_sprite.position.y = _sprite_base_y

## O 2º Si (o ramo de desarmar de _do_pular): dois quiques curtos no lugar, de pé na pose do
## pulo, com um toque agachado depois de cada um (UNARM_HOPS). NÃO prende nada: state,
## grid_position, position, _tween, _jumping e _after_jump ficam como estão, então a nota seguinte
## começa na hora e o corta (ver _play_animation). Fica parado se não está de pé, solto e sem
## nada na fila do salto; com a corrida armada o 2º Si segue devolvendo a largada.
func _start_unarm_hop() -> void:
	if state != State.IDLE or _jumping or not _after_jump.is_empty() or _run_next:
		return
	if not is_inside_tree() or _animated_sprite == null:
		return
	# O timer solto de um gesto anterior (Si Lá Si) acordaria no meio do pulinho e o cortaria:
	# a marca sobe, e ele já não é o do momento.
	_gesture_gen += 1
	_reset_sprite_arc()
	_arc_tween = create_tween().set_trans(Tween.TRANS_QUAD)
	_hop_tween = _arc_tween
	_hop_pose("jump")
	for i in range(UNARM_HOPS.size()):
		var peak: float = UNARM_HOPS[i][0]
		var half_sec: float = UNARM_HOPS[i][1]
		if i > 0:
			_arc_tween.tween_callback(_hop_pose.bind("jump"))
		_arc_tween.tween_property(_animated_sprite, "position:y",
			_sprite_base_y - peak, half_sec).set_ease(Tween.EASE_OUT)
		_arc_tween.tween_property(_animated_sprite, "position:y",
			_sprite_base_y, half_sec).set_ease(Tween.EASE_IN)
		_arc_tween.tween_callback(_hop_pose.bind("crouch"))
		_arc_tween.tween_interval(UNARM_HOP_TOUCH_SEC)
	_arc_tween.tween_callback(_end_unarm_hop)

func _hop_pose(pose: String) -> void:
	_play_animation(pose, _last_direction, true)

## O pulinho acabou sozinho: volta ao repouso (idle).
func _end_unarm_hop() -> void:
	_hop_tween = null
	_return_to_idle_if_static()

## Corta o pulinho, se está vivo, e devolve o sprite ao chão. Um _hop_tween que o reset, o
## tropeço ou o salto já mataram (o _arc_tween é outro) só é esquecido: o arco novo não se toca.
func _cancel_unarm_hop() -> void:
	if _hop_tween == null:
		return
	if _hop_tween == _arc_tween and _hop_tween.is_valid():
		_reset_sprite_arc()
	_hop_tween = null

## Spawna N polígonos de poeira na posição atual; cada um sobe, desvanece e se
## autodestroi. top_level=true mantém-os fixos no mundo (não seguem o personagem).
## `trail` (um passo de tela, ver screen_step) empurra a poeira para esse lado: nasce um pouco
## adiante e escorrega mais nele. `small`: os quadradinhos menores e mais curtos da chegada.
func _spawn_dust_puffs(count := DUST_PUFF_COUNT, trail := Vector2.ZERO, small := false) -> void:
	for i in range(count):
		var puff := Polygon2D.new()
		var s: float = randf_range(2.0, 3.0) if small else randf_range(2.0, 4.0)
		puff.polygon = PackedVector2Array([
			Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)
		])
		puff.color = DUST_PUFF_COLOR
		puff.top_level = true
		puff.position = position + Vector2(randf_range(-12.0, 12.0), randf_range(0.0, 8.0)) + trail * 6.0
		add_child(puff)
		var lifetime: float = DUST_PUFF_LIFETIME * randf_range(0.7, 1.0) * (0.7 if small else 1.0)
		var drift := Vector2(randf_range(-10.0, 10.0), -randf_range(8.0, 14.0))
		if trail != Vector2.ZERO:
			drift += trail * randf_range(6.0, 12.0)
		puff.set_meta("drift", drift)
		var t := puff.create_tween()
		t.set_parallel(true)
		t.tween_property(puff, "modulate:a", 0.0, lifetime)
		t.tween_property(puff, "position", puff.position + drift, lifetime)
		t.chain().tween_callback(puff.queue_free)
