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

const RETRATO_GRANDE := "res://assets/sprites/pipeline/character/bust_%s_160x200.png"
## O nome do desenho quando a expressão da fala não tem um só seu.
const MESMO_DESENHO := { "arthur_neutro": "arthur_calmo", "helena_neutro": "helena_calmo",
	"helena_feliz": "helena_rindo" }

## O retrato grande que uma fala do Arthur ou da Helena tem de mostrar.
func _grande_de(quem: String, qual: String) -> String:
	var nome := "%s_%s" % [quem.to_lower(), qual]
	return RETRATO_GRANDE % MESMO_DESENHO.get(nome, nome)

## Os dois têm o conjunto inteiro: numa conversa deles não se misturam o retrato novo e o antigo.
func test_every_line_of_arthur_and_helena_shows_its_own_large_portrait():
	var sem := {}
	for fala: Dictionary in Fala.todas():
		if fala.quem in ["Arthur", "Helena"]:
			var tex := Fala.retrato(fala.quem, fala.expressao)
			if tex == null or tex.resource_path != _grande_de(fala.quem, fala.expressao):
				sem["%s %s" % [fala.quem, fala.expressao]] = true
	assert_eq(sem.keys(), [], "falas sem o retrato grande próprio")

func test_the_angry_line_shows_the_angry_face():
	var d = _open()
	assert_eq(d._rosto.textura.resource_path, _grande_de("Arthur", "bravo"))

const RETRATO_DO_PIPELINE := "res://assets/sprites/pipeline/character/portrait_%s_98x98.png"
## Quem, além do Arthur, já tem rostos desenhados: nenhuma fala deles cai no provisório.
const COM_ROSTO := ["Helena", "Helena (7)", "Médica"]

func test_anyone_with_a_drawn_face_in_the_pipeline_wears_it():
	for caso in [["Helena (7)", "cansado", "helena_7_cansado"], ["Médica", "triste", "medica_triste"]]:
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
func test_every_large_portrait_is_asked_for_by_some_line_of_the_game():
	var pedidos := {}
	for fala: Dictionary in Fala.todas():
		if fala.quem in ["Arthur", "Helena"]:
			pedidos[_grande_de(fala.quem, fala.expressao).get_file()] = true
	var orfaos: Array = []
	for arquivo in DirAccess.get_files_at(RETRATO_GRANDE.get_base_dir()):
		if arquivo.begins_with("bust_") and arquivo.ends_with(".png") and not pedidos.has(arquivo):
			orfaos.append(arquivo)
	assert_eq(orfaos, [], "retratos que ninguém pede")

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

## O palco: o Arthur à esquerda, a outra pessoa à direita, e quem fala em evidência.
const DUPLA := [
	{ "quem": "Helena", "texto": "Pai? Como você chegou até aqui sozinho?", "expressao": "surpreso" },
	{ "quem": "Arthur", "texto": "Aprendi a escutar.", "expressao": "bravo" },
	{ "quem": "Helena", "texto": "E você?", "expressao": "preocupado" },
]

func _nomes(d) -> Array:
	return d._palco.bustos().map(func(busto): return busto.quem)

func test_both_people_are_on_stage_from_the_first_line_with_arthur_on_the_left():
	var d = _open(DUPLA)
	await wait_frames(2)
	assert_eq(_nomes(d), ["Arthur", "Helena"])
	assert_lt(d._palco.busto_de("Arthur").get_global_rect().get_center().x,
		d._palco.busto_de("Helena").get_global_rect().get_center().x)

func test_whoever_speaks_is_lit_and_in_front_and_the_other_is_dimmed():
	CueSettings.vision_effects_enabled = false  # sem transição: o estado vale na hora
	var d = _open(DUPLA)
	await wait_frames(2)
	var arthur = d._palco.busto_de("Arthur")
	var helena = d._palco.busto_de("Helena")
	assert_eq(helena.modulate, Color.WHITE)
	assert_lt(arthur.modulate.v, 0.6, "quem ouve fica escuro")
	assert_gt(helena.get_index(), arthur.get_index(), "quem fala fica à frente")
	assert_lt(helena.position.y + helena.size.y, arthur.position.y + arthur.size.y, "e um pouco mais alto")
	d.advance()
	assert_eq(arthur.modulate, Color.WHITE)
	assert_lt(helena.modulate.v, 0.6)
	assert_gt(arthur.get_index(), helena.get_index())
	assert_eq(d._rosto, arthur)

