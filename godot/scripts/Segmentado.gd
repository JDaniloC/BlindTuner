extends GridContainer
## Escolha de um entre poucos: botões de 96 num ButtonGroup, em linha ou em grade. O ativo é o
## botão ligado, e a variação do tema diz as cores. `escolhido` sai quando quem joga troca de
## opção; marcar por código não o emite. Sem class_name (usar por preload).

signal escolhido(indice: int)

const LADO := 96.0

var botoes: Array[Button] = []
var selecionado := 0

func _init(itens: Array = [], colunas := 0, variacao: StringName = &"Segmento", vao := 8) -> void:
	columns = colunas if colunas > 0 else maxi(1, itens.size())
	add_theme_constant_override("h_separation", vao)
	add_theme_constant_override("v_separation", vao)
	var grupo := ButtonGroup.new()
	for i in itens.size():
		var botao := Button.new()
		botao.text = itens[i]
		botao.theme_type_variation = variacao
		botao.toggle_mode = true
		botao.button_group = grupo
		botao.custom_minimum_size = Vector2(LADO, LADO)
		botao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		botao.set_pressed_no_signal(i == 0)
		botao.toggled.connect(_ao_alternar.bind(i))
		add_child(botao)
		botoes.append(botao)

func selecionar(indice: int) -> void:
	if indice < 0 or indice >= botoes.size():
		return
	selecionado = indice
	for i in botoes.size():
		botoes[i].set_pressed_no_signal(i == indice)

func _ao_alternar(ligado: bool, indice: int) -> void:
	if not ligado or indice == selecionado:
		return
	selecionado = indice
	escolhido.emit(indice)
