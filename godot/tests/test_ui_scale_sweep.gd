extends GutTest
## Varredura das telas de menu, dos modais e do HUD da partida num telefone de 720x1280:
## todo texto num dos seis tamanhos da escala (nunca abaixo de 26), todo botão e deslizante
## com pelo menos 96x96 e nada cortado pelos lados. A barra de rolagem não é alvo
## (arrasta-se o conteúdo). Da partida fica fora só as teclas do piano (tipo "Partida" do
## tema), cujo desenho ainda vai mudar: a faixa da Prática Livre passa pela régua.

const SCALE := [26, 32, 40, 48, 56, 80]
const SCREEN := Vector2(720, 1280)
const TOUCH := 96.0
const SAVE_PATH := "user://test_scale_sweep_save.json"
const CUES_PATH := "user://test_scale_sweep_cues.cfg"

var _phone: SubViewport
var _cues_before: bool
var _measured := 0

var _effects_before: bool

func before_each() -> void:
	# As folhas nascem no lugar: a medida não pode pegar uma no meio da subida.
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false
	SaveManager.save_file_path = SAVE_PATH
	SaveManager.load_data()
	_cues_before = ColorSchemeSettings.shows_control_cues()
	ColorSchemeSettings.config_path = CUES_PATH
	_phone = SubViewport.new()
	_phone.size = Vector2i(SCREEN)
	add_child_autofree(_phone)
	_measured = 0

