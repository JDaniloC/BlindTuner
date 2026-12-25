extends GutTest
## Os cadernos em partes (volumes 1 a 3): cada música inteira, uma fase por parte, com as notas
## de docs/cadernos/partituras.json. O mapa de cada parte sai das notas dela.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")

const TEST_SAVE_PATH := "user://test_cadernos_save.json"
## Partes em que quase nada é nota de movimento. A 2_12, parte 10, não tem nenhuma.
const QUASE_PARADAS := ["arcade_suzuki_2_12_10", "arcade_suzuki_2_9_8", "arcade_suzuki_2_10_11",
	"arcade_suzuki_3_4_2"]

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	AudioManager.set_instrument("piano")
	AudioManager._stop_current()

func _partituras() -> Array:
	var caminho := ProjectSettings.globalize_path("res://").path_join("../docs/cadernos/partituras.json")
	return JSON.parse_string(FileAccess.get_file_as_string(caminho))

## O que se toca numa parte, para comparar partes: nota, duração e pausa.
func _assinatura(parte: Dictionary) -> Array:
	return parte["notas"].map(func(n): return [n["n"], float(n["d"]), float(n.get("pausa_depois", 0.0))])

## { id da peça: as partes que entram no jogo, na ordem }. A 3_2 é o Minueto nº 3 (1_15) com um
## trio no meio: do que repete a 1_15 nada entra.
func _esperado() -> Dictionary:
	var pecas := _partituras()
	var minueto_3: Array = []
	for peca in pecas:
		if peca["id"] == "1_15":
			minueto_3 = peca["partes"].map(_assinatura)
	var out := {}
	for peca in pecas:
		var partes: Array = peca["partes"]
		if peca["id"] == "3_2":
			partes = partes.filter(func(p): return not minueto_3.has(_assinatura(p)))
		out[peca["id"]] = partes
	return out

func _fases(capitulo: int) -> Array:
	return LevelCatalog.by_chapter(capitulo)

func _todas() -> Array:
	return LevelCatalog.ALL.filter(func(l): return l.chapter >= 101 and l.chapter <= 103)

# --- O conteúdo ---------------------------------------------------------------

func test_every_part_of_the_scores_is_a_level_exactly_as_written():
	var esperado := _esperado()
	var bpm := {}
	for peca in _partituras():
		bpm[peca["id"]] = float(peca["bpm"])
	var errado: Array = []
	for peca_id: String in esperado:
		var partes: Array = esperado[peca_id]
		for i in partes.size():
			var id := "arcade_suzuki_%s_%d" % [peca_id, i + 1]
			var fase = LevelCatalog.by_id(id)
			if fase == null:
				errado.append(id + ": falta")
				continue
			var notas: Array = []
			var oitavas: Array = []
			var duracoes: Array = []
			var pausas: Array = []
			for n: Dictionary in partes[i]["notas"]:
				var nome: String = n["n"]
				notas.append(nome.left(-1) + "4")
				oitavas.append(int(nome.right(1)))
				duracoes.append(float(n["d"]))
				pausas.append(float(n.get("pausa_depois", 0.0)))
			if Array(fase.notes) != notas:
				errado.append(id + ": notas")
			if Array(fase.note_octaves) != oitavas:
				errado.append(id + ": oitavas")
			if Array(fase.note_durations) != duracoes:
				errado.append(id + ": durações")
			if Array(fase.note_rests) != pausas:
				errado.append(id + ": pausas")
			if fase.bpm != bpm[peca_id]:
				errado.append(id + ": bpm")
			if fase.chapter != 100 + int(peca_id.get_slice("_", 0)):
				errado.append(id + ": capítulo")
			if fase.instrument != "violin":
				errado.append(id + ": instrumento")
	assert_eq(errado, [])

func test_every_note_is_inside_the_violin_range_of_the_books():
	var fora: Array = []
	for fase in _todas():
		for i in fase.notes.size():
			var midi: int = 12 * (fase.octave_of(i) + 1) \
				+ NoteMapping.NOTES.keys().find(fase.notes[i])
			if midi < 55 or midi > 84:  # do Sol3, a corda mais grave, ao Dó6
				fora.append("%s: %s%d" % [fase.id, fase.notes[i], fase.octave_of(i)])
	assert_eq(fora, [])

