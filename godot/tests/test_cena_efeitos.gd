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

# --------------------------------------------------------------------------
# Fusão entre ilustrações
# --------------------------------------------------------------------------

func test_a_picture_can_melt_into_the_next():
	var cena := _cena([_q(), _q({"imagem": OUTRA, "funde": 1.0})])
	_passar(cena)
	assert_eq(cena.estado().mistura, 0.0)
	cena.avancar(0.5)
	assert_almost_eq(cena.estado().mistura, 0.5, 0.01)
	assert_eq(_no_shader(cena, "arte_antes").resource_path, ARTE)
	assert_eq(_no_shader(cena, "arte").resource_path, OUTRA)
	cena.avancar(2.0)
	assert_eq(cena.estado().mistura, 1.0)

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