func after_each() -> void:
	CueSettings.vision_effects_enabled = _effects_before
	get_tree().paused = false
	ColorSchemeSettings.set_control_cues(_cues_before)
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH
	for path in [SAVE_PATH, CUES_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()

func _open(path: String) -> Control:
	var node: Control = load(path).instantiate()
	_phone.add_child(node)
	await wait_frames(4)
	return node

# --- A régua ---

func _scroll_above(node: Control) -> ScrollContainer:
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return parent
		parent = parent.get_parent()
	return null

## Dentro da tela; o que rola só precisa caber na largura da área que rola.
func _assert_on_screen(node: Control, what: String) -> void:
	var r := node.get_global_rect()
	var scroll := _scroll_above(node)
	if scroll == null:
		assert_true(node.get_viewport_rect().grow(0.5).encloses(r), "%s fora da tela: %s" % [what, r])
		return
	var view := scroll.get_global_rect()
	assert_true(r.position.x >= view.position.x - 0.5 and r.end.x <= view.end.x + 0.5,
		"%s cortado pelos lados: %s em %s" % [what, r, view])

## Seta, emoji, estrela e marca de certo ou errado escritos com a fonte: o aparelho pode não
## ter o desenho, e o leitor de tela fala o nome do sinal. Ícone nos menus é desenhado.
const FONT_SYMBOLS := [[0x2190, 0x21FF], [0x2600, 0x27BF], [0x2B00, 0x2BFF], [0x1F300, 0x1FAFF]]

func _font_symbols(text: String) -> Array:
	var found: Array = []
	for i in text.length():
		var code := text.unicode_at(i)
		if FONT_SYMBOLS.any(func(span: Array): return code >= span[0] and code <= span[1]):
			found.append("U+%04X" % code)
	return found

func test_the_ruler_knows_a_font_symbol() -> void:
	assert_eq(_font_symbols("Nota: Dó# (1.ª) · 3 de 4…"), [])
	for symbol in ["\u2192", "\u2605", "\u2713", "\u2717", "\u2b50", "\U01F512"]:
		assert_eq(_font_symbols("a %s b" % symbol).size(), 1, symbol)

func _measure(root: Node, where: String) -> void:
	for node: Node in [root] + root.find_children("*", "Control", true, false):
		if node.is_queued_for_deletion() or not (node as Control).is_visible_in_tree():
			continue
		if node is BaseButton or node is Slider:
			var side: Vector2 = node.size
			assert_true(side.x >= TOUCH and side.y >= TOUCH, "%s: alvo %s \"%s\" com %s" % [
				where, node.get_class(), str(node.get("text")).left(40), side])
		if not (node is Label or node is Button) or node.text.is_empty():
			continue
		var size: int = node.get_theme_font_size("font_size")
		var what := "%s: %s \"%s\"" % [where, node.get_class(), node.text.left(40)]
		assert_true(size in SCALE, "%s em %d px, fora da escala" % [what, size])
		assert_eq(_font_symbols(node.text), [], "%s usa sinal da fonte" % what)
		_assert_on_screen(node, what)
		_measured += 1

func _assert_measured(at_least: int) -> void:
	assert_gt(_measured, at_least - 1, "a varredura precisa ter olhado os textos da tela")

# --- Menus ---

func test_main_menu() -> void:
	var menu := await _open("res://scenes/MainMenu.tscn")
	_measure(menu, "Capa")
	SaveManager.record_level_completion("hist_plim_plim", 3, 42.0, 0, 5)
	menu._update_stars_display()
	await wait_frames(2)
	_measure(menu, "Capa com estrelas")
	menu.handle_go_back()
	await wait_frames(4)
	assert_not_null(menu.get("_exit_sheet"), "a pergunta antes de sair")
	if menu.get("_exit_sheet") != null:
		_measure(menu._exit_sheet, "Capa, sair do jogo")
	# 9 textos na Capa vazia, 10 com progresso (a contagem de estrelas) e 3 na pergunta.
	_assert_measured(22)

## Os Ajustes rolam (o dedo sobre uma chave ou um botão rola e não aciona: test_ui_pieces e o
## teste abaixo), e todos os controles têm alvo de pelo menos 96.
func test_settings_and_the_reset_sheet() -> void:
	var screen := await _open("res://scenes/SettingsScreen.tscn")
	_measure(screen, "Ajustes")
	screen._scroll.ensure_control_visible(screen._reset_btn)
	await wait_frames(2)
	_measure(screen, "Ajustes, no fim")
	screen._reset_btn.pressed.emit()
	await wait_frames(3)
	_measure(screen._sheet, "Ajustes, apagar o progresso")
	_assert_measured(30)

func test_credits_screen() -> void:
	var screen := await _open("res://scenes/CreditsScreen.tscn")
	_measure(screen, "Créditos")
	screen._scroll.scroll_vertical = 100000
	await wait_frames(2)
	_measure(screen, "Créditos, no fim")
	_assert_measured(150)

func test_a_drag_over_a_switch_scrolls_the_settings_and_changes_nothing() -> void:
	var screen := await _open("res://scenes/SettingsScreen.tscn")
	var max_fps := Engine.max_fps
	Engine.max_fps = 60
	# A rolagem só arrasta com tela de toque: o mouse passa por dedo.
	Input.emulate_touch_from_mouse = true
	var bar: VScrollBar = screen._scroll.get_v_scroll_bar()
	assert_gt(bar.max_value, screen._scroll.size.y, "a lista é mais alta que a tela")
	for target: Button in [screen._vision_toggle, screen._colors_btn]:
		screen._scroll.scroll_vertical = 0
		await wait_frames(2)
		var pressed_before: bool = target.button_pressed
		var at: Vector2 = target.get_global_rect().get_center()
		_touch(at, true)
		for i in 8:
			await get_tree().process_frame
			_drag(at - Vector2(0, 30 * (i + 1)), Vector2(0, -30))
		_touch(at - Vector2(0, 240), false)
		await wait_frames(4)
		assert_gt(screen._scroll.scroll_vertical, 0, "rolou")
		assert_eq(target.button_pressed, pressed_before, "a chave não mudou")
		assert_null(screen._sub_modal, "as cores não abriram")
	Input.emulate_touch_from_mouse = false
	Engine.max_fps = max_fps

func _touch(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	_phone.push_input(event)

func _drag(at: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = at
	event.global_position = at
	event.relative = relative
	_phone.push_input(event)

func test_both_tabs_of_the_diary() -> void:
	SaveManager.record_level_completion("ch1_tempo_partitura", 3, 42.0, 0, 5)
	var diary := await _open("res://scenes/LevelSelectScreen.tscn")
	for i in 2:
		diary._mostrar_aba(i)
		await wait_frames(3)
		_measure(diary, "Diário, %s" % diary._abas.botoes[i].text)
	_assert_measured(80)

func test_colour_screen_confirmation_and_editor() -> void:
	var scheme := ColorSchemeSettings.scheme_id
	ColorSchemeSettings.config_path = "user://test_scale_colors.cfg"
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)  # com os "Editar"
	var screen := await _open("res://scenes/ColorSchemeScreen.tscn")
	_measure(screen, "Cores")
	screen._on_reset_pressed()
	await wait_seconds(0.3)
	_measure(screen._confirm_panel, "Cores, confirmação")
	screen._on_reset_cancelled()
	screen._modal.open_for(0)
	screen._modal._warning_label.text = "Essa cor está parecida com a de Ré#"
	screen._modal._warning.visible = true
	await wait_frames(3)
	_measure(screen._modal, "Editor de cor")
	_assert_measured(40)
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme(scheme)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ColorSchemeSettings.config_path))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