func test_the_three_volumes_hold_every_piece_and_nothing_else():
	assert_eq(_fases(101).size(), 54, "vol. 1: 12 músicas")
	assert_eq(_fases(102).size(), 106, "vol. 2: 12 músicas")
	assert_eq(_fases(103).size(), 98, "vol. 3: 7 músicas, a 3_2 só com o trio")
	for capitulo in [101, 102, 103]:
		var pecas: Array = []
		for fase in _fases(capitulo):
			if not pecas.has(fase.piece_id):
				pecas.append(fase.piece_id)
		assert_eq(pecas.size(), {101: 12, 102: 12, 103: 7}[capitulo], str(capitulo))
	for fase in _todas():
		assert_false(fase.composer.contains("Suzuki"), "%s: peça do próprio Suzuki" % fase.id)
		assert_false(fase.song_title.is_empty(), fase.id)
		assert_false(fase.composer.is_empty(), fase.id)
		assert_false(fase.beacon_sound_id.is_empty(), fase.id)
		assert_false(fase.beacon_hint.is_empty(), fase.id)
	for n in range(8, 13):
		assert_null(LevelCatalog.by_id("arcade_suzuki_1_%d_1" % n), "1_%d saiu" % n)

func test_the_minuet_of_volume_3_brings_only_the_trio():
	var partes := _todas().filter(func(f): return f.piece_id == "3_2")
	assert_eq(partes.size(), 7)
	assert_eq(partes[0].notes[0], "As4", "começa no trio, em Sol menor")
	assert_eq(partes[0].note_octaves[0], 5)

# --- O que o jogador lê -------------------------------------------------------

func test_each_part_says_which_one_it_is_and_the_song_keeps_its_place_in_the_volume():
	var fase = LevelCatalog.by_id("arcade_suzuki_1_2_2")
	assert_eq(fase.part, 2)
	assert_eq(fase.parts, 3)
	assert_eq(fase.piece_title, "O Barquinho no Riacho")
	assert_eq(fase.title, "O Barquinho no Riacho, parte 2 de 3")
	assert_eq(fase.number_label(), "C1.2")
	assert_eq(fase.numbered_title(), "C1.2 O Barquinho no Riacho, parte 2 de 3")
	# Os números seguem a lista do caderno: o Minueto nº 1 é a oitava música do volume 1.
	assert_eq(LevelCatalog.by_id("arcade_suzuki_1_13_1").number_label(), "C1.8")
	assert_eq(LevelCatalog.by_id("arcade_suzuki_3_7_26").number_label(), "C3.7")

## Os títulos e os textos de antes: a abertura na primeira parte, o fecho na última.
func test_the_story_opens_on_the_first_part_and_closes_on_the_last():
	var primeira = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	var ultima = LevelCatalog.by_id("arcade_suzuki_1_1_2")
	assert_eq(primeira.piece_title, "A Janela e as Estrelas da Noite")
	assert_string_starts_with(primeira.story_intro, "A noite cai serena sobre a casa")
	assert_eq(primeira.story_outro, "")
	assert_eq(ultima.story_intro, "")
	assert_string_starts_with(ultima.story_outro, "O mecanismo de corda da caixinha")
	assert_eq(LevelCatalog.by_id("arcade_suzuki_1_17_1").piece_title, "Cadê os Meus Óculos?")
	var sem_texto: Array = []
	var no_meio: Array = []
	for fase in _todas():
		if fase.part == 1 and fase.story_intro.is_empty():
			sem_texto.append(fase.id + ": sem abertura")
		if fase.part == fase.parts and fase.story_outro.is_empty():
			sem_texto.append(fase.id + ": sem fecho")
		if (fase.part > 1 and not fase.story_intro.is_empty()) \
				or (fase.part < fase.parts and not fase.story_outro.is_empty()):
			no_meio.append(fase.id)
	assert_eq(sem_texto, [])
	assert_eq(no_meio, [])

func test_no_two_songs_share_a_title():
	var titulos := {}
	for fase in _todas():
		titulos[fase.piece_title] = fase.piece_id
	assert_eq(titulos.size(), 31)

# --- A ordem ------------------------------------------------------------------

