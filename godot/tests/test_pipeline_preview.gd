extends GutTest
## Cena de pré-visualização do pipeline (PipelinePreview): piso 7x7, Arthur novo e personagem atual.
## Passa sem importação prévia dos PNGs novos (a cena usa o fallback Image.load_from_file).

const PreviewScript := preload("res://scripts/PipelinePreview.gd")
const PreviewScene := preload("res://scenes/PipelinePreview.tscn")

var _preview: Node2D

func before_each() -> void:
	_preview = PreviewScene.instantiate()
	add_child_autofree(_preview)

func test_scene_instantiates_with_script_and_camera() -> void:
	assert_not_null(_preview, "a cena deve instanciar")
	assert_eq(_preview.get_script(), PreviewScript)
	var camera := _preview.get_node_or_null("Camera2D") as Camera2D
	assert_not_null(camera, "deve ter Camera2D")
	assert_eq(camera.zoom, Vector2(1.6, 1.6), "mesmo zoom da Playground")
	assert_eq(camera.position, PreviewScript.grid_to_world(Vector2i(3, 3)), "câmera centrada no piso")

func test_builds_49_floor_tiles_from_atlas() -> void:
	var floor_node := _preview.get_node("Floor")
	assert_eq(floor_node.get_child_count(), 49, "7x7 tiles")
	assert_eq(_preview.floor_tile_count, 49)
	for tile in floor_node.get_children():
		assert_not_null(tile.texture, "tile %s sem textura" % tile.name)
		assert_true(tile.region_enabled)
		assert_eq(tile.region_rect.size, Vector2(64, 32), "região 64x32 do atlas")
		assert_true(Rect2(0, 0, 512, 96).encloses(tile.region_rect), "região dentro do atlas 512x96")

func test_floor_uses_several_variants_and_light_classes() -> void:
	var seen := {}
	for tile in _preview.get_node("Floor").get_children():
		seen[tile.region_rect.position] = true
	assert_gt(seen.size(), 4, "o piso deve misturar várias variantes (%d vistas)" % seen.size())

func test_floor_variant_is_deterministic_and_respects_pools() -> void:
	var pools := { "dark": [Vector2i(0, 0)], "mid": [Vector2i(2, 0), Vector2i(3, 0)], "light": [Vector2i(7, 0)] }
	for x in range(7):
		for y in range(7):
			var a: Vector2i = PreviewScript.floor_variant_for(x, y, pools)
			assert_eq(a, PreviewScript.floor_variant_for(x, y, pools), "mesma tile, mesma variante")
			var in_pool := false
			for cls in pools:
				if a in pools[cls]:
					in_pool = true
			assert_true(in_pool, "variante (%d,%d) deve vir de um pool" % [x, y])

func test_arthur_sprite_has_64x64_frame_textures() -> void:
	var arthur := _preview.get_node("Arthur")
	var sprite := arthur.get_node("Sprite") as Sprite2D
	assert_not_null(sprite.texture)
	assert_eq(sprite.texture.get_size(), Vector2(64, 64), "quadro 64x64")
	assert_eq(sprite.scale, Vector2.ONE, "escala 1 (1 px de arte = 1 px de mundo)")
	assert_eq(sprite.offset, Vector2(-32, -60), "pivô (32, 60) na origem do nó")
	assert_eq(arthur.position, PreviewScript.grid_to_world(Vector2i(3, 3)), "Arthur na tile central")
	assert_not_null(arthur.get_node_or_null("ContactShadow"), "sombra de contato")
	assert_eq(arthur.z_index, int(arthur.position.y) + 1, "z = y + 1 como no jogo")

func test_old_character_is_32x32_at_2x_on_neighbouring_tile() -> void:
	var old := _preview.get_node("AtualCharacter")
	var sprite := old.get_node("Sprite") as Sprite2D
	assert_eq(sprite.texture.get_size(), Vector2(32, 32))
	assert_eq(sprite.scale, Vector2(2, 2))
	assert_ne(old.position, _preview.get_node("Arthur").position)
	assert_not_null(old.get_node_or_null("ContactShadow"))

