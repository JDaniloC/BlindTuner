extends GutTest
## Os efeitos das cenas animadas (cor, fusão, chuva, anéis, silhuetas, notas no ar e sons), numa cena inventada.

const Cena := preload("res://scripts/Cena.gd")
const ARTE := "res://assets/sprites/pipeline/scene/mala_laudo_570x320.png"
const OUTRA := "res://assets/sprites/pipeline/scene/mala_vazia_570x320.png"
const POSTE := "res://assets/sprites/pipeline/furniture/poste_rua_27x94.png"

var _efeitos := true
var _narrador := false
var _screen: SubViewport

func before_each():
	_efeitos = CueSettings.vision_effects_enabled
	_narrador = AccessibleAnnouncer.tts_enabled
	CueSettings.vision_effects_enabled = true
	AccessibleAnnouncer.tts_enabled = false
	_screen = SubViewport.new()
	_screen.size = Vector2i(720, 1280)
	add_child_autofree(_screen)

func after_each():
	CueSettings.vision_effects_enabled = _efeitos
	AccessibleAnnouncer.tts_enabled = _narrador

func _q(extra := {}) -> Dictionary:
	var q := {"imagem": ARTE, "foco": Vector2(0.5, 0.5), "zoom": 1.0, "dura": 3.0, "legenda": "a", "notas": []}
	q.merge(extra, true)
	return q

func _cena(quadros: Array) -> Cena:
	var cena := Cena.new()
	cena.montar({"quadros": quadros})
	_screen.add_child(cena)
	cena.set_process(false)
	return cena

func _passar(cena: Cena) -> void:
	cena.avancar(20.0)
	cena.continuar()

func _no_shader(cena: Cena, nome: String):
	return (cena._arte.material as ShaderMaterial).get_shader_parameter(nome)

func _antes(cena: Cena, nome: String):
	return (cena._arte_antes.material as ShaderMaterial).get_shader_parameter(nome)

# --------------------------------------------------------------------------
# Cor
# --------------------------------------------------------------------------

func test_a_picture_keeps_its_colors_by_default():
	var cena := _cena([_q()])
	cena.avancar(1.0)
	assert_eq([cena.estado().cor_dentro, cena.estado().cor_fora], [1.0, 1.0])
	assert_eq(_no_shader(cena, "cor_fora"), 1.0)

func test_a_picture_can_start_without_color_and_gain_it():
	var cena := _cena([_q({"de": {"cor_dentro": 0.0, "cor_fora": 0.0}})])
	cena.avancar(0.01)
	assert_lt(cena.estado().cor_dentro, 0.05)
	cena.avancar(2.0)
	assert_eq(cena.estado().cor_dentro, 1.0)

func test_color_can_stay_only_around_the_focus():
	var cena := _cena([_q({"cor": {"dentro": 1.0, "fora": 0.0}})])
	cena.avancar(20.0)
	assert_eq([cena.estado().cor_dentro, cena.estado().cor_fora], [1.0, 0.0])
	assert_eq(_no_shader(cena, "cor_fora"), 0.0)

func test_the_same_picture_keeps_the_color_it_had():
	var cena := _cena([_q({"cor": {"dentro": 0.0, "fora": 0.0}}), _q()])
	_passar(cena)
	assert_lt(cena.estado().cor_dentro, 0.05, "a cor volta aos poucos, não de um golpe")
	cena.avancar(2.0)
	assert_eq(cena.estado().cor_dentro, 1.0)

func test_without_effects_the_color_changes_at_once():
	CueSettings.vision_effects_enabled = false
	var cena := _cena([_q({"de": {"cor_dentro": 0.0}, "cor": {"dentro": 0.5, "fora": 0.5}})])
	cena.avancar(0.01)
	assert_eq(cena.estado().cor_dentro, 0.5)

func test_the_same_picture_can_still_say_where_it_starts():
	var cena := _cena([_q(), _q({"de": {"cor_dentro": 0.0}})])
	_passar(cena)
	assert_lt(cena.estado().cor_dentro, 0.05)

func test_a_black_screen_goes_on_from_where_it_was():
	var cena := _cena([_q({"imagem": "", "zoom": 1.2}), _q({"imagem": "", "zoom": 1.2})])
	_passar(cena)
	assert_almost_eq(cena.estado().zoom, 1.2, 0.001)

