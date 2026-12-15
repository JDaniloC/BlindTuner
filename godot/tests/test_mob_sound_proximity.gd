extends GutTest

## Bicho e gente não ficam fazendo barulho: fazem-se ouvir uma vez quando Arthur chega
## perto, e só voltam a soar depois de ele se afastar.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const MOBS := {
	"cat": preload("res://scripts/mobs/CatMob.gd"),
	"dog": preload("res://scripts/mobs/DogMob.gd"),
	"pigeon": preload("res://scripts/mobs/PigeonMob.gd"),
	"canary": preload("res://scripts/mobs/CanaryMob.gd"),
	"pedestrian": preload("res://scripts/mobs/PedestrianMob.gd"),
	"postman": preload("res://scripts/mobs/PostmanMob.gd"),
	"baker": preload("res://scripts/mobs/BakerMob.gd"),
}
const HOME := Vector2i(5, 5)
## Mais que o intervalo do cronômetro antigo mais longo (o do carteiro, 5,5 s).
const QUIET_SEC := 5.8

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	LevelManager.is_sandbox = true

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true

func _mob(type: String) -> Node2D:
	var mob: Node2D = MOBS[type].new()
	mob.grid_position = HOME
	add_child_autofree(mob)
	return mob

## Houve som desde a última pergunta?
func _heard(mob: Node) -> bool:
	var sounded: bool = mob._audio_player.stream != null
	mob._audio_player.stream = null
	return sounded

## Faz de conta que o tempo passou, para nenhum intervalo mínimo esconder uma repetição.
func _later(mob: Node) -> void:
	mob._last_alert_time_ms = -100000
	mob._last_cane_reaction_time_ms = -100000

func test_a_mob_left_alone_makes_no_sound():
	var mobs := {}
	for type in MOBS:
		mobs[type] = _mob(type)
	await get_tree().create_timer(QUIET_SEC).timeout
	for type in mobs:
		assert_false(_heard(mobs[type]), "%s: calado sem ninguém por perto" % type)

func test_a_mob_speaks_once_when_arthur_gets_close():
	for type in MOBS:
		var mob := _mob(type)
		var walk := [
			[Vector2i(4, 0), false, "a quatro casas"],
			[Vector2i(2, 0), true, "chegou a duas casas"],
			[Vector2i(1, 0), false, "mais perto"],
			[Vector2i(2, 1), false, "rodeando"],
			[Vector2i(3, 0), false, "um passo para fora"],
			[Vector2i(2, 0), false, "e de volta: ainda é a mesma visita"],
			[Vector2i(4, 0), false, "foi embora"],
			[Vector2i(2, 0), true, "voltou"],
		]
		for step in walk:
			_later(mob)
			mob.on_player_moved(HOME + step[0])
			assert_eq(_heard(mob), step[1], "%s: %s" % [type, step[2]])

func test_steps_beside_a_mob_do_not_repeat_the_sound():
	for type in MOBS:
		var mob := _mob(type)
		mob.on_player_moved(HOME + Vector2i(1, 0))
		assert_true(_heard(mob), "%s: chegou" % type)
		for i in range(3):
			_later(mob)
			mob.on_cane_tap(mob.position + Vector2(12, 8), "D4")
			assert_false(_heard(mob), "%s: passo %d ao lado" % [type, i])

func test_tapping_on_purpose_still_gets_an_answer():
	for type in MOBS:
		var mob := _mob(type)
		mob.on_player_moved(HOME + Vector2i(1, 0))
		_heard(mob)
		_later(mob)
		mob.on_tactile_pulse(Vector2.ZERO, HOME + Vector2i(1, 0))
		assert_true(_heard(mob), "%s: responde ao tatear" % type)

func test_no_mob_talks_over_the_replay():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset("ch2_sem_baba", 1, 0, false)
	assert_gt(p._mobs.size(), 0, "a cena 2.1 tem gente e bicho")
	p._on_phase_changed(p._conductor.Phase.REPLAY)
	for mob in p._mobs:
		_heard(mob)
		mob.on_player_moved(mob.grid_position + Vector2i(1, 0))
		assert_false(_heard(mob), "%s: calado durante a melodia" % mob.mob_name)
	p._on_phase_changed(p._conductor.Phase.CALL)
	for mob in p._mobs:
		mob.on_player_moved(mob.grid_position + Vector2i(1, 0))
		assert_true(_heard(mob), "%s: volta a se fazer ouvir na vez do jogador" % mob.mob_name)
