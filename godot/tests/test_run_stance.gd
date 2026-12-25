extends GutTest
## A corrida armada deixa de ser "o Arthur parado em pé": ele se assenta numa postura de largada
## (inclinado para a frente, não agachado), recua um instante ao soltar a direção e arranca com poeira
## atrás dos calcanhares. Nada disso usa imagem nova: quando as folhas desenhadas chegarem
## (largada e agachamento), elas entram no lugar do dublê feito em código, sem mudar o jogo.

const CharacterScene := preload("res://scenes/Character.tscn")
const CharacterScript := preload("res://scripts/Character.gd")
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")

const POSE_DIR := "res://assets/sprites/pipeline/character/"
const SHEET := POSE_DIR + "arthur_idle_64x320.png"
const CROUCH_SHEET := POSE_DIR + "arthur_agacha_poses_64x320.png"
const START_SHEET := POSE_DIR + "arthur_largada_poses_64x320.png"
const JUMP_SHEET := POSE_DIR + "arthur_pulo_poses_64x320.png"
const BASE_OFFSET := Vector2(0, -28)
const PIVOT := Vector2(32, 60)
const CANE_COLORS := ["f5efe4", "b9414b"]
const ROWS := ["s", "se", "e", "ne", "n"]
const MIRROR := { "w": "e", "sw": "se", "nw": "ne" }
const EAST := Vector2i(1, -1)  # D4
const GRID := {
	"s": Vector2i(1, 1), "se": Vector2i(1, 0), "e": Vector2i(1, -1), "ne": Vector2i(0, -1),
	"n": Vector2i(-1, -1), "nw": Vector2i(-1, 0), "w": Vector2i(-1, 1), "sw": Vector2i(0, 1),
}

func _make_character(blocked := {}) -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = Vector2i(5, 5)
	c.blocked_tiles = blocked
	add_child_autofree(c)
	return c

func _anim(c: Node) -> String:
	return String(c._animated_sprite.animation).get_slice("_", 0)

func _atlas(c: Node, anim: String, index: int) -> AtlasTexture:
	return c._animated_sprite.sprite_frames.get_frame_texture(anim, index) as AtlasTexture

func _image(c: Node, anim: String, index: int) -> Image:
	var atlas := _atlas(c, anim, index)
	return atlas.atlas.get_image().get_region(Rect2i(atlas.region))

## Média de x dos pixels das 12 primeiras linhas desenhadas: onde está a cabeça.
func _head_x(img: Image) -> float:
	var top := img.get_used_rect().position.y
	var sum := 0.0
	var count := 0
	for y in range(top, top + 12):
		for x in range(64):
			if img.get_pixel(x, y).a > 0.0:
				sum += x
				count += 1
	return sum / maxf(count, 1)

func _colors(img: Image) -> Dictionary:
	var out := {}
	for y in range(64):
		for x in range(64):
			var px := img.get_pixel(x, y)
			if px.a > 0.0:
				out[px.to_rgba32()] = true
	return out

func _only_opaque_or_clear(img: Image) -> bool:
	for y in range(64):
		for x in range(64):
			var a := img.get_pixel(x, y).a
			if a != 0.0 and a != 1.0:
				return false
	return true

func _rows(img: Image, from: int, to: int) -> PackedByteArray:
	return img.get_region(Rect2i(0, from, 64, to - from)).get_data()

## Só o que se vê: o RGB escondido dos pixels transparentes (que a importação mexe) não conta.
func _visible_data(img: Image) -> PackedByteArray:
	var clean := img.duplicate() as Image
	for y in range(64):
		for x in range(64):
			if clean.get_pixel(x, y).a == 0.0:
				clean.set_pixel(x, y, Color(0, 0, 0, 0))
	return clean.get_data()

## Pixel mais baixo nas cores da bengala, relativo ao pivô (x = média da linha).
func _lowest_cane_pixel(img: Image) -> Vector2:
	for y in range(63, -1, -1):
		var xs: Array[int] = []
		for x in range(64):
			var px := img.get_pixel(x, y)
			if px.a > 0.0 and px.to_html(false) in CANE_COLORS:
				xs.append(x)
		if not xs.is_empty():
			var sum := 0.0
			for x in xs:
				sum += x
			return Vector2(sum / xs.size(), y) - PIVOT
	return Vector2.INF

