extends GutTest

# "Retomar o Caminho" abre a primeira cena da campanha liberada e ainda não concluída,
# pelo que está no save: o app reaberto não lembra em que cena o jogador estava.

const MainMenuScene := preload("res://scenes/MainMenu.tscn")

const TEST_SAVE_PATH := "user://test_resume_path_save.json"

var _level_before = null
var _campaign: Array = []

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	_campaign = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3).map(func(l): return l.id)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true

func _finish(level_id: String) -> void:
	LevelManager.select_level(level_id)
	LevelManager.complete_level({"first_try_hits": 0})

## Fecha e abre o app: sobra só o que está em disco.
func _reopen() -> void:
	SaveManager.load_data()
	LevelManager.current_level = LevelCatalog.get_first_level()

## Aperta o botão sem deixar a cena trocar; devolve a cena que ele escolheu.
func _scene_opened_by_the_play_button() -> String:
	var menu = MainMenuScene.instantiate()
	add_child_autofree(menu)
	SceneManager._is_transitioning = true
	menu._play_btn.pressed.emit()
	SceneManager._is_transitioning = false
	return LevelManager.current_level.id

func test_a_new_player_starts_at_the_first_scene():
	assert_eq(_scene_opened_by_the_play_button(), SaveManager.FIRST_LEVEL_ID)

func test_after_reopening_the_app_it_goes_to_the_first_unfinished_scene():
	for done in [1, 2, 4, 9]:
		for id in _campaign.slice(0, done):
			_finish(id)
		_reopen()
		assert_eq(_scene_opened_by_the_play_button(), _campaign[done], "%d cenas concluídas" % done)

func test_replaying_an_old_scene_does_not_send_the_player_back():
	for id in _campaign.slice(0, 3):
		_finish(id)
	_finish(_campaign[0])  # revivida pelo Diário: é a "cena atual"
	assert_eq(_scene_opened_by_the_play_button(), _campaign[3])

func test_the_notebooks_do_not_move_the_story():
	_finish("arcade_suzuki_1_1_1")
	_reopen()
	assert_eq(_scene_opened_by_the_play_button(), SaveManager.FIRST_LEVEL_ID)

func test_with_the_ten_scenes_done_it_opens_the_diary():
	assert_eq(_campaign.size(), 10)
	for id in _campaign:
		_finish(id)
	_reopen()
	var menu = MainMenuScene.instantiate()
	add_child_autofree(menu)
	watch_signals(SceneManager)
	menu._play_btn.pressed.emit()
	assert_signal_emitted_with_parameters(SceneManager, "transition_started", [SceneManager.LEVEL_SELECT_SCENE])
	if SceneManager._is_transitioning:
		await SceneManager.transition_finished
	get_tree().unload_current_scene()
