extends GutTest

# A Prática Livre é um mapa grande: os ambientes das fases ligados por portas, cada um com os
# seus móveis arrumados e os seus moradores, sem o corredor de tralha em volta do caminho.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")
const MapaLivre := preload("res://scripts/MapaLivre.gd")

## O que faz cada ambiente ser reconhecido.
const ASSINATURA := {
	"quarto": ["bed_single", "wardrobe", "dresser"],
	"sala": ["piano_fechado", "estante_partituras", "armchair"],
	"cozinha": ["bancada_cozinha", "mesa_jantar", "fogao", "geladeira", "pia_cozinha"],
	"banheiro": ["banheira", "pia", "vaso_sanitario", "toalheiro"],
	"consultorio": ["cadeira_exame", "foroptero", "quadro_optometrico", "cadeiras_espera", "recepcao", "medica"],
	"rua": ["semaforo_sonoro", "portao_casa", "poste_rua", "caixa_correio", "bicicleta_carteiro"],
	"padaria": ["balcao_padaria", "banca_alberto", "caixa_frutas", "forno_padaria", "prateleira_paes"],
	"praca": ["chafariz", "banco_praca", "arvore_praca"],
	"estacao": ["relogio_estacao", "placa_partidas", "vagao_porta", "bilheteria"],
}
## Ficam no meio do cômodo de propósito; o resto encosta numa beirada.
const DE_CENTRO := ["mesa_jantar", "obst_cadeira", "chafariz", "cadeira_exame", "foroptero",
	"carrinho_bagagem", "mala_viagem"]
const ATRAS := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1)]
const ALTO_PX := 27.0

func before_each():
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)

func _playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

func _moveis(p: Node) -> Array:
	var out: Array = []
	for no in p._walls_node.get_children():
		if no.has_meta("movel") and not no.is_queued_for_deletion():
			out.append(no)
	return out

func _caminho(preset) -> Array:
	var mapa = MapPresets.by_id(preset.map_id)
	return SinglePath.path_cells(mapa.start_grid, preset.notes)

func _mapa() -> Resource:
	return MapPresets.by_id(SequencePresets.ALL[0].map_id)

# --- O mapa -------------------------------------------------------------------

func test_the_three_sequences_play_on_the_same_big_map():
	var primeiro = _mapa()
	for preset in SequencePresets.ALL:
		var mapa = MapPresets.by_id(preset.map_id)
		assert_true(MapaLivre.e_livre(mapa.id), "%s joga no mapa livre" % preset.id)
		assert_eq(mapa.size, primeiro.size, preset.id)
		assert_eq(mapa.walls, primeiro.walls, preset.id)
	assert_gte(primeiro.size.x, 20)

func test_the_map_joins_the_environments_of_the_levels():
	var ids: Array = MapaLivre.COMODOS.map(func(c): return c.id)
	for id in ASSINATURA:
		assert_has(ids, id)

func test_the_practice_opens_on_the_big_map():
	var p = _playground()
	assert_true(MapaLivre.e_livre(p._current_map_id))
	assert_eq(p._character.grid_position, _mapa().start_grid)

func test_each_room_is_recognisable_by_its_furniture():
	var p = _playground()
	var por_comodo := {}
	for movel in _moveis(p):
		var onde := MapaLivre.comodo_de(movel.get_meta("casas")[0])
		if not por_comodo.has(onde):
			por_comodo[onde] = []
		por_comodo[onde].append(movel.get_meta("movel"))
	for id in ASSINATURA:
		for peca in ASSINATURA[id]:
			assert_has(por_comodo.get(id, []), peca, "%s: falta %s" % [id, peca])

func test_every_piece_of_furniture_is_drawn():
	var p = _playground()
	assert_gt(_moveis(p).size(), 30)
	for movel in _moveis(p):
		var sprites: Array = movel.get_children().filter(func(c): return c is Sprite2D)
		assert_gt(sprites.size(), 0, "%s sem desenho" % movel.get_meta("movel"))
		for s in sprites:
			assert_not_null(s.texture, movel.get_meta("movel"))

func test_the_furniture_is_solid_stays_in_its_room_and_never_shares_a_tile():
	var p = _playground()
	var ocupadas := {}
	var erros: Array = []
	for movel in _moveis(p):
		var casas: Array = movel.get_meta("casas")
		var onde := MapaLivre.comodo_de(casas[0])
		for casa in casas:
			if ocupadas.has(casa):
				erros.append("%s e %s em %s" % [ocupadas[casa], movel.get_meta("movel"), casa])
			ocupadas[casa] = movel.get_meta("movel")
			if not p._wall_tiles.has(casa):
				erros.append("%s atravessável em %s" % [movel.get_meta("movel"), casa])
			if onde.is_empty() or MapaLivre.comodo_de(casa) != onde:
				erros.append("%s fora do cômodo em %s" % [movel.get_meta("movel"), casa])
	assert_eq(erros, [])

