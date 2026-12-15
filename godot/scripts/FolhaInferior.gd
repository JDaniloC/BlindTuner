extends Control
## A folha que sobe nos menus: véu sobre a tela e um cartão de papel encostado embaixo, com
## a altura do conteúdo. O `corpo` rola quando não cabe e o `rodape` fica fixo. O véu segura
## o toque e não fecha a folha: quem a abre decide quando ela sai (e o Voltar também).
## Sem class_name (usar por preload).

const HudLayout := preload("res://scripts/HudLayout.gd")
const PadScroll := preload("res://scripts/PadScroll.gd")
const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")

const LARGURA := 720.0
## Sobra sempre este tanto de tela em cima da folha.
const TOPO_LIVRE := 48.0
const VEU := Color("#1b1821")
const ENTRADA_SEC := 0.2
const GUARDA_SEC := 0.45
## Respiro para o anel de foco dentro da área que rola, que o cortaria.
const ANEL := 8
const NAVEGACAO: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right",
	&"ui_focus_next", &"ui_focus_prev"]

var veu: ColorRect
var painel: PanelContainer
var rolagem: ScrollContainer
var corpo: VBoxContainer
var rodape: VBoxContainer
var vao := 16
## Ignora os toques dos primeiros 450 ms (ações destrutivas). Definir antes de entrar na tela.
var guarda_toque := false
## Recuos (em cima, embaixo) da área segura do aparelho.
var recuos_tela := Vector2.ZERO

var _margem: MarginContainer
var _pilha: VBoxContainer
var _sangria: MarginContainer
var _miolo: MarginContainer
var _pergunta: Control
var _guarda: Control
var _altura_travada := 0.0
var _ajuste_pedido := false
## De 0 (fora da tela) a 1 (no lugar).
var _entrada := 1.0:
	set(value):
		_entrada = value
		_posicionar()

func _init(alfa_veu := 0.80, vao_px := 16) -> void:
	vao = vao_px
	theme = UI_THEME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	veu = ColorRect.new()
	veu.color = Color(VEU, alfa_veu)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	veu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veu)

	painel = PanelContainer.new()
	painel.theme_type_variation = &"Folha"
	add_child(painel)
	_margem = MarginContainer.new()
	painel.add_child(_margem)
	_pilha = _coluna()
	_margem.add_child(_pilha)

	_sangria = _margens(-ANEL)
	_pilha.add_child(_sangria)
	rolagem = ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolagem.follow_focus = true
	rolagem.add_child(PadScroll.new())
	_sangria.add_child(rolagem)
	_miolo = _margens(ANEL)
	_miolo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rolagem.add_child(_miolo)
	corpo = _coluna()
	_miolo.add_child(corpo)

	rodape = _coluna()
	_pilha.add_child(rodape)

## Esc ou o B do controle: o "Voltar" de quem não tem o do Android. O `ui_cancel` do
## projeto só traz o Esc.
static func pede_voltar(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton
		and event.pressed and event.button_index == JOY_BUTTON_B)

static func recuos(viewport_size: Vector2) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	return HudLayout.insets_from(DisplayServer.get_display_safe_area(),
		DisplayServer.window_get_size(), viewport_size)

func _ready() -> void:
	recuos_tela = recuos(get_viewport_rect().size)
	# O Enter não pode acionar o que ficou atrás do véu.
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and not is_ancestor_of(focused):
		focused.release_focus()
	resized.connect(_pedir_ajuste)
	_miolo.minimum_size_changed.connect(_pedir_ajuste)
	rodape.minimum_size_changed.connect(_pedir_ajuste)
	if CueSettings.vision_effects_enabled:
		_entrada = 0.0
		create_tween().tween_property(self, "_entrada", 1.0, ENTRADA_SEC) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ajustar()
	_pedir_ajuste()
	if guarda_toque:
		guardar_toques()