func test_the_next_level_is_the_next_part_and_then_the_next_song():
	assert_eq(LevelCatalog.get_next_level("arcade_suzuki_1_2_1").id, "arcade_suzuki_1_2_2")
	assert_eq(LevelCatalog.get_next_level("arcade_suzuki_1_2_3").id, "arcade_suzuki_1_3_1")
	assert_eq(LevelCatalog.get_next_level("arcade_suzuki_1_7_3").id, "arcade_suzuki_1_13_1")
	assert_eq(LevelCatalog.get_next_level("arcade_suzuki_1_17_13").id, "arcade_suzuki_2_1_1")
	assert_null(LevelCatalog.get_next_level("arcade_suzuki_3_7_26"), "os cadernos acabam aqui")

func test_the_first_part_of_each_volume_starts_open_and_the_rest_in_order():
	var abertas := _todas().filter(func(f): return SaveManager.is_level_unlocked(f.id)) \
		.map(func(f): return f.id)
	assert_eq(abertas, ["arcade_suzuki_1_1_1", "arcade_suzuki_2_1_1", "arcade_suzuki_3_1_1"])
	LevelManager.select_level("arcade_suzuki_1_1_1")
	var resumo: Dictionary = LevelManager.complete_level({"total_notes": 14, "first_try_hits": 14})
	assert_eq(resumo.next_level_id, "arcade_suzuki_1_1_2")
	assert_true(resumo.is_new_unlock)
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_1_1_2"))
	assert_false(SaveManager.is_level_unlocked("arcade_suzuki_1_2_1"))

## Ids que saíram do catálogo ficam no arquivo sem contar nem abrir nada.
func test_a_save_with_ids_that_are_gone_breaks_nothing():
	var velho := SaveManager.get_default_data()
	velho["unlocked_levels"].append_array(["arcade_suzuki_1_8", "arcade_suzuki_1_9", "arcade_suzuki_2_4"])
	for id in ["arcade_suzuki_1_8", "arcade_suzuki_1_1"]:
		velho["completed_levels"][id] = {"stars": 3, "best_time": 10.0, "min_trips": 0}
	var arquivo := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	arquivo.store_string(JSON.stringify(velho))
	arquivo.close()
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 0)
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_1_1_1"))
	assert_false(SaveManager.is_level_unlocked("arcade_suzuki_1_2_1"))
	LevelManager.is_sandbox = false
	assert_false(LevelManager.select_level("arcade_suzuki_1_8"))
	SceneManager.set("level_left", "arcade_suzuki_1_8")
	var diario = load("res://scenes/LevelSelectScreen.tscn").instantiate()
	add_child_autofree(diario)
	assert_eq(diario._abas.selecionado, 0)

# --- Os mapas -----------------------------------------------------------------

func test_every_part_has_a_room_drawn_from_its_notes():
	var errado: Array = []
	for fase in _todas():
		var mapa = MapPresets.by_id(fase.map_id)
		if mapa == null:
			errado.append(fase.id + ": sem mapa")
			continue
		var caminho: Array = SinglePath.path_cells(mapa.start_grid, fase.notes, fase.jumps_over_holes)
		var dentro := Rect2i(Vector2i.ONE, mapa.size - Vector2i(2, 2))
		if not caminho.all(func(c): return dentro.has_point(c)):
			errado.append(fase.id + ": sai da sala")
		if caminho[-1] != mapa.goal_grid:
			errado.append(fase.id + ": não termina no objetivo")
		if not mapa.walls.is_empty():
			errado.append(fase.id + ": parede no caminho")
		if SceneryThemes.by_id(mapa.theme_id) == null:
			errado.append(fase.id + ": tema")
	assert_eq(errado, [])

func test_the_animals_of_the_songs_sit_beside_the_path():
	var com_bicho := 0
	var errado: Array = []
	for fase in _todas():
		if fase.mobs_data.is_empty():
			continue
		com_bicho += 1
		var mapa = MapPresets.by_id(fase.map_id)
		var caminho: Array = SinglePath.path_cells(mapa.start_grid, fase.notes, false)
		var usadas: Array = []
		for bicho: Dictionary in fase.mobs_data:
			var casa: Vector2i = bicho.grid
			if caminho.has(casa) or usadas.has(casa) \
					or not Rect2i(Vector2i.ONE, mapa.size - Vector2i(2, 2)).has_point(casa):
				errado.append("%s: %s em %s" % [fase.id, bicho.type, casa])
			usadas.append(casa)
	assert_eq(errado, [])
	assert_gt(com_bicho, 0, "os bichos continuam nas músicas que falam deles")