func test_furniture_lines_the_edges_of_the_rooms():
	var p = _playground()
	var soltos: Array = []
	for movel in _moveis(p):
		var nome: String = movel.get_meta("movel")
		if DE_CENTRO.has(nome):
			continue
		var casa: Vector2i = movel.get_meta("casas")[0]
		var area: Rect2i = MapaLivre.comodo(MapaLivre.comodo_de(casa)).casas
		var na_beira := casa.x == area.position.x or casa.y == area.position.y \
				or casa.x == area.end.x - 1 or casa.y == area.end.y - 1
		if not na_beira:
			soltos.append("%s em %s" % [nome, casa])
	assert_eq(soltos, [])

# --- Circulação ---------------------------------------------------------------

func _livres_alcancados(p: Node, de: Vector2i) -> Dictionary:
	var vistos := {de: true}
	var fila: Array = [de]
	while not fila.is_empty():
		var casa: Vector2i = fila.pop_front()
		for passo in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = casa + passo
			if not vistos.has(n) and not p._wall_tiles.has(n):
				vistos[n] = true
				fila.append(n)
	return vistos

func test_every_room_and_every_free_tile_can_be_walked_to():
	var p = _playground()
	var mapa = _mapa()
	var vistos := _livres_alcancados(p, mapa.start_grid)
	var presas: Array = []
	for x in range(1, mapa.size.x - 1):
		for y in range(1, mapa.size.y - 1):
			var casa := Vector2i(x, y)
			if not p._wall_tiles.has(casa) and not vistos.has(casa):
				presas.append(casa)
	assert_eq(presas, [], "casas livres sem acesso")
	for comodo in MapaLivre.COMODOS:
		assert_true(vistos.keys().any(func(c): return comodo.casas.has_point(c)), comodo.id)

func test_the_doors_are_two_tiles_wide_and_clear_on_both_sides():
	var p = _playground()
	assert_gt(MapaLivre.PORTAS.size(), 4)
	for porta in MapaLivre.PORTAS:
		assert_eq(porta.size(), 2)
		var vertical: bool = porta[0].x == porta[1].x
		var lado := Vector2i(1, 0) if vertical else Vector2i(0, 1)
		for casa: Vector2i in porta:
			assert_false(p._wall_tiles.has(casa), "porta fechada em %s" % casa)
			assert_false(p._wall_tiles.has(casa + lado), "porta entupida em %s" % (casa + lado))
			assert_false(p._wall_tiles.has(casa - lado), "porta entupida em %s" % (casa - lado))

# --- As sequências ------------------------------------------------------------

func test_the_sequences_cross_free_floor_and_end_on_their_goal():
	var p = _playground()
	for preset in SequencePresets.ALL:
		p._begin_preset(preset.id, 0, 0, false)
		var caminho := _caminho(preset)
		var fechadas: Array = caminho.filter(func(c): return p._wall_tiles.has(c))
		assert_eq(fechadas, [], preset.id)
		assert_eq(caminho.back(), MapPresets.by_id(preset.map_id).goal_grid, preset.id)

func test_nothing_tall_hides_a_sequence():
	var p = _playground()
	var tapados: Array = []
	for preset in SequencePresets.ALL:
		var caminho := _caminho(preset)
		for movel in _moveis(p):
			if float(movel.get_meta("altura")) <= ALTO_PX:
				continue
			for casa: Vector2i in movel.get_meta("casas"):
				for atras in ATRAS:
					if caminho.has(casa + atras):
						tapados.append("%s: %s em %s tapa %s" % [preset.id, movel.get_meta("movel"), casa, casa + atras])
	assert_eq(tapados, [])

func test_no_clutter_is_thrown_around_the_path():
	var p = _playground()
	for preset in SequencePresets.ALL:
		p._begin_preset(preset.id, 0, 0, false)
		var tralha: Array = p._walls_node.get_children().filter(
			func(n): return n.has_meta("obstacle_cell") and not n.is_queued_for_deletion())
		assert_eq(tralha.size(), 0, preset.id)

func test_the_sequence_is_marked_on_the_floor():
	var p = _playground()
	for preset in SequencePresets.ALL:
		p._begin_preset(preset.id, 0, 0, false)
		var marcadas := {}
		for no in p._floor_node.get_children():
			if no.has_meta("trail_cell") and not no.is_queued_for_deletion():
				marcadas[no.get_meta("trail_cell")] = true
		for casa in _caminho(preset):
			assert_true(marcadas.has(casa), "%s: %s sem marca" % [preset.id, casa])
		assert_eq(marcadas.size(), _caminho(preset).size(), "%s: só o caminho" % preset.id)

# --- Os moradores -------------------------------------------------------------

