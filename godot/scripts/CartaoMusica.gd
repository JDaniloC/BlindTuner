extends "res://scripts/CartaoMemoria.gd"
## A linha de uma música dos cadernos no Diário: o selo, o título, a peça, quantas partes tem e
## quantas estão afinadas. Tocar abre e fecha as partes, e a seta diz como está. Fechada, a linha
## da próxima lembrança leva a marca dela; aberta, quem leva é a parte. Sem class_name.

const SETA := 32.0

var seta: Control
var _proxima := false

func _init(numero := "", titulo := "", peca := "", partes := 0, afinadas := 0, proxima := false) -> void:
	super(numero, titulo, peca, 0, 0, proxima)
	_proxima = proxima
	var rodape := notas_lbl.get_parent()
	for estrela in estrelas:
		rodape.remove_child(estrela)
		estrela.free()
	estrelas.clear()
	notas_lbl.text = "%d partes · %d %s" % [partes, afinadas, "afinada" if afinadas == 1 else "afinadas"]
	notas_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	seta = UiIcon.new(&"chevron", SETA)
	rodape.add_child(seta)

func abrir(aberta: bool) -> void:
	seta.glifo = &"chevron_baixo" if aberta else &"chevron"
	var marcada := _proxima and not aberta
	theme_type_variation = &"CartaoProximo" if marcada else &"CartaoMemoria"
	selo.theme_type_variation = &"SeloProximo" if marcada else &"SeloNumero"
	if etiqueta != null:
		etiqueta.visible = marcada
