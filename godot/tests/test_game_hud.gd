extends GutTest
## O que sobra no GameHUD: a Pausa redonda, a faixa de escolhas da Prática Livre e o painel
## de resultado. O que se lê durante a vez mora na pílula (test_note_panel.gd).

const HudScene := preload("res://scenes/GameHUD.tscn")

func _hud() -> Node:
	var h = HudScene.instantiate()
	add_child_autofree(h)
	return h

## Tela de projeto: a janela raiz em headless não tem esse tamanho.
func _phone() -> SubViewport:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	return screen

func _tap(viewport: Viewport, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		viewport.push_input(event)

func _texts(h: Node, kind: String) -> Array:
	var out: Array = []
	for node in h.find_children("*", kind, true, false):
		if node.is_visible_in_tree() and node.text != "":
			out.append(node.text)
	return out

func test_preset_dropdown_filled_from_presets():
	var h = _hud()
	assert_eq(h._preset_opt.item_count, SequencePresets.ALL.size())

func test_cue_dropdown_has_four_levels():
	var h = _hud()
	assert_eq(h._cue_opt.item_count, 4)

func test_start_button_emits_selection():
	var h = _hud()
	watch_signals(h)
	h._preset_opt.select(1)   # "medio"
	h._cue_opt.select(2)      # nível 2
	h._mode_opt.select(1)     # Piano Virtual
	h._on_start_pressed()
	assert_signal_emitted_with_parameters(h, "start_requested", ["medio", 2, 1])

func test_show_stats_reveals_panel_and_text():
	var h = _hud()
	h.show_stats({ "first_try_hits": 4, "total_trips": 2, "elapsed_sec": 12.5 })
	assert_true(h._stats_panel.visible)
	assert_string_contains(h._stats_label.text, "4")
	assert_string_contains(h._stats_label.text, "2")
	assert_string_contains(h._stats_label.text, "12.5")

func test_restart_button_emits():
	var h = _hud()
	watch_signals(h)
	h._on_restart_pressed()
	assert_signal_emitted(h, "restart_requested")

func test_start_button_default_selection_emits_first_preset():
	var h = _hud()
	watch_signals(h)
	h._on_start_pressed()  # sem select() — usa defaults (índice 0 auto-selecionado)
	assert_signal_emitted_with_parameters(h, "start_requested",
		[SequencePresets.ALL[0].id, 0, 0])

func test_hide_stats_conceals_panel():
	var h = _hud()
	h.show_stats({ "first_try_hits": 1, "total_trips": 0, "elapsed_sec": 1.0 })
	h.hide_stats()
	assert_false(h._stats_panel.visible)

func test_mode_dropdown_has_three_options():
	# Um item por valor de InputModeSettings.Mode: o índice do dropdown é
	# emitido cru como input_mode em start_requested. Sobrar item aqui
	# mandaria um modo inexistente para o Playground.
	var h = _hud()
	assert_eq(h._mode_opt.item_count, 3)

# --- A barra antiga acabou ------------------------------------------------------

## Na campanha só fica a Pausa: título, fase, contagem, Cores e Pistas saíram da barra
## (a pílula mostra os três primeiros; os dois últimos já estão na Pausa).
func test_the_campaign_has_no_bar():
	var h = _hud()
	h.set_campaign_mode()
	assert_false(h._top_panel.is_visible_in_tree())
	assert_eq(_texts(h, "Button"), ["Pausa"])
	assert_eq(_texts(h, "Label"), [])

func test_free_practice_keeps_only_the_choices():
	var h = _hud()
	h.set_sandbox_mode()
	assert_true(h._top_panel.is_visible_in_tree())
	var na_faixa: Array = h._top_panel.find_children("*", "Button", true, false)
	assert_eq(na_faixa, [h._preset_opt, h._cue_opt, h._mode_opt, h._start_btn])
	assert_eq(h._top_panel.find_children("*", "Label", true, false), [])
	for text: String in _texts(h, "Button"):
		assert_false(text in ["Cores", "Pistas nos controles"], text)

func test_the_practice_choices_fit_their_band():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	var band := Rect2(16, 128, 688, 112)
	h.place(Rect2(16, 16, 96, 96), band)
	await wait_frames(2)
	assert_eq(h._top_panel.get_global_rect(), band)
	assert_lte(h._row1.get_combined_minimum_size().x, h._row1.size.x)

# --- A Pausa redonda ------------------------------------------------------------

func test_pause_is_a_96_circle_that_takes_a_real_tap():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	await wait_frames(2)
	assert_eq(h._pause_btn.get_global_rect(), Rect2(16, 16, 96, 96))
	assert_eq(h._pause_btn.text, "Pausa")
	var box := h._pause_btn.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.corner_radius_top_left, 48)
	watch_signals(h)
	_tap(screen, h._pause_btn.get_global_rect().get_center())
	assert_signal_emit_count(h, "pause_requested", 1)

## Nem o estado apertado nem o papel noturno alargam o botão além do alvo.
func test_pause_darkens_without_growing():
	var h = _hud()
	for night in [false, true]:
		h.set_night(night)
		var body := (h._pause_btn.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
		if night:
			assert_lt(body.get_luminance(), 0.2)
		else:
			assert_gt(body.get_luminance(), 0.8)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBox = h._pause_btn.get_theme_stylebox(state)
			assert_lte(sb.get_minimum_size().y + 36.0, 96.0, "%s: não passa de 96 de alto" % state)
		assert_eq(h._pause_btn.get_combined_minimum_size().y, 96.0, "noite %s" % night)
		assert_lte(h._pause_btn.get_combined_minimum_size().x, 96.0, "noite %s" % night)
