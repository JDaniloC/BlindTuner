extends GutTest
## Quarto em corte: as duas bordas voltadas para a câmera (x ou y máximos) não são
## desenhadas, para não cobrir o personagem, mas continuam bloqueando.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const WALL_SPRITE_OFFSET := Vector2(0, -20)

var _pg = null

func before_each():
	_pg = PlaygroundScene.instantiate()
	add_child_autofree(_pg)

func _build(map_id: String) -> Variant:
	_pg._current_map_id = map_id
	_pg._build_room()
	await get_tree().process_frame  # a sala anterior sai por queue_free
	return MapPresets.by_id(map_id)

func _front_tiles(size: Vector2i) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for x in range(size.x):
		tiles.append(Vector2i(x, size.y - 1))
	for y in range(size.y - 1):
		tiles.append(Vector2i(size.x - 1, y))
	return tiles

## Posições dos filhos vivos de `node`, opcionalmente só os de um z_index.
func _positions(node: Node, z: Variant = null) -> Dictionary:
	var found := {}
	for child in node.get_children():
		if child is Node2D and not child.is_queued_for_deletion() and (z == null or child.z_index == z):
			found[child.position] = true
	return found

func test_front_border_is_not_drawn_but_still_blocks_in_every_map():
	for preset in MapPresets.ALL:
		var map = await _build(preset.id)
		var floor_at := _positions(_pg._floor_node, -100)
		var walls_at := _positions(_pg._walls_node)
		var offenders: Array[String] = []
		for tile in _front_tiles(map.size):
			var center: Vector2 = _pg._character.grid_to_world(tile)
			if floor_at.has(center):
				offenders.append("piso %s" % tile)
			if walls_at.has(center) or walls_at.has(center + WALL_SPRITE_OFFSET):
				offenders.append("parede %s" % tile)
			if not _pg._character.blocked_tiles.has(tile):
				offenders.append("sem colisão %s" % tile)
		assert_eq(offenders, [] as Array[String], "%s: borda da frente" % preset.id)
		assert_eq(floor_at.size(), (map.size.x - 1) * (map.size.y - 1), "%s: piso do resto" % preset.id)

func test_back_walls_are_still_drawn():
	for map_id in ["quarto", "banheiro"]:
		var map = await _build(map_id)
		var walls_at := _positions(_pg._walls_node)
		for tile in [Vector2i(0, 4), Vector2i(4, 0)]:
			var center: Vector2 = _pg._character.grid_to_world(tile)
			assert_true(walls_at.has(center) or walls_at.has(center + WALL_SPRITE_OFFSET),
				"%s: parede do fundo em %s" % [map_id, tile])

## A espessura da laje acompanha a borda visível do piso.
func test_floor_slab_sits_on_the_last_walkable_row_and_column():
	var map = await _build("quarto")
	var slabs := 0
	for child in _pg._floor_node.get_children():
		if child is Polygon2D and child.z_index == -101 and not child.is_queued_for_deletion():
			slabs += 1
			var edge := false
			for i in range(map.size.x - 1):
				if child.position in [_pg._character.grid_to_world(Vector2i(i, map.size.y - 2)),
						_pg._character.grid_to_world(Vector2i(map.size.x - 2, i))]:
					edge = true
			assert_true(edge, "laje fora da borda visível: %s" % child.position)
	assert_eq(slabs, (map.size.x - 1) + (map.size.y - 1))

## O eco da bengala não pode redesenhar a parede da frente como um prisma alto.
func test_cane_echo_is_flat_on_the_front_border():
	var map = await _build("quarto")
	_pg._spawn_obstacle_highlight(Vector2i(3, map.size.y - 1))
	assert_eq(_pg.get_child(_pg.get_child_count() - 1).get_child_count(), 1, "frente: só o contorno no chão")
	_pg._spawn_obstacle_highlight(Vector2i(3, 0))
	assert_gt(_pg.get_child(_pg.get_child_count() - 1).get_child_count(), 1, "fundo: prisma completo")
