extends GutTest

# Cada cenário tem um único caminho: o que a melodia desenha. Toda casa vizinha a
# ele é ocupada, então errar é sempre dar em alguma coisa.

const SinglePath := preload("res://scripts/SinglePath.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

func after_each():
	CueSettings.set_level(0)
	LevelManager.is_sandbox = true

func _all_melodies() -> Array:
	var out: Array = []
	out.append_array(SequencePresets.ALL)
	out.append_array(LevelCatalog.ALL)
	return out

## Onde se chega andando (8 vizinhos) ou pulando (2 casas, por cima de chão ou bueiro).
func _reachable(map, blocked: Dictionary, holes: Dictionary) -> Dictionary:
	var seen := {map.start_grid: true}
	var queue: Array = [map.start_grid]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n: Vector2i = cell + Vector2i(dx, dy)
				if (dx == 0 and dy == 0) or blocked.has(n) or not _inside(map, n):
					continue
				if not holes.has(n) and not seen.has(n):
					seen[n] = true
					queue.append(n)
				var far: Vector2i = n + Vector2i(dx, dy)
				if _inside(map, far) and not blocked.has(far) and not holes.has(far) and not seen.has(far):
					seen[far] = true
					queue.append(far)
	return seen

func _inside(map, cell: Vector2i) -> bool:
	return cell.x > 0 and cell.y > 0 and cell.x < map.size.x - 1 and cell.y < map.size.y - 1

func test_path_cells_follow_movement_notes_and_ignore_actions():
	var cells: Array = SinglePath.path_cells(Vector2i(1, 6), ["Cs4", "A4", "Ds4"])
	assert_eq(cells.size(), 3)
	assert_eq(cells[1], Vector2i(1, 5))
	assert_eq(cells[2], Vector2i(2, 5))

func test_only_the_path_is_reachable_in_every_level():
	for preset in _all_melodies():
		var map = MapPresets.by_id(preset.map_id)
		var jumps: bool = SinglePath.jumps_in(preset)
		var blocked := {}
		for w in map.walls:
			blocked[w] = true
		for o in SinglePath.obstacles(map, preset.notes, jumps):
			blocked[o] = true
		var path := {}
		for c in SinglePath.path_cells(map.start_grid, preset.notes, jumps):
			path[c] = true
		var holes := {}
		for h in SinglePath.holes(map.start_grid, preset.notes, jumps):
			holes[h] = true
		var reached := _reachable(map, blocked, holes)
		var leaks: Array = reached.keys().filter(func(c): return not path.has(c))
		var lost: Array = path.keys().filter(func(c): return not reached.has(c))
		assert_eq(leaks, [], "%s: casas fora do caminho alcançáveis" % preset.id)
		assert_eq(lost, [], "%s: casas do caminho inalcançáveis" % preset.id)

func test_playground_corridor_is_built_even_when_the_room_was_already_up():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	var preset = LevelCatalog.by_id("ch1_tempo_partitura")
	p._current_map_id = preset.map_id
	p._build_room()  # a sala já montada, sem melodia
	p._begin_preset(preset.id, 0)  # mesmo mapa
	var map = MapPresets.by_id(preset.map_id)
	var path: Array = SinglePath.path_cells(map.start_grid, preset.notes, SinglePath.jumps_in(preset))
	var open: Array = []
	for c in path:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n: Vector2i = c + Vector2i(dx, dy)
				if not path.has(n) and not p._wall_tiles.has(n) and not p._hazard_tiles.has(n):
					open.append(n)
	assert_eq(open, [])

## O corredor de uma melodia no quarto 8x8, de (1,6).
func _melody_in_the_bedroom(p: Node, notes: Array) -> void:
	p._current_map_id = "quarto"
	var preset = preload("res://scripts/SequencePreset.gd").new()
	preset.map_id = "quarto"
	var typed: Array[String] = []
	typed.assign(notes)
	preset.notes = typed
	p._conductor.load_preset(preset)
	p._build_room()

func test_every_new_obstacle_is_visible():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	_melody_in_the_bedroom(p, SequencePresets.by_id("curto").notes)
	var drawn := {}
	for node in p._walls_node.get_children():
		if not node.is_queued_for_deletion() and node.has_meta("obstacle_cell"):
			drawn[node.get_meta("obstacle_cell")] = true
	var preset = SequencePresets.by_id("curto")
	var expected: Array = SinglePath.obstacles(MapPresets.by_id("quarto"), preset.notes)
	assert_gt(expected.size(), 0)
	assert_eq(drawn.size(), expected.size())
	for cell in expected:
		assert_true(drawn.has(cell), "obstáculo invisível em %s" % cell)

func test_a_new_melody_in_the_same_room_replaces_the_old_corridor():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	_melody_in_the_bedroom(p, SequencePresets.by_id("curto").notes)
	assert_true(p._wall_tiles.has(Vector2i(2, 6)))
	var other = preload("res://scripts/SequencePreset.gd").new()
	other.map_id = "quarto"
	var notes: Array[String] = ["Ds4"]  # (1,6) -> (2,6)
	other.notes = notes
	p._conductor.load_preset(other)
	p._spawn_single_path_obstacles(MapPresets.by_id("quarto"), SceneryThemes.by_id("quarto"))
	assert_false(p._wall_tiles.has(Vector2i(2, 6)), "a casa agora faz parte do caminho")
	assert_true(p._wall_tiles.has(Vector2i(0, 0)), "a borda continua lá")

func test_free_practice_without_a_melody_has_no_corridor():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	assert_false(p._wall_tiles.has(Vector2i(2, 6)))
