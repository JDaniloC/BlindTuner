extends GutTest

# As casas fechadas do corredor mostram os objetos do cenário (pipeline de arte), e não
# cubos: um conjunto por cenário (docs/story.md), sempre igual na mesma casa, e nada
# alto na frente do que o jogador precisa ver.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")

const CASA := ["obst_partituras", "obst_banqueta", "obst_caixa", "obst_cadeira", "obst_vaso",
	"blanket_folded"]
const RUA := ["obst_vaso", "obst_canteiro", "obst_lixeira", "obst_frade"]
const PRACA := ["obst_canteiro", "obst_lixeira", "obst_frade"]
## Cozinha e porão sem o cobertor, que ali lê como almofada.
const COZINHA := ["obst_partituras", "obst_caixa", "obst_caixote", "obst_sacos", "obst_vaso",
	"obst_cadeira"]
const PORAO := ["obst_partituras", "obst_caixa", "obst_sacos", "obst_fitas", "obst_banqueta",
	"obst_cadeira"]
const MERCEARIA := ["obst_caixote", "obst_sacos", "obst_barril"]
## Casa logo atrás e à direita do bueiro, na tela: é onde fica a tampa puxada.
const LID := Vector2i(0, -1)
## As sete cenas em que o cenário se vê (o Ato III é tela preta).
const SCENE_SETS := {
	"ch1_tempo_partitura": CASA,
	"ch1_gaveta_trancada": CASA,
	"ch1_cancelamento": COZINHA,
	"ch2_sem_baba": RUA,
	"ch2_gravacao_esquecida": PORAO,
	"ch2_treino_bairro": PRACA,
	"ch2_ligacao_maestro": MERCEARIA,
}
## Casas logo atrás, na tela, de quem está em (x, y).
const BEHIND := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1)]
## Altura acima do centro da casa até onde o objeto não tapa quem está logo atrás.
const LOW_PX := 27
## O escuro da boca do bueiro, em volta do centro da casa.
const MOUTH := Rect2(-14, -6, 28, 11)
## Onde uma parede cheia, a partir do bueiro, cobre parte da boca.
const WALLS_OVER_THE_MOUTH := [Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]

var _manifest: Dictionary = PipelineAssets.load_manifest()

func before_each():
	LevelManager.is_sandbox = true

func after_each():
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

## Uma cena por vez: o quadro libera os nós da anterior (sem ele, centenas de cenas deixam a
## conta ao quadrado).
func _begin(p: Node, preset_id: String) -> void:
	await get_tree().process_frame
	p._begin_preset(preset_id, 1, 0, false)

func _all_melodies() -> Array:
	var out: Array = []
	out.append_array(LevelCatalog.ALL)
	out.append_array(SequencePresets.ALL)
	return out

## { casa: nó do obstáculo } dos que estão valendo.
func _obstacles(p: Node) -> Dictionary:
	var out := {}
	for node in p._walls_node.get_children():
		if node.has_meta("obstacle_cell") and not node.is_queued_for_deletion():
			out[node.get_meta("obstacle_cell")] = node
	return out

func _sprite(node: Node) -> Sprite2D:
	for child in node.get_children():
		if child is Sprite2D:
			return child
	return null

func _props(p: Node) -> Dictionary:
	var out := {}
	var nodes := _obstacles(p)
	for cell in nodes:
		out[cell] = nodes[cell].get_meta("obstacle_prop", "")
	return out

func _mob_cells(preset) -> Array:
	var mobs = preset.get("mobs_data")
	if not (mobs is Array):
		return []
	return mobs.map(func(m): return m.grid)

func _height(prop_id: String) -> float:
	return PipelineAssets.prop_info(prop_id, _manifest).pivot.y

# --- O desenho ----------------------------------------------------------------

