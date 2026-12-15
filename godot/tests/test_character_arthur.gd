extends GutTest
## Sr. Arthur novo (folhas do pipeline de pixel art): idle estático 64x64 e caminhada de 4 quadros,
## 5 linhas de direção. walk usa a folha de caminhada e run, a mesma caminhada inclinada para a frente
## (montada em memória); o resto é o idle com movimento procedural (offset por quadro). Nomes e
## contagens das animações são os de antes (mais as da largada); walk/run têm fps próprios para o
## passo ser visível.

const CharacterScene := preload("res://scenes/Character.tscn")
const CaneAcousticPulseScript := preload("res://scripts/CaneAcousticPulse.gd")

const SHEET := "res://assets/sprites/pipeline/character/arthur_idle_64x320.png"
const WALK_SHEET := "res://assets/sprites/pipeline/character/arthur_walk_64x64.png"
const WALK_STATES := ["walk"]
const BREATH_SHEET := "res://assets/sprites/pipeline/character/arthur_breath_64x64.png"
## Direções cuja caminhada são 2 poses geradas (A, B, A, B); as outras têm 4 quadros.
const TWO_POSE_ROWS := ["s", "e", "ne"]
## Ações com pose gerada: direção da folha -> [folha, linha], nos quadros listados (nos outros, o idle).
const POSE_DIR := "res://assets/sprites/pipeline/character/"
const POSES := {
	"attack": { "frames": [1, 2, 3, 4, 5], "rows": {
		"se": ["arthur_bengala_poses_diag_64x128.png", 0],
		"e": ["arthur_bengala_poses_e_64x128.png", 1],
		"ne": ["arthur_bengala_poses_ne_64x64.png", 0],
		"s": ["arthur_bengala_poses_sn_64x128.png", 0],
		"n": ["arthur_bengala_poses_sn_64x128.png", 1] } },
	"interact": { "frames": [1, 2, 3], "rows": {
		"se": ["arthur_pegar_poses_diag_64x128.png", 0],
		"e": ["arthur_pegar_poses_e_64x128.png", 1],
		"ne": ["arthur_pegar_poses_diag_64x128.png", 1],
		"s": ["arthur_pegar_poses_sn_64x128.png", 0],
		"n": ["arthur_pegar_poses_n_64x64.png", 0] } },
	"trip": { "frames": [0, 1, 2, 3], "rows": {
		"se": ["arthur_tropeco_poses_diag_64x128.png", 0],
		"e": ["arthur_tropeco_poses_e_64x128.png", 0],
		"ne": ["arthur_tropeco_poses_diag_64x128.png", 1],
		"s": ["arthur_tropeco_poses_sn_64x128.png", 0],
		"n": ["arthur_tropeco_poses_sn_64x128.png", 1] } },
	"jump": { "frames": [0, 1, 2, 3, 4], "rows": {
		"s": ["arthur_pulo_poses_64x320.png", 0],
		"se": ["arthur_pulo_poses_64x320.png", 1],
		"e": ["arthur_pulo_poses_64x320.png", 2],
		"ne": ["arthur_pulo_poses_64x320.png", 3],
		"n": ["arthur_pulo_poses_64x320.png", 4] } },
	# Folha opcional: enquanto não existir, o agachamento é o idle de pernas encurtadas.
	"crouch": { "frames": [0], "rows": {
		"s": ["arthur_agacha_poses_64x320.png", 0],
		"se": ["arthur_agacha_poses_64x320.png", 1],
		"e": ["arthur_agacha_poses_64x320.png", 2],
		"ne": ["arthur_agacha_poses_64x320.png", 3],
		"n": ["arthur_agacha_poses_64x320.png", 4] } },
	# Folha opcional: enquanto não existir, a largada é a caminhada com o tronco inclinado.
	# A pose é o último quadro da preparação e o único do recuo (os outros: idle e uma ligação em código).
	"runprep": { "frames": [2], "rows": {
		"s": ["arthur_largada_poses_64x320.png", 0],
		"se": ["arthur_largada_poses_64x320.png", 1],
		"e": ["arthur_largada_poses_64x320.png", 2],
		"ne": ["arthur_largada_poses_64x320.png", 3],
		"n": ["arthur_largada_poses_64x320.png", 4] } },
	"runset": { "frames": [0], "rows": {
		"s": ["arthur_largada_poses_64x320.png", 0],
		"se": ["arthur_largada_poses_64x320.png", 1],
		"e": ["arthur_largada_poses_64x320.png", 2],
		"ne": ["arthur_largada_poses_64x320.png", 3],
		"n": ["arthur_largada_poses_64x320.png", 4] } },
}
## Direções espelhadas -> linha da folha usada.
const MIRROR := { "w": "e", "sw": "se", "nw": "ne" }
const BASE_OFFSET := Vector2(0, -28)
const PIVOT := Vector2(32, 60)
const CANE_COLORS := ["f5efe4", "b9414b"]
const ROWS := ["s", "se", "e", "ne", "n"]
const STATES := {
	"idle":     { "count": 4, "fps": 1.0,  "loop": true },  # um quadro por passo de BREATH_CYCLE
	"walk":     { "count": 4, "fps": 4.8, "loop": true },
	"run":      { "count": 4, "fps": 8.0, "loop": true },
	"rotate":   { "count": 4, "fps": 10.0, "loop": false },
	"jump":     { "count": 5, "fps": 10.0, "loop": false },
	"interact": { "count": 4, "fps": 8.0, "loop": false },
	"attack":   { "count": 7, "fps": 12.0, "loop": false },
	"trip":     { "count": 5, "fps": 10.0, "loop": false },
	"crouch":   { "count": 1, "fps": 1.0,  "loop": true },
	"runprep":  { "count": 3, "fps": 10.0, "loop": false },  # idle, ligação e pose: assenta e segura
	"runset":   { "count": 1, "fps": 1.0,  "loop": true },   # a pose recuada pelo offset, antes do passo
}
## Direção na tela -> vetor de grade (o que o Character usa).
const GRID := {
	"s": Vector2i(1, 1), "se": Vector2i(1, 0), "e": Vector2i(1, -1), "ne": Vector2i(0, -1),
	"n": Vector2i(-1, -1), "nw": Vector2i(-1, 0), "w": Vector2i(-1, 1), "sw": Vector2i(0, 1),
}
## Direção na tela -> empurrão `d`.
const SCREEN := {
	"s": Vector2(0, 1), "se": Vector2(1, 1), "e": Vector2(1, 0), "ne": Vector2(1, -1),
	"n": Vector2(0, -1), "nw": Vector2(-1, -1), "w": Vector2(-1, 0), "sw": Vector2(-1, 1),
}

