extends GutTest
## A cena pode sugerir um controle. Se o jogador usa outro, um aviso curto vem antes da melodia,
## segura o jogo até a resposta, e a troca vale só naquela cena.

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Modos := preload("res://scripts/InputModeSettings.gd")

const TEST_SAVE_PATH := "user://test_aviso_de_controle.json"
const RODA := Modos.Mode.JOYSTICK
const PIANO := Modos.Mode.PIANO
const BRACO := Modos.Mode.PITCH_SCROLL
## As aulas da infância, a fita de Helena aos sete anos, a volta ao piano e as aulas da aluna.
const NO_PIANO := ["T00-005", "T00-010", "T00-020", "T00-030", "T05-110", "T06-010",
	"T11-020", "T11-025", "T11-030", "T12-025", "T12-030"]
const NO_BRACO := ["T02-060", "T06-020", "T06-030", "T07-020", "T09-030", "T09-050", "T09-060",
	"T10-030"]
const FRASE := "Para mais imersão, esta cena pode ser jogada no Piano."

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	InputModeSettings.set_mode(RODA)
	InputModeSettings.recusados.clear()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(RODA)
	InputModeSettings.recusados.clear()
	AudioManager.set_instrument("piano")

func _id(fase: String) -> String:
	for cena: Dictionary in NovaHistoria.CENAS:
		if cena["fase"] == fase:
			return cena["id"]
	return ""

func _abrir(fase: String, tela: Node = self) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(_id(fase))
	var p = PlaygroundScene.instantiate()
	if tela == self:
		add_child_autofree(p)
	else:
		tela.add_child(p)
	return p

## Do bilhete (e das falas) até onde a melodia começaria.
func _ouvir(p: Node) -> void:
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		p._story_intro_modal.dialogue.skip()

## A cena aberta no aviso, já fora da guarda contra o toque repetido. Os quadros antes da
## espera deixam passar o peso de montar a sala, que senão contaria como tempo esperado.
func _no_aviso(fase: String) -> Node:
	var p = _abrir(fase)
	_ouvir(p)
	await wait_frames(2)
	await wait_seconds(0.6)
	return p

func _fase_da_melodia(p: Node) -> int:
	return p._conductor.phase

func _aperta(p: Node, acao: String) -> void:
	for apertada in [true, false]:
		var evento := InputEventAction.new()
		evento.action = acao
		evento.pressed = apertada
		p.get_viewport().push_input(evento)

# --- Quem sugere o quê ---------------------------------------------------------------------------

func test_the_lessons_suggest_the_piano_and_the_cello_scenes_the_neck():
	for cena: Dictionary in NovaHistoria.CENAS:
		var esperado := -1
		if cena["fase"] in NO_PIANO:
			esperado = PIANO
		elif cena["fase"] in NO_BRACO:
			esperado = BRACO
		assert_eq(LevelCatalog.by_id(cena["id"]).suggested_input_mode, esperado, cena["fase"])

# --- O aviso --------------------------------------------------------------------------------------

func test_the_warning_comes_before_the_melody_and_holds_the_game():
	var telefone := SubViewport.new()
	telefone.size = Vector2i(720, 1280)
	add_child_autofree(telefone)
	var p = _abrir("T00-005", telefone)
	_ouvir(p)
	var aviso = p._aviso_de_controle
	assert_not_null(aviso)
	assert_eq(aviso.usar_btn.text, "Usar o Piano")
	assert_eq(aviso.manter_btn.text, "Continuar com a Roda")
	# O nome do controle não cai sozinho na linha de baixo: "no" e "Piano" não se separam.
	var textos: Array = aviso.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_has(textos, FRASE.replace("no Piano", "no\u00a0Piano"))
	await wait_seconds(1.5)
	assert_string_contains(AccessibleAnnouncer._last_announced_text, FRASE)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE, "a melodia espera a resposta")
	_so_o_controle(p, RODA)
	for botao: Button in [aviso.usar_btn, aviso.manter_btn]:
		assert_gte(botao.size.y, 120.0, botao.text)
		assert_gte(botao.size.x, 600.0, botao.text)
		assert_true(Rect2(0, 0, 720, 1280).encloses(botao.get_global_rect()), botao.text)

func _so_o_controle(p: Node, modo: int) -> void:
	assert_eq(InputModeSettings.mode, modo)
	assert_eq(p._joystick.visible, modo == RODA)
	assert_eq(p._piano_input.visible, modo == PIANO)
	assert_eq(p._pitch_scroll_input.visible, modo == BRACO)

func test_using_the_suggested_control_is_only_for_this_scene():
	var p = await _no_aviso("T00-005")
	p._aviso_de_controle.usar_btn.pressed.emit()
	assert_null(p._aviso_de_controle)
	_so_o_controle(p, PIANO)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW, "agora a melodia toca")
	assert_eq(InputModeSettings.preferido(), RODA, "a escolha do jogador não muda")
	p.free()
	assert_eq(InputModeSettings.mode, RODA)
	_so_o_controle(_abrir("T02-070"), RODA)