func test_all_eight_facings_have_frames_and_flip() -> void:
	var expected := {
		"s": [0, false], "se": [1, false], "e": [2, false], "ne": [3, false], "n": [4, false],
		"sw": [1, true], "w": [2, true], "nw": [3, true],
	}
	var arthur_sprite := _preview.get_node("Arthur/Sprite") as Sprite2D
	var old_sprite := _preview.get_node("AtualCharacter/Sprite") as Sprite2D
	for i in range(PreviewScript.DIRECTIONS.size()):
		_preview.set_facing(i)
		var dir_name: String = PreviewScript.DIRECTIONS[i]
		assert_eq(_preview.facing_name(), dir_name)
		var row: int = expected[dir_name][0]
		var flipped: bool = expected[dir_name][1]
		assert_not_null(arthur_sprite.texture, "Arthur sem quadro em %s" % dir_name)
		assert_not_null(old_sprite.texture, "atual sem quadro em %s" % dir_name)
		assert_eq(arthur_sprite.texture.region, Rect2(0, row * 64, 64, 64), "linha do Arthur em %s" % dir_name)
		assert_eq(old_sprite.texture.region, Rect2(0, row * 32, 32, 32), "linha do atual em %s" % dir_name)
		assert_eq(arthur_sprite.flip_h, flipped, "flip do Arthur em %s" % dir_name)
		assert_eq(old_sprite.flip_h, flipped, "flip do atual em %s" % dir_name)

func test_rotate_facing_wraps_around_the_eight_directions() -> void:
	_preview.set_facing(0)
	_preview.rotate_facing(-1)
	assert_eq(_preview.facing_name(), "nw")
	_preview.rotate_facing(1)
	assert_eq(_preview.facing_name(), "n")
	for i in range(8):
		_preview.rotate_facing(1)
	assert_eq(_preview.facing_name(), "n", "8 passos voltam ao começo")

func test_facing_label_shows_current_direction() -> void:
	_preview.set_facing(PreviewScript.DIRECTIONS.find("sw"))
	var label := _preview.get_node("UI/FacingLabel") as Label
	assert_string_contains(label.text, "SW")

# A folha de 5 vistas trouxe a vista NE de verdade: não é cópia de N, o manifest não tem
# linha provisória e a legenda não avisa mais nada.
func test_arthur_ne_is_a_real_view_not_a_copy_of_n() -> void:
	var image: Image = PreviewScript.load_texture_from_file(PreviewScript.ARTHUR_SHEET).get_image()
	var ne := image.get_region(Rect2i(0, 3 * 64, 64, 64))
	var n := image.get_region(Rect2i(0, 4 * 64, 64, 64))
	assert_ne(ne.get_data(), n.get_data(), "linha NE não pode ser cópia da linha N")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/pipeline/manifest.json"))
	for row in manifest["assets"]["arthur"]["rows"]:
		assert_eq(row["status"], "candidate", "linha %s do Arthur no manifest" % row["dir"])
	for dir_name in ["ne", "nw"]:
		_preview.set_facing(PreviewScript.DIRECTIONS.find(dir_name))
		var label := _preview.get_node("UI/FacingLabel") as Label
		assert_false(label.text.contains("provisória"), label.text)

func test_toggle_old_character_visibility() -> void:
	var old := _preview.get_node("AtualCharacter") as Node2D
	assert_true(old.visible)
	_preview.toggle_old_character()
	assert_false(old.visible)
	_preview.toggle_old_character()
	assert_true(old.visible)

func test_world_to_grid_inverts_grid_to_world() -> void:
	for x in range(7):
		for y in range(7):
			var g := Vector2i(x, y)
			assert_eq(PreviewScript.world_to_grid(PreviewScript.grid_to_world(g)), g)
			assert_eq(PreviewScript.world_to_grid(PreviewScript.grid_to_world(g) + Vector2(10, 4)), g, "ponto dentro do losango")
	assert_false(PreviewScript.is_tile_in_floor(Vector2i(-1, 0)))
	assert_false(PreviewScript.is_tile_in_floor(Vector2i(7, 3)))
	assert_true(PreviewScript.is_tile_in_floor(Vector2i(6, 6)))

func test_facing_index_for_delta_matches_game_directions() -> void:
	# Mesmas direções de Character.DIRECTION_TO_KEY: (1,1)=S (1,0)=SE (1,-1)=E (0,-1)=NE (-1,-1)=N ...
	var by_delta := {
		Vector2i(1, 1): "s", Vector2i(1, 0): "se", Vector2i(1, -1): "e", Vector2i(0, -1): "ne",
		Vector2i(-1, -1): "n", Vector2i(-1, 0): "nw", Vector2i(-1, 1): "w", Vector2i(0, 1): "sw",
	}
	for delta in by_delta:
		var idx: int = PreviewScript.facing_index_for_delta(delta)
		assert_eq(PreviewScript.DIRECTIONS[idx], by_delta[delta], "delta %s" % delta)
		var far: int = PreviewScript.facing_index_for_delta(delta * 3)
		assert_eq(far, idx, "deslocamento maior na mesma direção %s" % delta)