func _make_character() -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = Vector2i(5, 5)
	c.blocked_tiles = {}
	add_child_autofree(c)
	return c

func _play(c: Node, state_name: String, dir_name: String) -> void:
	c._last_direction = GRID[dir_name]
	c._play_animation(state_name, GRID[dir_name])

func _assert_idle_at_base(c: Node, context: String) -> void:
	assert_true(String(c._animated_sprite.animation).begins_with("idle"), "%s: volta ao idle" % context)
	assert_eq(c._animated_sprite.frame, 0, "%s: quadro 0" % context)
	assert_eq(c._animated_sprite.offset, BASE_OFFSET, "%s: offset base" % context)

func test_sprite_frames_use_pipeline_sheets_with_same_counts_and_fps():
	var c = _make_character()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	assert_eq(sf.get_animation_names().size(), 55, "11 estados x 5 linhas")
	for state_name in STATES:
		var info: Dictionary = STATES[state_name]
		for row in range(ROWS.size()):
			var anim := "%s_%s" % [state_name, ROWS[row]]
			assert_true(sf.has_animation(anim), "falta %s" % anim)
			var count: int = c.BREATH_CYCLE.size() if state_name == "idle" else info.count
			assert_eq(sf.get_frame_count(anim), count, "contagem de %s" % anim)
			assert_eq(sf.get_animation_speed(anim), info.fps, "fps de %s" % anim)
			assert_eq(sf.get_animation_loop(anim), info.loop, "loop de %s" % anim)
			for i in range(sf.get_frame_count(anim)):
				var atlas := sf.get_frame_texture(anim, i) as AtlasTexture
				assert_not_null(atlas, "%s[%d] é AtlasTexture" % [anim, i])
				var walking: bool = state_name in WALK_STATES
				if state_name == "idle":
					var step: Array = c.BREATH_CYCLE[i]
					assert_eq(atlas.atlas.resource_path, BREATH_SHEET, "%s[%d] folha" % [anim, i])
					assert_eq(atlas.region, Rect2(step[0] * 64, row * 64, 64, 64), "%s[%d] região" % [anim, i])
					assert_almost_eq(sf.get_frame_duration(anim, i), float(step[1]), 0.001, "%s[%d] duração" % [anim, i])
					continue
				if state_name in POSES and ROWS[row] in POSES[state_name].rows and i in POSES[state_name].frames \
						and FileAccess.file_exists(POSE_DIR + POSES[state_name].rows[ROWS[row]][0]):
					var pose: Array = POSES[state_name].rows[ROWS[row]]
					assert_eq(atlas.atlas.resource_path, POSE_DIR + pose[0], "%s[%d] folha" % [anim, i])
					assert_eq(atlas.region, Rect2(0, pose[1] * 64, 64, 64), "%s[%d] região" % [anim, i])
					continue
				# dublês montados na memória, na mesma grade: o agachamento, a pose da largada e a
				# ligação entre o idle e ela
				if state_name == "crouch" or (state_name in ["runprep", "runset"] and i in POSES[state_name].frames) \
						or (state_name == "runprep" and i == 1):
					assert_eq(atlas.atlas.resource_path, "", "%s[%d] folha" % [anim, i])
					assert_eq(atlas.region, Rect2(0, row * 64, 64, 64), "%s[%d] região" % [anim, i])
					continue
				if state_name == "run":  # a caminhada inclinada, 4 colunas montadas na memória
					assert_eq(atlas.atlas.resource_path, "", "%s[%d] folha" % [anim, i])
					assert_eq(atlas.region, Rect2(i * 64, row * 64, 64, 64), "%s[%d] região" % [anim, i])
					continue
				assert_eq(atlas.atlas.resource_path, WALK_SHEET if walking else SHEET, "%s[%d] folha" % [anim, i])
				var column := i % 4 if walking else 0
				assert_eq(atlas.region, Rect2(column * 64, row * 64, 64, 64), "%s[%d] região" % [anim, i])
				assert_eq(sf.get_frame_duration(anim, i), 1.0, "%s[%d] duração" % [anim, i])

