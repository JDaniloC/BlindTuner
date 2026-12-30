extends GutTest
## Rede de segurança de layout dos controles de input NA CENA DE JOGO.
##
## Por que este arquivo existe: as tasks do Plano A cresceram o teclado do Piano
## (tecla branca de 160 pra 280px) e o braço do Scroll (BOARD_SIZE pra 110x400)
## sem que nenhuma delas listasse Playground.tscn entre seus arquivos. As caixas
## que hospedam esses controles na cena continuaram com o tamanho antigo e, como
## nenhum teste instanciava a cena de jogo, 7 dos 12 ícones de tecla e as duas
## cravelhas da direita passaram a ser desenhados fora da tela em silêncio.
##
## O truque: instanciar dentro de um SubViewport do tamanho de projeto
## (720x1280). A janela raiz em headless NÃO tem esse tamanho -- ela vem 1280x1280
## --, então medir contra o viewport do runner daria folga horizontal demais e
## deixaria passar exatamente o transbordo do braço do Scroll, que era 30px.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
## O tamanho de projeto e uma tela alta.
const SIZES := [Vector2i(720, 1280), Vector2i(720, 1600)]

var _screen: SubViewport
var _level_before = null
var _sandbox_before := true

func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _design_size() -> Vector2i:
	# Tipagem explícita: get_setting devolve Variant e ":=" não infere daí.
	var w: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var h: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	return Vector2i(w, h)

func _playground_at(size: Vector2i) -> Node:
	_screen = SubViewport.new()
	_screen.size = size
	add_child_autofree(_screen)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	return p

func _playground_at_design_size() -> Node:
	return _playground_at(_design_size())

## A cena da campanha como o jogador a recebe, sem a faixa de escolhas da Prática.
func _campaign_at(size: Vector2i, level_id: String) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(level_id)
	return _playground_at(size)

func _expected(size: Vector2i, timed := false) -> Dictionary:
	# Na campanha há a fileira da ajuda (Confianca.gd); na Prática Livre, não.
	return HudLayout.compute(Vector2(size), 0.0, 0.0, InputModeSettings.mode,
		timed, LevelManager.is_sandbox, not LevelManager.is_sandbox)

func _assert_on_screen(rect: Rect2, what: String) -> void:
	var screen := _screen.get_visible_rect()
	assert_true(screen.encloses(rect),
		"%s está fora da tela: %s não cabe em %s" % [what, rect, screen])

func test_piano_key_icons_are_fully_on_screen():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var piano: Control = p.get_node("UI/PianoInput")
	for i in range(piano._key_icons.size()):
		var icon: Control = piano._key_icons[i]
		_assert_on_screen(icon.get_global_rect(), "ícone da tecla %s" % piano._button_notes[i])

func test_piano_keys_are_fully_on_screen():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var piano: Control = p.get_node("UI/PianoInput")
	for i in range(piano._buttons.size()):
		_assert_on_screen(piano._buttons[i].get_global_rect(), "tecla %s" % piano._button_notes[i])

func test_pitch_scroll_board_is_fully_on_screen():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var scroll: Control = p.get_node("UI/PitchScrollInput")
	# O braço é desenhado em coordenadas locais de 0 até BOARD_SIZE, sem clip --
	# medir a caixa do nó não bastaria se ela fosse menor que o desenho.
	var board := Rect2(scroll.global_position, scroll.BOARD_SIZE)
	_assert_on_screen(board, "braço do PitchScrollInput")
	_assert_on_screen(scroll.get_global_rect(), "caixa do PitchScrollInput")

func test_pitch_scroll_touch_area_matches_the_drawn_board():
	# Regressão medida, e a mais silenciosa daqui: custom_minimum_size PERDE
	# para os offsets do .tscn quando o Control é filho do CanvasLayer. Com
	# BOARD_SIZE crescendo pra (150, 780) e os offsets do Playground.tscn
	# parados, o nó ficou com size=(110, 400) e minsize=(150, 780). O desenho
	# vaza -- isso o teste acima pega --, mas _gui_input só recebe evento dentro
	# do rect do nó, então os 380px de baixo do braço viram zona morta e o
	# jogador nunca alcança as notas graves. Nada mais acusa isso.
	var p = _playground_at_design_size()
	await wait_frames(2)
	var scroll: Control = p.get_node("UI/PitchScrollInput")
	assert_eq(scroll.size, scroll.BOARD_SIZE,
		"a área de toque do braço precisa cobrir o desenho inteiro")

