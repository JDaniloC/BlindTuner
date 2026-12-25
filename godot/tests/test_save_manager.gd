extends GutTest

const TEST_SAVE_PATH := "user://test_save_data.json"
const TEMP_PATH := TEST_SAVE_PATH + ".tmp"
const UNREADABLE_COPY_PATH := TEST_SAVE_PATH + ".corrompido"

## O save, o temporário da gravação (ou a pasta que um teste põe no lugar) e a
## cópia do ilegível.
func _remove_test_files() -> void:
	for path in [TEST_SAVE_PATH, TEMP_PATH, UNREADABLE_COPY_PATH]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)

func before_each():
	SaveManager.save_file_path = TEST_SAVE_PATH
	_remove_test_files()
	SaveManager.load_data()

func after_each():
	_remove_test_files()
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()

func test_default_save_state():
	assert_true(SaveManager.is_level_unlocked("ch1_tempo_partitura"))
	assert_false(SaveManager.is_level_unlocked("ch1_cancelamento"))
	assert_eq(SaveManager.get_total_stars(), 0)

func test_unlock_level():
	assert_false(SaveManager.is_level_unlocked("ch1_cancelamento"))
	var unlocked := SaveManager.unlock_level("ch1_cancelamento")
	assert_true(unlocked)
	assert_true(SaveManager.is_level_unlocked("ch1_cancelamento"))
	# Desbloquear novamente retorna false (já estava desbloqueado)
	assert_false(SaveManager.unlock_level("ch1_cancelamento"))

func test_record_level_completion():
	SaveManager.record_level_completion("ch1_tempo_partitura", 2, 20.5, 1, 5)
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 2)
	assert_eq(SaveManager.get_total_stars(), 2)
	
	var rec := SaveManager.get_level_record("ch1_tempo_partitura")
	assert_eq(rec.get("stars"), 2)
	assert_eq(rec.get("best_time"), 20.5)
	assert_eq(rec.get("min_trips"), 1)
	
	# Nova tentativa melhorando estrelas e tempo
	SaveManager.record_level_completion("ch1_tempo_partitura", 3, 15.0, 0, 6)
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 3)
	rec = SaveManager.get_level_record("ch1_tempo_partitura")
	assert_eq(rec.get("stars"), 3)
	assert_eq(rec.get("best_time"), 15.0)
	assert_eq(rec.get("min_trips"), 0)

func _write_save(content: String) -> void:
	var file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	file.store_string(content)
	file.close()

## Save como a campanha anterior gravava: sem campaign_version.
func _old_save() -> Dictionary:
	return {
		"unlocked_levels": ["ch1_tempo_partitura", "ch1_quarto_radio", "ch3_praia_mare", "arcade_suzuki_1_1_2"],
		"completed_levels": {
			"ch1_tempo_partitura": {"stars": 3},
			"ch1_quarto_radio": {"stars": 3},
			"ch3_praia_mare": {"stars": 3},
			"arcade_suzuki_1_1_1": {"stars": 2, "best_time": 12.5},
		},
		"preferences": {"master_volume": 0.3, "talkback_enabled": true},
	}

## Numa versão atual do save nada é apagado, mas as estrelas de um nível que
## depois saiu do catálogo não contam no menu.
func test_stars_from_levels_that_left_the_catalog_do_not_count():
	var data := SaveManager.get_default_data()
	data["completed_levels"] = {
		"ch1_quarto_radio": {"stars": 3},
		"ch3_praia_mare": {"stars": 3},
		"arcade_suzuki_1_1_1": {"stars": 2},
	}
	_write_save(JSON.stringify(data))
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 2)
	assert_eq(SaveManager.get_level_stars("ch1_quarto_radio"), 3, "nada é apagado")

func test_default_data_is_born_at_the_current_campaign_version():
	var data := SaveManager.get_default_data()
	assert_true(data.has("campaign_version"))
	data["unlocked_levels"].append("ch2_sem_baba")
	data["completed_levels"] = {"ch2_sem_baba": {"stars": 3}}
	_write_save(JSON.stringify(data))
	SaveManager.load_data()
	assert_true(SaveManager.is_level_unlocked("ch2_sem_baba"))
	assert_eq(SaveManager.get_level_stars("ch2_sem_baba"), 3)