func test_the_neck_is_offered_in_the_cello_scenes():
	var p = await _no_aviso("T02-060")
	assert_eq(p._aviso_de_controle.usar_btn.text, "Usar o Braço")
	p._aviso_de_controle.usar_btn.pressed.emit()
	_so_o_controle(p, BRACO)

func test_who_refuses_is_not_asked_again_about_the_same_control_in_the_session():
	var p = await _no_aviso("T00-005")
	p._aviso_de_controle.manter_btn.pressed.emit()
	_so_o_controle(p, RODA)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	p.free()
	p = _abrir("T05-110")  # T00-020 virou aula, sem melodia para começar
	_ouvir(p)
	assert_null(p._aviso_de_controle, "o Piano já foi recusado")
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	p.free()
	p = _abrir("T02-060")
	_ouvir(p)
	assert_not_null(p._aviso_de_controle, "o Braço ainda não foi perguntado")

func test_who_already_uses_the_control_is_not_warned():
	InputModeSettings.escolher(PIANO)
	var p = _abrir("T00-005")
	_ouvir(p)
	assert_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)

func test_the_warning_names_the_control_the_player_uses():
	InputModeSettings.escolher(BRACO)
	var p = await _no_aviso("T00-005")
	assert_eq(p._aviso_de_controle.manter_btn.text, "Continuar com o Braço")

# --- Teclado e Voltar ----------------------------------------------------------------------------

func test_the_keyboard_walks_the_two_answers_and_enter_answers():
	var p = await _no_aviso("T00-005")
	var aviso = p._aviso_de_controle
	assert_true(aviso.usar_btn.has_focus())
	_aperta(p, "ui_down")
	assert_true(aviso.manter_btn.has_focus())
	assert_eq(AccessibleAnnouncer._last_announced_text, "Continuar com a Roda. Botão 2 de 2.")
	_aperta(p, "ui_down")
	assert_true(aviso.usar_btn.has_focus(), "o foco não sai do aviso")
	_aperta(p, "ui_down")
	_aperta(p, "ui_accept")
	assert_null(p._aviso_de_controle)
	_so_o_controle(p, RODA)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)

## Cena sem falas: o bilhete ainda está sumindo quando o aviso abre, e o teclado já é do aviso.
func test_the_keyboard_belongs_to_the_warning_while_the_card_is_still_fading():
	LevelManager.is_sandbox = false
	var sem_falas = LevelCatalog.by_id(_id("T00-010")).duplicate(true)
	sem_falas.dialogue_before = []
	LevelManager.current_level = sem_falas
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._story_intro_modal._on_start_pressed()
	await wait_frames(3)
	_aperta(p, "ui_down")
	assert_true(p._aviso_de_controle.manter_btn.has_focus())

## O Enter que começou a cena, repetido sem querer, não responde o aviso.
func test_a_double_enter_does_not_answer_the_warning():
	var p = _abrir("T00-005")
	_ouvir(p)
	await wait_frames(3)
	_aperta(p, "ui_accept")
	assert_not_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)

## O gesto do Android, o Esc e o B, como a tela os recebe.
func _voltar(p: Node, gesto: String) -> void:
	match gesto:
		"voltar":
			SceneManager._go_back()
		"esc":
			var tecla := InputEventKey.new()
			tecla.keycode = KEY_ESCAPE
			tecla.physical_keycode = KEY_ESCAPE
			tecla.pressed = true
			p.get_viewport().push_input(tecla)
		"b":
			var botao := InputEventJoypadButton.new()
			botao.button_index = JOY_BUTTON_B
			botao.pressed = true
			p.get_viewport().push_input(botao)

## Como no bilhete: volta à tela de onde a cena foi aberta, sem começar a melodia nem contar
## recusa. Recusar é só no botão.
func test_going_back_leaves_the_scene_like_on_the_card_and_refuses_nothing():
	var origem_antes: String = SceneManager.level_origin
	watch_signals(SceneManager)
	var vezes := 0
	for gesto in ["voltar", "esc", "b"]:
		SceneManager.level_origin = SceneManager.MAIN_MENU_SCENE
		var p = await _no_aviso("T00-005")
		_voltar(p, gesto)
		vezes += 1
		assert_signal_emit_count(SceneManager, "transition_started", vezes, gesto)
		var pedido: Variant = get_signal_parameters(SceneManager, "transition_started")
		assert_eq(pedido[0] if pedido != null else null, SceneManager.MAIN_MENU_SCENE, gesto)
		assert_eq(InputModeSettings.recusados, [] as Array[int], gesto + ": não é recusa")
		assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE, gesto + ": a melodia não começa")
		assert_true(p._pause_modal == null, gesto)
		_so_o_controle(p, RODA)
		# Enquanto a tela troca, o aviso que sobrou não responde mais.
		if p._aviso_de_controle != null:
			p._aviso_de_controle.manter_btn.pressed.emit()
		assert_eq(InputModeSettings.recusados, [] as Array[int], gesto)
		assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE, gesto)
		if SceneManager._is_transitioning:
			await wait_for_signal(SceneManager.transition_finished, 3.0)
			get_tree().unload_current_scene()
		p.free()
		# Aberta de novo, a cena pergunta outra vez.
		p = _abrir("T00-005")
		_ouvir(p)
		assert_not_null(p._aviso_de_controle, gesto + ": pergunta de novo")
		p.free()
		await wait_frames(2)
	SceneManager.level_origin = origem_antes

