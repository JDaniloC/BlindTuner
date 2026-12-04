extends GutTest

# Errar é físico: Arthur vai na direção que o jogador mandou e dá com algo lá
# (esbarrão) ou perde o pé (tropeço). Nunca na direção da resposta certa.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

func _playground_in_call() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset("curto", 0)  # start (1,6); 1ª nota certa: Cs4 (0,-1)
	for i in range(7):
		p._conductor._advance()
	return p

## Colisão e erro de corda duram o mesmo (0,2s): só as amostras os distinguem.
## O som de colisão é determinístico; o de corda leva ruído e nunca bate com ele.
func _is_playing_collision_sfx() -> bool:
	var stream: AudioStreamWAV = AudioManager._current_player.stream
	var collision: AudioStreamWAV = AudioManager._make_stream(
		AudioManager.COLLISION_FREQ, true, AudioManager.COLLISION_DURATION_SEC)
	return stream.data == collision.data

func before_each():
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	CueSettings.set_level(0)

func test_miss_lurches_toward_the_note_played_not_the_right_one():
	var p = _playground_in_call()
	p._on_note_triggered("Ds4")  # tocou (1,0); o certo era (0,-1)
	assert_eq(p._character._last_direction, Vector2i(1, 0))

func test_miss_with_action_note_keeps_the_direction_arthur_was_facing():
	var p = _playground_in_call()
	var before: Vector2i = p._character._last_direction
	p._on_note_triggered("A4")  # ação não tem direção
	assert_eq(p._character._last_direction, before)

func test_miss_shakes_the_screen():
	var p = _playground_in_call()
	p._on_note_triggered("C4")
	assert_gt(p._shake_remaining, 0.0)

func test_miss_into_something_sounds_like_a_bump():
	var p = _playground_in_call()
	p._on_note_triggered("C4")  # (0,5) é a borda do quarto
	await get_tree().create_timer(p.COLLISION_SFX_DELAY + 0.1).timeout
	assert_true(_is_playing_collision_sfx())

func test_miss_into_free_floor_sounds_like_a_stumble():
	var p = _playground_in_call()
	p._on_note_triggered("Cs4")  # acerto: (1,6) -> (1,5)
	p._on_note_triggered("F4")   # errado: volta para (1,6), que está livre
	await get_tree().create_timer(p.COLLISION_SFX_DELAY + 0.1).timeout
	assert_false(_is_playing_collision_sfx())
	var stream: AudioStreamWAV = AudioManager._current_player.stream
	var seconds: float = (stream.data.size() / 2.0) / AudioManager.MIX_RATE
	assert_almost_eq(seconds, AudioManager.NOTE_MISS_DURATION_SEC, 0.01)

func test_miss_does_not_count_the_same_mistake_twice():
	var p = _playground_in_call()
	p._on_note_triggered("C4")
	assert_eq(p._conductor._stats.total_trips, 1)