func test_an_old_save_loses_the_campaign_and_keeps_notebooks_and_preferences():
	_write_save(JSON.stringify(_old_save()))
	SaveManager.load_data()
	for id in ["ch1_tempo_partitura", "ch1_quarto_radio", "ch3_praia_mare"]:
		assert_eq(SaveManager.get_level_record(id), {}, id)
	assert_false(SaveManager.is_level_unlocked("ch1_quarto_radio"))
	assert_false(SaveManager.is_level_unlocked("ch3_praia_mare"))
	assert_true(SaveManager.is_level_unlocked("ch1_tempo_partitura"), "a cena 1.1 fica liberada")
	assert_eq(SaveManager.get_level_stars("arcade_suzuki_1_1_1"), 2)
	assert_eq(SaveManager.get_level_record("arcade_suzuki_1_1_1").get("best_time"), 12.5)
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_1_1_2"))
	assert_eq(SaveManager.get_preference("master_volume"), 0.3)
	assert_eq(SaveManager.get_preference("talkback_enabled"), true)

	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE_PATH))
	assert_true(on_disk.has("campaign_version"), "a migração grava a versão")
	assert_eq(on_disk["unlocked_levels"], ["ch1_tempo_partitura", "arcade_suzuki_1_1_2"])
	assert_eq(on_disk["completed_levels"].keys(), ["arcade_suzuki_1_1_1"])

func test_the_campaign_is_discarded_only_once():
	_write_save(JSON.stringify(_old_save()))
	SaveManager.load_data()
	SaveManager.record_level_completion("ch1_tempo_partitura", 3, 15.0, 0, 6)
	SaveManager.unlock_level("ch1_gaveta_trancada")
	SaveManager.load_data()
	assert_eq(SaveManager.get_level_stars("ch1_tempo_partitura"), 3)
	assert_true(SaveManager.is_level_unlocked("ch1_gaveta_trancada"))

## A gravação vai primeiro para um arquivo à parte: se falhar no meio, o save
## anterior continua inteiro.
func test_a_failed_write_leaves_the_previous_save_intact():
	_write_save(JSON.stringify(_old_save()))
	var before := FileAccess.get_file_as_string(TEST_SAVE_PATH)
	DirAccess.make_dir_absolute(TEMP_PATH)  # uma pasta no lugar do temporário: a escrita falha
	SaveManager.load_data()  # migra e tenta regravar
	assert_false(SaveManager.save_data())
	assert_eq(FileAccess.get_file_as_string(TEST_SAVE_PATH), before)

func test_saving_over_an_existing_file_leaves_no_temporary_behind():
	assert_true(SaveManager.save_data())
	SaveManager.set_preference("master_volume", 0.4)
	assert_false(FileAccess.file_exists(TEMP_PATH))
	SaveManager.load_data()
	assert_eq(SaveManager.get_preference("master_volume"), 0.4)

## A próxima gravação passa por cima do arquivo ilegível: antes, ele é copiado.
func test_an_unreadable_save_is_copied_aside_before_anything_overwrites_it():
	var content := "{\"completed_levels\": {\"arcade_suzuki_4_1\""
	_write_save(content)
	SaveManager.load_data()
	SaveManager.record_level_completion("ch1_tempo_partitura", 3, 10.0, 0, 4)
	assert_eq(FileAccess.get_file_as_string(UNREADABLE_COPY_PATH), content)
	_write_save("outro lixo")
	SaveManager.load_data()
	assert_eq(FileAccess.get_file_as_string(UNREADABLE_COPY_PATH), content, "a primeira cópia fica")

func test_reset_erases_the_progress_and_keeps_the_preferences():
	SaveManager.set_preference("talkback_enabled", true)
	SaveManager.record_level_completion("ch1_tempo_partitura", 3, 10.0, 0, 4)
	SaveManager.unlock_level("ch1_gaveta_trancada")
	SaveManager.reset_progress()
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 0)
	assert_false(SaveManager.is_level_unlocked("ch1_gaveta_trancada"))
	assert_eq(SaveManager.get_preference("talkback_enabled"), true)

