extends RefCounted
## Um cenário tem um único caminho: o que a melodia desenha. Toda casa vizinha a
## ele que não faz parte dele vira obstáculo, e por isso errar é sempre dar em algo.
## Os obstáculos saem da própria melodia: nível novo não precisa desenhar corredor.
##
## Nas cenas da campanha (`jumps`), o Si (pular) seguido de uma nota de movimento é um
## salto: o caminho avança duas casas e a saltada vira bueiro. Nos cadernos o Si é só
## uma nota da melodia e nada muda.

## A melodia deste preset salta? Os presets da Prática Livre nem têm a propriedade.
static func jumps_in(preset) -> bool:
	return preset != null and preset.get("jumps_over_holes") == true

## A nota de índice `index` é um salto?
static func is_jump(notes: Array, index: int, jumps: bool) -> bool:
	return jumps and index > 0 and NoteMapping.is_movement_note(notes[index]) \
			and NoteMapping.action_id_for(notes[index - 1]) == "pular"

## Casas onde Arthur pisa, na ordem; repete a casa se a melodia voltar nela.
static func path_cells(start: Vector2i, notes: Array, jumps := false) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [start]
	var pos := start
	for i in range(notes.size()):
		if not NoteMapping.is_movement_note(notes[i]):
			continue
		pos += NoteMapping.direction_for(notes[i]) * (2 if is_jump(notes, i, jumps) else 1)
		cells.append(pos)
	return cells

## Casas saltadas: os bueiros da cena. Casa que a melodia também pisa não vira bueiro
## (ele fecharia o próprio caminho): ali o salto passa por cima de chão livre.
static func holes(start: Vector2i, notes: Array, jumps := false) -> Array[Vector2i]:
	var walked := path_cells(start, notes, jumps)
	var out: Array[Vector2i] = []
	var pos := start
	for i in range(notes.size()):
		if not NoteMapping.is_movement_note(notes[i]):
			continue
		var step: Vector2i = NoteMapping.direction_for(notes[i])
		if is_jump(notes, i, jumps):
			pos += step
			if not out.has(pos) and not walked.has(pos):
				out.append(pos)
		pos += step
	return out

## Casas a ocupar ALÉM de `map.walls` e da borda.
static func obstacles(map, notes: Array, jumps := false) -> Array[Vector2i]:
	# O corredor também se fecha em volta do bueiro: não há como contorná-lo.
	var path := path_cells(map.start_grid, notes, jumps)
	path.append_array(holes(map.start_grid, notes, jumps))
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
