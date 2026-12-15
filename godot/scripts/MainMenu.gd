extends Control
## A Capa: o rádio, o quanto já foi lembrado e quatro botões (continuar a história, o
## Diário, a Prática livre e os Ajustes). O Voltar pergunta antes de sair do jogo.
##
## As medidas são as da maquete de 720x1280. Num telefone mais comprido o cabeçalho fica
## preso em cima, os botões embaixo e o rádio e o progresso no meio do que sobra.

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const RADIO_ICON := preload("res://assets/sprites/props/radio_vintage_48x48.png")
const SETTINGS_SCENE := preload("res://scenes/SettingsScreen.tscn")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")

const LARGURA := 720.0
const ALTURA := 1280.0
const PAUTA := Color("#d8cfc0")
## Quanto o desenho deixa livre em cima do primeiro texto e embaixo do último botão.
const FOLGA_DE_CIMA := 92.0
const FOLGA_DE_BAIXO := 168.0
## A quem a peça se prende quando a tela é mais alta que o desenho.
const EM_CIMA := 0.0
const NO_MEIO := 0.5
const EMBAIXO := 1.0

var _play_btn: BotaoLinha
var _select_btn: BotaoLinha
var _sandbox_btn: BotaoLinha
var _settings_btn: BotaoLinha
var _radio: TextureRect
var _stars_label: Label
var _star: Control
var _stars_count: Label
var _sub_screen: Control = null

## A pergunta antes de sair, enquanto está na tela.
var _exit_sheet: FolhaInferior
var _stay_btn: BotaoLinha
var _quit_btn: BotaoLinha
var _focus_before_exit: Control

var _coluna: Control

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_montar_fundo()
	_montar_cabecalho()
	_montar_progresso()
	_montar_botoes()
	_update_stars_display()
	_apresentar.call_deferred()

# --- Montagem ----------------------------------------------------------------

## Papel até a borda, as pautas de enfeite e a coluna de 720 no meio.
func _montar_fundo() -> void:
	var bg := PanelContainer.new()
	bg.theme_type_variation = &"Tela"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# A coluna mede a partir da borda da tela, sem a margem de conteúdo do painel.
	var paper := bg.get_theme_stylebox("panel").duplicate() as StyleBox
	paper.set_content_margin_all(0)
	bg.add_theme_stylebox_override("panel", paper)

	var sheet := Control.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_desenhar_pautas.bind(sheet))
	bg.add_child(sheet)

	var insets := FolhaInferior.recuos(get_viewport_rect().size)
	_coluna = Control.new()
	_coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coluna.anchor_left = 0.5
	_coluna.anchor_right = 0.5
	_coluna.anchor_bottom = 1.0
	_coluna.offset_left = -LARGURA / 2.0
	_coluna.offset_right = LARGURA / 2.0
	_coluna.offset_top = maxf(0.0, insets.x - FOLGA_DE_CIMA)
	_coluna.offset_bottom = -maxf(0.0, insets.y - FOLGA_DE_BAIXO)
	sheet.add_child(_coluna)

## Quatro pautas de cinco linhas finas. São enfeite: desenhadas, para não contarem como cor
## que informa.
func _desenhar_pautas(sheet: Control) -> void:
	var extra := maxf(0.0, sheet.size.y - ALTURA)
	for top: float in [36.0, 360.0 + extra / 2.0, 600.0 + extra / 2.0, 1196.0 + extra]:
		for line in 5:
			sheet.draw_rect(Rect2(0, top + line * 12.0, sheet.size.x, 1), PAUTA)

## Põe `node` na coluna. `rect` é o da maquete de 1280 de altura; `ancora` diz a quem ele
## se prende quando a tela é mais alta.
func _por(node: Control, rect: Rect2, ancora: float) -> void:
	node.anchor_top = ancora
	node.anchor_bottom = ancora
	node.offset_left = rect.position.x
	node.offset_right = rect.end.x
	node.offset_top = rect.position.y - ALTURA * ancora
	node.offset_bottom = node.offset_top + rect.size.y
	_coluna.add_child(node)

func _texto(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _montar_cabecalho() -> void:
	_por(_texto("Uma partitura em três atos", &"LegendaForte"), Rect2(0, 92, 720, 36), EM_CIMA)
	_por(_texto("BlindTuner", &"Display"), Rect2(0, 128, 720, 110), EM_CIMA)
	var subtitle := _texto("Onde a visão descansa\ne a música lembra", &"Apoio")
	subtitle.add_theme_constant_override("line_spacing", 0)
	_por(subtitle, Rect2(0, 236, 720, 90), EM_CIMA)

	_radio = TextureRect.new()
	_radio.texture = RADIO_ICON
	_radio.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_radio.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_radio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_por(_radio, Rect2(264, 330, 192, 192), NO_MEIO)

## "2 de 10 lembranças · (estrela) 5 estrelas"
func _montar_progresso() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_label = _texto("", &"Label")
	row.add_child(_stars_label)
	_star = UiIcon.new(&"estrela", 30.0)
	_star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_star)
	_stars_count = _texto("", &"Label")
	row.add_child(_stars_count)
	_por(row, Rect2(0, 540, 720, 45), NO_MEIO)