# --- Em jogo ------------------------------------------------------------------

func _jogar(id: String) -> Node:
	LevelManager.is_sandbox = false
	assert_true(LevelManager.select_level(id), id)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._story_intro_modal._on_start_pressed()
	return p

func _ate_a_vez_do_jogador(p: Node) -> void:
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()

## O passo que estiver andando termina já: o relógio do teste não é o da melodia.
func _fim_do_passo(p: Node) -> void:
	var tween: Tween = p._character._tween
	if tween != null and tween.is_valid() and tween.is_running():
		tween.pause()
		tween.custom_step(2.0)

func test_parts_with_almost_no_steps_can_be_finished():
	for id: String in QUASE_PARADAS:
		var p = _jogar(id)
		var c = p._conductor
		var fase = LevelCatalog.by_id(id)
		_ate_a_vez_do_jogador(p)
		assert_eq(c.phase, c.Phase.CALL, id)
		for nota: String in fase.notes:
			assert_false(p._character.is_tripping(), "%s: tropeçou" % id)
			p._on_note_triggered(nota)
			_fim_do_passo(p)
		assert_eq(c.phase, c.Phase.REPLAY, id)
		c._timer.stop()
		while c.phase == c.Phase.REPLAY:
			c._advance()
			c._timer.stop()
			_fim_do_passo(p)
		assert_eq(c.phase, c.Phase.DONE, id)
		assert_eq(p._character.grid_position, MapPresets.by_id(fase.map_id).goal_grid, id)
		assert_not_null(p._victory_modal, id)
		assert_eq(SaveManager.get_level_stars(id), 3, id)
		p.free()

## Os desenhos do objetivo. Os do primeiro cômodo montado ainda estão na fila para sair.
func _objetos(p: Node) -> Array:
	return p._goal_node.get_children().filter(
		func(c): return c is Sprite2D and not c.is_queued_for_deletion())

## Arthur parado em `casa`, e o quadro que isso desenha.
func _por_em(p: Node, casa: Vector2i) -> void:
	p._character.grid_position = casa
	p._character.position = p._character.grid_to_world(casa)
	p._process(0.016)

## O caminho passa pelo objetivo e por trás dele: ali o objeto fica translúcido e Arthur se vê.
func test_the_goal_object_never_hides_arthur():
	var p = _jogar("arcade_suzuki_2_10_1")  # o relógio de pêndulo, o objeto mais alto
	var mapa = MapPresets.by_id(LevelCatalog.by_id("arcade_suzuki_2_10_1").map_id)
	var objetos := _objetos(p)
	assert_eq(objetos.size(), 1)
	for casa: Vector2i in [Vector2i.ZERO, Vector2i(-1, -1)]:
		_por_em(p, mapa.goal_grid + casa)
		assert_lt(objetos[0].modulate.a, 0.5, "Arthur em %s do objeto" % casa)
	# Na frente dele, ao lado sem encostar, ou longe, o objeto é sólido.
	for casa: Vector2i in [Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-4, 1),
			Vector2i(-5, -5)]:
		_por_em(p, mapa.goal_grid + casa)
		assert_eq(objetos[0].modulate.a, 1.0, "Arthur em %s do objeto" % casa)

## Sem passo nenhum, o objetivo é a própria casa: o objeto de que a dica fala está lá, e Arthur
## se vê através dele.
func test_a_part_without_steps_shows_its_object_see_through():
	var p = _jogar("arcade_suzuki_2_12_10")
	var mapa = MapPresets.by_id(LevelCatalog.by_id("arcade_suzuki_2_12_10").map_id)
	assert_eq(mapa.start_grid, mapa.goal_grid)
	var objetos := _objetos(p)
	assert_eq(objetos.size(), 1)
	p._process(0.016)
	assert_lt(objetos[0].modulate.a, 0.5)

## A dica e o texto de cada música falam de coisas da sala: nenhuma fica só com a marca no chão.
func test_every_song_draws_an_object_at_its_goal():
	var p = _jogar("arcade_suzuki_1_1_1")
	var sem: Array = []
	for fase in _todas().filter(func(f): return f.part == 1):
		var antes := _objetos(p)
		p._current_map_id = fase.map_id
		p._spawn_goal_prop(Vector2.ZERO)
		var novos := _objetos(p).filter(func(c): return not antes.has(c))
		if novos.is_empty() or novos.any(func(c): return c.texture == null):
			sem.append(fase.piece_id)
	assert_eq(sem, [])