func test_scene_scale_and_pivot_offset():
	var c = CharacterScene.instantiate()
	var sprite: AnimatedSprite2D = c.get_node("AnimatedSprite")
	assert_eq(sprite.scale, Vector2(1, 1))
	assert_eq(sprite.offset, BASE_OFFSET)
	c.free()

func test_motion_offset_tables():
	var c = _make_character()
	for dir_name in GRID:
		var g: Vector2i = GRID[dir_name]
		var d: Vector2 = SCREEN[dir_name]
		# walk e idle: o movimento já está desenhado nos quadros, então o offset é zero.
		var bob := { "idle": [0, 0, 0, 0], "walk": [0, 0, 0, 0], "jump": [0, 0, 0, 0, 0], "crouch": [0],
			"runprep": [0, 0, 0] }
		for state_name in bob:
			for i in range(bob[state_name].size()):
				assert_eq(c.motion_offset(state_name, i, g), Vector2(0, bob[state_name][i]),
					"%s %s[%d]" % [state_name, dir_name, i])
		# o voo da corrida: só o quadro de cima sobe; o empurrão fixo de 1 px saiu
		var run_y := [0, -2, 0, -2]
		for i in range(run_y.size()):
			assert_eq(c.motion_offset("run", i, g), Vector2(0, run_y[i]),
				"run %s[%d]" % [dir_name, i])
		# o recuo antes da arrancada: a pose desenhada ainda aplica a tabela (2 px contra a direção)
		assert_eq(c.motion_offset("runset", 0, g), d * -2, "runset %s" % dir_name)
		var trip_x := [2, -2, 2, -2, 0]
		for i in range(trip_x.size()):
			assert_eq(c.motion_offset("trip", i, g), Vector2(trip_x[i], 0),
				"tropeço %s[%d]" % [dir_name, i])
		var rotate_x := [2, -2, 2, -2]
		for i in range(rotate_x.size()):
			assert_eq(c.motion_offset("rotate", i, g), Vector2(rotate_x[i], 0),
				"rotate %s[%d]" % [dir_name, i])
		var interact := [0, 1, 2, 1]
		for i in range(interact.size()):
			var reach: Vector2 = Vector2.ZERO if MIRROR.get(dir_name, dir_name) in POSES.interact.rows else d * interact[i]
			assert_eq(c.motion_offset("interact", i, g), reach,
				"interact %s[%d]" % [dir_name, i])
		var attack := [0, 1, 2, 2, 2, 1, 0]
		for i in range(attack.size()):
			var push: Vector2 = Vector2.ZERO if MIRROR.get(dir_name, dir_name) in POSES.attack.rows else d * attack[i]
			assert_eq(c.motion_offset("attack", i, g), push,
				"attack %s[%d]" % [dir_name, i])
	# Espelho (oeste): o recuo também espelha (contra a direção, que em w aponta para a esquerda).
	assert_eq(c.motion_offset("runset", 0, GRID["w"]).x, 2.0, "runset em w desloca x +2")
	# E chega ao sprite desenhado (offset não é espelhado pelo flip_h).
	_play(c, "runset", "w")
	assert_true(c._animated_sprite.flip_h, "w é espelhado")
	assert_eq(c._animated_sprite.offset, BASE_OFFSET + Vector2(2, 0), "runset em w no sprite")
	_play(c, "run", "w")
	assert_eq(c._animated_sprite.offset, BASE_OFFSET, "run em w no quadro 0 fica no offset base")