func _montar_botoes() -> void:
	_play_btn = BotaoLinha.new("Começar", 120.0, &"BotaoPrincipal")
	_play_btn.icone = &"play"
	_play_btn.pressed.connect(_on_play_pressed)
	_por(_play_btn, Rect2(48, 656, 624, 120), EMBAIXO)
	_falar_no_foco(_play_btn, 1, func(): return "%s: %s." % [_play_btn.text, _nome_da_proxima()])

	_select_btn = _botao_secundario("Diário de memórias", 792)
	_select_btn.pressed.connect(_on_select_pressed)
	_falar_no_foco(_select_btn, 2, func():
		return "Diário de memórias. Folheie os capítulos e memórias gravadas.")

	_sandbox_btn = _botao_secundario("Prática livre", 904)
	_sandbox_btn.pressed.connect(func(): SceneManager.start_sandbox())
	_falar_no_foco(_sandbox_btn, 3, func():
		return "Prática livre. Dedilhe notas e explore passos sem objetivos ou tempo.")

	_settings_btn = _botao_secundario("Ajustes", 1016)
	_settings_btn.pressed.connect(_on_settings_pressed)
	_falar_no_foco(_settings_btn, 4, func():
		return "Ajustes. Configure volume, voz do narrador e contraste.")

func _botao_secundario(title: String, top: float) -> BotaoLinha:
	var button := BotaoLinha.new(title, 96.0, &"BotaoSecundario")
	button.seta = true
	_por(button, Rect2(48, top, 624, 96), EMBAIXO)
	return button

func _falar_no_foco(button: Button, place: int, what: Callable) -> void:
	button.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s Botão %d de 4." % [what.call(), place]))

## Ao abrir: o foco vai para continuar, e a tela se apresenta por cima do aviso do foco.
func _apresentar() -> void:
	_play_btn.grab_focus()
	AccessibleAnnouncer.announce("focus",
		"Menu. %s: %s. 4 opções." % [_play_btn.text, _nome_da_proxima()])

# --- Progresso ---------------------------------------------------------------

func _campanha() -> Array:
	return LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)

## A primeira cena da campanha liberada e ainda não concluída, ou null. Vale o save: o app
## reaberto não lembra a cena atual.
func _proxima_cena() -> LevelData:
	for lvl in _campanha():
		if SaveManager.is_level_unlocked(lvl.id) and SaveManager.get_level_stars(lvl.id) == 0:
			return lvl
	return null

func _nome_da_proxima() -> String:
	var next := _proxima_cena()
	return "Diário de memórias" if next == null else next.title

## Só a campanha conta: os cadernos do Diário não são lembranças da história.
func _update_stars_display() -> void:
	var campaign := _campanha()
	var done := 0
	var stars := 0
	for lvl in campaign:
		var earned: int = SaveManager.get_level_stars(lvl.id)
		stars += earned
		done += 1 if earned > 0 else 0
	_stars_label.text = "Abra os ouvidos para o primeiro acorde" if done == 0 \
		else "%d de %d lembranças ·" % [done, campaign.size()]
	_star.visible = done > 0
	_stars_count.visible = done > 0
	_stars_count.text = "%d %s" % [stars, "estrela" if stars == 1 else "estrelas"]
	var next := _proxima_cena()
	_play_btn.text = "Começar" if done == 0 else "Continuar"
	_play_btn.apoio = "Diário de memórias" if next == null \
		else "%d.%d %s" % [next.chapter, next.level_number, next.title]

# --- Ações -------------------------------------------------------------------

## Abre a próxima cena; com todas concluídas, o Diário.
func _on_play_pressed() -> void:
	var next := _proxima_cena()
	if next == null:
		SceneManager.go_to_level_select()
	else:
		SceneManager.start_level(next.id)

func _on_select_pressed() -> void:
	SceneManager.go_to_level_select()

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
		_settings_btn.grab_focus()
	)

# --- Voltar e sair -----------------------------------------------------------

## Esc e o B do controle fazem o mesmo que o Voltar do Android.
func _unhandled_input(event: InputEvent) -> void:
	if FolhaInferior.pede_voltar(event) and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		handle_go_back()

## Com os Ajustes abertos, o Voltar é deles; na Capa, pergunta antes de sair.
func handle_go_back() -> void:
	if _exit_sheet != null:
		_fechar_pergunta()
	elif _sub_screen != null:
		_sub_screen.handle_go_back()
	else:
		_perguntar_se_sai()

func _perguntar_se_sai() -> void:
	_focus_before_exit = get_viewport().gui_get_focus_owner()
	_exit_sheet = FolhaInferior.new()
	# O segundo toque de um toque duplo não sai do jogo.
	_exit_sheet.guarda_toque = true
	var question := _texto("Sair do jogo?", &"TituloFolha")
	_exit_sheet.corpo.add_child(question)
	_stay_btn = BotaoLinha.new("Ficar", 120.0, &"BotaoPrincipal")
	_stay_btn.centralizado = true
	_stay_btn.pressed.connect(_fechar_pergunta)
	_exit_sheet.rodape.add_child(_stay_btn)
	_quit_btn = BotaoLinha.new("Sair", 96.0, &"BotaoPerigo")
	_quit_btn.centralizado = true
	_quit_btn.pressed.connect(func(): SceneManager.quit_app.call())
	_exit_sheet.rodape.add_child(_quit_btn)
	add_child(_exit_sheet)
	_stay_btn.grab_focus()
	_stay_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Ficar. Botão 1 de 2."))
	_quit_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Sair. Botão 2 de 2."))
	AccessibleAnnouncer.announce("focus", "Sair do jogo? Ficar. Botão 1 de 2.")

func _fechar_pergunta() -> void:
	_exit_sheet.hide()
	_exit_sheet.queue_free()
	_exit_sheet = null
	if is_instance_valid(_focus_before_exit):
		_focus_before_exit.grab_focus()
	else:
		_play_btn.grab_focus()