func test_every_closed_tile_of_the_seven_scenes_shows_an_object_of_that_place():
	var p = _playground()
	for id in SCENE_SETS:
		p._begin_preset(id, 1, 0, false)
		var lvl = LevelCatalog.by_id(id)
		var map = MapPresets.by_id(lvl.map_id)
		var mobs := _mob_cells(lvl)
		var lids: Array = SinglePath.holes(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl)).map(
			func(h): return h + LID)
		var expected: Array = SinglePath.obstacles(map, lvl.notes, SinglePath.jumps_in(lvl)).filter(
			func(c): return not mobs.has(c) and not lids.has(c))
		var nodes := _obstacles(p)
		assert_eq(nodes.size(), expected.size(), "%s: um objeto por casa fechada" % id)
		var wrong: Array = []
		var used := {}
		for cell in expected:
			if not nodes.has(cell):
				wrong.append("%s invisível" % cell)
				continue
			var prop: String = nodes[cell].get_meta("obstacle_prop", "")
			used[prop] = true
			var sprite := _sprite(nodes[cell])
			if sprite == null or sprite.texture == null:
				wrong.append("%s sem sprite" % cell)
			elif not SCENE_SETS[id].has(prop):
				wrong.append("%s com %s, que não é deste cenário" % [cell, prop])
		assert_eq(wrong, [], id)
		assert_gte(used.size(), 3, "%s: variado" % id)
		for cell in mobs:
			assert_false(nodes.has(cell), "%s: casa com bicho fica sem objeto (%s)" % [id, cell])

func test_the_object_stands_on_its_pivot_with_a_contact_shadow():
	var p = _playground()
	p._begin_preset("ch2_ligacao_maestro", 1, 0, false)
	var nodes := _obstacles(p)
	assert_gt(nodes.size(), 0)
	for cell in nodes:
		var node: Node2D = nodes[cell]
		var center: Vector2 = p._character.grid_to_world(cell)
		assert_eq(node.position, center)
		assert_eq(node.z_index, int(center.y), "mesma ordem de desenho dos cubos")
		var sprite := _sprite(node)
		assert_not_null(sprite)
		if sprite == null:
			return
		var info := PipelineAssets.prop_info(node.get_meta("obstacle_prop"), _manifest)
		assert_false(sprite.centered)
		assert_eq(sprite.offset, -info.pivot, "o pivô do manifest cai no centro da casa")
		assert_eq(sprite.position, Vector2.ZERO)
		assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		var shadows: Array = node.get_children().filter(func(c): return c is Polygon2D)
		assert_eq(shadows.size(), 1, "só a sombra de contato, sem faces de cubo")
		if shadows.size() == 1:
			assert_false(shadows[0].z_as_relative)
			assert_eq(shadows[0].z_index, -95, "a sombra fica no chão, sob tudo o que está em pé")

func test_the_same_tile_always_gets_the_same_object():
	var p = _playground()
	var first := {}
	for id in SCENE_SETS:
		p._begin_preset(id, 1, 0, false)
		first[id] = _props(p)
	var other = _playground()
	for id in SCENE_SETS:
		other._begin_preset(id, 1, 0, false)
		assert_eq(_props(other), first[id], id)

## Vizinhas na tela: lado a lado na grade, ou uma logo acima da outra (1,1). Em volta
## do bueiro a repetição é de propósito (os frades sinalizam o buraco).
func test_neighbouring_tiles_rarely_repeat_the_same_object():
	var p = _playground()
	for id in SCENE_SETS:
		p._begin_preset(id, 1, 0, false)
		var props := _props(p)
		var holes: Array = p._hazard_tiles.keys()
		var guards := func(c: Vector2i):
			return holes.any(func(h): return maxi(absi(h.x - c.x), absi(h.y - c.y)) == 1)
		var pairs := 0
		var same := 0
		for cell in props:
			for offset in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				if props.has(cell + offset) and not (guards.call(cell) and guards.call(cell + offset)):
					pairs += 1
					if props[cell + offset] == props[cell]:
						same += 1
		assert_gt(pairs, 0, id)
		assert_lte(float(same) / maxi(pairs, 1), 0.2, "%s: %d de %d vizinhas iguais" % [id, same, pairs])

# --- Sem tapar a vista --------------------------------------------------------

func test_nothing_tall_stands_in_front_of_where_the_player_looks():
	var p = _playground()
	var offenders: Array = []
	for preset in _all_melodies():
		await _begin(p, preset.id)
		var map = MapPresets.by_id(preset.map_id)
		var jumps: bool = SinglePath.jumps_in(preset)
		var walked: Array = SinglePath.path_cells(map.start_grid, preset.notes, jumps)
		walked.append_array(_mob_cells(preset))
		var props := _props(p)
		for cell in props:
			for offset in BEHIND:
				if walked.has(cell + offset) and _height(props[cell]) > LOW_PX:
					offenders.append("%s: %s em %s tapa %s" % [preset.id, props[cell], cell, cell + offset])
	assert_eq(offenders, [])

