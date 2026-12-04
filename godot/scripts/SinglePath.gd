extends RefCounted
## Um cenário tem um único caminho: o que a melodia desenha. Toda casa vizinha a
## ele que não faz parte dele vira obstáculo, e por isso errar é sempre dar em algo.
## Os obstáculos saem da própria melodia: nível novo não precisa desenhar corredor.

## Casas por onde Arthur passa, na ordem; repete a casa se a melodia voltar nela.
static func path_cells(start: Vector2i, notes: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [start]
	var pos := start
	for note in notes:
		if not NoteMapping.is_movement_note(note):
			continue
		pos += NoteMapping.direction_for(note)
		cells.append(pos)
	return cells

## Casas a ocupar ALÉM de `map.walls` e da borda.
static func obstacles(map, notes: Array) -> Array[Vector2i]:
	var path := path_cells(map.start_grid, notes)
	var taken := {}
	for cell: Vector2i in map.walls:
		taken[cell] = true
	for cell: Vector2i in path:
		taken[cell] = true
	var out: Array[Vector2i] = []
	for cell: Vector2i in path:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n := cell + Vector2i(dx, dy)
				var inside: bool = n.x > 0 and n.y > 0 and n.x < map.size.x - 1 and n.y < map.size.y - 1
				if inside and not taken.has(n):
					taken[n] = true
					out.append(n)
	return out