# --- Modais ---

func test_every_story_note() -> void:
	for height in [1280, 1600]:
		_phone.size = Vector2i(720, height)
		var note: Control = load("res://scenes/StoryIntroModal.tscn").instantiate()
		_phone.add_child(note)
		for level in LevelCatalog.ALL:
			note.setup(level)
			await wait_frames(3)
			_measure(note, "Bilhete %s em %d" % [level.id, height])
			assert_null(_scroll_above(note._start_btn), "começar não pode ficar na área que rola")
			assert_true(note.get_viewport_rect().encloses(note._start_btn.get_global_rect()),
				"%s em %d: o botão fica na tela" % [level.id, height])
		note.free()
	_assert_measured(LevelCatalog.ALL.size() * 12)

func test_every_spoken_line() -> void:
	var lines: Array = []
	for level in LevelCatalog.ALL:
		lines.append_array(level.dialogue_before)
		lines.append_array(level.dialogue_after)
	assert_gt(lines.size(), 10, "há falas para medir")
	var talk: Control = load("res://scenes/DialogueModal.tscn").instantiate()
	talk.setup(lines)
	_phone.add_child(talk)
	for i in lines.size():
		talk._show_line(i)
		await wait_frames(2)
		_measure(talk, "Fala %d" % i)
	# A fala sem "quem" (o relógio da sala de espera) não tem o nome para medir.
	var mudas := lines.filter(func(f): return str(f.get("quem", "")) == "").size()
	_assert_measured(lines.size() * 6 - mudas)

## A folha da Pausa cabe inteira em 1280, até com o subtítulo comprido e a faixa da pausa
## automática.
func test_pause_and_its_questions() -> void:
	var pause: Control = load("res://scenes/PauseModal.tscn").instantiate()
	pause.subtitulo = "3.3 Saguão de Embarque · nota 12 de 12"
	pause.automatica = true
	_phone.add_child(pause)
	await wait_frames(4)
	var folha = pause._folha
	assert_lte(folha.rolagem.get_v_scroll_bar().max_value, folha.rolagem.size.y + 0.5,
		"a Pausa precisa caber sem rolar")
	assert_gte(folha.painel.get_global_rect().position.y, 48.0)
	for on in [true, false]:
		pause._cues_toggle.button_pressed = on
		await wait_frames(2)
		_measure(pause, "Pausa")
	for ask in [pause._on_restart_pressed, pause._on_menu_pressed]:
		ask.call()
		await wait_frames(3)
		_measure(pause, "Pausa, pergunta")
		pause._close_confirm_dialog()
		await wait_frames(2)
	_assert_measured(22)

func test_victory_of_every_campaign_scene() -> void:
	var victory := await _open("res://scenes/VictoryModal.tscn")
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter <= 4):
		for stars in [1, 3]:
			victory.display_result(level, {"stars": stars, "first_try_hits": 3, "trips": 4,
				"wall_bumps": 4, "pitch_misses": 2, "elapsed_sec": 342.0, "has_next_level": true})
			await wait_frames(3)
			_measure(victory, "Vitória %s" % level.id)
			assert_lte(victory._content.get_minimum_size().x, 624.0, "%s: conteúdo alargou" % level.id)
			for button: Button in [victory._next_btn, victory._retry_btn, victory._menu_btn]:
				assert_null(_scroll_above(button), "as ações não rolam")
	_assert_measured(150)  # a tela enxuta: título, cena, frase, três linhas e três botões