func test_pitch_scroll_board_does_not_cover_the_note_panel():
	# O braço cresceu pra cima, e o NotePanel não fica onde o .tscn diz: o
	# Playground o reposiciona logo abaixo da barra do topo do HUD, cuja altura
	# muda com o que o HUD tiver. Medir a cena inteira é o único jeito honesto.
	var p = _playground_at_design_size()
	await wait_frames(2)
	var scroll := (p.get_node("UI/PitchScrollInput") as Control).get_global_rect()
	assert_false(scroll.intersects((p.get_node("UI/NotePanel") as Control).get_global_rect()),
		"o braço do Scroll cobre o NotePanel")

func test_joystick_and_special_actions_are_fully_on_screen():
	var p = _playground_at_design_size()
	await wait_frames(2)
	_assert_on_screen((p.get_node("UI/DirectionJoystick") as Control).get_global_rect(), "DirectionJoystick")
	_assert_on_screen((p.get_node("UI/SpecialActionPanel") as Control).get_global_rect(), "SpecialActionPanel")

func test_joystick_drawn_reach_is_fully_on_screen():
	# A caixa do nó não é o desenho: as fatias saem do centro e o thumb chega a
	# RADIUS+THUMB_RADIUS dele. Medir só get_global_rect() deixaria passar um
	# transbordo do desenho, que é como o joystick já vivia (108px de alcance
	# dentro de uma meia-caixa de 100px).
	var p = _playground_at_design_size()
	await wait_frames(2)
	var j: Control = p.get_node("UI/DirectionJoystick")
	var alcance: float = j.RADIUS + j.THUMB_RADIUS
	var centro := j.get_global_rect().get_center()
	_assert_on_screen(Rect2(centro - Vector2.ONE * alcance, Vector2.ONE * alcance * 2.0),
		"alcance desenhado do joystick")
	assert_true(j.get_global_rect().encloses(Rect2(centro - Vector2.ONE * alcance, Vector2.ONE * alcance * 2.0)),
		"a área de toque do joystick precisa cobrir o desenho inteiro")

## Regra do layout "ler em cima, tocar embaixo": a coluna da direita empilha as ações sobre
## o Ouvir. Substitui a antiga, de centrar ações e roda na mesma linha.
func test_actions_sit_in_the_right_column_above_the_listen_button():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var actions := (p.get_node("UI/SpecialActionPanel") as Control).get_global_rect()
	var listen: Rect2 = _expected(_design_size()).replay
	assert_eq(actions.end.x, listen.end.x, "as ações encostam na mesma margem do Ouvir")
	assert_lte(actions.end.y, listen.position.y, "as ações ficam acima do Ouvir")

func test_joystick_does_not_overlap_the_note_panel_or_the_actions():
	# O joystick cresceu na direção do painel de ações (mesma faixa de baixo) e
	# para cima, na direção do NotePanel.
	var p = _playground_at_design_size()
	await wait_frames(2)
	var j := (p.get_node("UI/DirectionJoystick") as Control).get_global_rect()
	assert_false(j.intersects((p.get_node("UI/NotePanel") as Control).get_global_rect()),
		"o joystick cobre o NotePanel")
	assert_false(j.intersects((p.get_node("UI/SpecialActionPanel") as Control).get_global_rect()),
		"o joystick cobre os botões de ação")

func test_character_portrait_is_fully_on_screen():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var portrait: Control = p.get_node("UI/CharacterPortrait")
	_assert_on_screen(portrait.get_global_rect(), "CharacterPortrait")

func test_character_portrait_does_not_overlap_note_panel():
	var p = _playground_at_design_size()
	await wait_frames(2)
	var portrait := (p.get_node("UI/CharacterPortrait") as Control).get_global_rect()
	var note_panel := (p.get_node("UI/NotePanel") as Control).get_global_rect()
	assert_false(portrait.intersects(note_panel), "o CharacterPortrait sobrepõe o NotePanel")

