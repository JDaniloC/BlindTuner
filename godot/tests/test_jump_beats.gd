extends GutTest

# O pulo ganha som e vibração na decolagem e na aterrissagem (pedido do dono em 2026-12-16).
# O Character só avisa (`jump_beat`); quem toca e vibra é o Playground. O arco, os tempos e as
# poses do pulo aprovado não mudam: o aviso entra no mesmo quadro de cada marco, sem esperar.

const CharacterScene := preload("res://scenes/Character.tscn")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

const START := Vector2i(5, 5)
const OVER := Vector2i(6, 4)
const LANDING := Vector2i(7, 3)

var _level_before = null
var _vibration_before = null

func before_each():
	_level_before = LevelManager.current_level
	_vibration_before = SaveManager.get_preference("vibration", true)
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	SaveManager.set_preference("vibration", _vibration_before)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _make_character(blocked := {}, hazards := {}) -> Node:
	var c = CharacterScene.instantiate()
	c.grid_position = START
	c.blocked_tiles = blocked
	c.hazard_tiles = hazards
	add_child_autofree(c)
	return c

func _anim(c: Node) -> String:
	return String(c._animated_sprite.animation).get_slice("_", 0)

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

## Escuta os avisos do pulo: [{kind, anim, at_ms}], com a pose que estava no quadro do aviso.
func _listen(c: Node) -> Array:
	var seen: Array = []
	var t0 := Time.get_ticks_msec()
	c.jump_beat.connect(func(kind: StringName):
		seen.append({ "kind": kind, "anim": _anim(c), "at_ms": Time.get_ticks_msec() - t0 }))
	return seen

func _jump(c: Node, armed := ["B4"]) -> void:
	for note in armed:
		c.handle_action(note)
	c.handle_note("D4")

# --- O Character avisa --------------------------------------------------------

func test_a_jump_beats_once_at_takeoff_and_once_at_landing():
	var c = _make_character({}, { OVER: true })
	var seen := _listen(c)
	_jump(c)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC + c.JUMP_LAND_SEC + 0.25)
	assert_eq(seen.size(), 2, "um aviso na decolagem e um na aterrissagem (viu %s)" % [seen])
	assert_eq(seen[0].kind, &"takeoff")
	assert_eq(seen[1].kind, &"landing")
	assert_eq(c.grid_position, LANDING)

func test_takeoff_beats_in_the_frame_the_air_pose_starts_and_landing_in_the_crouch():
	var c = _make_character({}, { OVER: true })
	var seen := _listen(c)
	_jump(c)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC + 0.3)
	assert_eq(seen.size(), 2)
	assert_eq(seen[0].anim, "jump", "a decolagem avisa quando a pose do ar já entrou")
	assert_eq(seen[1].anim, "crouch", "a aterrissagem avisa quando a pose agachada já entrou")

func test_the_beats_keep_the_approved_timing():
	var c = _make_character({}, { OVER: true })
	var seen := _listen(c)
	_jump(c)
	await _wait(c.JUMP_CROUCH_SEC + c.JUMP_AIR_SEC + 0.3)
	assert_eq(seen.size(), 2)
	var air_ms: float = (seen[1].at_ms - seen[0].at_ms)
	# O ar dura JUMP_AIR_SEC (0,48 s). Folga de 2 quadros a 60 fps para o relógio real.
	assert_almost_eq(air_ms, c.JUMP_AIR_SEC * 1000.0, 45.0,
			"da decolagem à aterrissagem passam 0,48 s, como antes")

func test_a_running_jump_beats_the_same_way():
	var c = _make_character({}, { OVER: true })
	var seen := _listen(c)
	_jump(c, ["As4", "B4"])
	await _wait(c.JUMP_RUN_UP_SEC + c.JUMP_AIR_SEC + c.JUMP_LAND_SEC + 0.3)
	assert_eq(seen.map(func(s): return s.kind), [&"takeoff", &"landing"])

func test_a_jump_that_trips_does_not_beat():
	var c = _make_character({ OVER: true })
	var seen := _listen(c)
	_jump(c)
	await _wait(0.9)
	assert_true(c.is_tripping() or c.grid_position == START)
	assert_eq(seen.size(), 0, "tropeçar no lugar não é decolar")

func test_walking_and_the_unarm_hop_do_not_beat():
	var c = _make_character()
	var seen := _listen(c)
	c.handle_note("D4")
	await _wait(0.6)
	c.handle_action("B4")
	c.handle_action("B4")  # o 2º Si desarma e faz o pulinho no lugar
	await _wait(0.6)
	assert_eq(seen.size(), 0, "andar e o pulinho do 2º Si não têm marco de pulo")

func test_a_restart_in_the_air_never_beats_the_landing():
	var c = _make_character({}, { OVER: true })
	var seen := _listen(c)
	_jump(c)
	await _wait(c.JUMP_CROUCH_SEC + 0.1)
	assert_eq(seen.size(), 1, "só a decolagem até aqui")
	c._land_now()
	await _wait(c.JUMP_AIR_SEC + c.JUMP_LAND_SEC)
	assert_eq(seen.size(), 1, "o recomeço corta o pulo: não há aterrissagem")

# --- O Playground toca e vibra ------------------------------------------------

func _make_playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

func test_the_playground_listens_to_the_jump():
	var p = _make_playground()
	await get_tree().process_frame
	assert_true(p._character.jump_beat.is_connected(p._on_jump_beat))

func test_takeoff_and_landing_each_make_a_sound_without_cutting_the_note():
	var p = _make_playground()
	await get_tree().process_frame
	var before: int = AudioManager.get_child_count()
	var note_player = AudioManager.play_note("A4")
	assert_not_null(note_player)
	p._on_jump_beat(&"takeoff")
	assert_true(is_instance_valid(note_player) and note_player.playing,
			"a nota que está soando continua: o som do pulo não interrompe")
	p._on_jump_beat(&"landing")
	assert_gt(AudioManager.get_child_count(), before + 1, "um player novo por marco")

func test_the_two_taps_of_the_vibration_follow_the_switch():
	var p = _make_playground()
	await get_tree().process_frame
	SaveManager.set_preference("vibration", true)
	assert_true(p._vibrate_for_jump(&"takeoff"), "toque da decolagem")
	assert_true(p._vibrate_for_jump(&"landing"), "toque da aterrissagem")
	assert_lt(p.JUMP_TAP_MS[&"takeoff"], p.JUMP_TAP_MS[&"landing"], "o da aterrissagem é o mais firme")
	assert_between(p.JUMP_TAP_MS[&"takeoff"], 10, 60, "toque curto, não um zumbido")
	assert_between(p.JUMP_TAP_MS[&"landing"], 10, 60, "toque curto, não um zumbido")
	SaveManager.set_preference("vibration", false)
	assert_false(p._vibrate_for_jump(&"takeoff"), "com a chave Vibração desligada não vibra")
	assert_false(p._vibrate_for_jump(&"landing"), "com a chave Vibração desligada não vibra")
	assert_false(p._vibrate_for_jump(&"qualquer_outro"), "marco desconhecido não vibra")

func test_the_sound_exists_in_the_audio_manager_and_is_short():
	for kind in [&"takeoff", &"landing"]:
		var stream: AudioStreamWAV = AudioManager._generate_jump_beat_stream(kind)
		assert_not_null(stream, String(kind))
		var sec: float = float(stream.data.size()) / 2.0 / float(stream.mix_rate)
		assert_between(sec, 0.04, 0.25, "%s: curto o bastante para não cobrir a nota (%.3f s)" % [kind, sec])