func test_move_arthur_updates_grid_and_facing() -> void:
	_preview.move_arthur_to(Vector2i(5, 3))  # (+2, 0) = sudeste
	assert_eq(_preview.arthur_grid, Vector2i(5, 3))
	assert_eq(_preview.facing_name(), "se")
	assert_eq((_preview.get_node("Arthur/Sprite") as Sprite2D).texture.region, Rect2(0, 64, 64, 64))
	await wait_seconds(0.4)
	assert_eq(_preview.get_node("Arthur").position, PreviewScript.grid_to_world(Vector2i(5, 3)), "tween termina no centro da tile")
	assert_eq(_preview.get_node("Arthur").z_index, int(_preview.get_node("Arthur").position.y) + 1)

func test_parse_screenshot_arg() -> void:
	assert_eq(PreviewScript.parse_screenshot_arg(PackedStringArray()), "")
	assert_eq(PreviewScript.parse_screenshot_arg(PackedStringArray(["--outra=1"])), "")
	assert_eq(PreviewScript.parse_screenshot_arg(PackedStringArray(["--screenshot=C:/tmp/a=b/x.png"])), "C:/tmp/a=b/x.png")
	assert_eq(PreviewScript.parse_screenshot_arg(PackedStringArray(["--x", "--screenshot=/tmp/y.png", "--z"])), "/tmp/y.png")

func test_parse_facing_arg() -> void:
	assert_eq(PreviewScript.parse_facing_arg(PackedStringArray()), -1)
	assert_eq(PreviewScript.parse_facing_arg(PackedStringArray(["--facing=zz"])), -1)
	assert_eq(PreviewScript.parse_facing_arg(PackedStringArray(["--screenshot=a.png", "--facing=SW"])), PreviewScript.DIRECTIONS.find("sw"))
	assert_eq(PreviewScript.parse_facing_arg(PackedStringArray(["--facing=n"])), 0)

func test_captions_label_both_characters() -> void:
	assert_string_contains(_preview.get_node("AtualCharacter/Caption").text, "Atual")
	assert_string_contains(_preview.get_node("AtualCharacter/Caption").text, "32x32 @2x")
	assert_string_contains(_preview.get_node("Arthur/Caption").text, "Novo")
	assert_string_contains(_preview.get_node("Arthur/Caption").text, "64x64 @1x")

func test_fallback_loads_pipeline_pngs_without_import() -> void:
	var arthur: Texture2D = PreviewScript.load_texture_from_file(PreviewScript.ARTHUR_SHEET)
	assert_not_null(arthur, "folha do Arthur via Image.load_from_file")
	assert_eq(arthur.get_size(), Vector2(64, 320))
	var atlas: Texture2D = PreviewScript.load_texture_from_file(PreviewScript.FLOOR_ATLAS)
	assert_not_null(atlas)
	assert_eq(atlas.get_size(), Vector2(512, 96))
	assert_null(PreviewScript.load_texture_from_file("res://assets/sprites/pipeline/nao_existe.png"))

func test_furniture_node_places_all_eight_props_with_manifest_pivots() -> void:
	var furniture := _preview.get_node_or_null("Furniture") as Node2D
	assert_not_null(furniture, "deve ter nó Furniture")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PreviewScript.FLOOR_MANIFEST))
	var expected_ids := ["coat_rack", "wardrobe", "dresser", "armchair", "mirror", "blanket_folded", "bed_single", "radio"]
	for prop_id in expected_ids:
		var sprite := furniture.get_node_or_null(prop_id) as Sprite2D
		assert_not_null(sprite, "móvel %s deve estar em Furniture" % prop_id)
		assert_not_null(sprite.texture, "%s deve ter textura" % prop_id)
		assert_false(sprite.centered, "%s usa pivô explícito (centered=false)" % prop_id)
		var piv: Dictionary = manifest["assets"][prop_id]["pivot"]
		assert_eq(sprite.offset, -Vector2(float(piv["x"]), float(piv["y"])), "offset de %s = -pivot" % prop_id)
	var bed := furniture.get_node("bed_single") as Sprite2D
	var bed_center := (PreviewScript.grid_to_world(Vector2i(0, 5)) + PreviewScript.grid_to_world(Vector2i(1, 5))) * 0.5
	assert_eq(bed.position, bed_center, "cama 2x1 centrada entre (0,5) e (1,5)")
	assert_true(furniture.visible)
	_preview.toggle_furniture()
	assert_false(furniture.visible)
	_preview.toggle_furniture()
	assert_true(furniture.visible)
