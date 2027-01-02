extends Node
## Autoload singleton — Gerenciamento e persistência de dados do jogador.
## Salva níveis desbloqueados, estrelas, recordes e preferências.

const Laboratorio := preload("res://scripts/Laboratorio.gd")

const DEFAULT_SAVE_PATH := "user://save_data.json"
## Cena 1.1: a única da campanha que já nasce desbloqueada.
const FIRST_LEVEL_ID := "ch1_tempo_partitura"
## Versão da campanha gravada no save. Subir este número descarta, uma única vez,
## o progresso da campanha de quem tem um save anterior (os cadernos ficam).
const CAMPAIGN_VERSION := 2
var save_file_path: String = DEFAULT_SAVE_PATH

var _data: Dictionary = {}

func _ready() -> void:
	load_data()

func get_default_data() -> Dictionary:
	return {
		"campaign_version": CAMPAIGN_VERSION,
		"unlocked_levels": [FIRST_LEVEL_ID],
		"completed_levels": {},
		"preferences": {
			"master_volume": 1.0,
			"instrument_volume": 1.0,
			"sfx_volume": 1.0,
			"preferred_input_mode": 0,
			"narrator_enabled": false,
			"vision_effects": true,
			"vibration": true
		}
	}

func get_preference(key: String, default_value = null):
	if _data.is_empty():
		load_data()
	var prefs: Dictionary = _data.get("preferences", {})
	return prefs.get(key, default_value)

func set_preference(key: String, value) -> void:
	if _data.is_empty():
		load_data()
	if not _data.has("preferences") or not (_data["preferences"] is Dictionary):
		_data["preferences"] = get_default_data()["preferences"]
	_data["preferences"][key] = value
	save_data()

func load_data() -> void:
	if not FileAccess.file_exists(save_file_path):
		_data = get_default_data()
		return
	
	var file := FileAccess.open(save_file_path, FileAccess.READ)
	if file == null:
		_data = get_default_data()
		return
	
	var json_str := file.get_as_text()
	file.close()
	
	var json := JSON.new()
	var err := json.parse(json_str)
	if err != OK or not (json.data is Dictionary):
		if not json_str.is_empty():
			_set_aside_unreadable_save()
		_data = get_default_data()
		return
	
	_data = json.data
	# Garante chaves essenciais
	if not _data.has("unlocked_levels") or not (_data["unlocked_levels"] is Array):
		_data["unlocked_levels"] = [FIRST_LEVEL_ID]
	if not _data.has("completed_levels") or not (_data["completed_levels"] is Dictionary):
		_data["completed_levels"] = {}
	if not _data.has("preferences") or not (_data["preferences"] is Dictionary):
		_data["preferences"] = get_default_data()["preferences"]
	# Só um arquivo que deu para ler é migrado e regravado.
	if _is_from_an_older_campaign():
		_discard_old_campaign()
		save_data()

## A próxima gravação passa por cima do arquivo ilegível: a cópia deixa o progresso
## ainda recuperável à mão. A primeira cópia fica.
func _set_aside_unreadable_save() -> void:
	var copy_path := save_file_path + ".corrompido"
	if not FileAccess.file_exists(copy_path):
		DirAccess.copy_absolute(save_file_path, copy_path)

## O JSON devolve número como float; ausente ou de outro tipo conta como antigo.
func _is_from_an_older_campaign() -> bool:
	return _number(_data.get("campaign_version"), 0) < CAMPAIGN_VERSION

## Apaga o progresso da campanha (ids "ch..."); cadernos e preferências ficam.
func _discard_old_campaign() -> void:
	var unlocked: Array = _data["unlocked_levels"].filter(
		func(id): return id is String and not id.begins_with("ch"))
	unlocked.push_front(FIRST_LEVEL_ID)
	_data["unlocked_levels"] = unlocked
	var completed: Dictionary = _data["completed_levels"]
	for id in completed.keys():
		if str(id).begins_with("ch"):
			completed.erase(id)
	_data["campaign_version"] = CAMPAIGN_VERSION

static func _number(value, fallback: float) -> float:
	return float(value) if value is float or value is int else fallback