## Refaz a altura e a posição a partir do conteúdo.
func ajustar() -> void:
	_ajuste_pedido = false
	if not is_inside_tree():
		return
	_margem.add_theme_constant_override("margin_bottom", int(recuos_tela.y))
	var caixa := painel.get_theme_stylebox("panel")
	var bordas := caixa.get_margin(SIDE_TOP) + caixa.get_margin(SIDE_BOTTOM) + recuos_tela.y
	var maximo := size.y - maxf(TOPO_LIVRE, recuos_tela.x)
	if _pergunta == null:
		rodape.visible = rodape.get_child_count() > 0
		var pe := rodape.get_combined_minimum_size().y + vao if rodape.visible else 0.0
		var cabe := maximo - bordas - pe
		rolagem.custom_minimum_size.y = minf(_miolo.get_combined_minimum_size().y,
			cabe + ANEL * 2)
	var altura := maxf(_altura_travada, painel.get_combined_minimum_size().y)
	painel.size = Vector2(minf(LARGURA, size.x), minf(altura, maximo))
	_posicionar()

## Põe `conteudo` no lugar do corpo e do rodapé sem a folha encolher nem pular (a
## confirmação de uma ação). Com `com_guarda`, os toques voltam a esperar.
func mostrar_no_lugar(conteudo: Control, com_guarda := false) -> void:
	_altura_travada = painel.size.y
	_sangria.visible = false
	rodape.visible = false
	_pergunta = conteudo
	conteudo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pilha.add_child(conteudo)
	ajustar()
	_pedir_ajuste()
	if com_guarda:
		guardar_toques()

func voltar_ao_conteudo() -> void:
	if _pergunta == null:
		return
	_pilha.remove_child(_pergunta)
	_pergunta.queue_free()
	_pergunta = null
	_altura_travada = 0.0
	_sangria.visible = true
	ajustar()
	_pedir_ajuste()

## Uma película por cima de tudo engole os toques por um instante: o segundo toque de um
## toque duplo não cai no botão que acabou de aparecer.
func guardar_toques() -> void:
	if _guarda != null:
		_guarda.queue_free()
	_guarda = Control.new()
	_guarda.set_anchors_preset(Control.PRESET_FULL_RECT)
	_guarda.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_guarda)
	# Ligado direto ao método: se a folha sair antes do prazo, a ligação some com ela.
	get_tree().create_timer(GUARDA_SEC).timeout.connect(_guarda.queue_free)

## Teclado e controle: o foco anda em laço pelos controles da folha e não sai dela.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not NAVEGACAO.any(
			func(action: StringName): return event.is_action_pressed(action, true)):
		return
	var targets := _focaveis()
	if targets.is_empty():
		return
	ligar_em_laco(targets)
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not painel.is_ancestor_of(focused):
		targets[0].grab_focus()
		get_viewport().set_input_as_handled()

func _focaveis() -> Array:
	return painel.find_children("*", "Control", true, false).filter(func(c: Control):
		return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() \
			and not c.is_queued_for_deletion())

## Encadeia o foco em laço: cima, baixo e Tab andam pela ordem; os lados, só entre os
## vizinhos de uma mesma linha ou grade.
static func ligar_em_laco(targets: Array) -> void:
	var total := targets.size()
	for i in total:
		var control: Control = targets[i]
		var before := control.get_path_to(targets[(i - 1 + total) % total])
		var after := control.get_path_to(targets[(i + 1) % total])
		control.focus_neighbor_top = before
		control.focus_neighbor_bottom = after
		control.focus_previous = before
		control.focus_next = after
		var row := [control]
		if control.get_parent() is HBoxContainer or control.get_parent() is GridContainer:
			row = targets.filter(func(c: Control): return c.get_parent() == control.get_parent())
		var at := row.find(control)
		control.focus_neighbor_left = control.get_path_to(row[(at - 1 + row.size()) % row.size()])
		control.focus_neighbor_right = control.get_path_to(row[(at + 1) % row.size()])

func _pedir_ajuste() -> void:
	if not _ajuste_pedido:
		_ajuste_pedido = true
		ajustar.call_deferred()

func _posicionar() -> void:
	if painel != null:
		painel.position = Vector2(floorf((size.x - painel.size.x) / 2.0),
			size.y - painel.size.y * _entrada)

func _coluna() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", vao)
	return box

func _margens(px: int) -> MarginContainer:
	var box := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		box.add_theme_constant_override(side, px)
	return box