func test_armed_jump_crouches_and_armed_run_leans_into_the_stance_in_every_direction():
	for armed in [["B4", "crouch"], ["As4", "runprep"]]:
		for dir_name in GRID:
			var c = _make_character()
			c._last_direction = GRID[dir_name]
			c.handle_action(armed[0])
			var sprite: AnimatedSprite2D = c._animated_sprite
			assert_true(String(sprite.animation).begins_with(armed[1]), "%s em %s" % [armed[1], dir_name])
			assert_eq(sprite.offset, BASE_OFFSET, "%s parado em %s" % [armed[1], dir_name])
			assert_eq(sprite.flip_h, dir_name in ["nw", "w", "sw"], "flip em %s" % dir_name)

func test_reset_and_trip_exit_restore_base_offset():
	# reset() no meio do tropeço
	var c = _make_character()
	c.blocked_tiles = { Vector2i(4, 4): true }
	c.handle_note("C4")
	assert_eq(c.state, c.State.TRIP)
	c._animated_sprite.frame = 1
	assert_eq(c._animated_sprite.offset, BASE_OFFSET + Vector2(-2, 0), "tremor do tropeço")
	c.reset()
	_assert_idle_at_base(c, "reset no tropeço")

	# reset() no meio do attack: com a pose desenhada o corpo não desliza
	c = _make_character()
	c._last_direction = GRID["s"]
	c.tatear()
	c._animated_sprite.frame = 3
	assert_eq(c._animated_sprite.offset, BASE_OFFSET, "attack com pose, sem avanço")
	c.reset()
	_assert_idle_at_base(c, "reset no attack")

	# fim natural do tropeço (mesmo caminho do timer)
	c = _make_character()
	c.blocked_tiles = { Vector2i(4, 4): true }
	c.handle_note("C4")
	c._animated_sprite.frame = 2
	assert_ne(c._animated_sprite.offset, BASE_OFFSET)
	c._exit_trip()
	_assert_idle_at_base(c, "saída do tropeço")

	# animação estática interrompida pelo timer de retorno
	c = _make_character()
	_play(c, "rotate", "s")
	c._animated_sprite.frame = 1
	assert_ne(c._animated_sprite.offset, BASE_OFFSET)
	c._return_to_idle_if_static()
	_assert_idle_at_base(c, "fim do giro")

	# fim do tween de movimento no meio da corrida
	c = _make_character()
	_play(c, "run", "nw")
	c._animated_sprite.frame = 1  # o voo: o quadro 2 já é o contato, sem offset
	assert_ne(c._animated_sprite.offset, BASE_OFFSET)
	c._on_tween_finished()
	_assert_idle_at_base(c, "fim da corrida")

