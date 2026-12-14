extends Control
## Menu Principal do BlindTuner.
## Oferece acesso à campanha ("Continuar" e "Diário de Memórias"), configurações e cores.

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const RADIO_ICON := preload("res://assets/sprites/props/radio_vintage_48x48.png")
const COLOR_SCREEN_SCENE := preload("res://scenes/ColorSchemeScreen.tscn")
const SETTINGS_SCENE := preload("res://scenes/SettingsScreen.tscn")

var _play_btn: Button
var _select_btn: Button
var _settings_btn: Button
var _colors_btn: Button
var _stars_label: Label
var _sub_screen: Control = null

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := PanelContainer.new()
	bg.theme_type_variation = &"Tela"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	bg.add_child(margin)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 24)
	margin.add_child(col)

	# --- Cabeçalho ---
	var header_box := VBoxContainer.new()
	header_box.alignment = BoxContainer.ALIGNMENT_CENTER
	header_box.add_theme_constant_override("separation", 8)
	col.add_child(header_box)

	var title := Label.new()
	title.text = "BlindTuner"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.14, 0.11, 0.08))
	header_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Onde a visão descansa e a música lembra"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.28, 0.22, 0.16))
	header_box.add_child(subtitle)

	# --- Ilustração Central com Palco Acústico 2D ---
	var center_box := CenterContainer.new()
	col.add_child(center_box)

	var stage := RadioStage2D.new()
	stage.custom_minimum_size = Vector2(240, 120)
	center_box.add_child(stage)

	var radio_tex := TextureRect.new()
	radio_tex.texture = RADIO_ICON
	radio_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	radio_tex.custom_minimum_size = Vector2(96, 96)
	radio_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	radio_tex.pivot_offset = Vector2(48, 48)
	center_box.add_child(radio_tex)

	# Pulso harmônico suave no rádio simulando calor das válvulas e som
	var r_tw := create_tween().set_loops()
	r_tw.tween_property(radio_tex, "scale", Vector2(1.05, 1.05), 1.5).set_trans(Tween.TRANS_SINE)
	r_tw.tween_property(radio_tex, "scale", Vector2(0.98, 0.98), 1.5).set_trans(Tween.TRANS_SINE)

	# --- Contador de Estrelas ---
	_stars_label = Label.new()
	_stars_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stars_label.add_theme_font_size_override("font_size", 17)
	_stars_label.add_theme_color_override("font_color", Color(0.30, 0.16, 0.04))
	col.add_child(_stars_label)

	# --- Lista de Botões ---
	var btn_box := VBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 16)
	col.add_child(btn_box)

	_play_btn = Button.new()
	_play_btn.custom_minimum_size = Vector2(260, 56)
	_play_btn.text = "Começar a Lembrar"
	_play_btn.pressed.connect(_on_play_pressed)
	_play_btn.focus_entered.connect(func():
		var total: int = SaveManager.get_total_stars()
		var action_text := "Retomar o caminho da memória atual" if total > 0 else "Começar a lembrar. Inicia a primeira memória"
		AccessibleAnnouncer.announce("focus", "%s. Botão 1 de 5." % action_text)
	)
	btn_box.add_child(_play_btn)

	_select_btn = Button.new()
	_select_btn.custom_minimum_size = Vector2(260, 56)
	_select_btn.text = "Diário de Memórias"
	_select_btn.pressed.connect(_on_select_pressed)
	_select_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Diário de Memórias. Folheie os capítulos e memórias gravadas. Botão 2 de 5.")
	)
	btn_box.add_child(_select_btn)

	var sandbox_btn := Button.new()
	sandbox_btn.custom_minimum_size = Vector2(260, 56)
	sandbox_btn.text = "Prática Livre"
	sandbox_btn.pressed.connect(func(): SceneManager.start_sandbox())
	sandbox_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Prática Livre. Dedilhe notas e explore passos sem objetivos ou tempo. Botão 3 de 5.")
	)
	btn_box.add_child(sandbox_btn)

	_settings_btn = Button.new()
	_settings_btn.custom_minimum_size = Vector2(260, 56)
	_settings_btn.text = "Ajustes e Acessibilidade"
	_settings_btn.pressed.connect(_on_settings_pressed)
	_settings_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Ajustes e Acessibilidade. Configure volume, voz do narrador e contraste. Botão 4 de 5.")
	)
	btn_box.add_child(_settings_btn)

	_colors_btn = Button.new()
	_colors_btn.custom_minimum_size = Vector2(260, 56)
	_colors_btn.text = "Cores e Contrastes"
	_colors_btn.pressed.connect(_on_colors_pressed)
	_colors_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Cores e Contrastes. Personalize a paleta visual das doze notas. Botão 5 de 5.")
	)
	btn_box.add_child(_colors_btn)

	# --- Rodapé ---
	var footer := Label.new()
	footer.text = "BlindTuner • Uma jornada de afeto e som"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 14)
	footer.add_theme_color_override("font_color", Color(0.32, 0.27, 0.22))
	col.add_child(footer)

	_update_stars_display()