func test_the_change_of_speaker_fades_when_the_effects_are_on():
	var d = _open(DUPLA)
	await wait_frames(2)
	d.advance()
	var helena = d._palco.busto_de("Helena")
	assert_gt(helena.modulate.v, 0.6, "ainda escurecendo")
	await wait_seconds(0.4)
	assert_lt(helena.modulate.v, 0.6)

func test_the_listener_starts_neutral_and_then_keeps_the_face_of_their_last_line():
	var d = _open(DUPLA)
	assert_eq(d._palco.busto_de("Arthur").expressao, "neutro")
	assert_not_null(d._palco.busto_de("Arthur").textura)
	d.advance()
	assert_eq(d._palco.busto_de("Helena").expressao, "surpreso")

func test_someone_talking_alone_stands_in_the_middle():
	var d = _open([{ "quem": "Arthur", "texto": "Sozinho.", "expressao": "triste" }])
	await wait_frames(2)
	assert_eq(_nomes(d), ["Arthur"])
	assert_almost_eq(d._rosto.get_global_rect().get_center().x, 360.0, 1.0)

func test_a_third_voice_takes_the_place_of_the_other_one_never_of_arthur():
	var d = _open([
		{ "quem": "Dona Rosa", "texto": "Bom dia." },
		{ "quem": "Aluna", "texto": "Professor!" },
		{ "quem": "Arthur", "texto": "Bom dia às duas." },
	])
	assert_eq(_nomes(d), ["Arthur", "Dona Rosa"])
	d.advance()
	assert_eq(_nomes(d), ["Arthur", "Aluna"])
	d.advance()
	assert_eq(_nomes(d), ["Arthur", "Aluna"])

func test_the_name_sits_on_the_side_of_who_speaks():
	var d = _open(DUPLA)
	assert_eq(d._speaker_lbl.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT)
	d.advance()
	assert_eq(d._speaker_lbl.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT)

func test_the_faces_are_big_stay_on_screen_and_pass_behind_the_panel():
	var d = _open(DUPLA)
	await wait_frames(2)
	assert_lt(d._palco.get_index(), d._panel.get_index(), "o painel é desenhado por cima")
	var view := _screen.get_visible_rect()
	for busto in d._palco.bustos():
		var area: Rect2 = busto.get_global_rect()
		assert_gte(area.size.x, 240.0, "%s grande o bastante para a baixa visão" % busto.quem)
		assert_gte(area.position.y, 0.0, "%s: a cabeça não sai por cima" % busto.quem)
		# o rosto fica no miolo do retrato: os ombros podem sair pelas bordas, o rosto não
		assert_true(view.encloses(area.grow_individual(-area.size.x / 4.0, 0, -area.size.x / 4.0, -area.size.y / 2.0)),
			"%s: o rosto está na tela" % busto.quem)

func test_someone_with_faces_has_one_even_before_speaking():
	for caso in [["Médica", "triste", "medica_calmo"], ["Helena (7)", "cansado", "helena_7_cansado"]]:
		var d = _open([
			{ "quem": "Arthur", "texto": "Oi." },
			{ "quem": caso[0], "texto": "Oi.", "expressao": caso[1] },
		])
		var rosto = d._palco.busto_de(caso[0])
		assert_not_null(rosto.textura, caso[0])
		if rosto.textura != null:
			assert_eq(rosto.textura.resource_path, RETRATO_DO_PIPELINE % caso[2], caso[0])

