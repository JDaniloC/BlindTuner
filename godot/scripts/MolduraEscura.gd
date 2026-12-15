extends RefCounted
## A moldura das telas escuras dos menus (Diário, Ajustes, Cores e Créditos): o fundo chapado
## até a borda, a coluna de 720 no meio com as folgas do aparelho, o Voltar redondo, o título e
## a lista que rola. Sem class_name (usar por preload).

const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const BotaoVoltar := preload("res://scripts/BotaoVoltar.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")

const LARGURA := 720.0
## Onde a lista começa e termina na coluna: o conteúdo fica em 48..672 e a barra em 692.
const LISTA_DE := 40.0
const LISTA_ATE := 704.0
## O vão entre o Voltar e o que vem depois dele: o título à direita e o primeiro bloco embaixo.
const VAO := 16.0
## O título começa 16 depois do disco, tem a altura dele e vai até onde a lista vai.
const TITULO := Rect2(BotaoVoltar.CANTO_X + BotaoVoltar.LADO + VAO, BotaoVoltar.CANTO_Y,
	LISTA_ATE - (BotaoVoltar.CANTO_X + BotaoVoltar.LADO + VAO), BotaoVoltar.LADO)
## O primeiro bloco da tela (abas, segmentos ou a lista) fica a 16 da base do disco.
const PRIMEIRO_BLOCO_EM := BotaoVoltar.CANTO_Y + BotaoVoltar.LADO + VAO
## O título é de uma linha. Se ela não couber na caixa (com este respiro até a borda da lista), o
## corpo cai de 56 para este, que é o corpo do TituloFolha. Hoje só o "Diário de memórias" cai.
const TITULO_MENOR := 48
const TITULO_RESPIRO := 8.0

var voltar: Button
var titulo_lbl: Label
var coluna: Control
var lista: ListaArrastavel

## `conteudo_em` é a altura, na tela de 1280, do primeiro item da lista.
static func montar(tela: Control, titulo: String, conteudo_em := PRIMEIRO_BLOCO_EM) -> RefCounted:
	var moldura = new()
	moldura._montar(tela, titulo, conteudo_em)
	return moldura

func _montar(tela: Control, titulo: String, conteudo_em: float) -> void:
	var fundo := PanelContainer.new()
	fundo.theme_type_variation = &"TelaEscura"
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.add_child(fundo)

	var recuos := FolhaInferior.recuos(tela.get_viewport_rect().size)
	coluna = Control.new()
	coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coluna.anchor_left = 0.5
	coluna.anchor_right = 0.5
	coluna.anchor_bottom = 1.0
	coluna.offset_left = -LARGURA / 2.0
	coluna.offset_right = LARGURA / 2.0
	coluna.offset_top = recuos.x
	coluna.offset_bottom = -recuos.y
	# Dentro do fundo, para o que está na coluna estar de fato sobre o escuro. O nó do meio
	# existe porque o PanelContainer estica o filho e desfaria as âncoras da coluna.
	var area := Control.new()
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo.add_child(area)
	area.add_child(coluna)

	voltar = BotaoVoltar.new()
	coluna.add_child(voltar)

	titulo_lbl = Label.new()
	titulo_lbl.text = titulo
	titulo_lbl.theme_type_variation = &"TituloPapel"
	titulo_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Uma linha só, no corpo do tema; o corpo só cai se a linha não couber na caixa.
	titulo_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	titulo_lbl.position = TITULO.position
	titulo_lbl.size = TITULO.size
	coluna.add_child(titulo_lbl)
	var fonte := titulo_lbl.get_theme_font("font")
	var corpo := titulo_lbl.get_theme_font_size("font_size")
	if fonte.get_string_size(titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, corpo).x > TITULO.size.x - TITULO_RESPIRO:
		titulo_lbl.add_theme_font_size_override("font_size", TITULO_MENOR)

	lista = ListaArrastavel.new()
	lista.anchor_bottom = 1.0
	lista.offset_left = LISTA_DE
	lista.offset_right = LISTA_ATE
	lista.offset_top = conteudo_em - FocusRing.OUTSET
	coluna.add_child(lista)