func test_trip_after_armed_jump_restarts_the_shake():
	var c = _make_character()
	c._last_direction = GRID["n"]
	c.blocked_tiles = { Vector2i(4, 4): true }
	c.handle_action("B4")
	c.handle_note("C4")            # troca o agachamento armado pelo tropeço
	assert_eq(c.state, c.State.TRIP)
	assert_eq(c._animated_sprite.frame, 0, "o tropeço recomeça do quadro 0")
	assert_eq(c._animated_sprite.offset, BASE_OFFSET + Vector2(2, 0))

func test_no_scale_or_rotation_during_states():
	var c = _make_character()
	var sprite: AnimatedSprite2D = c._animated_sprite
	var base_pos: Vector2 = sprite.position
	for state_name in STATES:
		for dir_name in GRID:
			_play(c, state_name, dir_name)
			for i in range(STATES[state_name].count):
				sprite.frame = i
				var context := "%s %s[%d]" % [state_name, dir_name, i]
				assert_eq(sprite.scale, Vector2.ONE, "%s: sem scale" % context)
				assert_eq(sprite.rotation, 0.0, "%s: sem rotação" % context)
				assert_eq(sprite.skew, 0.0, "%s: sem skew" % context)
				assert_eq(sprite.position, base_pos, "%s: position é só do arco de pulo" % context)
				assert_eq(sprite.offset, BASE_OFFSET + c.motion_offset(state_name, i, GRID[dir_name]),
					"%s: offset segue a tabela" % context)

## Bater na parede toca o tropeço; de lado, com o corpo desequilibrado.
func test_wall_bump_plays_the_stumble():
	var c = _make_character()
	c.blocked_tiles = { c.grid_position + GRID["e"]: true }
	c.handle_note("D4")
	assert_eq(c.state, c.State.TRIP)
	assert_eq(c._animated_sprite.animation, &"trip_e")
	var atlas := c._animated_sprite.sprite_frames.get_frame_texture("trip_e", 0) as AtlasTexture
	assert_eq(atlas.atlas.resource_path, POSE_DIR + POSES.trip.rows.e[0])
	c._exit_trip()
	_assert_idle_at_base(c, "depois do tropeço")

## Onde há pose, a bengala vai à frente: o pulso sonoro nasce na ponta desenhada.
func test_sweep_pulse_starts_at_the_drawn_cane_tip():
	for dir_name in GRID:
		var key: String = MIRROR.get(dir_name, dir_name)
		var c = _make_character()
		c._last_direction = GRID[dir_name]
		var resting: Vector2 = c.get_cane_tip_world_position() - c.position
		watch_signals(c)
		c.tatear()
		assert_signal_emitted(c, "tactile_pulse_requested")
		var tip: Vector2 = get_signal_parameters(c, "tactile_pulse_requested")[0] - c.position
		if key not in POSES.attack.rows:
			assert_eq(tip, resting, "%s: sem pose, ponta parada" % dir_name)
			continue
		var pose: Array = POSES.attack.rows[key]
		var img := Image.load_from_file(ProjectSettings.globalize_path(POSE_DIR + pose[0]))
		var drawn := _lowest_cane_pixel(img, Rect2(0, pose[1] * 64, 64, 64))
		assert_ne(drawn, Vector2.INF, "%s: bengala visível na pose" % dir_name)
		if MIRROR.has(dir_name):
			drawn.x = -drawn.x
		assert_lte(tip.distance_to(drawn), 2.0, "%s: pulso %s, bengala %s" % [dir_name, tip, drawn])
		assert_ne(tip, resting, "%s: ponta da pose, não a do idle" % dir_name)

