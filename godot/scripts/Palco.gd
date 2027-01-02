extends Control
## Quem está na conversa, lado a lado e de frente um para o outro: o Arthur à esquerda,
## a outra pessoa à direita.
## Quem fala fica claro, à frente e um pouco mais alto; quem ouve, no escuro.

const Fala := preload("res://scripts/Fala.gd")
const Rosto := preload("res://scripts/Rosto.gd")

const PROTAGONISTA := "Arthur"
const LARGURA := 400.0  # 2,5x o retrato de 160: separados, sem o rosto ficar pequeno
## Quanto o retrato desce além do topo do painel, que o cobre.
const ATRAS := 72.0
const DESTAQUE := 24.0
const NO_ESCURO := Color(0.36, 0.36, 0.44)
const TROCA_SEC := 0.2

var _lados: Array[Rosto] = []
var _falando: Rosto
var _tween: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in 2:
		var rosto := Rosto.new()
		rosto.espelhado = i == 0
		add_child(rosto)
		_lados.append(rosto)
	resized.connect(_arrumar)

## Põe em cena a fala `indice` e devolve o retrato de quem a diz. Fala sem "quem" é um som
## da cena: os dois ficam no escuro, ouvindo, e não há retrato a devolver.
func encenar(falas: Array, indice: int) -> Rosto:
	var quem := str(falas[indice].get("quem", ""))
	var elenco := _elenco(falas, indice)
	_falando = null
	for i in _lados.size():
		var rosto := _lados[i]
		rosto.visible = i < elenco.size()
		if not rosto.visible:
			continue
		rosto.mostrar(elenco[i], _cara(falas, indice, elenco[i]))
		if elenco[i] == quem:
			_falando = rosto
	if _falando != null:
		move_child(_falando, -1)
	_arrumar()
	_iluminar()
	return _falando

## Os retratos em cena, da esquerda para a direita.
func bustos() -> Array:
	return _lados.filter(func(rosto): return rosto.visible)

func busto_de(nome: String) -> Rosto:
	for rosto in bustos():
		if rosto.quem == nome:
			return rosto
	return null

## Para que lado o nome de quem fala se alinha.
func alinhamento() -> HorizontalAlignment:
	if not _lados[1].visible:
		return HORIZONTAL_ALIGNMENT_CENTER
	return HORIZONTAL_ALIGNMENT_LEFT if _falando == _lados[0] else HORIZONTAL_ALIGNMENT_RIGHT

## O Arthur (ou quem abre uma conversa sem ele) de um lado; do outro, a última pessoa que
## falou — e, antes de ela falar, a primeira que vai falar.
func _elenco(falas: Array, indice: int) -> Array:
	var nomes := falas.map(func(f): return str(f.get("quem", ""))).filter(func(n): return n != "")
	if nomes.is_empty():
		return []
	var primeiro: String = PROTAGONISTA if PROTAGONISTA in nomes else nomes[0]
	var outro := func(nome): return nome != primeiro
	var todos := nomes.filter(outro)
	if todos.is_empty():
		return [primeiro]
	var ja_falaram := falas.slice(0, indice + 1).map(func(f): return str(f.get("quem", ""))) \
			.filter(func(n): return n != "" and n != primeiro)
	return [primeiro, todos[0] if ja_falaram.is_empty() else ja_falaram.back()]

## A cara da última fala de cada um: quem ouve não volta à expressão de antes. Quem ainda
## não falou fica neutro, ou, sem esse rosto, com o da primeira fala que vai dizer.
func _cara(falas: Array, indice: int, nome: String) -> String:
	for i in range(indice, -1, -1):
		if str(falas[i].get("quem", "")) == nome:
			return Fala.expressao(falas[i])
	if Fala.retrato(nome, Fala.EXPRESSAO_PADRAO) == null:
		for i in range(indice + 1, falas.size()):
			if str(falas[i].get("quem", "")) == nome:
				return Fala.expressao(falas[i])
	return Fala.EXPRESSAO_PADRAO

func _arrumar() -> void:
	var sozinho := not _lados[1].visible
	for i in _lados.size():
		var rosto := _lados[i]
		rosto.size = rosto.medida(LARGURA, size.y + ATRAS - DESTAQUE)
		var centro := size.x * (0.5 if sozinho else 0.25 + 0.5 * i)
		var base := size.y + ATRAS - (DESTAQUE if rosto == _falando else 0.0)
		# A margem vazia do retrato pode sair da tela; a figura, não.
		var figura := rosto.figura()
		var x := clampf(centro - rosto.size.x / 2.0, -figura.position.x, size.x - figura.end.x)
		rosto.position = Vector2(x, base - rosto.size.y)

func _iluminar() -> void:
	if _tween != null:
		_tween.kill()
	var suave := CueSettings.vision_effects_enabled and is_inside_tree()
	if suave:
		_tween = create_tween().set_parallel()
	for rosto in _lados:
		var tom := Color.WHITE if rosto == _falando else NO_ESCURO
		if suave:
			_tween.tween_property(rosto, "modulate", tom, TROCA_SEC)
		else:
			rosto.modulate = tom
