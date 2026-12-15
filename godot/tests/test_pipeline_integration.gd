extends GutTest
## Testes de integração dos assets do pipeline (atlas de piso + 8 móveis do quarto)
## no PipelineAssets.gd e no Playground.gd (casa_estudio e quarto_lullaby).

const PipelineAssets := preload("res://scripts/PipelineAssets.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")


func test_pipeline_assets_reads_manifest_pools_and_eight_props() -> void:
	var manifest := PipelineAssets.load_manifest()
	assert_gt(manifest.get("assets", {}).size(), 0, "manifest deve carregar")
	var pools := PipelineAssets.floor_pools_from_manifest(manifest)
	assert_true(pools.has("dark") and pools.has("mid") and pools.has("light"), "atlas tem as 3 classes de luz")
	for prop_id in ["armchair", "bed_single", "blanket_folded", "coat_rack", "dresser", "mirror", "radio", "wardrobe"]:
		var info := PipelineAssets.prop_info(prop_id, manifest)
		assert_gt(info.size.x, 0, "%s width > 0" % prop_id)
		assert_gt(info.size.y, 0, "%s height > 0" % prop_id)
		assert_not_null(PipelineAssets.load_texture(info.path), "%s textura carrega" % prop_id)
	var bed_info := PipelineAssets.prop_info("bed_single", manifest)
	assert_eq(bed_info.footprint, Vector2i(2, 1), "bed_single ocupa 2x1 tiles")


func test_playground_studio_uses_floor_atlas_and_all_bedroom_props() -> void:
	var pg = PlaygroundScene.instantiate()
	add_child_autofree(pg)
	pg._begin_preset("ch1_tempo_partitura", 0, 0, false)
	assert_eq(pg._current_map_id, "casa_estudio")

	var floor_sprites := 0
	var regions := {}
	for child in pg._floor_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D and child.texture == pg.FLOOR_WOOD_ATLAS:
			floor_sprites += 1
			assert_true(child.region_enabled, "tile do piso usa region_enabled")
			assert_eq(child.region_rect.size, Vector2(64, 32), "tile 64x32 do atlas")
			regions[child.region_rect.position] = true
	assert_eq(floor_sprites, 110, "casa_estudio 11x12: 10x11 tiles do atlas (borda da frente em corte)")
	assert_gt(regions.size(), 4, "piso mistura múltiplas variantes do atlas")

	var found_textures := {}
	for child in pg._walls_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D and child.texture != null:
			found_textures[child.texture] = child
	for expected_tex in [pg.BED_PROP, pg.WARDROBE_PROP, pg.DRESSER_PROP, pg.ARMCHAIR_PROP, pg.MIRROR_PROP, pg.COAT_RACK_PROP, pg.BLANKET_PROP]:
		assert_true(found_textures.has(expected_tex), "móvel do quarto deve estar em _walls_node")
		assert_false((found_textures[expected_tex] as Sprite2D).centered, "móvel usa pivô do manifest")

	var goal_dresser: Sprite2D = null
	var goal_radio: Sprite2D = null
	for child in pg._goal_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D:
			if child.texture == pg.DRESSER_PROP:
				goal_dresser = child
			elif child.texture == pg.RADIO_PROP:
				goal_radio = child
	assert_not_null(goal_dresser, "objetivo do quarto tem a cômoda")
	assert_not_null(goal_radio, "objetivo do quarto tem o rádio")
	assert_lt(goal_radio.position.y, goal_dresser.position.y, "rádio fica apoiado acima da cômoda")


func test_playground_quarto_lullaby_uses_floor_atlas_and_multitile_bed() -> void:
	var pg = PlaygroundScene.instantiate()
	add_child_autofree(pg)
	pg._begin_preset("ch1_gaveta_trancada", 1, 0, false)
	assert_eq(pg._current_map_id, "quarto_lullaby")

	var floor_sprites := 0
	for child in pg._floor_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D and child.texture == pg.FLOOR_WOOD_ATLAS:
			floor_sprites += 1
	assert_eq(floor_sprites, 117, "quarto_lullaby 14x10: 13x9 tiles do atlas (borda da frente em corte)")

	var bed: Sprite2D = null
	var dresser: Sprite2D = null
	for child in pg._walls_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D:
			if child.texture == pg.BED_PROP:
				bed = child
			elif child.texture == pg.DRESSER_PROP:
				dresser = child
	assert_not_null(bed, "cama 2x1 em quarto_lullaby")
	assert_not_null(dresser, "cômoda em quarto_lullaby")
	var expected_bed_pos: Vector2 = (pg._character.grid_to_world(Vector2i(1, 7)) + pg._character.grid_to_world(Vector2i(2, 7))) * 0.5
	assert_eq(bed.position, expected_bed_pos, "cama 2x1 centrada entre (1,7) e (2,7)")
	assert_eq(dresser.position, pg._character.grid_to_world(Vector2i(1, 6)), "cômoda em (1,6)")

	var drawer: Sprite2D = null
	for child in pg._goal_node.get_children():
		if not child.is_queued_for_deletion() and child is Sprite2D and child.texture == pg.DRESSER_PROP:
			drawer = child
	assert_not_null(drawer, "o objetivo da 1.2 é a gaveta")
	assert_eq(drawer.position, pg._character.grid_to_world(Vector2i(11, 7)), "no objetivo")