# --------------------------------------------------------------------------
# Fusão entre ilustrações
# --------------------------------------------------------------------------

func test_a_picture_can_melt_into_the_next():
	var cena := _cena([_q(), _q({"imagem": OUTRA, "funde": 1.0})])
	_passar(cena)
	assert_eq(cena.estado().mistura, 0.0)
	cena.avancar(0.5)
	assert_almost_eq(cena.estado().mistura, 0.5, 0.01)
	assert_true(cena._arte_antes.visible)
	assert_eq(_antes(cena, "arte").resource_path, ARTE)
	assert_eq(_no_shader(cena, "arte").resource_path, OUTRA)
	assert_almost_eq(cena._arte.self_modulate.a, 0.5, 0.01, "a nova aparece por cima da anterior")
	cena.avancar(2.0)
	assert_eq(cena.estado().mistura, 1.0)
	assert_eq(cena._arte.self_modulate.a, 1.0)
	assert_false(cena._arte_antes.visible)

func test_the_picture_left_behind_keeps_its_framing_and_light():
	var luz := {"dentro": 0.3, "fora": 0.6, "forca": 0.7, "altura": 1.0}
	var cena := _cena([_q({"zoom": 1.2, "luz": luz, "cor": {"dentro": 0.0, "fora": 0.0}}),
		_q({"imagem": OUTRA, "funde": 1.0, "foco": Vector2(0.2, 0.5)})])
	cena.avancar(20.0)
	var no_fim: float = _no_shader(cena, "arte_origem").x
	cena.continuar()
	cena.avancar(0.1)
	assert_true(cena._arte_antes.visible)
	if not cena._arte_antes.visible:
		return
	assert_almost_eq(_antes(cena, "zoom"), 1.2, 0.001)
	assert_almost_eq(_antes(cena, "forca"), 0.7, 0.001)
	assert_eq(_antes(cena, "cor_fora"), 0.0)
	assert_eq(_antes(cena, "arte_origem").x, no_fim)

func test_without_effects_nothing_melts():
	CueSettings.vision_effects_enabled = false
	var cena := _cena([_q(), _q({"imagem": OUTRA, "funde": 1.0})])
	_passar(cena)
	assert_eq(cena.estado().mistura, 1.0)

# --------------------------------------------------------------------------
# Chuva
# --------------------------------------------------------------------------

func test_rain_falls_only_where_it_is_asked():
	var cena := _cena([_q(), _q({"chuva": true})])
	cena.avancar(1.0)
	assert_eq(cena.gotas(), [])
	_passar(cena)
	cena.avancar(1.0)
	var antes: Array = cena.gotas()
	assert_gt(antes.size(), 20)
	cena.avancar(0.1)
	assert_ne(cena.gotas(), antes, "as gotas caem")
	cena.avancar(20.0)
	var no_fim: Array = cena.gotas()
	cena.avancar(0.1)
	assert_ne(cena.gotas(), no_fim, "e seguem caindo enquanto a cena espera o toque")

func test_without_effects_the_rain_stands_still():
	CueSettings.vision_effects_enabled = false
	var cena := _cena([_q({"chuva": true})])
	cena.avancar(0.5)
	var antes: Array = cena.gotas()
	assert_gt(antes.size(), 20, "a chuva se vê")
	cena.avancar(0.5)
	assert_eq(cena.gotas(), antes)

# --------------------------------------------------------------------------
# Anéis de som e silhuetas
# --------------------------------------------------------------------------

func test_a_ring_opens_at_its_time_grows_and_leaves():
	var cena := _cena([_q({"dura": 5.0, "aneis": [{"em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4", "some": 2.0}]})])
	cena.avancar(0.2)
	assert_eq(cena.aneis(), [])
	cena.avancar(0.4)
	assert_eq(cena.aneis().size(), 1)
	if cena.aneis().size() != 1:
		return
	var primeiro: Dictionary = cena.aneis()[0]
	assert_eq(primeiro.cor, NoteMapping.color_for("C4"))
	assert_eq(primeiro.cor.a, 1.0, "a cor da nota, não o transparente de nota desconhecida")
	assert_eq(primeiro.em, cena.ponto_na_tela(Vector2(0.5, 0.5)))
	cena.avancar(0.3)
	assert_gt(cena.aneis()[0].raio, primeiro.raio)
	cena.avancar(3.0)
	assert_eq(cena.aneis(), [])