## O bueiro é o que precisa saltar à vista: nada sobre a boca, e ao lado dele nenhum
## canteiro (redondo, de borda cinza, confunde com a boca).
func test_the_manhole_stands_out_from_what_surrounds_it():
	var p = _playground()
	var offenders: Array = []
	var holes_seen := 0
	for preset in _all_melodies():
		await _begin(p, preset.id)
		var map = MapPresets.by_id(preset.map_id)
		var props := _props(p)
		for hole in SinglePath.holes(map.start_grid, preset.notes, SinglePath.jumps_in(preset)):
			holes_seen += 1
			var centre: Vector2 = p._character.grid_to_world(hole)
			var mouth := Rect2(centre + MOUTH.position, MOUTH.size)
			for cell in props:
				var info := PipelineAssets.prop_info(props[cell], _manifest)
				var drawn := Rect2(p._character.grid_to_world(cell) - info.pivot, Vector2(info.size))
				var in_front: bool = cell.x + cell.y > hole.x + hole.y
				if in_front and drawn.intersects(mouth):
					offenders.append("%s: %s em %s cobre a boca" % [preset.id, props[cell], cell])
				if maxi(absi(cell.x - hole.x), absi(cell.y - hole.y)) == 1 and props[cell] == "obst_canteiro":
					offenders.append("%s: canteiro colado no bueiro em %s" % [preset.id, cell])
			for offset in WALLS_OVER_THE_MOUTH:
				if map.walls.has(hole + offset):
					offenders.append("%s: parede em %s cobre a boca" % [preset.id, hole + offset])
	assert_gt(holes_seen, 0)
	assert_eq(offenders, [])

## A mesma regra para as paredes do mapa, que são ainda mais altas que os objetos: onde
## uma taparia Arthur, quem fecha a casa é o corredor, baixo. Os móveis ficam.
func test_no_map_wall_of_the_seven_scenes_covers_where_arthur_walks():
	var p = _playground()
	var offenders: Array = []
	for id in SCENE_SETS:
		p._begin_preset(id, 1, 0, false)
		var lvl = LevelCatalog.by_id(id)
		var map = MapPresets.by_id(lvl.map_id)
		var walked: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		for wall in map.walls:
			if p._furniture_cells.has(wall):
				continue
			for offset in BEHIND:
				if walked.has(wall + offset):
					offenders.append("%s: parede em %s tapa %s" % [id, wall, wall + offset])
	assert_eq(offenders, [])

## A tampa puxada é o que faz o anel ser lido como bueiro aberto: nem parede nem objeto
## em cima dela, e a casa continua fechada.
func test_nothing_covers_the_lid_beside_the_manhole():
	var p = _playground()
	var lids := 0
	for preset in _all_melodies():
		await _begin(p, preset.id)
		var map = MapPresets.by_id(preset.map_id)
		var jumps: bool = SinglePath.jumps_in(preset)
		var path: Array = SinglePath.path_cells(map.start_grid, preset.notes, jumps)
		for hole in SinglePath.holes(map.start_grid, preset.notes, jumps):
			var lid: Vector2i = hole + LID
			lids += 1
			assert_does_not_have(map.walls, lid, "%s: parede sobre a tampa" % preset.id)
			assert_false(_obstacles(p).has(lid), "%s: objeto sobre a tampa" % preset.id)
			if not path.has(lid):
				assert_true(p._wall_tiles.has(lid), "%s: a casa da tampa continua fechada" % preset.id)
	assert_gt(lids, 0)

## Nas cenas do bairro não sobra bloco liso no meio da sala: quem fecha é o corredor, com
## objeto. (A casa da poltrona é parede, mas quem aparece é o móvel.)
func test_the_neighbourhood_scenes_have_no_plain_blocks_inside():
	var p = _playground()
	var offenders: Array = []
	for id in ["ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro"]:
		p._begin_preset(id, 1, 0, false)
		for wall in MapPresets.by_id(LevelCatalog.by_id(id).map_id).walls:
			if not p._furniture_cells.has(wall):
				offenders.append("%s: %s" % [id, wall])
	assert_eq(offenders, [])

## A cozinha e o porão têm corredores longos: com pouca variedade viram um tabuleiro.
func test_the_long_corridors_of_the_house_use_at_least_five_objects():
	var p = _playground()
	for id in ["ch1_cancelamento", "ch2_gravacao_esquecida"]:
		p._begin_preset(id, 1, 0, false)
		var used := {}
		for prop in _props(p).values():
			used[prop] = true
		assert_gte(used.size(), 5, "%s: %s" % [id, used.keys()])

# --- Todos os corredores ------------------------------------------------------