## O gesto de pegar dura os seus 4 quadros.
func test_interact_lasts_its_frames():
	var c = _make_character()
	var fps: float = c._animated_sprite.sprite_frames.get_animation_speed("interact_e")
	assert_almost_eq(c.INTERACT_DURATION_SEC, 4.0 / fps, 0.01)

## Pixel mais baixo das cores da bengala no recorte, relativo ao pivô (x = média da linha).
func _lowest_cane_pixel(img: Image, region: Rect2) -> Vector2:
	for y in range(int(region.size.y) - 1, -1, -1):
		var xs: Array[int] = []
		for x in range(int(region.size.x)):
			var px := img.get_pixel(int(region.position.x) + x, int(region.position.y) + y)
			if px.a > 0.0 and px.to_html(false) in CANE_COLORS:
				xs.append(x)
		if not xs.is_empty():
			var sum := 0.0
			for x in xs:
				sum += x
			return Vector2(sum / xs.size(), y) - PIVOT
	return Vector2.INF

func test_cane_tip_matches_drawn_cane_in_all_directions():
	var img := Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	assert_not_null(img)
	for dir_name in GRID:
		var parent := Node2D.new()
		add_child_autofree(parent)
		var c = CharacterScene.instantiate()
		c.grid_position = Vector2i(5, 3)
		parent.add_child(c)
		_play(c, "idle", dir_name)
		var sprite: AnimatedSprite2D = c._animated_sprite
		var atlas := sprite.sprite_frames.get_frame_texture(sprite.animation, 0) as AtlasTexture
		var drawn := _lowest_cane_pixel(img, atlas.region)
		assert_ne(drawn, Vector2.INF, "bengala visível em %s" % dir_name)
		if sprite.flip_h:
			drawn.x = -drawn.x
		var tip: Vector2 = c.get_cane_tip_world_position() - c.position
		assert_lte(tip.distance_to(drawn), 2.0,
			"%s: ponta %s longe da bengala desenhada %s" % [dir_name, tip, drawn])
		c.spawn_cane_acoustic_pulse("D4")
		var pulses := parent.get_children().filter(func(n): return n is CaneAcousticPulseScript)
		assert_eq(pulses.size(), 1, "um pulso em %s" % dir_name)
		if pulses.size() == 1:
			assert_eq(pulses[0].position, c.get_cane_tip_world_position(), "pulso nasce na ponta em %s" % dir_name)

func _frame_pixels(c: Node, anim: String, index: int) -> PackedByteArray:
	var atlas := c._animated_sprite.sprite_frames.get_frame_texture(anim, index) as AtlasTexture
	var img := Image.load_from_file(ProjectSettings.globalize_path(atlas.atlas.resource_path))
	return img.get_region(Rect2i(atlas.region)).get_data()

## A corrida não repete mais a caminhada: é a caminhada inclinada para a frente (test_run_stance.gd).
func test_walk_frames_come_from_walk_sheet_and_differ():
	var c = _make_character()
	for row in ROWS:
		var idle := _frame_pixels(c, "idle_" + row, 0)
		for state_name in WALK_STATES:
			var anim := "%s_%s" % [state_name, row]
			var seen := {}
			for i in range(STATES[state_name].count):
				var atlas := c._animated_sprite.sprite_frames.get_frame_texture(anim, i) as AtlasTexture
				assert_eq(atlas.atlas.resource_path, WALK_SHEET, "%s[%d]" % [anim, i])
				var pixels := _frame_pixels(c, anim, i)
				assert_ne(pixels, idle, "%s[%d] não é o idle" % [anim, i])
				seen[pixels] = true
			var expected := 2 if row in TWO_POSE_ROWS else 4
			assert_eq(seen.size(), expected, "%s: %d quadros diferentes" % [anim, expected])

