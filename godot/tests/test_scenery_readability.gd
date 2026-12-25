extends GutTest

# Leitura do cenário (docs/style.md §1, §2 e §4): o caminho é chão claro e contínuo,
# o resto escurece, o fundo tem altura de parede e o chão não é um xadrez.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")
const CorridorLight := preload("res://scripts/CorridorLight.gd")

const CENAS := ["ch1_tempo_partitura", "ch1_gaveta_trancada", "ch1_cancelamento",
	"ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro",
	"ch3_rumo_estacao", "ch3_saguao_embarque", "ch3_porta_vagao"]

func before_each():
	LevelManager.is_sandbox = true

func after_each():
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _scene(id: String) -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	var lvl = LevelCatalog.by_id(id)
	p._begin_preset(id, lvl.default_cue_level, 0, false)
	await get_tree().process_frame  # a sala anterior sai por queue_free
	return p

## { casa: nó do ladrilho } (a costura também é marcada, mas não é o ladrilho)
func _floor_by_cell(p: Node) -> Dictionary:
	var out := {}
	for node in p._floor_node.get_children():
		if node.has_meta("floor_cell") and not node is Line2D and not node.is_queued_for_deletion():
			out[node.get_meta("floor_cell")] = node
	return out

## Casas onde Arthur pisa ou que ele salta.
func _lit_cells(p: Node) -> Dictionary:
	var lvl = p._conductor._preset
	var map = MapPresets.by_id(p._current_map_id)
	var jumps: bool = SinglePath.jumps_in(lvl)
	var out := {}
	for cell in SinglePath.path_cells(map.start_grid, lvl.notes, jumps):
		out[cell] = true
	for cell in SinglePath.holes(map.start_grid, lvl.notes, jumps):
		out[cell] = true
	return out

func test_the_path_is_lit_and_everything_else_is_darkened():
	for id in CENAS:
		var p = await _scene(id)
		var floor_at := _floor_by_cell(p)
		var lit := _lit_cells(p)
		var wrong: Array[String] = []
		for cell in floor_at:
			var dim: bool = floor_at[cell].modulate.get_luminance() < 0.99
			if lit.has(cell) == dim:
				wrong.append("%s %s" % [cell, "escuro no caminho" if dim else "claro fora dele"])
		assert_gt(floor_at.size(), 0, "%s: piso marcado com a casa" % id)
		assert_eq(wrong, [] as Array[String], id)

func test_path_floor_stands_out_from_closed_floor():
	for id in CENAS:
		var p = await _scene(id)
		var floor_at := _floor_by_cell(p)
		var lit := _lit_cells(p)
		var on := CorridorLight.average_luminance(floor_at, lit, true)
		var off := CorridorLight.average_luminance(floor_at, lit, false)
		var wanted := 2.0 if id.begins_with("ch1") else 3.0
		assert_gt((on + 0.05) / (off + 0.05), wanted,
			"%s: caminho %.3f contra fechado %.3f" % [id, on, off])

func test_the_floor_is_not_a_checkerboard():
	for id in CENAS:
		var p = await _scene(id)
		var floor_at := _floor_by_cell(p)
		var colors: Array = []
		for cell in floor_at:
			var node = floor_at[cell]
			if node is Polygon2D:
				colors.append(node.color.get_luminance())
		if colors.is_empty():
			continue  # tábua do atlas: a variação é da própria madeira
		assert_lt(colors.max() / maxf(colors.min(), 0.001), 1.15, "%s: um só material" % id)

## O cômodo em Dó do Laboratório, o único de mapa desenhado com parede interna.
const MAPA_COM_PAREDES := "arcade_s1_twinkle_do"

func test_back_walls_are_tall_and_the_inner_ones_are_not():
	var inner := 0
	# Nenhuma cena do catálogo tem parede interna: o mapa do Laboratório cobre essa metade.
	for id in CENAS + [MAPA_COM_PAREDES]:
		var p = await _scene("ch1_cancelamento" if id == MAPA_COM_PAREDES else id)
		if id == MAPA_COM_PAREDES:
			p._current_map_id = MAPA_COM_PAREDES
			p._build_room()
			await get_tree().process_frame
		var back := 0
		for node in p._walls_node.get_children():
			if node.is_queued_for_deletion() or not node.has_meta("wall_cell"):
				continue
			var cell: Vector2i = node.get_meta("wall_cell")
			var height: int = node.get_meta("wall_height")
			# No canto, os dois planos se cruzariam em X para fora da sala.
			assert_ne(cell, Vector2i.ZERO, "%s: nada desenhado na casa do canto" % id)
			if cell.x == 0 or cell.y == 0:
				back += 1
				assert_gt(height, 70, "%s: fundo em %s" % [id, cell])
			else:
				inner += 1
				assert_lt(height, 40, "%s: parede interna em %s" % [id, cell])
		assert_gt(back, 10, "%s: há parede de fundo" % id)
	assert_gt(inner, 0, "alguma parede interna foi conferida")

func test_restarting_keeps_the_same_light():
	var p = await _scene("ch1_cancelamento")
	var before := _floor_by_cell(p)
	var lit_before := {}
	for cell in before:
		lit_before[cell] = before[cell].modulate
	p._begin_preset("ch1_cancelamento", 0, 0, false)
	await get_tree().process_frame
	var after := _floor_by_cell(p)
	for cell in after:
		assert_eq(after[cell].modulate, lit_before[cell], "%s" % cell)