func test_each_resident_lives_in_its_own_place():
	var p = _playground()
	var onde := {}
	for mob in p._mobs:
		var nome: String = mob.get_script().resource_path.get_file().get_basename()
		var comodo := MapaLivre.comodo_de(mob.grid_position)
		if not onde.has(nome):
			onde[nome] = []
		if not onde[nome].has(comodo):
			onde[nome].append(comodo)
	assert_eq(onde, {
		"CatMob": ["sala"], "CanaryMob": ["cozinha"], "DogMob": ["rua"], "PostmanMob": ["rua"],
		"BakerMob": ["padaria"], "PedestrianMob": ["padaria"], "PigeonMob": ["praca"],
	})

func test_helena_stands_in_the_music_room_and_is_solid():
	var p = _playground()
	var helena: Array = _moveis(p).filter(func(m): return m.get_meta("movel") == "helena")
	assert_eq(helena.size(), 1)
	if helena.size() == 1:
		assert_eq(MapaLivre.comodo_de(helena[0].get_meta("casas")[0]), "sala")

func test_no_resident_blocks_the_view_of_a_sequence():
	var p = _playground()
	var casas := {}
	for mob in p._mobs:
		assert_false(casas.has(mob.grid_position), "dois moradores em %s" % mob.grid_position)
		casas[mob.grid_position] = true
	for preset in SequencePresets.ALL:
		for casa in _caminho(preset):
			assert_false(casas.has(casa), "%s: morador em %s" % [preset.id, casa])

func test_the_residents_stay_when_the_sequence_changes():
	var p = _playground()
	var total: int = p._mobs.size()
	assert_gt(total, 6)
	for preset in SequencePresets.ALL:
		p._begin_preset(preset.id, 0, 0, false)
		assert_eq(p._mobs.size(), total, preset.id)

# --- A câmera -----------------------------------------------------------------

func test_the_camera_frames_the_room_arthur_is_in():
	var p = _playground()
	for comodo in MapaLivre.COMODOS:
		var area: Rect2i = comodo.casas
		var meio: Vector2i = area.position + area.size / 2
		p._character.grid_position = meio
		p._character.position = p._character.grid_to_world(meio)
		var alvo: Vector2 = p._camera_target()
		var zoom: Vector2 = p._camera.zoom
		var tabuleiro: Rect2 = p.board_rect()
		var no_meio_do_tabuleiro: Vector2 = alvo + (tabuleiro.get_center() - p.get_viewport_rect().size * 0.5) / zoom
		var centro: Vector2 = (p._character.grid_to_world(area.position)
				+ p._character.grid_to_world(area.end - Vector2i.ONE)) * 0.5
		assert_lt(no_meio_do_tabuleiro.distance_to(centro), 64.0, comodo.id)

func test_a_doorway_keeps_the_camera_on_the_room_left_behind():
	var p = _playground()
	p._character.grid_position = Vector2i(4, 4)
	p._character.position = p._character.grid_to_world(Vector2i(4, 4))
	var no_quarto: Rect2 = p._room_rect()
	var portas: Array = MapaLivre.PORTAS.duplicate()
	assert_gt(portas.size(), 0)
	if portas.is_empty():
		return
	p._character.grid_position = portas[0][0]
	assert_eq(p._room_rect(), no_quarto)

## Entre os lugares ao ar livre a passagem é aberta e comprida: dá para andar por ela sem
## entrar em cômodo nenhum, e a câmera não pode ficar presa no que ficou para trás.
func test_arthur_never_leaves_the_board_along_an_open_passage():
	var p = _playground()
	var tabuleiro: Rect2 = p.board_rect()
	var fora: Array = []
	var passeio: Array = []
	for y in range(8, 21):
		passeio.append(Vector2i(14, y))
	for x in range(20, 7, -1):
		passeio.append(Vector2i(x, 14))
	p._character.grid_position = Vector2i(17, 10)  # sai da padaria
	p._camera_target()
	for casa: Vector2i in passeio:
		p._character.grid_position = casa
		p._character.position = p._character.grid_to_world(casa)
		var na_tela: Vector2 = (p._character.position - p._camera_target()) * p._camera.zoom \
				+ p.get_viewport_rect().size * 0.5
		if not tabuleiro.grow(-24.0).has_point(na_tela):
			fora.append(casa)
	assert_eq(fora, [])

# --- A campanha não muda ------------------------------------------------------

func test_campaign_rooms_get_nothing_from_the_big_map():
	LevelManager.is_sandbox = false
	var antes = LevelManager.current_level
	LevelManager.select_level("ch1_tempo_partitura")
	var p = _playground()
	assert_eq(p._current_map_id, "casa_estudio")
	assert_eq(_moveis(p).size(), 0)
	assert_gt(p._walls_node.get_children().filter(func(n): return n.has_meta("obstacle_cell")).size(), 0,
		"a cena continua com o corredor")
	LevelManager.current_level = antes