## Grava num arquivo à parte e só então o põe no lugar do save: uma escrita
## interrompida não deixa o jogador com um arquivo truncado.
func save_data() -> bool:
	var temp_path := save_file_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(JSON.stringify(_data, "\t"))
	file.flush()
	stored = stored and file.get_error() == OK
	file.close()
	if not stored:
		DirAccess.remove_absolute(temp_path)
		return false
	return DirAccess.rename_absolute(temp_path, save_file_path) == OK

func is_level_unlocked(level_id: String) -> bool:
	if _data.is_empty():
		load_data()
	var default_unlocked := [
		FIRST_LEVEL_ID,
		"arcade_suzuki_1_1_1",  # cadernos 1 a 3: a primeira parte da primeira música
		"arcade_suzuki_2_1_1",
		"arcade_suzuki_3_1_1"
	]
	var unlocked: Array = _data.get("unlocked_levels", [])
	if level_id in default_unlocked or level_id in unlocked:
		return true
	return level_id.begins_with("hist_") and _cena_da_historia_aberta(level_id)

## Na história cada cena concluída abre a seguinte. Vale pelas estrelas, e não só pela lista do
## save: quem concluiu cenas quando estavam todas abertas não tem a seguinte anotada.
func _cena_da_historia_aberta(level_id: String) -> bool:
	if Laboratorio.tudo_aberto() or get_level_stars(level_id) > 0:
		return true
	var anterior := ""
	for lvl in LevelCatalog.campanha():
		if lvl.id == level_id:
			return anterior == "" or get_level_stars(anterior) > 0
		anterior = lvl.id
	return false

func unlock_level(level_id: String) -> bool:
	if level_id.is_empty():
		return false
	if _data.is_empty():
		load_data()
	var unlocked: Array = _data.get("unlocked_levels", [])
	if not (level_id in unlocked):
		unlocked.append(level_id)
		_data["unlocked_levels"] = unlocked
		save_data()
		return true
	return false

func record_level_completion(
	level_id: String,
	stars: int,
	elapsed_sec: float,
	trips: int,
	first_try_hits: int
) -> Dictionary:
	if _data.is_empty():
		load_data()
	
	var completed: Dictionary = _data.get("completed_levels", {})
	var prev := get_level_record(level_id)

	var prev_stars := get_level_stars(level_id)
	var best_time := _number(prev.get("best_time"), INF)
	var min_trips := int(_number(prev.get("min_trips"), 999999))

	var new_stars := maxi(stars, prev_stars)
	var new_best_time := minf(elapsed_sec, best_time)
	var new_min_trips := mini(trips, min_trips)
	
	var entry := {
		"stars": new_stars,
		"best_time": new_best_time,
		"min_trips": new_min_trips,
		"last_elapsed_sec": elapsed_sec,
		"last_first_try_hits": first_try_hits
	}
	
	completed[level_id] = entry
	_data["completed_levels"] = completed
	_defeats().erase(level_id)
	save_data()
	return entry

## Derrotas por falta de confiança em cada fase; concluir a fase zera.
func get_defeats(level_id: String) -> int:
	return int(_number(_defeats().get(level_id), 0))

func record_defeat(level_id: String) -> int:
	var total := get_defeats(level_id) + 1
	_defeats()[level_id] = total
	save_data()
	return total

func _defeats() -> Dictionary:
	if _data.is_empty():
		load_data()
	if not (_data.get("defeats") is Dictionary):
		_data["defeats"] = {}
	return _data["defeats"]

func get_level_stars(level_id: String) -> int:
	return int(_number(get_level_record(level_id).get("stars"), 0))

## Entrada estragada no arquivo conta como nível não concluído.
func get_level_record(level_id: String) -> Dictionary:
	if _data.is_empty():
		load_data()
	var completed: Dictionary = _data.get("completed_levels", {})
	var record = completed.get(level_id)
	return record if record is Dictionary else {}

## Só níveis que existem no catálogo: o save pode guardar os que já saíram dele.
func get_total_stars() -> int:
	if _data.is_empty():
		load_data()
	var total := 0
	var completed: Dictionary = _data.get("completed_levels", {})
	for k in completed:
		if LevelCatalog.by_id(k) != null:
			total += get_level_stars(k)
	return total

## Só o progresso: volume, voz do narrador e demais preferências são do jogador.
func reset_progress() -> void:
	if _data.is_empty():
		load_data()
	var preferences: Dictionary = _data["preferences"]
	_data = get_default_data()
	_data["preferences"] = preferences
	save_data()