## A sala maior que a tela: a câmera segue Arthur e ele fica no tabuleiro em todo o caminho.
func test_the_camera_follows_arthur_across_a_big_room():
	var tela := SubViewport.new()
	tela.size = Vector2i(720, 1280)
	add_child_autofree(tela)
	LevelManager.is_sandbox = false
	LevelManager.select_level("arcade_suzuki_2_3_6")
	var p = PlaygroundScene.instantiate()
	tela.add_child(p)
	await wait_frames(2)
	var fase = LevelCatalog.by_id("arcade_suzuki_2_3_6")
	var mapa = MapPresets.by_id(fase.map_id)
	assert_gte(mapa.size.x, 16, "pré-condição: sala grande")
	var alvos := {}
	for casa: Vector2i in SinglePath.path_cells(mapa.start_grid, fase.notes, false):
		p._character.grid_position = casa
		p._character.position = p._character.grid_to_world(casa)
		p._camera.position = p._camera_target()
		alvos[p._camera.position] = true
		var na_tela: Vector2 = (p._character.position - p._camera.position) * p._camera.zoom \
			+ Vector2(tela.size) * 0.5
		assert_true(p.board_rect().has_point(na_tela), "%s: Arthur em %s fora de %s" % [
			casa, na_tela, p.board_rect()])
	assert_gt(alvos.size(), 1, "a câmera andou")

## Os controles só têm doze notas: a oitava (3 a 6) vem da fase.
func test_the_player_answers_in_octaves_three_and_six():
	for oitava in [3, 6]:
		var achada: Array = []
		for fase in _todas():
			var i: int = Array(fase.note_octaves).find(oitava)
			if i >= 0:
				achada = [fase, i]
				break
		assert_false(achada.is_empty(), "há nota na oitava %d" % oitava)
		var fase = achada[0]
		var i: int = achada[1]
		var p = _jogar(fase.id)
		var c = p._conductor
		_ate_a_vez_do_jogador(p)
		c._index = i
		AudioManager._stop_current()
		p._on_note_triggered(fase.notes[i])
		var som: AudioStreamWAV = AudioManager._current_player.stream
		var esperado: AudioStreamWAV = AudioManager._make_stream(
			NoteMapping.frequency_for(fase.notes[i], oitava), false, AudioManager.NOTE_DURATION_SEC)
		assert_eq(som.data, esperado.data, "oitava %d" % oitava)
		assert_eq(p._note_panel._freq.text, "%d Hz" % NoteMapping.frequency_for(fase.notes[i], oitava))
		p._on_call_cue(fase.notes[i], i)
		assert_eq(p._pitch_scroll_input.sound_octave, oitava)
		p.free()
		AudioManager._stop_current()

## No fim de uma parte, o botão leva à seguinte e diz qual é.
func test_the_victory_of_a_part_offers_the_next_one():
	var tela: Control = load("res://scenes/VictoryModal.tscn").instantiate()
	add_child_autofree(tela)
	tela.display_result(LevelCatalog.by_id("arcade_suzuki_1_2_1"), {"stars": 3,
		"has_next_level": true, "first_try_hits": 13})
	assert_eq(tela._next_btn.text, "Próxima parte")
	await wait_frames(2)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "parte 2 de 3")
	tela.display_result(LevelCatalog.by_id("arcade_suzuki_1_2_3"), {"stars": 3,
		"has_next_level": true, "first_try_hits": 14})
	assert_eq(tela._next_btn.text, "Próxima lembrança")

## Nas partes do meio não há texto de cena: o bilhete não mostra aspas vazias.
func test_the_card_of_a_middle_part_has_no_empty_quote():
	var bilhete: Control = load("res://scenes/StoryIntroModal.tscn").instantiate()
	add_child_autofree(bilhete)
	bilhete.setup(LevelCatalog.by_id("arcade_suzuki_1_2_2"))
	assert_false(bilhete._story_lbl.visible)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "parte 2 de 3")
	assert_false(AccessibleAnnouncer._last_announced_text.contains(". ."), "frase vazia na fala")
	bilhete.setup(LevelCatalog.by_id("arcade_suzuki_1_2_1"))
	assert_true(bilhete._story_lbl.visible)
