extends GutTest

# A conversa com rosto, texto escrito na hora e lugar para a dublagem.

const DialogueScene := preload("res://scenes/DialogueModal.tscn")
const Fala := preload("res://scripts/Fala.gd")

const LINES := [
	{ "quem": "Arthur", "texto": "Você apressou o compasso de novo, Helena.", "expressao": "bravo" },
	{ "quem": "Seu Alberto", "texto": "Pão quentinho!" },
]

var _screen: SubViewport
var _effects: bool

func before_each():
	_effects = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = true
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)

func after_each():
	CueSettings.vision_effects_enabled = _effects

func _open(lines: Array = LINES) -> Node:
	var d = DialogueScene.instantiate()
	d.setup(lines)
	_screen.add_child(d)
	return d

func _settle(d) -> void:
	d._shown_at_ms -= 1000

func test_the_text_is_written_over_time_and_the_reader_gets_it_whole():
	var d = _open()
	assert_eq(d._text_lbl.visible_characters, 0, "começa em branco")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, LINES[0].texto)
	await wait_seconds(0.4)
	assert_gt(d._text_lbl.visible_characters, 0, "vai escrevendo")
	assert_lt(d._text_lbl.visible_characters, LINES[0].texto.length(), "ainda não acabou")

func test_the_first_tap_completes_the_line_and_the_next_one_advances():
	var d = _open()
	_settle(d)
	d._try(d.advance)
	assert_false(d.escrevendo(), "o primeiro toque completa")
	assert_eq(d._index, 0)
	d._try(d.advance)
	assert_eq(d._index, 0, "a segunda batida do toque duplo não leva a fala")
	_settle(d)
	d._try(d.advance)
	assert_eq(d._index, 1)

func test_without_vision_effects_the_line_appears_at_once():
	CueSettings.vision_effects_enabled = false
	var d = _open()
	assert_false(d.escrevendo())

func test_pausing_stops_the_writing():
	var d = _open()
	d.paused = true
	await wait_seconds(0.3)
	assert_eq(d._text_lbl.visible_characters, 0)

func test_every_line_shows_the_face_of_who_speaks():
	var d = _open()
	assert_eq(d._rosto.quem, "Arthur")
	assert_eq(d._rosto.expressao, "bravo")
	assert_not_null(d._rosto.textura, "o Arthur já tem retrato")
	d.advance()
	assert_eq(d._rosto.quem, "Seu Alberto")
	assert_eq(d._rosto.expressao, "neutro")
	assert_null(d._rosto.textura, "sem arte ainda: rosto provisório com a inicial")

const RETRATO_DO_ARTHUR := "res://assets/sprites/pipeline/character/portrait_%s_98x98.png"
## Os retratos de conversa que já chegaram (lote10) e o rosto do HUD que cobre o que falta.
const DESENHADOS := ["bravo", "serio", "teimoso", "triste", "vendado"]
const AINDA_DO_HUD := { "neutro": "idle", "feliz": "happy", "assustado": "confused",
	"disfarcando": "idle", "orgulhoso": "idle" }

func test_arthur_wears_the_drawn_face_and_the_hud_one_covers_what_is_missing():
	for qual: String in DESENHADOS:
		assert_eq(Fala.retrato("Arthur", qual).resource_path, RETRATO_DO_ARTHUR % qual, qual)
	for qual: String in AINDA_DO_HUD:
		assert_eq(Fala.retrato("Arthur", qual).resource_path, RETRATO_DO_ARTHUR % AINDA_DO_HUD[qual], qual)
	var d = _open()
	assert_eq(d._rosto.textura.resource_path, RETRATO_DO_ARTHUR % "bravo", "a fala brava mostra o rosto bravo")

const RETRATO_DO_PIPELINE := "res://assets/sprites/pipeline/character/portrait_%s_98x98.png"
## Quem, além do Arthur, já tem rostos desenhados: nenhuma fala deles cai no provisório.
const COM_ROSTO := ["Helena", "Helena (7)", "Médica"]

func test_anyone_with_a_drawn_face_in_the_pipeline_wears_it():
	for caso in [["Helena", "rindo", "helena_rindo"], ["Helena (7)", "cansado", "helena_7_cansado"],
			["Médica", "triste", "medica_triste"], ["Helena", "neutro", "helena_calmo"],
			["Helena", "feliz", "helena_rindo"]]:
		var tex := Fala.retrato(caso[0], caso[1])
		assert_not_null(tex, "%s %s" % [caso[0], caso[1]])
		if tex != null:
			assert_eq(tex.resource_path, RETRATO_DO_PIPELINE % caso[2], "%s %s" % [caso[0], caso[1]])

func test_no_line_of_someone_with_faces_falls_back_to_the_placeholder():
	var sem := {}
	for fala: Dictionary in Fala.todas():
		if fala.quem in COM_ROSTO and Fala.retrato(fala.quem, fala.expressao) == null:
			sem["%s %s" % [fala.quem, fala.expressao]] = true
	assert_eq(sem.keys(), [], "falas sem rosto")

## Retrato que nenhuma fala pede não foi ligado a nada.
func test_every_drawn_face_is_asked_for_by_some_line_of_the_game():
	var pedidas := {}
	for fala: Dictionary in Fala.todas():
		if fala.quem == "Arthur":
			pedidas[fala.expressao] = true
	for qual: String in DESENHADOS:
		assert_true(pedidas.has(qual), "alguma fala do Arthur pede o rosto %s" % qual)

func test_a_voice_file_is_named_after_who_speaks_and_what_is_said():
	var path := Fala.caminho_da_voz({ "quem": "Seu Alberto", "texto": "Pão quentinho!" })
	assert_string_starts_with(path, "res://assets/voz/seu_alberto/")
	assert_string_ends_with(path, ".mp3")
	assert_ne(path, Fala.caminho_da_voz({ "quem": "Seu Alberto", "texto": "Pão frio!" }),
		"texto que muda pede gravação nova")

func test_without_recordings_nothing_plays_and_the_reader_speaks():
	var d = _open()
	assert_false(d._voz.playing)
	assert_string_starts_with(AccessibleAnnouncer._last_announced_text, "Arthur: ")

func test_the_export_lists_every_line_of_the_campaign_once():
	var falas: Array = Fala.todas()
	var files := {}
	for fala in falas:
		assert_has(fala, "arquivo")
		assert_has(fala, "quem")
		assert_has(fala, "texto")
		files[fala.arquivo] = true
	assert_eq(files.size(), falas.size(), "sem gravação repetida")
	assert_true(falas.any(func(f): return f.texto == "A cor não toca nada. Um, dois, três. Ouça!"))

func test_the_portrait_fits_the_phone_with_the_longest_line():
	var longest := "Eu fui chamada para tocar fora do país, pai. Não preciso da sua batuta. " \
			+ "E, se um dia o senhor quiser me ouvir de verdade, vai ter de aprender a esperar."
	var d = _open([{ "quem": "Seu Alberto", "texto": longest }])
	await wait_frames(2)
	var view := _screen.get_visible_rect()
	assert_true(view.encloses(d._panel.get_global_rect()), "painel fora da tela")
	assert_gte(d._rosto.size.x, 160.0, "rosto grande o bastante para a baixa visão")
	assert_true(view.encloses(d._rosto.get_global_rect()))