## Arquivo ilegível: o jogo segue com o padrão e carregar não escreve por cima.
func test_a_corrupted_save_falls_back_to_defaults_without_overwriting_it():
	for content in ["{\"completed_levels\": {\"arcade_suzuki_4_1\"", "[1, 2]", "null", ""]:
		_write_save(content)
		SaveManager.load_data()
		assert_true(SaveManager.is_level_unlocked("ch1_tempo_partitura"), content)
		assert_eq(SaveManager.get_total_stars(), 0, content)
		assert_eq(FileAccess.get_file_as_string(TEST_SAVE_PATH), content)

func test_wrong_types_neither_break_the_game_nor_wipe_the_notebooks():
	_write_save(JSON.stringify({
		"campaign_version": "2",
		"unlocked_levels": [null, 7, "arcade_suzuki_1_1_2", "ch2_sem_baba"],
		"completed_levels": {
			"arcade_suzuki_1_1_1": {"stars": 2},
			"arcade_suzuki_1_1_2": 7,
			"arcade_suzuki_1_2_1": {"stars": null, "best_time": "rápido", "min_trips": []},
		},
		"preferences": "alto",
	}))
	SaveManager.load_data()
	assert_false(SaveManager.is_level_unlocked("ch2_sem_baba"), "versão ilegível: campanha antiga")
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_1_1_2"))
	assert_eq(SaveManager.get_level_stars("arcade_suzuki_1_1_1"), 2)
	assert_eq(SaveManager.get_level_record("arcade_suzuki_1_1_2"), {})
	assert_eq(SaveManager.get_level_stars("arcade_suzuki_1_2_1"), 0)
	assert_eq(SaveManager.get_total_stars(), 2)
	assert_eq(SaveManager.get_preference("master_volume"), 1.0)
	for id in ["arcade_suzuki_1_1_2", "arcade_suzuki_1_2_1"]:
		SaveManager.record_level_completion(id, 3, 10.0, 1, 4)
		var record := SaveManager.get_level_record(id)
		assert_eq(record.get("stars"), 3, id)
		assert_eq(record.get("best_time"), 10.0, id)
		assert_eq(record.get("min_trips"), 1, id)

func test_wrong_types_of_the_lists_themselves_are_replaced():
	_write_save(JSON.stringify({
		"unlocked_levels": "tudo",
		"completed_levels": {"arcade_suzuki_1_1_1": {"stars": 2}},
	}))
	SaveManager.load_data()
	assert_true(SaveManager.is_level_unlocked("ch1_tempo_partitura"))
	assert_eq(SaveManager.get_level_stars("arcade_suzuki_1_1_1"), 2)
	_write_save(JSON.stringify({"campaign_version": [], "completed_levels": "nada"}))
	SaveManager.load_data()
	assert_eq(SaveManager.get_total_stars(), 0)
	assert_true(SaveManager.unlock_level("ch1_gaveta_trancada"))

## O que o narrador decide ao abrir o jogo com o save atual.
func _narrator_at_boot() -> bool:
	var announcer = preload("res://scripts/AccessibleAnnouncer.gd").new()
	add_child_autofree(announcer)
	return announcer.is_tts_enabled()

func test_the_narrator_voice_starts_off():
	assert_false(_narrator_at_boot(), "sem save nenhum")
	_write_save(JSON.stringify({"preferences": {"master_volume": 0.5}}))
	SaveManager.load_data()
	assert_false(_narrator_at_boot(), "save que nunca falou da voz")

## A versão de teste vinha com a voz ligada e gravou isso no save sem o jogador pedir.
func test_the_voice_saved_by_default_does_not_turn_it_on():
	_write_save(JSON.stringify({"preferences": {"talkback_enabled": true}}))
	SaveManager.load_data()
	assert_false(_narrator_at_boot())

func test_whoever_turns_the_voice_on_keeps_it():
	var announcer = preload("res://scripts/AccessibleAnnouncer.gd").new()
	add_child_autofree(announcer)
	announcer.set_tts_enabled(true)
	SaveManager.load_data()
	assert_true(_narrator_at_boot())

func test_save_and_reload_persistence():
	SaveManager.unlock_level("ch2_sem_baba")
	SaveManager.record_level_completion("ch2_sem_baba", 3, 30.0, 0, 10)
	
	# Recria o estado lendo do arquivo gravado
	SaveManager.load_data()
	assert_true(SaveManager.is_level_unlocked("ch2_sem_baba"))
	assert_eq(SaveManager.get_level_stars("ch2_sem_baba"), 3)
