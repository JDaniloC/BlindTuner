extends GutTest
## Cada cena da história nova tem o seu instrumento (e, em algumas, um controle que combina com
## ele). Sem o campo na cena, é o piano.

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_instrumentos_da_historia.json"
## As cenas de Helena, no violoncelo dela.
const NO_VIOLONCELO := ["T02-060", "T06-020", "T06-030", "T07-020", "T09-030", "T09-050", "T09-060",
	"T10-030"]
## O canário (duas cenas) e o assovio de Arthur.
const NA_FLAUTA := ["T03-070", "T07-040", "T08-010"]

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	AudioManager.set_instrument("piano")

func _fase(codigo: String):
	for cena: Dictionary in NovaHistoria.CENAS:
		if cena["fase"] == codigo:
			return LevelCatalog.by_id(cena["id"])
	return null

func _codigos(instrumento: String) -> Array:
	return NovaHistoria.CENAS.filter(func(c): return LevelCatalog.by_id(c["id"]).instrument == instrumento) \
		.map(func(c): return c["fase"])

# --- O instrumento ---------------------------------------------------------------------------

func test_the_scenes_of_helena_are_played_on_the_cello():
	assert_eq(_codigos("cello"), NO_VIOLONCELO)

func test_the_canary_and_the_whistle_are_played_on_the_flute():
	assert_eq(_codigos("flute"), NA_FLAUTA)

func test_every_other_scene_stays_on_the_piano():
	assert_eq(_codigos("piano").size(), NovaHistoria.CENAS.size() - NO_VIOLONCELO.size() - NA_FLAUTA.size())

## Nenhuma nota da história precisa trocar de oitava ou calar: todas estão gravadas no instrumento.
func test_every_note_of_the_story_is_recorded_in_the_instrument_of_its_scene():
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter <= 4):
		for i in lvl.notes.size():
			if NoteMapping.is_rest(lvl.notes[i]):
				continue
			var midi := roundi(69.0 + 12.0 * log(NoteMapping.frequency_for(lvl.notes[i], lvl.octave_of(i)) / 440.0) / log(2.0))
			assert_true(ResourceLoader.exists("res://assets/som/%s/%d.wav" % [lvl.instrument, midi]),
				"%s: %s na oitava %d fora do %s" % [lvl.id, lvl.notes[i], lvl.octave_of(i), lvl.instrument])

func test_the_scene_sounds_with_its_instrument():
	for codigo in ["T03-070", "T02-060", "T00-010"]:
		var lvl = _fase(codigo)
		LevelManager.is_sandbox = false
		LevelManager.select_level(lvl.id)
		var p = PlaygroundScene.instantiate()
		add_child_autofree(p)
		assert_eq(AudioManager.get_instrument(), lvl.instrument, codigo)