## Quanto da distância até o destino já foi andada.
func _progress(c: Node, start: Vector2, target: Vector2) -> float:
	return (c.position - start).length() / (target - start).length()

func _blank_sheet(color: Color) -> ImageTexture:
	var img := Image.create(64, 320, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

# --- O tempo da corrida --------------------------------------------------------

func test_the_windup_only_eats_the_slack_of_an_armed_run():
	assert_eq(CharacterScript.RUN_MOVE_DURATION, 0.24, "o passo da corrida não muda")
	assert_eq(CharacterScript.RUN_WINDUP_SEC, 0.08)
	for case in [
			[true, INF, 0.08, 0.24],
			[false, INF, 0.0, 0.24],
			[true, 0.4737, 0.08, 0.24],  # a fase 2.4 (114 bpm): a nota da direção dura 1 batida
			[true, 0.30, 0.06, 0.24],
			[true, 0.24, 0.0, 0.24],
			[true, 0.20, 0.0, 0.20],
			[false, 0.20, 0.0, 0.20]]:
		var t: Vector2 = CharacterScript.run_step_timing(case[0], case[1])
		assert_almost_eq(t.x, case[2], 0.0001, "antecipação de %s" % [case])
		assert_almost_eq(t.y, case[3], 0.0001, "deslocamento de %s" % [case])
	var broken: Array = []
	for hundredths in range(5, 101):
		var max_sec := hundredths * 0.01
		for armed in [true, false]:
			var t: Vector2 = CharacterScript.run_step_timing(armed, max_sec)
			if t.x + t.y > max_sec + 0.0001 or t.x > 0.0801 or t.y > 0.2401 or t.x < 0.0 or t.y <= 0.0:
				broken.append([armed, max_sec, t])
			if not armed and t.x != 0.0:
				broken.append(["antecipação sem estar armada", max_sec, t])
	assert_eq(broken, [], "antecipação + passo nunca passa do teto e só a corrida armada antecipa")

# --- A espera armada: a pose de largada ------------------------------------------

func test_an_armed_run_leans_into_the_start_stance_and_holds_it():
	var chars := {}
	for dir_name in GRID:
		var c = _make_character()
		c._last_direction = GRID[dir_name]
		watch_signals(c)
		var start_pos: Vector2 = c.position
		c.handle_action("As4")
		var sprite: AnimatedSprite2D = c._animated_sprite
		var row: String = MIRROR.get(dir_name, dir_name)
		assert_eq(sprite.animation, StringName("runprep_" + row), "pose de largada em %s" % dir_name)
		assert_eq(sprite.flip_h, dir_name in ["nw", "w", "sw"], "flip em %s" % dir_name)
		assert_eq(sprite.offset, BASE_OFFSET, "a inclinação está nos quadros, o sprite não anda: %s" % dir_name)
		assert_eq(c.position, start_pos, "armar não move: %s" % dir_name)
		assert_eq(c.grid_position, Vector2i(5, 5), "armar não anda: %s" % dir_name)
		assert_signal_emit_count(c, "armed_state_changed", 1)
		assert_signal_emitted_with_parameters(c, "armed_state_changed", [true, false])
		chars[dir_name] = c
	await get_tree().create_timer(0.35).timeout
	for dir_name in chars:
		var c = chars[dir_name]
		var sprite: AnimatedSprite2D = c._animated_sprite
		var row: String = MIRROR.get(dir_name, dir_name)
		assert_eq(sprite.animation, StringName("runprep_" + row), "continua na largada: %s" % dir_name)
		assert_eq(sprite.frame, 2, "assentou no último quadro: %s" % dir_name)
		assert_false(sprite.is_playing(), "segura a pose parada, sem tremor perpétuo: %s" % dir_name)
		assert_eq(sprite.offset, BASE_OFFSET, "%s" % dir_name)
	# armar de novo desarma e ele se levanta
	var one = chars["e"]
	watch_signals(one)
	one.handle_action("As4")
	assert_false(one._run_next)
	assert_eq(_anim(one), "idle")
	assert_signal_emitted_with_parameters(one, "armed_state_changed", [false, false])

## É a regra para a folha desenhada também: largada não é agachamento.
func test_the_start_stance_is_a_lean_not_a_crouch():
	var c = _make_character()
	var drawn := FileAccess.file_exists(START_SHEET)
	for row in ROWS:
		var idle := _image(c, "runprep_" + row, 0)
		var stand := _image(c, "runprep_" + row, 2)
		var crouch := _image(c, "crouch_" + row, 0)
		var idle_rect := idle.get_used_rect()
		var stand_rect := stand.get_used_rect()
		var crouch_rect := crouch.get_used_rect()
		var drop := stand_rect.position.y - idle_rect.position.y
		assert_between(drop, 2, 5, "%s: a cabeça desce pouco" % row)
		assert_between(stand_rect.end.y - idle_rect.end.y, -1, 1, "%s: o ponto mais baixo fica no chão do idle" % row)
		if row in ["se", "e", "ne"]:
			assert_gte(_head_x(stand) - _head_x(idle), 3.0, "%s: a cabeça vai à frente" % row)
		else:
			assert_gte(drop, 2, "%s: de frente e de costas a cabeça desce" % row)
		assert_lt(drop, crouch_rect.position.y - idle_rect.position.y, "%s: menos que o agachamento" % row)
		assert_ne(stand.get_data(), idle.get_data(), "%s: não é o idle" % row)
		assert_ne(stand.get_data(), crouch.get_data(), "%s: não é o agachamento" % row)
		if not drawn:
			assert_true(_only_opaque_or_clear(stand), "%s: alfa só 0 ou 255" % row)
			var allowed := _colors(idle)
			for col in range(4):
				allowed.merge(_colors(_image(c, "walk_" + row, col)))
			for color in _colors(stand):
				assert_true(allowed.has(color), "%s: nenhuma cor nova no dublê (%08x)" % [row, color])

func test_the_link_frame_sits_half_way_between_idle_and_stance():
	var c = _make_character()
	for row in ROWS:
		var atlas0 := _atlas(c, "runprep_" + row, 0)
		assert_eq(atlas0.atlas.resource_path, SHEET, "%s: o primeiro quadro é o idle" % row)
		assert_eq(atlas0.region, Rect2(0, ROWS.find(row) * 64, 64, 64), "%s" % row)
		var link_atlas := _atlas(c, "runprep_" + row, 1)
		assert_eq(link_atlas.atlas.resource_path, "", "%s: a ligação é feita em código" % row)
		var idle := _image(c, "runprep_" + row, 0)
		var link := _image(c, "runprep_" + row, 1)
		var stand := _image(c, "runprep_" + row, 2)
		assert_eq(link.get_used_rect().position.y - idle.get_used_rect().position.y, 1, "%s: a cabeça desce 1 px" % row)
		assert_eq(link.get_used_rect().end.y, idle.get_used_rect().end.y, "%s: os pés ficam" % row)
		if row in ["se", "e", "ne"]:
			var lean := _head_x(link) - _head_x(idle)
			assert_between(lean, 1.0, 4.0, "%s: meia inclinação" % row)
			assert_lt(lean, _head_x(stand) - _head_x(idle), "%s: menos que a pose" % row)

func test_the_drawn_sheets_replace_the_stand_ins_by_themselves():
	var c = _make_character()
	var crouch_sheet := _blank_sheet(Color(1, 0, 0, 1))
	var start_sheet := _blank_sheet(Color(0, 1, 0, 1))
	c._pose_loader = func(path: String) -> Texture2D:
		if path == CROUCH_SHEET:
			return crouch_sheet
		if path == START_SHEET:
			return start_sheet
		return PipelineAssets.load_texture(path)
	c._animated_sprite.sprite_frames = c._build_sprite_frames()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	for row in range(ROWS.size()):
		var name: String = ROWS[row]
		var region := Rect2(0, row * 64, 64, 64)
		var crouch := sf.get_frame_texture("crouch_" + name, 0) as AtlasTexture
		assert_true(crouch.atlas == crouch_sheet, "%s: o agachamento desenhado entra sozinho" % name)
		assert_eq(crouch.region, region, name)
		var prep := sf.get_frame_texture("runprep_" + name, 2) as AtlasTexture
		assert_true(prep.atlas == start_sheet, "%s: a largada desenhada é a pose" % name)
		assert_eq(prep.region, region, name)
		var set_frame := sf.get_frame_texture("runset_" + name, 0) as AtlasTexture
		assert_true(set_frame.atlas == start_sheet, "%s: e o recuo" % name)
		assert_eq(set_frame.region, region, name)
		var link := sf.get_frame_texture("runprep_" + name, 1) as AtlasTexture
		assert_false(link.atlas == start_sheet, "%s: a ligação segue em código" % name)
		assert_eq(link.atlas.resource_path, "", name)
		var idle := sf.get_frame_texture("runprep_" + name, 0) as AtlasTexture
		assert_eq(idle.atlas.resource_path, SHEET, name)
		var jump := sf.get_frame_texture("jump_" + name, 0) as AtlasTexture
		assert_eq(jump.atlas.resource_path, JUMP_SHEET, "%s: o pulo não muda" % name)
		assert_eq(jump.region, region, name)

func test_without_the_drawn_sheets_the_stand_ins_are_built_in_memory():
	var c = _make_character()
	c._pose_loader = func(_path: String) -> Texture2D: return null
	c._animated_sprite.sprite_frames = c._build_sprite_frames()
	var sf: SpriteFrames = c._animated_sprite.sprite_frames
	for row in range(ROWS.size()):
		var name: String = ROWS[row]
		var region := Rect2(0, row * 64, 64, 64)
		var crouch := sf.get_frame_texture("crouch_" + name, 0) as AtlasTexture
		var prep := sf.get_frame_texture("runprep_" + name, 2) as AtlasTexture
		var set_frame := sf.get_frame_texture("runset_" + name, 0) as AtlasTexture
		for atlas in [crouch, prep, set_frame]:
			assert_eq(atlas.atlas.resource_path, "", "%s: dublê em memória" % name)
			assert_eq(atlas.region, region, name)
		assert_true(prep.atlas == set_frame.atlas, "%s: um dublê só para a pose e o recuo" % name)
		assert_false(prep.atlas == crouch.atlas, "%s: a largada não é o dublê do agachamento" % name)
	# com o carregador padrão e o arquivo ausente, o mesmo
	if not FileAccess.file_exists(START_SHEET):
		var d = _make_character()
		for name in ROWS:
			assert_eq(_atlas(d, "runprep_" + name, 2).atlas.resource_path, "", name)

# --- O passo: antecipação, arrancada, chegada ------------------------------------

func test_an_armed_run_coils_then_bursts_then_lands():
	var c = _make_character()
	var start: Vector2 = c.position
	c.handle_action("As4")
	c.handle_note("D4")
	c._tween.pause()
	var target: Vector2 = c.grid_to_world(c.grid_position)
	assert_eq(c.state, c.State.RUN)
	assert_eq(String(c._animated_sprite.animation), "runset_e", "recua ao soltar a direção")
	assert_eq(c.grid_position, Vector2i(6, 4), "o destino já vale na hora")
	assert_eq(c.position, start, "o deslocamento espera a antecipação")
	assert_eq(c._animated_sprite.offset, BASE_OFFSET + Vector2(-2, 0), "2 px contra a direção")
	c._tween.custom_step(0.081)
	assert_eq(String(c._animated_sprite.animation), "run_e", "depois da antecipação, a arrancada")
	assert_true(c._animated_sprite.frame in [0, 2], "começa no pé alternado")
	assert_lt(c.position.distance_to(start), 0.5, "acabou de sair")
	c._tween.custom_step(0.06)
	var progress := _progress(c, start, target)
	assert_between(progress, 0.30, 0.99, "sai rápido e assenta (linear daria 0,25): %f" % progress)
	c._tween.custom_step(0.3)
	assert_eq(c.position, target, "chegou")
	assert_eq(_anim(c), "idle", "volta ao repouso")
	assert_eq(c._animated_sprite.offset, BASE_OFFSET)
	assert_true(c._after_jump.is_empty(), "nada ficou preso na fila")
	assert_eq(c.state, c.State.IDLE)

func test_a_double_tap_run_has_no_windup():
	var c = _make_character()
	var start: Vector2 = c.position
	c._last_note_key = "D4"
	c._last_note_time_ms = Time.get_ticks_msec()
	c.handle_note("D4")
	c._tween.pause()
	assert_eq(c.state, c.State.RUN)
	assert_eq(String(c._animated_sprite.animation), "run_e", "toque duplo: direto na corrida")
	c._tween.custom_step(0.05)
	assert_gt(c.position.distance_to(start), 1.0, "já saiu do lugar")
	assert_eq(c.RUN_MOVE_DURATION, 0.24, "continua 1,67x mais rápida que andar")
	assert_almost_eq(c.MOVE_DURATION / c.RUN_MOVE_DURATION, 1.67, 0.01)

func test_run_dust_comes_out_at_the_burst_and_at_the_landing():
	var c = _make_character()
	var start: Vector2 = c.position
	var before := c.get_child_count()
	c.handle_action("As4")
	c.handle_note("D4")
	c._tween.pause()
	assert_eq(c.get_child_count() - before, 0, "na antecipação ainda não levanta poeira")
	c._tween.custom_step(0.081)
	assert_eq(c.get_child_count() - before, c.DUST_PUFF_COUNT, "a largada levanta 4")
	var burst: Array = c.get_children().slice(before)
	c._tween.custom_step(0.5)
	assert_eq(c.get_child_count() - before, c.DUST_PUFF_COUNT + c.DUST_LAND_PUFF_COUNT, "a chegada, mais 3")
	var landing: Array = c.get_children().slice(before + c.DUST_PUFF_COUNT)
	for puff in burst:
		assert_lte((puff.get_meta("drift") as Vector2).x, 4.0, "a poeira da largada escorrega para trás (e)")
		assert_lte(puff.position.x - start.x, 6.0, "e nasce atrás dos calcanhares")
	for puff in landing:
		assert_gte((puff.get_meta("drift") as Vector2).x, -4.0, "a da chegada escorrega para a frente (e)")
		assert_gte(puff.position.x - c.position.x, -6.0)
		assert_lte((puff.polygon as PackedVector2Array)[1].x, 3.0, "quadradinhos menores na chegada")
	# no toque duplo os 4 da largada saem na hora; andar não levanta poeira
	var d = _make_character()
	var d_before := d.get_child_count()
	d._last_note_key = "D4"
	d._last_note_time_ms = Time.get_ticks_msec()
	d.handle_note("D4")
	assert_eq(d.get_child_count() - d_before, d.DUST_PUFF_COUNT, "toque duplo: poeira na hora")
	var w = _make_character()
	var w_before := w.get_child_count()
	w.handle_note("D4")
	w._tween.pause()
	w._tween.custom_step(1.0)
	assert_eq(w.get_child_count(), w_before, "andar não levanta poeira")

func test_the_trail_of_the_dust_pushes_it_behind_the_heels():
	var c = _make_character()
	var before := c.get_child_count()
	for i in range(100):
		c._spawn_dust_puffs()
	var plain: Array = c.get_children().slice(before)
	before = c.get_child_count()
	for i in range(100):
		c._spawn_dust_puffs(4, Vector2(-1, 0))
	var trailing: Array = c.get_children().slice(before)
	assert_eq(plain.size(), 400)
	assert_eq(trailing.size(), 400)
	var plain_sum := 0.0
	for puff in plain:
		plain_sum += (puff.get_meta("drift") as Vector2).x
	var trailing_sum := 0.0
	for puff in trailing:
		trailing_sum += (puff.get_meta("drift") as Vector2).x
	assert_lt(absf(plain_sum / 400.0), 2.0, "sem rastro a poeira não tem lado")
	assert_lt(trailing_sum / 400.0, -6.0, "com rastro a poeira segue atrás (esperado -9)")

func test_consecutive_runs_alternate_the_starting_foot_and_share_the_walk_counter():
	var c = _make_character()
	var sprite: AnimatedSprite2D = c._animated_sprite
	for expected in [0, 2, 0, 2]:
		c._try_run(GRID["se"])
		assert_eq(sprite.animation, &"run_se")
		assert_eq(sprite.frame, expected, "a corrida começa no quadro %d" % expected)
		c._on_tween_finished()
	# o contador é o da caminhada: depois de uma corrida que começou no 0, o andar começa no 2
	c.reset()
	c._try_run(GRID["e"])
	assert_eq(sprite.frame, 0)
	c._on_tween_finished()
	c._try_walk(GRID["e"])
	assert_eq(sprite.animation, &"walk_e")
	assert_eq(sprite.frame, 2, "o andar seguinte pega o outro pé")
	c._on_tween_finished()
	# um passo bloqueado não gasta o pé
	c.blocked_tiles = { c.grid_position + GRID["e"]: true }
	c._try_run(GRID["e"])
	assert_eq(c.state, c.State.TRIP)
	c._exit_trip()
	c.blocked_tiles = {}
	c._try_run(GRID["e"])
	assert_eq(sprite.frame, 0, "o tropeço não consumiu o pé")
	# e recomeça com o reset
	c._on_tween_finished()
	c.reset()
	c._try_run(GRID["e"])
	assert_eq(sprite.frame, 0, "reset volta ao primeiro pé")

func test_an_armed_run_starts_on_the_alternate_foot_too():
	var c = _make_character()
	var sprite: AnimatedSprite2D = c._animated_sprite
	var seen: Array = []
	for i in range(4):
		c.handle_action("As4")
		c.handle_note("D4" if i % 2 == 0 else "C4")
		c._tween.pause()
		c._tween.custom_step(c.RUN_WINDUP_SEC + 0.001)
		assert_eq(String(sprite.animation).get_slice("_", 0), "run")
		seen.append(sprite.frame)
		c._tween.custom_step(1.0)
	assert_eq(seen, [0, 2, 0, 2])

# --- Os quadros da corrida ----------------------------------------------------------

func test_run_frames_are_the_walk_leaned_forward_on_the_pixel_grid():
	var c = _make_character()
	for r in range(ROWS.size()):
		var row: String = ROWS[r]
		var distinct := {}
		for i in range(4):
			var atlas := _atlas(c, "run_" + row, i)
			assert_eq(atlas.atlas.resource_path, "", "run_%s[%d]: folha montada em memória" % [row, i])
			assert_eq(atlas.region, Rect2(i * 64, r * 64, 64, 64), "run_%s[%d] região" % [row, i])
			var run := _image(c, "run_" + row, i)
			var walk := _image(c, "walk_" + row, i)
			assert_ne(_visible_data(run), _visible_data(walk), "run_%s[%d] não é a caminhada" % [row, i])
			assert_true(_only_opaque_or_clear(run), "run_%s[%d]: alfa só 0 ou 255" % [row, i])
			var allowed := _colors(walk)
			for color in _colors(run):
				assert_true(allowed.has(color), "run_%s[%d]: nenhuma cor nova (%08x)" % [row, i, color])
			var run_rect := run.get_used_rect()
			var walk_rect := walk.get_used_rect()
			if row in ["se", "e", "ne"]:
				assert_between(_head_x(run) - _head_x(walk), 2.0, 3.0, "run_%s[%d]: inclinada para a frente" % [row, i])
				assert_eq(run_rect.end.y, walk_rect.end.y, "run_%s[%d]: pés no mesmo chão" % [row, i])
			else:
				assert_gte(run_rect.position.y - walk_rect.position.y, 2, "run_%s[%d]: a cabeça mais baixa" % [row, i])
			if row == "s":
				assert_eq(run_rect.end.y - walk_rect.end.y, 2, "run_s[%d]: a folha da caminhada em s fica 2 px acima do idle" % i)
			elif row in ["n"]:
				assert_eq(run_rect.end.y, walk_rect.end.y, "run_n[%d]: pés no mesmo chão" % i)
			distinct[_visible_data(run)] = true
		var expected := 2 if row in ["s", "e", "ne"] else 4
		assert_eq(distinct.size(), expected, "run_%s: %d quadros diferentes (a caminhada em %s também)" % [row, expected, row])

func test_the_lean_keeps_the_cane_tip_and_the_shoes_where_they_were():
	var c = _make_character()
	var drawn := FileAccess.file_exists(START_SHEET)
	for r in range(ROWS.size()):
		var row: String = ROWS[r]
		var down := 2 if row == "s" else 0
		var cases: Array = []
		for i in range(4):
			cases.append(["run_" + row, i, _image(c, "walk_" + row, i)])
		cases.append(["runprep_" + row, 2, _image(c, "walk_" + row, 0)])
		cases.append(["runset_" + row, 0, _image(c, "walk_" + row, 0)])
		for case in cases:
			var frame := _image(c, case[0], case[1])
			var label := "%s[%d]" % [case[0], case[1]]
			var tip := _lowest_cane_pixel(frame)
			assert_ne(tip, Vector2.INF, "%s: bengala visível" % label)
			var is_pose := String(case[0]).begins_with("runprep") or String(case[0]).begins_with("runset")
			# a ponta fica perto da do idle, onde o pulso sonoro nasce (a caminhada em se[2] já tem a
			# bengala 2,7 px fora dela: por isso a folga nos quadros da corrida). Vale para a arte desenhada.
			assert_lte(tip.distance_to(c.CANE_TIP_BY_KEY[row]), 2.0 if is_pose else 3.0,
				"%s: ponta %s, a do idle %s (o pulso sonoro nasce ali)" % [label, tip, c.CANE_TIP_BY_KEY[row]])
			# a arte desenhada não sai da caminhada: não tem "quadro de origem" para repetir
			if drawn and is_pose:
				continue
			# a inclinação não mexe na ponta: ela fica onde estava no quadro de origem
			var origin_tip := _lowest_cane_pixel(case[2]) + Vector2(0, down)
			assert_lte(tip.distance_to(origin_tip), 1.0,
				"%s: ponta %s, a do quadro de origem %s" % [label, tip, origin_tip])
			assert_eq(_rows(frame, 60 + down, 64), _rows(case[2], 60, 64 - down),
				"%s: as 4 últimas linhas (pés e ponta da bengala) não saem do lugar" % label)

# --- O que o armado faz com o resto das ações ------------------------------------------

func test_arming_the_run_during_a_step_takes_the_stance_when_it_ends():
	var c = _make_character()
	c.handle_note("D4")
	c.handle_action("As4")
	assert_eq(_anim(c), "walk", "armar não congela o passo")
	c._tween.pause()
	c._tween.custom_step(1.0)
	assert_eq(_anim(c), "runprep", "no fim do passo ele se assenta")
	var r = _make_character()
	r._try_run(GRID["e"])
	r.handle_action("As4")
	assert_eq(_anim(r), "run", "armar também não congela a corrida")
	r._tween.pause()
	r._tween.custom_step(1.0)
	assert_eq(_anim(r), "runprep", "fim de uma corrida com a corrida armada de novo")

func test_the_jump_still_wins_when_both_are_armed_and_the_stance_returns_when_it_is_disarmed():
	var c = _make_character()
	c.handle_action("As4")
	c.handle_action("B4")
	assert_eq(_anim(c), "crouch", "com os dois armados o pulo vence")
	c.handle_action("B4")
	assert_eq(_anim(c), "runprep", "desarmar só o pulo devolve a largada")
	c.handle_action("As4")
	assert_eq(_anim(c), "idle", "desarmar a corrida levanta")
	# o pulo com embalo segue a mesma sequência
	var j = _make_character()
	j.handle_action("As4")
	j.handle_action("B4")
	j.handle_note("D4")
	j._tween.pause()
	var seen: Array = [_anim(j)]
	for step in [j.JUMP_RUN_UP_SEC + 0.01, j.JUMP_AIR_SEC, j.JUMP_LAND_SEC + 0.01]:
		j._tween.custom_step(step)
		seen.append(_anim(j))
	assert_eq(seen, ["run", "jump", "crouch", "idle"], "embalo, pulo, aterrissagem agachada, idle")

func test_a_gesture_with_the_run_armed_goes_back_to_the_stance_and_a_trip_clears_it():
	var c = _make_character()
	c.handle_action("As4")
	c.handle_action("A4")
	assert_eq(_anim(c), "interact")
	c._return_to_idle_if_static()  # o que o fim do gesto faz
	assert_eq(_anim(c), "runprep", "depois de pegar, de volta à largada")
	var t = _make_character({ Vector2i(4, 4): true })
	t.handle_action("As4")
	t.handle_note("C4")
	assert_eq(t.state, t.State.TRIP)
	assert_false(t._run_next, "o tropeço apaga a corrida armada")
	t._exit_trip()
	assert_eq(_anim(t), "idle", "e a pose não volta sozinha")