func test_a_silhouette_appears_in_the_dark():
	var figura := {"textura": POSTE, "em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4"}
	var cena := _cena([_q({"imagem": "", "figuras": [figura]})])
	var preto: Image = (_no_shader(cena, "arte") as Texture2D).get_image()
	assert_eq(preto.get_size(), Vector2i(570, 320))
	assert_eq(preto.get_pixel(285, 160), Color(0, 0, 0, 1))
	cena.avancar(0.2)
	assert_eq(cena.figuras(), [])
	cena.avancar(1.5)
	assert_eq(cena.figuras().size(), 1)
	if cena.figuras().size() == 1:
		assert_eq(cena.figuras()[0].alfa, 1.0)
		assert_eq(cena.figuras()[0].textura.get_size(), (load(POSTE) as Texture2D).get_size())

func test_the_silhouette_is_drawn_in_the_color_of_the_note():
	var figura := {"textura": POSTE, "em": Vector2(0.5, 0.5), "t": 0.0, "cor": "C4"}
	var cena := _cena([_q({"imagem": "", "figuras": [figura]})])
	cena.avancar(1.0)
	var desenho: Image = cena.figuras()[0].textura.get_image()
	var origem := (load(POSTE) as Texture2D).get_image()
	if origem.is_compressed():
		origem.decompress()
	var cor := NoteMapping.color_for("C4")
	var contorno := 0
	var miolo := 0
	var linhas_de_dentro := 0
	var errados := 0
	for y in range(desenho.get_height()):
		for x in range(desenho.get_width()):
			var p := desenho.get_pixel(x, y)
			if origem.get_pixel(x, y).a < 0.5:
				errados += 1 if p.a > 0.0 else 0
				continue
			if absf(p.r - cor.r) > 0.01 or absf(p.g - cor.g) > 0.01:
				errados += 1
			if p.a < 0.5:
				miolo += 1
				continue
			contorno += 1
			if x > 0 and y > 0 and x < desenho.get_width() - 1 and y < desenho.get_height() - 1 \
					and [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].all(
						func(v): return origem.get_pixel(x + v.x, y + v.y).a >= 0.5):
				linhas_de_dentro += 1
	assert_eq(errados, 0, "nada fora do sprite, e tudo na cor da nota")
	assert_gt(contorno, 0)
	assert_gt(miolo, 0)
	assert_gt(linhas_de_dentro, 0, "as linhas de dentro do desenho")

func test_without_effects_rings_silhouettes_and_notes_are_still():
	CueSettings.vision_effects_enabled = false
	var cena := _cena([_q({"aneis": [{"em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4", "some": 2.0}],
		"figuras": [{"textura": POSTE, "em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4"}],
		"sai_de": Vector2(0.5, 0.5), "notas": [["C4", 4, 0.0, 0.5]]})])
	cena.avancar(0.5)
	assert_eq(cena.notas_no_ar(), [])
	assert_eq([cena.aneis().size(), cena.figuras().size()], [1, 1])
	if cena.aneis().size() != 1 or cena.figuras().size() != 1:
		return
	assert_eq(cena.figuras()[0].alfa, 1.0)
	var raio: float = cena.aneis()[0].raio
	cena.avancar(0.4)
	assert_eq(cena.aneis()[0].raio, raio)
	cena.avancar(2.0)
	assert_eq(cena.aneis(), [])

func test_every_ring_that_leaves_has_time_to_leave():
	for id: String in Cena.CENAS:
		for q: Dictionary in Cena.CENAS[id]["quadros"]:
			for a: Dictionary in q.get("aneis", []):
				if a.has("some"):
					assert_lte(a["some"] + Cena.ANEL_SOME_SEG, q["dura"] + 0.001, "%s: %s" % [id, q["legenda"]])

