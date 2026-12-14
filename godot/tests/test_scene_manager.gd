extends GutTest

func test_scene_manager_exists_and_has_overlay():
	assert_not_null(SceneManager)
	assert_eq(SceneManager.layer, 100)
	assert_not_null(SceneManager._overlay)
	assert_eq(SceneManager._overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)

func test_scene_constants_valid_format():
	assert_true(SceneManager.MAIN_MENU_SCENE.begins_with("res://"))
	assert_true(SceneManager.LEVEL_SELECT_SCENE.begins_with("res://"))
	assert_true(SceneManager.GAMEPLAY_SCENE.begins_with("res://"))

## De que cena a fase foi aberta: é para lá que o bilhete volta.
func _origin_after_starting_from(scene_path: String) -> Variant:
	var current := get_tree().current_scene
	var fake: Node = null
	if scene_path != "":
		fake = Node.new()
		fake.scene_file_path = scene_path
		get_tree().root.add_child(fake)
	get_tree().current_scene = fake
	SceneManager._is_transitioning = true  # sem trocar de cena de verdade
	SceneManager.start_level("ch1_tempo_partitura")
	SceneManager._is_transitioning = false
	get_tree().current_scene = current
	if fake != null:
		fake.free()
	return SceneManager.get("level_origin")

func test_start_level_remembers_where_it_came_from():
	var level_before = LevelManager.current_level
	var sandbox_before := LevelManager.is_sandbox
	var origin_before: Variant = SceneManager.get("level_origin")
	assert_eq(_origin_after_starting_from(SceneManager.MAIN_MENU_SCENE), SceneManager.MAIN_MENU_SCENE)
	assert_eq(_origin_after_starting_from(SceneManager.GAMEPLAY_SCENE), SceneManager.MAIN_MENU_SCENE,
		"a próxima cena, aberta da partida, mantém a origem")
	assert_eq(_origin_after_starting_from(SceneManager.LEVEL_SELECT_SCENE), SceneManager.LEVEL_SELECT_SCENE)
	_origin_after_starting_from(SceneManager.MAIN_MENU_SCENE)
	assert_eq(_origin_after_starting_from(""), SceneManager.LEVEL_SELECT_SCENE, "sem origem, o Diário")
	SceneManager.set("level_origin", origin_before)
	LevelManager.current_level = level_before
	LevelManager.is_sandbox = sandbox_before
