extends Button
## Chave dos menus: um cartão de papel inteiro tocável, com o nome, o estado escrito
## ("Ligada", "Desligados"…, concordando com o nome) e o trilho à direita. O cartão não inverte de cor: quem diz o
## estado são a palavra e o trilho, que acompanham também o set_pressed_no_signal. A fala
## fica com a tela dona. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")

const ALTURA := 120.0
const CONTORNO := 3.0
## Folgas por dentro do contorno.
const FOLGA_CIMA := 12.0
const FOLGA_DIREITA := 20.0
const FOLGA_ESQUERDA := 28.0
const VAO := 16.0
const TRILHO := Vector2(112, 56)
const PINO := 48.0
## Onde o pino fica dentro do trilho, desligada e ligada.
const PINO_DESLIGADA := Vector2(5, 4)
const PINO_LIGADA := Vector2(59, 4)
const CHECK := 30.0
const LINHAS := 2

var rotulo := "":
	set(value):
		rotulo = value
		rotulo_lbl.text = value
		_arrumar()

## A terminação que concorda com o nome: "a", "as" ou "os".
var terminacao := "a"

var rotulo_lbl: Label
var estado_lbl: Label
var trilho: Panel
## Um pino para cada estado; só o do estado aparece.
var pino_ligada: Panel
var pino_desligada: Panel
## O check desenhado no pino da chave ligada.
var marca: Control

func _init(nome := "", concorda := "a") -> void:
	terminacao = concorda
	toggle_mode = true
	theme_type_variation = &"ChaveTrilho"
	custom_minimum_size = Vector2(0, ALTURA)

	rotulo_lbl = _peca(Label.new())
	rotulo_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rotulo_lbl.max_lines_visible = LINHAS
	estado_lbl = _peca(Label.new())
	estado_lbl.theme_type_variation = &"Legenda"
	trilho = _peca(Panel.new())
	trilho.size = TRILHO
	pino_desligada = _pino(&"PinoChave", PINO_DESLIGADA)
	pino_ligada = _pino(&"PinoChaveLigado", PINO_LIGADA)
	marca = UiIcon.new(&"check", CHECK)
	marca.position = Vector2.ONE * (PINO - CHECK) / 2.0
	pino_ligada.add_child(marca)
	rotulo = nome

func _ready() -> void:
	# A palavra e o trilho se refazem a cada desenho: é o que o set_pressed_no_signal pede.
	draw.connect(atualizar)
	toggled.connect(func(_ligada: bool): atualizar())
	rotulo_lbl.minimum_size_changed.connect(_arrumar)
	atualizar()
	_arrumar()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED:
		_arrumar()

func atualizar() -> void:
	var ligada := button_pressed
	var palavra := ("Ligad" if ligada else "Desligad") + terminacao
	if estado_lbl.text != palavra:
		estado_lbl.text = palavra
	var caixa := &"TrilhoChaveLigado" if ligada else &"TrilhoChave"
	if trilho.theme_type_variation != caixa:
		trilho.theme_type_variation = caixa
	pino_ligada.visible = ligada
	pino_desligada.visible = not ligada

func _peca(node: Control, pai: Control = self) -> Control:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(node)
	return node

func _pino(variacao: StringName, lugar: Vector2) -> Panel:
	var pino: Panel = _peca(Panel.new(), trilho)
	pino.theme_type_variation = variacao
	pino.position = lugar
	pino.size = Vector2(PINO, PINO)
	return pino

## O nome quebra em até duas linhas na largura que o trilho deixa, e o cartão cresce com ele.
func _arrumar() -> void:
	if not is_node_ready():
		return
	var util := size.x - 2.0 * CONTORNO - FOLGA_ESQUERDA - FOLGA_DIREITA - TRILHO.x - VAO
	if util <= 0.0:
		return
	rotulo_lbl.size.x = util
	var nome := rotulo_lbl.get_minimum_size().y
	var palavra := estado_lbl.get_minimum_size().y
	var pede := maxf(ALTURA, nome + palavra + 2.0 * (CONTORNO + FOLGA_CIMA))
	if not is_equal_approx(custom_minimum_size.y, pede):
		custom_minimum_size.y = pede
		# Um Control não encolhe sozinho quando o mínimo diminui.
		size.y = pede
	var x := CONTORNO + FOLGA_ESQUERDA
	var y := floorf((size.y - nome - palavra) / 2.0)
	rotulo_lbl.position = Vector2(x, y)
	rotulo_lbl.size = Vector2(util, nome)
	estado_lbl.position = Vector2(x, y + nome)
	estado_lbl.size = Vector2(util, palavra)
	trilho.position = Vector2(size.x - CONTORNO - FOLGA_DIREITA - TRILHO.x,
		floorf((size.y - TRILHO.y) / 2.0))
