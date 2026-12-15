extends Button
## Cartão ainda fechado do Diário: escuro, de contorno tracejado, com o cadeado e o que falta.
## Continua focável e tocável, para a fala dizer o que falta. O tracejado é desenhado aqui,
## porque a StyleBoxFlat não traceja. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")

const ALTURA := 96.0
const CONTORNO := 3.0
const RAIO := 16.0
const TRACO := 12.0
const VAO_DO_TRACO := 8.0
const COR_DO_TRACO := Color("#a89884")
const FOLGA := 24.0
const CADEADO := 40.0

var _cadeado: Control

func _init(texto := "") -> void:
	text = texto
	theme_type_variation = &"CartaoFechado"
	custom_minimum_size = Vector2(0, ALTURA)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cadeado = UiIcon.new(&"cadeado", CADEADO)
	add_child(_cadeado)

func _ready() -> void:
	resized.connect(_por_o_cadeado)
	_por_o_cadeado()

func _por_o_cadeado() -> void:
	_cadeado.position = Vector2(FOLGA, floorf((size.y - CADEADO) / 2.0))

func _draw() -> void:
	var beira := Rect2(Vector2.ZERO, size).grow(-CONTORNO / 2.0)
	var volta := PackedVector2Array()
	var raio := RAIO - CONTORNO / 2.0
	# Os quatro cantos, no sentido do relógio a partir do de cima à direita.
	for canto: Array in [[Vector2(beira.end.x - raio, beira.position.y + raio), -90.0],
			[beira.end - Vector2(raio, raio), 0.0],
			[Vector2(beira.position.x + raio, beira.end.y - raio), 90.0],
			[beira.position + Vector2(raio, raio), 180.0]]:
		for i in 7:
			volta.append(canto[0] + Vector2.from_angle(deg_to_rad(float(canto[1]) + i * 15.0)) * raio)
	volta.append(volta[0])
	_tracejar(volta)

## Anda pela linha alternando traço e vão, sem recomeçar a cada canto.
func _tracejar(linha: PackedVector2Array) -> void:
	var traco := PackedVector2Array([linha[0]])
	var pintando := true
	var resta := TRACO
	for i in range(1, linha.size()):
		var de := linha[i - 1]
		var ate := linha[i]
		var comprimento := de.distance_to(ate)
		var andado := 0.0
		while andado < comprimento:
			var passo := minf(resta, comprimento - andado)
			andado += passo
			resta -= passo
			var ponto := de.lerp(ate, andado / comprimento)
			if pintando:
				traco.append(ponto)
			if resta <= 0.0:
				if pintando:
					draw_polyline(traco, COR_DO_TRACO, CONTORNO, true)
				pintando = not pintando
				resta = TRACO if pintando else VAO_DO_TRACO
				traco = PackedVector2Array([ponto])
	if pintando and traco.size() > 1:
		draw_polyline(traco, COR_DO_TRACO, CONTORNO, true)