func test_joystick_is_on_the_left_and_actions_are_on_the_right():
	# Convenção canônica da indústria e ergonomia bimanual mobile:
	# D-Pad/Direcional no polegar esquerdo (X < 360), Ações no polegar direito (X > 360).
	var p = _playground_at_design_size()
	await wait_frames(2)
	var j_rect := (p.get_node("UI/DirectionJoystick") as Control).get_global_rect()
	var a_rect := (p.get_node("UI/SpecialActionPanel") as Control).get_global_rect()
	assert_lt(j_rect.get_center().x, 360.0, "o joystick deve ficar no quadrante esquerdo")
	assert_gt(a_rect.get_center().x, 360.0, "o painel de ações deve ficar no quadrante direito")


# --- O Playground escreve os retângulos do HudLayout ---------------------------

func _assert_controls_match(p: Node, layout: Dictionary, what: String) -> void:
	for pair in [["UI/DirectionJoystick", "wheel"], ["UI/SpecialActionPanel", "actions"],
			["UI/PianoInput", "piano"], ["UI/PitchScrollInput", "pitch"]]:
		var control: Control = p.get_node(pair[0])
		assert_eq(control.get_global_rect(), layout[pair[1]], "%s: %s" % [what, pair[0]])

func test_every_control_gets_the_exact_rect_of_the_layout():
	for size in SIZES:
		var p = _playground_at(size)
		await wait_frames(2)
		_assert_controls_match(p, _expected(size), str(size))

func test_resizing_the_screen_lays_it_out_again_without_gliding():
	var p = _playground_at(SIZES[0])
	await wait_frames(2)
	_screen.size = SIZES[1]
	# Sem esperar quadro: a câmera vai direto ao lugar novo.
	assert_eq(p._camera.position, p._camera_target())
	_assert_controls_match(p, _expected(SIZES[1]), "depois de crescer")
	assert_eq(p.board_rect(), _expected(SIZES[1]).board)

func test_arthur_is_on_the_board_in_every_input_mode():
	# Entre um teste e o outro o GUT segue dentro do passo de física, e a câmera nova que
	# caia no endereço de um nó recém-liberado é pulada pelo call_group: fica sem ser a
	# corrente, e a posição "na tela" sai igual à do mundo. Um quadro de processo sai disso.
	await get_tree().process_frame
	for size in SIZES:
		var p = _playground_at(size)
		p._camera.make_current()
		for mode in InputModeSettings.Mode.values():
			p._begin_preset("ch1_tempo_partitura", 0, mode, false)
			await wait_frames(2)
			var board: Rect2 = p.board_rect()
			assert_eq(board, _expected(size).board, "%s modo %d" % [size, mode])
			var at: Vector2 = p._character.get_global_transform_with_canvas().origin
			assert_true(board.has_point(at), "%s modo %d: Arthur em %s fora de %s" % [size, mode, at, board])
			if mode == InputModeSettings.Mode.PITCH_SCROLL:
				assert_lt(at.x, 538.0, "%s: Arthur atrás do braço" % size)

func test_the_board_makes_room_for_the_clock_only_in_timed_scenes():
	var p = _campaign_at(SIZES[0], "ch1_tempo_partitura")
	assert_eq(p.board_rect(), _expected(SIZES[0]).board, "sem relógio")
	p._begin_preset("ch3_saguao_embarque", 3)
	assert_eq(p.board_rect(), _expected(SIZES[0], true).board, "com relógio")
	p._begin_preset("ch1_tempo_partitura", 0)
	assert_eq(p.board_rect(), _expected(SIZES[0]).board, "de volta")

func test_the_act_three_clock_stays_clear_of_the_top():
	for size in SIZES:
		var p = _campaign_at(size, "ch3_saguao_embarque")
		# wait_frames conta quadros de física; o relógio só se atualiza no de processo.
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(p._clock_label.visible, "pré-condição: relógio na tela")
		var clock: Rect2 = p._clock_label.get_global_rect()
		var board: Rect2 = p.board_rect()
		assert_gte(clock.position.y, board.position.y, "%s: acima do tabuleiro" % size)
		assert_lt(clock.end.y, board.get_center().y, "%s: no alto dele" % size)
		assert_eq(clock.size.x, float(size.x), "%s: na largura toda" % size)
		assert_eq(clock.position.y, board.position.y, "%s: no alto do tabuleiro, sem remendo" % size)
		for other: Control in [p._hud._pause_btn, p.get_node("UI/NotePanel"), p.get_node("UI/ReplayButton")]:
			assert_false(clock.intersects(other.get_global_rect()), "%s: cruza %s" % [size, other.name])

