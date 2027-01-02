extends GutTest
## Toda cena da história termina com qualquer um dos três controles: cada nota entra pelo
## próprio controle (o dedo na roda, o botão de ação, a tecla, o dedo no braço), a cena começa
## no controle escolhido e Arthur chega ao objetivo.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Modos := preload("res://scripts/InputModeSettings.gd")

const TEST_SAVE_PATH := "user://test_historia_nos_tres_controles.json"

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(Modos.Mode.JOYSTICK)
	InputModeSettings.recusados.clear()
	AudioManager.set_instrument("piano")

func _cenas() -> Array:
	return LevelCatalog.ALL.filter(func(l): return l.chapter <= 4)

# --- Os três caminhos de entrada -----------------------------------------------------------------

func _toque(control: Control, onde: Vector2) -> void:
	for apertado in [true, false]:
		var evento := InputEventMouseButton.new()
		evento.button_index = MOUSE_BUTTON_LEFT
		evento.pressed = apertado
		evento.position = onde
		control._gui_input(evento)

## Nas oito direções, o dedo sai do centro da roda; nas quatro ações, o botão.
func _na_roda(p: Node, nota: String) -> void:
	if NoteMapping.is_movement_note(nota):
		var roda = p._joystick
		assert_true(roda.is_visible_in_tree())
		for graus in range(0, 360, 45):
			var rumo: Vector2 = Vector2.UP.rotated(deg_to_rad(graus)) * roda.RADIUS
			if roda.vector_to_note(rumo) == nota:
				_toque(roda, roda.size / 2.0 + rumo)
				return
		fail_test("a roda não tem a nota %s" % nota)
	else:
		var i: int = p._special_actions._button_notes.find(nota)
		var botao: Button = p._special_actions._buttons[i]
		assert_true(botao.is_visible_in_tree() and not botao.disabled, nota)
		botao.pressed.emit()

func _no_piano(p: Node, nota: String) -> void:
	var tecla: Button = p._piano_input._buttons[p._piano_input._button_notes.find(nota)]
	assert_true(tecla.is_visible_in_tree() and not tecla.disabled, nota)
	tecla.pressed.emit()

## O dedo encosta na altura da nota e levanta.
func _no_braco(p: Node, nota: String) -> void:
	var braco = p._pitch_scroll_input
	assert_true(braco.is_visible_in_tree())
	var altura: float = braco._y_for_frequency(float(NoteMapping.NOTES[nota]["freq"]))
	_toque(braco, Vector2(braco.size.x / 2.0, altura))

# --- A cena inteira ------------------------------------------------------------------------------

## A cena aberta como no jogo: bilhete, falas e, se houver, a pergunta sobre o controle e a cena animada.
func _abrir(lvl) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(lvl.id)
	var p = PlaygroundScene.instantiate()
	add_child(p)
	# As esperas da aula encurtadas: o que se confere aqui são os controles.
	p._aula.chamado_seg = 0.05
	p._aula.elogio_seg = 0.05
	p._aula.passo_seg = 0.05
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		p._story_intro_modal.dialogue.skip()
	if p._aviso_de_controle != null:
		p._aviso_de_controle.manter_btn.pressed.emit()
	assert_eq(p._cutscene != null, lvl.cutscene_before != "", "%s: a cena animada antes da música" % lvl.id)
	if p._cutscene != null:
		p._cutscene.avancar(1.0)  # passa da guarda contra o toque repetido
		p._cutscene.pular()
	return p

## Do começo da melodia ao objetivo, com o controle que estiver na tela.
func _joga(p: Node, lvl, modo: int) -> void:
	var onde := "%s no controle %s" % [lvl.id, Modos.NAMES[modo]]
	assert_eq(InputModeSettings.mode, modo, onde)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for i in lvl.notes.size():
		if c.phase != c.Phase.CALL:
			fail_test("%s: parou na nota %d" % [onde, i])
			return
		var nota: String = lvl.notes[i]
		match modo:
			Modos.Mode.JOYSTICK:
				_na_roda(p, nota)
			Modos.Mode.PIANO:
				_no_piano(p, nota)
			Modos.Mode.PITCH_SCROLL:
				# A altura do deslizar é a da nota pedida, mesmo antes de a pista dela tocar.
				assert_eq(p._pitch_scroll_input.sound_octave, lvl.octave_of(i), "%s: oitava da nota %d" % [onde, i])
				_no_braco(p, nota)
		if p._character.is_tripping():
			fail_test("%s: tropeçou na nota %d (%s)" % [onde, i, nota])
			return
	while c.phase == c.Phase.REPLAY:
		c._advance()
	assert_eq(c.phase, c.Phase.DONE, onde)
	assert_eq(p._character.grid_position, MapPresets.by_id(lvl.map_id).goal_grid, "%s: chega" % onde)

## A aula da infância não toca melodia: pede uma nota de cada vez, entre falas e cenas.
func _joga_a_aula(p: Node, lvl, modo: int) -> void:
	var onde := "%s no controle %s" % [lvl.id, Modos.NAMES[modo]]
	assert_eq(InputModeSettings.mode, modo, onde)
	for i in 60:
		if not p._aula.ativa:
			break
		var pedido: Dictionary = p._aula.pedido()
		if p._dialogue_modal != null:
			p._dialogue_modal.skip()
		elif p._cutscene != null:
			p._cutscene.avancar(1.0)
			p._cutscene.pular()
		elif pedido.is_empty() or p._aula.ouvindo:
			await wait_seconds(0.08)
		else:
			match modo:
				Modos.Mode.JOYSTICK:
					_na_roda(p, pedido.pede)
				Modos.Mode.PIANO:
					_no_piano(p, pedido.pede)
				Modos.Mode.PITCH_SCROLL:
					# O deslizar soa na oitava da resposta.
					assert_eq(p._pitch_scroll_input.sound_octave,
							int(pedido.get("resposta_oitava", pedido.get("oitava", 4))), "%s: %s" % [onde, pedido.pede])
					_no_braco(p, pedido.pede)
	assert_false(p._aula.ativa, "%s: a aula não acabou" % onde)
	assert_eq(p._character.grid_position, MapPresets.by_id(lvl.map_id).goal_grid, "%s: chega" % onde)

## Uma sala por cena, jogada três vezes: troca-se o controle e recomeça-se, como o jogador faria.
func test_every_scene_of_the_story_ends_with_each_of_the_three_controls():
	var cenas := _cenas()
	assert_gte(cenas.size(), 96, "a campanha e a história nova")
	for lvl in cenas:
		SaveManager.set_preference("preferred_input_mode", Modos.Mode.JOYSTICK)
		InputModeSettings.set_mode(Modos.Mode.JOYSTICK)
		var p = _abrir(lvl)
		for modo in [Modos.Mode.JOYSTICK, Modos.Mode.PIANO, Modos.Mode.PITCH_SCROLL]:
			if modo != Modos.Mode.JOYSTICK:
				InputModeSettings.escolher(modo)
				p._on_restart_requested()
			if lvl.aula.is_empty():
				_joga(p, lvl, modo)
			else:
				await _joga_a_aula(p, lvl, modo)
		p.free()
