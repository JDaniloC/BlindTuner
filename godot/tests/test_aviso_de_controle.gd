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
	var p = _abrir("T00-010", telefone)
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
	var p = await _no_aviso("T00-010")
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
	var p = await _no_aviso("T00-010")
	p._aviso_de_controle.manter_btn.pressed.emit()
	_so_o_controle(p, RODA)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	p.free()
	p = _abrir("T00-020")
	_ouvir(p)
	assert_null(p._aviso_de_controle, "o Piano já foi recusado")
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	p.free()
	p = _abrir("T02-060")
	_ouvir(p)
	assert_not_null(p._aviso_de_controle, "o Braço ainda não foi perguntado")

func test_who_already_uses_the_control_is_not_warned():
	InputModeSettings.escolher(PIANO)
	var p = _abrir("T00-010")
	_ouvir(p)
	assert_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)

func test_the_warning_names_the_control_the_player_uses():
	InputModeSettings.escolher(BRACO)
	var p = await _no_aviso("T00-010")
	assert_eq(p._aviso_de_controle.manter_btn.text, "Continuar com o Braço")

# --- Teclado e Voltar ----------------------------------------------------------------------------

func test_the_keyboard_walks_the_two_answers_and_enter_answers():
	var p = await _no_aviso("T00-010")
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
	var p = _abrir("T00-010")
	_ouvir(p)
	await wait_frames(3)
	_aperta(p, "ui_accept")
	assert_not_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)

func test_going_back_keeps_the_current_control():
	for gesto in ["voltar", "esc"]:
		InputModeSettings.recusados.clear()
		var p = await _no_aviso("T00-010")
		if gesto == "voltar":
			SceneManager._go_back()
		else:
			var tecla := InputEventKey.new()
			tecla.keycode = KEY_ESCAPE
			tecla.physical_keycode = KEY_ESCAPE
			tecla.pressed = true
			p.get_viewport().push_input(tecla)
		assert_null(p._aviso_de_controle, gesto)
		assert_true(p._pause_modal == null, gesto)
		_so_o_controle(p, RODA)
		assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW, gesto)
		p.free()

# --- Nada toca atrás do aviso --------------------------------------------------------------------

## A contagem do "Retomando" do bilhete não solta a melodia com o aviso aberto.
func test_the_resume_countdown_cannot_release_the_melody_behind_the_warning():
	var p = _abrir("T00-010")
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
	var p = await _no_aviso("T00-010")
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
	var p = await _no_aviso("T00-010")
	p._on_pause_requested()
	p._on_restart_from_pause()
	await wait_frames(3)
	assert_not_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.IDLE)

## Trocar pela Pausa para um controle que não é o sugerido: a pergunta continua, com o nome novo.
func test_another_control_chosen_in_the_pause_renames_the_keep_answer():
	var p = await _no_aviso("T00-010")
	p._on_pause_requested()
	InputModeSettings.escolher(BRACO)
	p._on_resume_from_pause()
	assert_eq(p._aviso_de_controle.manter_btn.text, "Continuar com o Braço")
	p._aviso_de_controle.manter_btn.pressed.emit()
	_so_o_controle(p, BRACO)

## Trocar para o controle sugerido pelos Ajustes da Pausa responde a pergunta: ela sai.
func test_choosing_the_suggested_control_in_the_pause_answers_the_warning():
	var p = await _no_aviso("T00-010")
	p._on_pause_requested()
	InputModeSettings.escolher(PIANO)
	p._on_resume_from_pause()
	assert_null(p._aviso_de_controle)
	assert_eq(_fase_da_melodia(p), p._conductor.Phase.PREVIEW)
	assert_false(p._conductor._timer.paused)
	assert_false(PIANO in InputModeSettings.recusados)