func test_the_results_of_free_practice() -> void:
	var hud := await _open("res://scenes/GameHUD.tscn")
	hud.show_stats({"first_try_hits": 5, "total_trips": 12, "pitch_misses": 6, "wall_bumps": 6, "elapsed_sec": 127.3})
	await wait_frames(3)
	_measure(hud._stats_panel, "Resultado da prática")
	_assert_measured(2)

# --- A partida ---

## Uma cena de cada ato, na vez do jogador, nos três modos; na roda, também com o eco.
func test_the_match_hud_of_the_campaign() -> void:
	var level_before = LevelManager.current_level
	var sandbox_before := LevelManager.is_sandbox
	LevelManager.is_sandbox = false
	for id in ["ch1_tempo_partitura", "ch2_sem_baba", "ch3_saguao_embarque"]:
		LevelManager.select_level(id)
		InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
		var p = load("res://scenes/Playground.tscn").instantiate()
		_phone.add_child(p)
		var note = p._story_intro_modal
		note._on_start_pressed()
		if note.dialogue != null:
			note.dialogue.skip()
		note.free()
		var c = p._conductor
		while c.phase == c.Phase.PREVIEW:
			c._advance()
		for mode in InputModeSettings.Mode.values():
			InputModeSettings.set_mode(mode)
			p._apply_input_mode()
			if mode == InputModeSettings.Mode.JOYSTICK:
				p._on_slice_hovered("Fs4")
			# O relógio só se atualiza no quadro de processo.
			await get_tree().process_frame
			await get_tree().process_frame
			await wait_frames(2)
			for piece in p.get_node("UI").get_children():
				if piece is Control and not piece.name in [&"PianoInput", &"ScreenFlash"]:
					_measure(piece, "HUD %s, modo %d, %s" % [id, mode, piece.name])
			p._on_slice_hovered("")
		p.free()
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	LevelManager.current_level = level_before
	LevelManager.is_sandbox = sandbox_before
	CueSettings.set_level(0)
	_assert_measured(60)

## A Prática Livre nos três controles: a faixa de escolhas (duas linhas de 96) e a pílula, antes
## e depois de tocar uma nota.
func test_free_practice_hud() -> void:
	var level_before = LevelManager.current_level
	var sandbox_before := LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	for mode in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(mode)
		var p = load("res://scenes/Playground.tscn").instantiate()
		_phone.add_child(p)
		await wait_frames(4)
		_measure(p._hud._top_panel, "Prática, faixa, modo %d" % mode)
		_measure(p._note_panel, "Prática, pílula vazia, modo %d" % mode)
		p._on_note_triggered("Ds4")
		await wait_frames(4)
		_measure(p._note_panel, "Prática, pílula com nota, modo %d" % mode)
		p.free()
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	LevelManager.current_level = level_before
	LevelManager.is_sandbox = sandbox_before
	CueSettings.set_level(0)
	_assert_measured(20)

# --- Listas abertas ---

func test_the_open_lists() -> void:
	_phone.gui_embed_subwindows = true
	var owners := {
		"res://scenes/GameHUD.tscn": ["_preset_opt", "_cue_opt"],
	}
	for path: String in owners:
		var screen := await _open(path)
		for owner_name: String in owners[path]:
			var option: OptionButton = screen.get(owner_name)
			option.show_popup()
			await wait_frames(3)
			var popup := option.get_popup()
			var what := "%s %s" % [path.get_file(), owner_name]
			var size := popup.get_theme_font_size("font_size")
			assert_true(size in SCALE, "%s: lista em %d px" % [what, size])
			var row := popup.get_theme_font("font").get_height(size) + popup.get_theme_constant("v_separation")
			assert_true(row >= TOUCH, "%s: item da lista com %s px de altura" % [what, row])
			assert_true(popup.position.x >= 0 and popup.position.x + popup.size.x <= SCREEN.x,
				"%s: lista passa da tela pelos lados: %s %s" % [what, popup.position, popup.size])
			popup.hide()
		screen.queue_free()
		await wait_frames(2)