## O retrato grande (160 x 200) tem vazio acima da cabeça: esse vazio pode sair do palco.
func test_a_large_portrait_is_sized_by_what_is_drawn_not_by_the_empty_top():
	var arte := Image.create_empty(160, 200, false, Image.FORMAT_RGBA8)
	arte.fill_rect(Rect2i(10, 18, 140, 182), Color.WHITE)
	var rosto = preload("res://scripts/Rosto.gd").new()
	add_child_autofree(rosto)
	rosto.textura = ImageTexture.create_from_image(arte)
	assert_eq(rosto.medida(480.0, 588.0), Vector2(480, 600), "três vezes: a figura tem 546 de altura")
	assert_eq(rosto.medida(400.0, 588.0), Vector2(400, 500), "o meio-termo: duas vezes e meia")
	assert_eq(rosto.medida(480.0, 500.0), Vector2(400, 500), "sem espaço, meio passo menor")

## O corte dos ombros fica escondido: o painel vai de borda a borda, até o pé da tela.
func test_the_panel_hides_where_the_portraits_end_from_edge_to_edge():
	var d = _open(DUPLA)
	await wait_frames(2)
	var painel: Rect2 = d._panel.get_global_rect()
	assert_eq([painel.position.x, painel.end.x], [0.0, 720.0], "sem margem nas laterais")
	assert_eq(painel.end.y, 1280.0, "até o pé da tela")
	for busto in d._palco.bustos():
		var fim: float = busto.get_global_rect().end.y
		assert_gt(fim, painel.position.y, "%s continua por trás do painel" % busto.quem)
		assert_lt(fim, painel.end.y, "%s não sai por baixo" % busto.quem)
	assert_false(d._palco.clip_contents, "nos cantos arredondados do painel o busto continua, sem vão")

## Os retratos olham para a esquerda (ou de frente): quem fica à esquerda é espelhado.
func test_the_two_face_each_other_whoever_is_speaking():
	var d = _open(DUPLA)
	for fala in DUPLA.size():
		assert_true(d._palco.busto_de("Arthur").espelhado, "o Arthur olha para a direita, para ela")
		assert_false(d._palco.busto_de("Helena").espelhado, "a Helena olha para a esquerda, para ele")
		d.advance()

## Onde a figura de um busto aparece na tela, sem a margem vazia do retrato.
func _na_tela(busto) -> Rect2:
	var figura: Rect2 = busto.figura()
	return Rect2(busto.global_position + figura.position, figura.size)

## Pedido da designer: separados, um vão entre os dois e ninguém cortado pela tela.
func test_the_two_stand_apart_and_whole_inside_the_screen():
	var d = _open(DUPLA)
	await wait_frames(2)
	var esquerda := _na_tela(d._palco.busto_de("Arthur"))
	var direita := _na_tela(d._palco.busto_de("Helena"))
	assert_gt(direita.position.x, esquerda.end.x, "há um vão entre os dois")
	assert_gte(esquerda.position.x, 0.0)
	assert_lte(direita.end.x, 720.0)

## O retrato grande no meio-termo, com a largura do desenho da Helena nos dois lados.
func test_the_large_portraits_stand_whole_and_just_apart():
	var d = _open(DUPLA)
	await wait_frames(2)
	var arte := Image.create_empty(160, 200, false, Image.FORMAT_RGBA8)
	arte.fill_rect(Rect2i(13, 18, 143, 182), Color.WHITE)
	for busto in d._palco.bustos():
		busto.textura = ImageTexture.create_from_image(arte)
	d._palco._arrumar()
	var esquerda = d._palco.busto_de("Arthur")
	var direita = d._palco.busto_de("Helena")
	assert_eq(esquerda.size, Vector2(400, 500), "duas vezes e meia")
	assert_gte(_na_tela(esquerda).position.x, 0.0, "o ombro de fora não é cortado")
	assert_lte(_na_tela(direita).end.x, 720.0, "nem o do outro lado")
	assert_gt(_na_tela(direita).position.x, _na_tela(esquerda).end.x, "há um vão entre os dois")