## A Prática Livre não tem corredor: joga no mapa grande (test_mapa_livre).
func test_notebooks_get_objects_too_and_never_the_manhole():
	var p = _playground()
	var wrong: Array = []
	for preset in LevelCatalog.ALL:
		await _begin(p, preset.id)
		var nodes := _obstacles(p)
		if nodes.is_empty():
			wrong.append("%s: sem corredor" % preset.id)
		for cell in nodes:
			var prop: String = nodes[cell].get_meta("obstacle_prop", "")
			if prop == "obst_bueiro":
				wrong.append("%s: bueiro sorteado em %s" % [preset.id, cell])
			if _sprite(nodes[cell]) == null:
				wrong.append("%s: cubo em %s" % [preset.id, cell])
	assert_eq(wrong, [])

func test_a_tile_that_already_has_furniture_gets_no_second_object():
	var p = _playground()
	# Nas cenas os móveis ficam nos cantos: um móvel posto à mão numa casa do corredor.
	p._begin_preset("ch1_cancelamento", 0, 0, false)
	var taken: Vector2i = _obstacles(p).keys()[0]
	var cozinha = MapPresets.by_id("casa_cozinha")
	p._furniture_cells[taken] = true
	p._spawn_single_path_obstacles(cozinha, SceneryThemes.by_id(cozinha.theme_id))
	assert_true(p._wall_tiles.has(taken), "continua fechada")
	assert_false(_obstacles(p).has(taken), "o móvel já é o obstáculo")
	var on_top: Array = []
	for preset in _all_melodies():
		await _begin(p, preset.id)
		var map = MapPresets.by_id(preset.map_id)
		for cell in _obstacles(p):
			if p._furniture_cells.has(cell) or map.walls.has(cell):
				on_top.append("%s %s" % [preset.id, cell])
	assert_eq(on_top, [])

func test_without_the_art_the_old_cube_is_drawn():
	var p = _playground()
	p._begin_preset("ch2_sem_baba", 1, 0, false)
	p._pipeline_manifest = { "assets": {} }
	p._spawn_single_path_obstacles(MapPresets.by_id("jardim_portao"), SceneryThemes.by_id("quarto"))
	var nodes := _obstacles(p)
	assert_gt(nodes.size(), 0)
	for cell in nodes:
		assert_null(_sprite(nodes[cell]))
		assert_eq(nodes[cell].get_child_count(), 3, "as três faces do cubo")

# --- O bueiro -----------------------------------------------------------------

func test_the_manhole_mouth_sits_on_the_centre_of_its_tile():
	var p = _playground()
	p._begin_preset("ch2_sem_baba", 1, 0, false)
	var holes: Array = p._floor_node.get_children().filter(
		func(n): return n.has_meta("hole_cell") and not n.is_queued_for_deletion())
	assert_eq(holes.size(), 1)
	if holes.size() != 1:
		return
	var sprite := _sprite(holes[0])
	assert_not_null(sprite, "a arte do bueiro")
	if sprite == null:
		return
	assert_false(sprite.centered)
	var mouth: Vector2 = -sprite.offset  # o pixel do PNG que cai no centro da casa
	var image := sprite.texture.get_image()
	# A boca escura mede 33 x 14 px: em volta do centro tudo é buraco.
	for around in [Vector2(0, 0), Vector2(-13, 0), Vector2(13, 0), Vector2(0, -5), Vector2(0, 4)]:
		var pixel := image.get_pixelv(Vector2i(mouth + around))
		assert_gt(pixel.a, 0.9, "dentro do desenho: %s" % around)
		assert_lt(pixel.v, 0.2, "escuro da boca: %s" % around)
	# E a borda de pedra está à mesma distância em cima e embaixo (à direita fica a tampa).
	var up := _reach(image, Vector2i(mouth), Vector2i.UP)
	var down := _reach(image, Vector2i(mouth), Vector2i.DOWN)
	assert_between(up - down, -1, 1, "centrado na vertical: %d acima, %d abaixo" % [up, down])
	assert_between(_reach(image, Vector2i(mouth), Vector2i.LEFT), 20, 22, "borda à esquerda")

## Quantos pixels desenhados há a partir de `from` na direção `step`.
func _reach(image: Image, from: Vector2i, step: Vector2i) -> int:
	var count := 0
	var at := from + step
	while Rect2i(Vector2i.ZERO, image.get_size()).has_point(at) and image.get_pixelv(at).a > 0.5:
		count += 1
		at += step
	return count
