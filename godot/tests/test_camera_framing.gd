extends GutTest

# A câmera enquadra a sala na janela livre entre a pista e os controles: a sala que
# cabe fica centralizada; a que não cabe segue o Arthur sem mostrar além da borda.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const CameraFraming := preload("res://scripts/CameraFraming.gd")

const VIEW := Vector2(360, 340)
const CENAS := ["ch1_tempo_partitura", "ch1_gaveta_trancada", "ch1_cancelamento",
	"ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro"]

func before_each():
	LevelManager.is_sandbox = true

func after_each():
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func test_a_room_that_fits_is_centred():
	var room := Rect2(-100, 0, 200, 150)
	assert_eq(CameraFraming.target(Vector2(90, 140), room, VIEW), Vector2(0, 75))

func test_a_bigger_room_follows_the_character():
	var room := Rect2(-400, -100, 800, 600)
	assert_eq(CameraFraming.target(Vector2(20, 180), room, VIEW), Vector2(20, 180))

func test_it_stops_at_the_edges_of_the_room():
	var room := Rect2(-400, -100, 800, 600)
	assert_eq(CameraFraming.target(Vector2(-390, -90), room, VIEW), Vector2(-220, 70))
	assert_eq(CameraFraming.target(Vector2(390, 490), room, VIEW), Vector2(220, 330))

func test_arthur_starts_inside_the_free_window_in_every_scene():
	for id in CENAS:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(720, 1280)
		add_child_autofree(viewport)
		var p = PlaygroundScene.instantiate()
		viewport.add_child(p)
		var lvl = LevelCatalog.by_id(id)
		p._begin_preset(id, lvl.default_cue_level, 0, false)
		await wait_frames(3)
		var at: Vector2 = p._character.get_global_transform_with_canvas().origin
		assert_between(at.x, 24.0, 696.0, "%s: x" % id)
		assert_between(at.y, p.WINDOW_TOP + 40.0, 1280.0 - p.WINDOW_BOTTOM - 8.0, "%s: y" % id)
