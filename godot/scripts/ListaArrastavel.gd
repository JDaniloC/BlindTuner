extends ScrollContainer
## Lista que rola com o dedo sobre qualquer coisa dela. O que seguraria o toque passa a
## deixá-lo seguir (PASS), e o aperto que vira arrasto, ou que só para o embalo, não aciona o
## botão nem alterna a chave. Teclado e controle trazem o item inteiro para a vista, e
## PageUp/PageDown e o analógico direito rolam. As telas põem os itens em `conteudo`.
## Sem class_name (usar por preload).

const PadScroll := preload("res://scripts/PadScroll.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")
## Folga, em unidades da tela de 720, para o dedo tremer num toque sem virar arrasto.
const DEADZONE := 24
## Quanto um item precisa de sobra em cima de si (uma etiqueta que passa da borda), em px.
const SOBRA_EM_CIMA := &"sobra_em_cima"

var conteudo: VBoxContainer
## A folga em volta do conteúdo: o anel de foco é desenhado por fora e a rolagem corta.
var margem: MarginContainer
## Arrastada, ou ainda no embalo.
var movendo := false

var _parada_em := -1  # quadro de física em que ela parou

func _init(vao := 16, folga_direita := 20) -> void:
	follow_focus = true
	scroll_deadzone = DEADZONE
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A barra tem lugar reservado: o conteúdo não muda de largura quando ela aparece.
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	get_v_scroll_bar().theme_type_variation = &"BarraEscura"

	margem = MarginContainer.new()
	margem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for lado in ["margin_left", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, FocusRing.OUTSET)
	margem.add_theme_constant_override("margin_right", folga_direita)
	add_child(margem)
	conteudo = VBoxContainer.new()
	conteudo.add_theme_constant_override("separation", vao)
	margem.add_child(conteudo)
	add_child(PadScroll.new(), false, Node.INTERNAL_MODE_BACK)

	scroll_started.connect(func(): movendo = true)
	scroll_ended.connect(func():
		movendo = false
		_parada_em = Engine.get_physics_frames()
	)

func _enter_tree() -> void:
	# O pai entra antes dos filhos: tudo o que chegar, agora ou depois, é avisado aqui.
	get_tree().node_added.connect(_ao_entrar)
	get_viewport().gui_focus_changed.connect(_ao_mudar_foco)

func _exit_tree() -> void:
	get_tree().node_added.disconnect(_ao_entrar)
	get_viewport().gui_focus_changed.disconnect(_ao_mudar_foco)

## Foco inicial: a lista fica onde está. Deixá-la seguir o foco aqui a rolaria pelas alturas
## ainda provisórias dos textos com quebra de linha.
func focar_sem_rolar(control: Control) -> void:
	follow_focus = false
	control.grab_focus()
	follow_focus = true

## Traz o item (filho de `conteudo`) inteiro, com o anel de foco. Item mais alto que a lista:
## fica o alto dele, e o resto se lê rolando.
func revelar(item: Control) -> void:
	if not is_instance_valid(item) or item.is_queued_for_deletion():
		return
	var y := conteudo.position.y + item.position.y
	var topo := int(y) - maxi(FocusRing.OUTSET, int(item.get_meta(SOBRA_EM_CIMA, 0)))
	var fim := int(y + item.size.y) + FocusRing.OUTSET
	scroll_vertical = clampi(scroll_vertical, mini(topo, fim - int(size.y)), topo)

## Botão, cartão ou amostra que chega: deixa o toque seguir até a lista. O deslizante fica de
## fora, porque o dedo que começa nele é para mexer no valor.
func _ao_entrar(node: Node) -> void:
	var control := node as Control
	if control == null or not margem.is_ancestor_of(control):
		return
	if control.mouse_filter == Control.MOUSE_FILTER_STOP and not control is Range:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	var botao := control as BaseButton
	if botao != null:
		var apertar := _ao_apertar.bind(botao)
		if not botao.button_down.is_connected(apertar):
			botao.button_down.connect(apertar)

## O toque na lista em movimento serve para pará-la, não para acionar o que está embaixo.
## Se esse toque muda o foco, a lista (follow_focus) para antes do button_down, no mesmo
## quadro; se o botão já tinha o foco, o button_down chega com ela ainda andando. O aviso de
## rolagem desfaz o aperto, como o Godot faz quando um arrasto começa.
func _ao_apertar(botao: BaseButton) -> void:
	if movendo or _parada_em == Engine.get_physics_frames():
		botao.notification(Control.NOTIFICATION_SCROLL_BEGIN)

## Teclado e controle (foco com anel) veem o item inteiro: o que fica em volta do botão
## também precisa ser lido. O toque não mexe a lista, nem o focar_sem_rolar.
func _ao_mudar_foco(control: Control) -> void:
	if not follow_focus or control == null or not conteudo.is_ancestor_of(control) \
			or not control.has_focus(true):
		return
	var item: Node = control
	while item.get_parent() != conteudo:
		item = item.get_parent()
	revelar.call_deferred(item)