# --- O Braço nas cenas de violoncelo --------------------------------------------------------------

## O dedo encosta na altura da nota e levanta.
func _no_braco(p: Node, nota: String) -> void:
	var braco = p._pitch_scroll_input
	var altura: float = braco._y_for_frequency(float(NoteMapping.NOTES[nota]["freq"]))
	for apertado in [true, false]:
		var evento := InputEventMouseButton.new()
		evento.button_index = MOUSE_BUTTON_LEFT
		evento.pressed = apertado
		evento.position = Vector2(braco.size.x / 2.0, altura)
		braco._gui_input(evento)

## As notas cuja marca no braço pinta alguma cor agora.
func _marcas_coloridas(p: Node) -> Array:
	var notas: Array = NoteMapping.NOTES.keys()
	var tapes: Array = p._pitch_scroll_input._tapes()
	var coloridas: Array = []
	for i in tapes.size():
		if tapes[i]["layers"].any(func(l): return l["color"].s >= 0.15):
			coloridas.append(notas[i])
	return coloridas

## Sem os adesivos, o braço marca as posições (como o teclado do piano) e a cor só aparece na
## nota que o jogador está tocando. O chamado do jogo não acende nada: seria a resposta.
func test_in_the_cello_scenes_the_neck_marks_the_positions_and_colours_only_what_sounds():
	for fase in NO_BRACO:
		InputModeSettings.recusados.clear()
		InputModeSettings.set_mode(RODA)
		var p = _abrir(fase)
		_ouvir(p)
		p._aviso_de_controle.usar_btn.pressed.emit()
		assert_eq(p._pitch_scroll_input._tapes().size(), 12, fase + ": uma marca por nota")
		var c = p._conductor
		while c.phase == c.Phase.PREVIEW:
			assert_eq(_marcas_coloridas(p), [], fase + ": a escuta não acende o braço")
			c._advance()
		assert_eq(c.phase, c.Phase.CALL, fase)
		assert_eq(_marcas_coloridas(p), [], fase + ": o chamado não acende o braço")
		var nota: String = c._preset.notes[0]
		_no_braco(p, nota)
		assert_eq(_marcas_coloridas(p), [nota], fase + ": a nota tocada soa na cor dela")
		c.replay_current_cue()
		assert_eq(_marcas_coloridas(p), [], fase + ": o chamado cortou a nota do jogador")
		p.free()

# --- Nada toca atrás do aviso --------------------------------------------------------------------

## A contagem do "Retomando" do bilhete não solta a melodia com o aviso aberto.
func test_the_resume_countdown_cannot_release_the_melody_behind_the_warning():
	var p = _abrir("T00-005")
	p._on_pause_requested()
	p._on_resume_from_pause()
	_ouvir(p)
	assert_not_null(p._aviso_de_controle)
	await wait_seconds(1.3)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)
	p._aviso_de_controle.manter_btn.pressed.emit()
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	assert_false(p._conductor._timer.paused)

func test_the_pause_over_the_warning_comes_back_to_the_warning():
	var p = await _no_aviso("T00-005")
	_aperta(p, "pause")
	assert_not_null(p._pause_modal)
	assert_not_null(p._aviso_de_controle)
	p._on_resume_from_pause()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, FRASE)
	await wait_seconds(1.2)
	assert_not_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)
	p._aviso_de_controle.manter_btn.pressed.emit()
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	assert_false(p._conductor._timer.paused)

func test_restarting_from_the_pause_does_not_start_behind_the_warning():
	var p = await _no_aviso("T00-005")
	p._on_pause_requested()
	p._on_restart_from_pause()
	await wait_frames(3)
	assert_not_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)

## Trocar pela Pausa para um controle que não é o sugerido: a pergunta continua, com o nome novo.
func test_another_control_chosen_in_the_pause_renames_the_keep_answer():
	var p = await _no_aviso("T00-005")
	p._on_pause_requested()
	InputModeSettings.escolher(BRACO)
	p._on_resume_from_pause()
	assert_eq(p._aviso_de_controle.manter_btn.text, "Continuar com o Braço")
	p._aviso_de_controle.manter_btn.pressed.emit()
	_so_o_controle(p, BRACO)

## Trocar para o controle sugerido pelos Ajustes da Pausa responde a pergunta: ela sai.
func test_choosing_the_suggested_control_in_the_pause_answers_the_warning():
	var p = await _no_aviso("T00-005")
	p._on_pause_requested()
	InputModeSettings.escolher(PIANO)
	p._on_resume_from_pause()
	assert_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	assert_false(p._conductor._timer.paused)
	assert_false(PIANO in InputModeSettings.recusados)