func _update_stars_display() -> void:
	var total: int = SaveManager.get_total_stars()
	if total > 0:
		_stars_label.text = "✨ %d lembranças afinadas no diário" % total
		_play_btn.text = "Retomar o Caminho"
	else:
		_stars_label.text = "Abra os ouvidos para o primeiro acorde"
		_play_btn.text = "Começar a Lembrar"

## Abre a primeira cena da campanha liberada e ainda não concluída; com todas
## concluídas, o Diário. Vale o save: o app reaberto não lembra a cena atual.
func _on_play_pressed() -> void:
	for lvl in LevelCatalog.ALL:
		if lvl.chapter <= 3 and SaveManager.is_level_unlocked(lvl.id) and SaveManager.get_level_stars(lvl.id) == 0:
			SceneManager.start_level(lvl.id)
			return
	SceneManager.go_to_level_select()

func _on_select_pressed() -> void:
	SceneManager.go_to_level_select()

## Daqui não há para onde voltar: sai do app.
func handle_go_back() -> void:
	SceneManager.quit_app.call()

func _on_settings_pressed() -> void:
	if _sub_screen != null:
		return
	var screen = SETTINGS_SCENE.instantiate()
	_sub_screen = screen
	add_child(screen)
	screen.closed.connect(func():
		_sub_screen.queue_free()
		_sub_screen = null
		_update_stars_display()
	)

func _on_colors_pressed() -> void:
	if _sub_screen != null:
		return
	var screen = COLOR_SCREEN_SCENE.instantiate()
	_sub_screen = screen
	add_child(screen)
	screen.closed.connect(func():
		_sub_screen.queue_free()
		_sub_screen = null
	)

class RadioStage2D extends Control:
	var _time: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5 + Vector2(0, 16)
		# 1. Base isométrica 2:1 de nogueira sob o rádio
		var w := 70.0
		var h := 35.0
		var poly := PackedVector2Array([
			center + Vector2(0, -h),
			center + Vector2(w, 0),
			center + Vector2(0, h),
			center + Vector2(-w, 0)
		])
		draw_colored_polygon(poly, Color(0.24, 0.16, 0.11, 0.95))
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(0.14, 0.09, 0.06), 2.0)
		draw_polyline(PackedVector2Array([poly[3], poly[2], poly[1]]), Color(0.38, 0.26, 0.17), 1.5)

		# 2. Anéis acústicos harmônicos 2:1 em expansão contínua
		for i in range(3):
			var phase := fmod(_time * 0.45 + float(i) * 0.33, 1.0)
			var cur_w := 24.0 + phase * 85.0
			var cur_h := cur_w * 0.5
			var alpha := (1.0 - phase) * 0.65
			var ring_color := Color(0.88, 0.72, 0.35, alpha)
			var pts: Array[Vector2] = []
			for s in range(25):
				var a := TAU * float(s) / 24.0
				pts.append(center + Vector2(cos(a) * cur_w, sin(a) * cur_h))
			draw_polyline(PackedVector2Array(pts), ring_color, 1.8)

		# 3. Partículas de poeira luminosa subindo
		for m in range(5):
			var m_phase := fmod(_time * 0.25 + float(m) * 0.2, 1.0)
			var mx := center.x + sin(float(m) * 2.3 + _time) * 45.0
			var my := center.y - m_phase * 50.0 - 5.0
			var m_alpha := sin(m_phase * PI) * 0.75
			var mote_color := Color(1.0, 0.92, 0.65, m_alpha)
			draw_rect(Rect2(Vector2(mx - 1.5, my - 1.5), Vector2(3.0, 3.0)), mote_color)