func test_with_the_narrator_sounds_rings_and_silhouettes_wait_for_the_voice():
	AccessibleAnnouncer.tts_enabled = true
	var cena := _cena([_q({"legenda": "uma frase que o narrador lê antes de tudo", "sons": [["toim", 0.5]],
		"aneis": [{"em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4", "some": 2.0}],
		"figuras": [{"textura": POSTE, "em": Vector2(0.5, 0.5), "t": 0.5, "cor": "C4"}]})])
	var espera: float = cena._dados["quadros"][0]["fim_da_fala"]
	assert_gt(espera, 1.0)
	cena.avancar(espera + 0.2)
	assert_eq([cena._soltos.size(), cena.aneis().size(), cena.figuras().size()], [0, 0, 0])
	cena.avancar(0.5)
	assert_eq([cena._soltos.size(), cena.aneis().size(), cena.figuras().size()], [1, 1, 1])
	assert_almost_eq(cena._dados["quadros"][0]["aneis"][0]["some"], 2.0 + espera, 0.001)

# --------------------------------------------------------------------------
# Notas que sobem de onde são cantadas
# --------------------------------------------------------------------------

func test_notes_rise_from_where_they_are_sung():
	var cena := _cena([_q({"sai_de": Vector2(0.3, 0.6), "notas": [["C4", 4, 0.0, 0.5]]})])
	cena.avancar(0.2)
	assert_eq(cena.notas_no_ar().size(), 1)
	if cena.notas_no_ar().size() != 1:
		return
	var no_comeco: float = cena.notas_no_ar()[0].em.y
	cena.avancar(0.8)
	assert_lt(cena.notas_no_ar()[0].em.y, no_comeco)
	cena.avancar(1.5)
	assert_eq(cena.notas_no_ar(), [])

func test_a_note_sung_near_the_end_does_not_stop_in_the_air():
	var cena := _cena([_q({"dura": 2.0, "sai_de": Vector2(0.5, 0.5), "notas": [["C4", 4, 1.5, 0.4]]})])
	cena.avancar(1.9)
	assert_eq(cena.notas_no_ar().size(), 1)
	cena.avancar(20.0)
	assert_eq(cena.notas_no_ar(), [])

# --------------------------------------------------------------------------
# Sons
# --------------------------------------------------------------------------

func test_a_sound_is_heard_at_its_time():
	var cena := _cena([_q({"sons": [["apito", 0.5]]})])
	cena.avancar(0.2)
	assert_eq(cena._soltos.size(), 0)
	cena.avancar(0.4)
	assert_eq(cena._soltos.size(), 1)
	if cena._soltos.size() == 1:
		assert_same(cena._soltos[0].stream, AudioManager._whistle_stream)

func test_the_map_scene_ends_with_the_clang_of_the_post():
	var cena := Cena.new()
	cena.setup("mapa")
	_screen.add_child(cena)
	cena.set_process(false)
	_passar(cena)
	_passar(cena)
	cena.avancar(0.4)
	assert_eq(cena._soltos.size(), 1)
	if cena._soltos.size() == 1:
		assert_same(cena._soltos[0].stream, AudioManager._clang_stream)

func test_pausing_holds_the_sound_and_skipping_cuts_it():
	var cena := _cena([_q({"sons": [["telefone", 0.0]]})])
	cena.avancar(1.0)
	assert_eq(cena._soltos.size(), 1)
	if cena._soltos.size() != 1:
		return
	var toque: AudioStreamPlayer = cena._soltos[0]
	cena.paused = true
	assert_true(toque.stream_paused)
	cena.paused = false
	cena.pular()
	assert_true(toque.is_queued_for_deletion())

func test_every_sound_a_scene_asks_for_exists():
	for id: String in Cena.CENAS:
		for q: Dictionary in Cena.CENAS[id]["quadros"]:
			for som: Array in q.get("sons", []):
				assert_true(Cena.SONS.has(som[0]), "%s: %s" % [id, som[0]])
	for nome: String in Cena.SONS:
		assert_true(AudioManager.has_method(Cena.SONS[nome]), nome)

func test_the_new_sounds_are_audible():
	for caso: Array in [["miado", AudioManager.play_meow_sfx], ["apito", AudioManager.play_whistle_sfx],
			["telefone", AudioManager.play_phone_sfx], ["toim", AudioManager.play_clang_sfx]]:
		var player: AudioStreamPlayer = caso[1].call()
		var stream: AudioStreamWAV = player.stream
		var pcm := stream.data
		var pico := 0
		for i in pcm.size() / 2:
			pico = maxi(pico, absi(pcm.decode_s16(i * 2)))
		assert_between(pico, 6000, 32767, caso[0])
		assert_between(pcm.size() / 2.0 / stream.mix_rate, 0.2, 2.5, caso[0])
		player.stop()
		player.queue_free()
