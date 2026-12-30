extends Control
## A dica da Helena: um contorno grosso em volta do controle certo, e onde ele fica, por
## extenso. Só desenha: o toque continua sendo do controle. Sem class_name (usar por preload).

const Modos := preload("res://scripts/InputModeSettings.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")
const NOME := "DicaDestaque"
const TINTA_PX := 16.0
const AMBAR_PX := 8.0
## Na ordem de NoteMapping as oito de movimento começam no alto e seguem o relógio.
const LADOS := ["em cima", "em cima, à direita", "à direita", "embaixo, à direita", "embaixo",
	"embaixo, à esquerda", "à esquerda", "em cima, à esquerda"]
const PALAVRAS := {"interagir": "Usar", "pegar": "Pegar", "correr": "Correr", "pular": "Pular"}
## Quanto o anel da dica passa do botão de ação.
const FOLGA_ACAO := 10.0
## Meia altura da faixa no braço: a fita de posição tem 12 e o dedo precisa de folga.
const MEIA_MARCA := 24.0

var pontos := PackedVector2Array()

static func onde_fica(nota: String, modo: int) -> String:
	var cromatico: int = NoteMapping.chromatic_index_for(nota)
	match modo:
		Modos.Mode.PIANO:
			var preta := nota.contains("s")
			var numero := 0
			for i in range(cromatico + 1):
				if NoteMapping.note_key_at(i).contains("s") == preta:
					numero += 1
			return "No piano, a tecla %s número %d, contando da esquerda." % [
				"preta" if preta else "branca", numero]
		Modos.Mode.PITCH_SCROLL:
			return "No braço, a marca %d de %d, contando de cima." % [cromatico + 1, NoteMapping.NOTES.size()]
	if NoteMapping.is_action_note(nota):
		return "É o botão %s." % PALAVRAS[NoteMapping.action_id_for(nota)]
	return "Na roda, %s." % LADOS[cromatico]

## Põe o contorno no controle do modo ativo e devolve o nó (filho dele, some com ele).
static func por(nota: String, modo: int, roda: Control, acoes: Control, piano: Control,
		braco: Control) -> Control:
	var destaque: Control = load("res://scripts/DicaDestaque.gd").new()
	destaque.name = NOME
	destaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pai: CanvasItem
	match modo:
		Modos.Mode.PIANO:
			pai = piano
			destaque.pontos = _tecla(piano, piano._button_notes.find(nota))
		Modos.Mode.PITCH_SCROLL:
			pai = braco
			var y: float = braco._y_for_frequency(float(NoteMapping.NOTES[nota]["freq"]))
			var largura: float = braco.NECK_WIDTH + 16.0
			destaque.pontos = _retangulo(Rect2((braco.BOARD_SIZE.x - largura) * 0.5, y - MEIA_MARCA,
				largura, MEIA_MARCA * 2.0))
		_:
			if NoteMapping.is_action_note(nota):
				pai = acoes
				var botao: Button = acoes._buttons[acoes._button_notes.find(nota)]
				destaque.pontos = _circulo(botao.position + botao.size * 0.5, botao.size.x * 0.5 + FOLGA_ACAO)
			else:
				pai = roda._slices_root
				destaque.pontos = roda._build_slice_polygon(roda._slice_note_keys.find(nota))
	pai.add_child(destaque)
	if pai == acoes:
		# Atrás dos botões: o anel aparece em volta e o adesivo com o nome continua inteiro.
		pai.move_child(destaque, 0)
	elif pai != piano and pai != braco:
		# Na roda, por cima das fatias e debaixo da seta, do nome e da mão.
		pai.move_child(destaque, roda._slice_icons[0].get_index())
	return destaque

## A tecla como se vê: a branca perde os pedaços que as pretas cobrem.
static func _tecla(piano: Control, indice: int) -> PackedVector2Array:
	var tecla: Button = piano._buttons[indice]
	var r := Rect2(tecla.position, tecla.size)
	if piano._button_notes[indice].contains("s"):
		return _retangulo(r)
	var esquerda := r.position.x
	var direita := r.end.x
	var fundo := r.position.y
	for i in range(piano._buttons.size()):
		if not piano._button_notes[i].contains("s"):
			continue
		var preta := Rect2(piano._buttons[i].position, piano._buttons[i].size)
		if preta.end.x <= r.position.x or preta.position.x >= r.end.x:
			continue
		fundo = preta.end.y
		if preta.get_center().x < r.get_center().x:
			esquerda = preta.end.x
		else:
			direita = preta.position.x
	var pontos := PackedVector2Array()
	for ponto: Vector2 in [Vector2(esquerda, r.position.y), Vector2(direita, r.position.y),
			Vector2(direita, fundo), Vector2(r.end.x, fundo), r.end, Vector2(r.position.x, r.end.y),
			Vector2(r.position.x, fundo), Vector2(esquerda, fundo)]:
		if pontos.is_empty() or not pontos[-1].is_equal_approx(ponto):
			pontos.append(ponto)
	if pontos[-1].is_equal_approx(pontos[0]):
		pontos.remove_at(pontos.size() - 1)
	return pontos

static func _retangulo(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y)])

static func _circulo(centro: Vector2, raio: float) -> PackedVector2Array:
	var volta := PackedVector2Array()
	for i in range(32):
		volta.append(centro + Vector2.from_angle(TAU * i / 32.0) * raio)
	return volta

## Tinta por fora e âmbar por dentro: aparece sobre papel, sobre as cores das notas e no escuro.
func _draw() -> void:
	if pontos.size() < 3:
		return
	var volta := pontos.duplicate()
	volta.append(pontos[0])
	volta.append(pontos[1])  # fecha o canto do começo
	draw_polyline(volta, HudPalette.INK, TINTA_PX, true)
	draw_polyline(volta, HudPalette.AMBER, AMBAR_PX, true)
