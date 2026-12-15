extends Control
## Os créditos: o que as licenças pedem e as peças do jogo. O texto das licenças é o de
## assets/ui/NOTICE.md, escrito aqui porque o .md não vai no pacote. As peças e os compositores
## saem do catálogo, com os nomes como estão lá.
##
## Cada cartão recebe o foco: sem toque, as setas passam de um ao outro, a lista acompanha e o
## cartão é lido.

signal closed

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const MolduraEscura := preload("res://scripts/MolduraEscura.gd")
const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const FocoPreso := preload("res://scripts/FocoPreso.gd")
const TextoPeca := preload("res://scripts/TextoPeca.gd")

const TITULO := "Créditos"
## De cada licença: o nome e, embaixo, o que ela pede que se diga.
const LICENCAS: Array = [
	["Complete UI Essential Pack",
		"de Crusenho Agus Hennihuno",
		"Creative Commons Attribution 4.0 (CC BY 4.0). Arquivos copiados sem modificação de pixel.",
		"https://creativecommons.org/licenses/by/4.0/",
		"https://crusenho.itch.io"],
	["Material Symbols",
		"do Google",
		"Licença Apache 2.0. Alterações: cor branca injetada e tamanho 96.",
		"https://www.apache.org/licenses/LICENSE-2.0",
		"https://fonts.google.com/icons"],
]

var _close_btn: Button
var _scroll: ListaArrastavel
## Um cartão por peça, na ordem do catálogo.
var _pecas: Array[Control] = []

## Um cartão de papel: o título e as linhas de apoio.
class Cartao extends PanelContainer:
	func _init(linhas: Array, apoio: StringName) -> void:
		theme_type_variation = &"CartaoPapel"
		focus_mode = Control.FOCUS_ALL
		var coluna := VBoxContainer.new()
		coluna.add_theme_constant_override("separation", 6)
		add_child(coluna)
		for i in linhas.size():
			var linha := Label.new()
			linha.text = linhas[i]
			if i > 0:
				linha.theme_type_variation = apoio
			linha.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			coluna.add_child(linha)
		var fala := ". ".join(linhas.map(func(t: String): return t.trim_suffix("."))) + "."
		focus_entered.connect(func():
			queue_redraw()
			AccessibleAnnouncer.announce("focus", fala)
		)
		focus_exited.connect(queue_redraw)

	## O painel não desenha o anel sozinho; o de toque fica escondido, como nos botões.
	func _draw() -> void:
		if has_focus(true):
			draw_style_box(get_theme_stylebox("focus", &"Button"), Rect2(Vector2.ZERO, size))

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var moldura := MolduraEscura.montar(self, TITULO)
	_close_btn = moldura.voltar
	_close_btn.pressed.connect(handle_go_back)
	_scroll = moldura.lista

	_secao("Interface")
	for licenca: Array in LICENCAS:
		_scroll.conteudo.add_child(Cartao.new(licenca, &"Legenda"))
	_secao("Músicas")
	_montar_pecas()

	add_child(FocoPreso.new())
	_apresentar.call_deferred()

func _apresentar() -> void:
	_close_btn.grab_focus()
	AccessibleAnnouncer.announce("focus", "%s." % TITULO)

## Uma peça tocada em várias cenas aparece uma vez.
func _montar_pecas() -> void:
	var vistas: Array = []
	for lvl in LevelCatalog.ALL:
		var peca := [TextoPeca.sem_quebra(lvl.song_title), TextoPeca.sem_quebra(lvl.composer)]
		if peca in vistas:
			continue
		vistas.append(peca)
		var cartao := Cartao.new(peca, &"Legenda")
		_pecas.append(cartao)
		_scroll.conteudo.add_child(cartao)

func _secao(nome: String) -> void:
	var folga := MarginContainer.new()
	folga.add_theme_constant_override("margin_top", 8)
	var titulo := Label.new()
	titulo.text = nome
	titulo.theme_type_variation = &"RotuloPapel80"
	folga.add_child(titulo)
	_scroll.conteudo.add_child(folga)

func handle_go_back() -> void:
	closed.emit()
	queue_free()