## A pílula, a Pausa e o Ouvir saem do mesmo HudLayout; na campanha não há barra.
func test_the_top_row_and_the_listen_button_get_the_exact_rect_of_the_layout():
	for size in SIZES:
		var p = _campaign_at(size, "ch1_tempo_partitura")
		await wait_frames(2)
		var layout := _expected(size)
		assert_eq((p.get_node("UI/NotePanel") as Control).get_global_rect(), layout.pill, "%s: pílula" % size)
		assert_eq((p.get_node("UI/ReplayButton") as Control).get_global_rect(), layout.replay, "%s: Ouvir" % size)
		assert_eq(p._hud._pause_btn.get_global_rect(), layout.pause, "%s: Pausa" % size)
		assert_false(p._hud._top_panel.is_visible_in_tree(), "%s: sem barra" % size)

func test_resizing_moves_the_top_row_and_the_listen_button_too():
	var p = _campaign_at(SIZES[0], "ch1_tempo_partitura")
	await wait_frames(2)
	_screen.size = SIZES[1]
	var layout := _expected(SIZES[1])
	assert_eq((p.get_node("UI/ReplayButton") as Control).get_global_rect(), layout.replay)
	assert_eq((p.get_node("UI/NotePanel") as Control).get_global_rect(), layout.pill)

## Prática Livre: as escolhas ficam numa faixa abaixo da pílula, e o tabuleiro abaixo dela.
func test_free_practice_keeps_its_choices_in_the_band_below_the_pill():
	LevelManager.is_sandbox = true
	var p = _playground_at(SIZES[0])
	await wait_frames(2)
	var layout := _expected(SIZES[0])
	assert_eq(p._hud._top_panel.get_global_rect(), layout.practice_bar)
	assert_false(p._hud._top_panel.get_global_rect().intersects(
		(p.get_node("UI/NotePanel") as Control).get_global_rect()), "a faixa cruza a pílula")
	assert_gte(p.board_rect().position.y, layout.practice_bar.end.y)

## O retrato do HUD é o medalhão: no retângulo do HudLayout, sem cruzar a pílula nem pedir toque.
func test_the_medallion_sits_exactly_where_the_layout_says():
	for sandbox in [false, true]:
		for size in SIZES:
			LevelManager.is_sandbox = sandbox
			LevelManager.select_level("ch1_tempo_partitura")
			var p = _playground_at(size)
			await wait_frames(2)
			var where := "%s, prática %s" % [size, sandbox]
			var portrait: Control = p.get_node("UI/CharacterPortrait")
			var rect := portrait.get_global_rect()
			assert_eq(rect.size, Vector2(96, 96), where)
			assert_eq(rect, _expected(size).medallion, where)
			assert_false(rect.intersects((p.get_node("UI/NotePanel") as Control).get_global_rect()), where)
			assert_false(rect.intersects(p._hud._pause_btn.get_global_rect()), where)
			if sandbox:
				assert_false(rect.intersects(p._hud._top_panel.get_global_rect()), where)
			for node: Control in [portrait] + portrait.find_children("*", "Control", true, false):
				assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: %s" % [where, node.name])

## Atos II e III: o HUD escurece junto; a ação armada chega à pílula pelo personagem.
func test_arming_an_action_reaches_the_pill():
	var p = _campaign_at(SIZES[0], "ch1_tempo_partitura")
	await wait_frames(2)
	p._character.handle_action("B4")
	assert_true(p._note_panel._armed_lbl.visible)
	assert_eq(p._note_panel._armed_lbl.text, "Pular: escolha a direção")
	p._character.handle_action("B4")
	assert_false(p._note_panel._armed_lbl.visible)