## Cada tile andado mostra 2 poses, longas o bastante para ver, sem um 3º quadro piscando no fim.
func test_each_step_shows_two_poses_long_enough_to_see():
	var c = _make_character()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	for step in [["walk_e", c.MOVE_DURATION, 0.18], ["run_e", c.RUN_MOVE_DURATION, 0.12]]:
		var fps := sf.get_animation_speed(step[0])
		assert_between(step[1] * fps, 1.7, 1.99, "%s: quadros mostrados por tile" % step[0])
		assert_gte(1.0 / fps, step[2], "%s: tempo de cada pose" % step[0])

## Respira parado: o corpo de cima desce e volta; o sprite não sai do lugar e os pés não mexem.
func test_idle_breathes_with_the_feet_planted():
	var c = _make_character()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	var idle_sheet := Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	for row in range(ROWS.size()):
		var anim: String = "idle_" + ROWS[row]
		var rest := idle_sheet.get_region(Rect2i(0, row * 64, 64, 64))
		assert_eq(_frame_pixels(c, anim, 0), rest.get_data(), "%s começa no idle" % anim)
		var seen := {}
		for i in range(sf.get_frame_count(anim)):
			var atlas := sf.get_frame_texture(anim, i) as AtlasTexture
			var img := Image.load_from_file(ProjectSettings.globalize_path(atlas.atlas.resource_path))
			var frame := img.get_region(Rect2i(atlas.region))
			seen[frame.get_data()] = true
			assert_eq(frame.get_region(Rect2i(0, 50, 64, 14)).get_data(),
				rest.get_region(Rect2i(0, 50, 64, 14)).get_data(), "%s[%d]: pés parados" % [anim, i])
		assert_gt(seen.size(), 1, "%s se mexe" % anim)
	for i in range(c.BREATH_CYCLE.size()):
		c._animated_sprite.frame = i
		assert_eq(c._animated_sprite.offset, BASE_OFFSET, "respiração sem balançar o sprite")

func test_consecutive_steps_alternate_the_starting_foot():
	var c = _make_character()
	var sprite: AnimatedSprite2D = c._animated_sprite
	for expected in [0, 2, 0, 2]:
		c._try_walk(GRID["se"])
		assert_eq(sprite.animation, &"walk_se")
		assert_eq(sprite.frame, expected, "passo começa no quadro %d" % expected)
		assert_eq(sprite.offset, BASE_OFFSET, "walk sem offset")
		c._on_tween_finished()
	# o pé seguinte vale também quando a direção muda
	c._try_walk(GRID["n"])
	assert_eq(sprite.frame, 0)
	c._on_tween_finished()
	c._try_walk(GRID["w"])
	assert_eq(sprite.frame, 2)
	assert_true(sprite.flip_h, "w é espelhado")

func test_step_started_mid_walk_jumps_to_the_next_foot():
	var c = _make_character()
	var sprite: AnimatedSprite2D = c._animated_sprite
	c._try_walk(GRID["s"])
	sprite.set_frame_and_progress(1, 0.5)
	c._try_walk(GRID["s"])   # mesma anim ainda tocando: play() sozinho não recomeça
	assert_eq(sprite.frame, 2)
	assert_eq(sprite.frame_progress, 0.0)

func test_blocked_step_does_not_consume_the_foot():
	var c = _make_character()
	c._try_walk(GRID["se"])          # esquerdo (quadro 0)
	c._on_tween_finished()
	c.blocked_tiles = { c.grid_position + GRID["se"]: true }
	c._try_walk(GRID["se"])          # parede: tropeço
	assert_eq(c.state, c.State.TRIP)
	c._exit_trip()
	c.blocked_tiles = {}
	c._try_walk(GRID["se"])
	assert_eq(c._animated_sprite.frame, 2)

func test_reset_restores_the_first_foot():
	var c = _make_character()
	c._try_walk(GRID["se"])
	c.reset()
	c._try_walk(GRID["se"])
	assert_eq(c._animated_sprite.frame, 0)

func test_flips_unchanged_while_walking():
	var c = _make_character()
	for dir_name in GRID:
		_play(c, "walk", dir_name)
		assert_eq(c._animated_sprite.flip_h, dir_name in ["nw", "w", "sw"], "flip em %s" % dir_name)
