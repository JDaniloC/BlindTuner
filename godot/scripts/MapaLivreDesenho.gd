extends RefCounted
## Desenha o MapaLivre: piso de cada lugar, paredes altas do fundo, muretas com os vãos,
## tapetes e móveis. Só arte que já existe, o resto é polígono. Sem class_name.

const Mapa := preload("res://scripts/MapaLivre.gd")
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")
const BackWall := preload("res://scripts/BackWall.gd")

## Gente parada no mapa como móvel: a primeira vista da folha.
const GENTE := {
	"helena": "res://assets/sprites/pipeline/character/helena_idle_64x320.png",
	"medica": "res://assets/sprites/pipeline/character/medica_idle_64x320.png",
}
const MADEIRA := "res://assets/sprites/pipeline/tilemap/floor_wood_atlas_64x32.png"

const PISO_Z := -100
const LAJE_Z := -101
const DETALHE_Z := -99
const TAPETE_Z := -98
const ENFEITE_Z := -97
const SOMBRA_Z := -95
const TRILHA_Z := -94

## Ladrilho em xadrez leve: [casa par, casa ímpar].
const XADREZ := {
	"consultorio": [Color("#CFDCD6"), Color("#BFD0CA")],
	"banheiro": [Color("#CFDEE4"), Color("#9DB6C2")],
	"cozinha": [Color("#D9BC8C"), Color("#BC8A5E")],
	"padaria": [Color("#CBA585"), Color("#BF9674")],
	"rua": [Color("#B7AD9C"), Color("#B1A796")],
	"praca": [Color("#C6BBA4"), Color("#B6AB94")],
	"estacao": [Color("#AEB2B8"), Color("#A7ABB1")],
}
const CALCADA := Color("#A89F8E")     # passagens abertas entre os lugares de fora
const GRAMA := [Color("#8A9B62"), Color("#83945C")]
const SOLEIRA := Color("#9A7650")
const ASFALTO := Color("#57565C")
const LASTRO := Color("#6E625A")      # o leito do trilho
const RUA_FAIXA := Rect2i(11, 10, 2, 2)
const ASFALTO_LINHAS := [10, 11]
const PLATAFORMA_LINHA := 19
const TRILHO_LINHA := 20
const PRACA_CENTRO := Vector2i(11, 18)

const MURETA_ALTURA := 22.0
const MURETA_MEIA := 0.10             # meia espessura, em fração de casa
const MURO_DENTRO := [Color("#D6C3A0"), Color("#7A5232")]   # pintura, capa de madeira
const MURO_FORA := [Color("#A8644A"), Color("#DCCBA6")]     # tijolo, capa de pedra
const BATENTE := Color("#E2B45A")

## Monta o cenário todo (menos o objetivo, os moradores e a trilha).
static func montar(chao: Node2D, cena: Node2D, g2w: Callable, manifesto: Dictionary, pools: Dictionary) -> void:
	var muros := Mapa.muretas()
	var vaos := Mapa.portas()
	for x in Mapa.TAMANHO.x - 1:
		for y in Mapa.TAMANHO.y - 1:
			_piso(chao, Vector2i(x, y), g2w, pools, muros, vaos)
	for tapete: Array in Mapa.TAPETES:
		_tapete(chao, tapete[0], tapete[1], tapete[2], g2w)
	for enfeite: Array in Mapa.ENFEITES:
		_enfeite(chao, enfeite[0], enfeite[1], enfeite[2], g2w)
	for i in range(1, Mapa.TAMANHO.x - 1):
		_parede_alta(cena, Vector2i(i, 0), g2w)
		_parede_alta(cena, Vector2i(0, i), g2w)
	for casa: Vector2i in muros:
		_mureta(cena, casa, g2w, muros, vaos)
	for movel: Dictionary in Mapa.MOVEIS:
		_movel(chao, cena, movel, g2w, manifesto)

## Marca no chão cada casa por onde a sequência passa.
static func marcar_caminho(chao: Node2D, casas: Array, g2w: Callable) -> void:
	for casa: Vector2i in casas:
		var marca := Node2D.new()
		marca.position = g2w.call(casa)
		marca.z_index = TRILHA_Z
		marca.set_meta("trail_cell", casa)
		var pts := _losango(30.0, 15.0)
		_poligono(marca, pts, Color(1.0, 0.85, 0.40, 0.70))
		pts.append(pts[0])
		var borda := Line2D.new()
		borda.points = pts
		borda.width = 2.0
		borda.default_color = Color(0.28, 0.15, 0.03, 0.85)
		marca.add_child(borda)
		chao.add_child(marca)

# --- Piso -----------------------------------------------------------------------

## De que cômodo é o material da casa; muretas e o fundo emprestam o do vizinho de dentro.
static func _material_de(casa: Vector2i, muros: Array[Vector2i]) -> String:
	var id := Mapa.comodo_de(casa)
	if not id.is_empty() or not (muros.has(casa) or casa.x == 0 or casa.y == 0):
		return id
	for passo in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		id = Mapa.comodo_de(casa + passo)
		if not id.is_empty():
			return id
	return ""

static func _piso(chao: Node2D, casa: Vector2i, g2w: Callable, pools: Dictionary,
		muros: Array[Vector2i], vaos: Array[Vector2i]) -> void:
	var centro: Vector2 = g2w.call(casa)
	var id := _material_de(casa, muros)
	var vao := vaos.has(casa)
	if not vao and (id == "quarto" or id == "sala"):
		var variante := PipelineAssets.floor_variant_for(casa.x, casa.y, pools)
		var tabua := Sprite2D.new()
		tabua.texture = load(MADEIRA)
		tabua.region_enabled = true
		tabua.region_rect = Rect2(variante.x * 64, variante.y * 32, 64, 32)
		tabua.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tabua.position = centro
		tabua.z_index = PISO_Z
		tabua.set_meta("floor_cell", casa)
		chao.add_child(tabua)
	else:
		var cor := CALCADA
		if vao:
			cor = SOLEIRA
		elif XADREZ.has(id):
			cor = XADREZ[id][(casa.x + casa.y) & 1]
		if id == "rua" and ASFALTO_LINHAS.has(casa.y):
			cor = ASFALTO
		elif id == "estacao" and casa.y == TRILHO_LINHA:
			cor = LASTRO
		elif id == "praca":
			if maxi(absi(casa.x - PRACA_CENTRO.x), absi(casa.y - PRACA_CENTRO.y)) <= 1:
				cor = Color("#A89C86")                 # o calçamento em volta do chafariz
			elif casa.x != PRACA_CENTRO.x and casa.y != PRACA_CENTRO.y:
				cor = GRAMA[(casa.x + casa.y) & 1]     # canteiros entre os dois caminhos
		var grao := float(((casa.x * 73856093) ^ (casa.y * 19349663)) & 3)
		var base := _poligono(chao, _losango(64.0, 32.0), cor.darkened(grao * 0.012))
		base.position = centro
		base.z_index = PISO_Z
		base.set_meta("floor_cell", casa)
		var junta := Line2D.new()
		var pts := _losango(64.0, 32.0)
		junta.points = PackedVector2Array([pts[0], pts[1], pts[2]])
		junta.width = 1.0
		junta.default_color = cor.darkened(0.14)
		junta.position = centro
		junta.z_index = DETALHE_Z
		chao.add_child(junta)
		if not vao:
			_detalhe(chao, casa, id, centro)
	_laje(chao, casa, centro)

## Ponto da casa em coordenadas locais: u ao longo de +x, v ao longo de +y, de -0.5 a 0.5.
static func _na_casa(u: float, v: float) -> Vector2:
	return Vector2((u - v) * 32.0, (u + v) * 16.0)

static func _faixa(chao: Node2D, centro: Vector2, u0: float, u1: float, v0: float, v1: float, cor: Color) -> void:
	var f := _poligono(chao, PackedVector2Array([
		_na_casa(u0, v0), _na_casa(u1, v0), _na_casa(u1, v1), _na_casa(u0, v1)]), cor)
	f.position = centro
	f.z_index = DETALHE_Z

static func _detalhe(chao: Node2D, casa: Vector2i, id: String, centro: Vector2) -> void:
	if id == "rua":
		if RUA_FAIXA.has_point(casa):  # faixa de pedestre
			for v in [-0.34, 0.0, 0.34]:
				_faixa(chao, centro, -0.5, 0.5, v - 0.09, v + 0.09, Color("#E9E4D6"))
		elif casa.y == ASFALTO_LINHAS[0]:
			_faixa(chao, centro, -0.3, 0.2, 0.45, 0.5, Color("#D9B24A"))  # a linha do meio
		if casa.y == ASFALTO_LINHAS[0]:
			_faixa(chao, centro, -0.5, 0.5, -0.5, -0.4, Color("#D8D0BE"))  # meio-fio
		elif casa.y == ASFALTO_LINHAS[1]:
			_faixa(chao, centro, -0.5, 0.5, 0.4, 0.5, Color("#D8D0BE"))
	elif id == "estacao":
		if casa.y == PLATAFORMA_LINHA:
			_faixa(chao, centro, -0.5, 0.5, 0.28, 0.46, Color("#E0BC3E"))
		elif casa.y == TRILHO_LINHA:
			for u in [-0.3, 0.2]:
				_faixa(chao, centro, u, u + 0.16, -0.42, 0.42, Color("#4A3426"))  # dormente
			for v in [-0.24, 0.24]:
				_faixa(chao, centro, -0.5, 0.5, v - 0.05, v + 0.05, Color("#B9BCC2"))

## Espessura do piso nas duas bordas voltadas para a câmera.
static func _laje(chao: Node2D, casa: Vector2i, centro: Vector2) -> void:
	var faces: Array = []
	if casa.y == Mapa.TAMANHO.y - 2:
		faces.append([PackedVector2Array([Vector2(-32, 0), Vector2(0, 16), Vector2(0, 26), Vector2(-32, 10)]), Color("#54381F")])
	if casa.x == Mapa.TAMANHO.x - 2:
		faces.append([PackedVector2Array([Vector2(0, 16), Vector2(32, 0), Vector2(32, 10), Vector2(0, 26)]), Color("#422C18")])
	for face: Array in faces:
		var p := _poligono(chao, face[0], face[1])
		p.position = centro
		p.z_index = LAJE_Z

static func _tapete(chao: Node2D, casas: Rect2i, cor: Color, borda: Color, g2w: Callable) -> void:
	var fim := casas.end - Vector2i.ONE
	var cantos := PackedVector2Array([
		g2w.call(casas.position) + Vector2(0, -16),
		g2w.call(Vector2i(fim.x, casas.position.y)) + Vector2(32, 0),
		g2w.call(fim) + Vector2(0, 16),
		g2w.call(Vector2i(casas.position.x, fim.y)) + Vector2(-32, 0)])
	var meio: Vector2 = (cantos[0] + cantos[2]) * 0.5
	for camada: Array in [[0.90, borda], [0.80, cor], [0.56, borda.darkened(0.12)], [0.50, cor.darkened(0.08)]]:
		var pts := PackedVector2Array()
		for canto in cantos:
			pts.append(meio.lerp(canto, camada[0]))
		_poligono(chao, pts, camada[1]).z_index = TAPETE_Z

static func _enfeite(chao: Node2D, caminho: String, casa: Vector2i, escala: float, g2w: Callable) -> void:
	var s := Sprite2D.new()
	s.texture = load(caminho)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.scale = Vector2(escala, escala)
	s.position = g2w.call(casa)
	s.z_index = ENFEITE_Z
	chao.add_child(s)

# --- Paredes ----------------------------------------------------------------------

static func _parede_alta(cena: Node2D, casa: Vector2i, g2w: Callable) -> void:
	var dentro := Vector2i(maxi(casa.x, 1), maxi(casa.y, 1))
	var id := Mapa.comodo_de(dentro)
	if id.is_empty():  # a junção de duas salas segue a anterior
		id = Mapa.comodo_de(dentro - (Vector2i(1, 0) if casa.y == 0 else Vector2i(0, 1)))
	var node := Node2D.new()
	node.position = g2w.call(casa)
	node.z_index = int(node.position.y)
	node.set_meta("wall_cell", casa)
	node.set_meta("wall_height", BackWall.HEIGHT)
	BackWall.draw(node, "y" if casa.y == 0 else "x", Mapa.comodo(id).parede, Mapa.VAOS.get(casa, ""))
	cena.add_child(node)

## Mureta baixa e fina no meio da casa, com um braço para cada lado em que ela continua;
## nos vãos, um batente mais alto mostra a passagem.
static func _mureta(cena: Node2D, casa: Vector2i, g2w: Callable,
		muros: Array[Vector2i], vaos: Array[Vector2i]) -> void:
	var cores: Array = MURO_DENTRO
	for passo in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var viz := Mapa.comodo(Mapa.comodo_de(casa + passo))
		if not viz.is_empty() and not viz.fundo:
			cores = MURO_FORA
	var node := Node2D.new()
	node.position = g2w.call(casa)
	node.z_index = int(node.position.y)
	node.set_meta("partition_cell", casa)
	var lados: Array[Vector2i] = []
	# Primeiro os braços que sobem na tela, depois os que descem.
	for passo in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]:
		var n: Vector2i = casa + passo
		var borda := n.x <= 0 or n.y <= 0 or n.x >= Mapa.TAMANHO.x - 1 or n.y >= Mapa.TAMANHO.y - 1
		if muros.has(n) or vaos.has(n) or borda:
			lados.append(passo)
	for passo in lados:
		if passo.x + passo.y < 0:
			_braco(node, passo, cores, vaos.has(casa + passo))
	_bloco(node, Vector2.ZERO, MURETA_MEIA, MURETA_ALTURA, cores[0], cores[1])
	for passo in lados:
		if passo.x + passo.y > 0:
			_braco(node, passo, cores, vaos.has(casa + passo))
	cena.add_child(node)

static func _braco(node: Node2D, passo: Vector2i, cores: Array, no_vao: bool) -> void:
	var ao_longo_de_x := passo.x != 0
	var ponta := _na_casa(passo.x * 0.5, passo.y * 0.5)
	var lado := _na_casa(0.0, MURETA_MEIA) if ao_longo_de_x else _na_casa(MURETA_MEIA, 0.0)
	var cima := Vector2(0, -MURETA_ALTURA)
	var face: Color = cores[0] if ao_longo_de_x else cores[0].darkened(0.18)
	_poligono(node, PackedVector2Array([lado, ponta + lado, ponta + lado + cima, lado + cima]), face)
	var rodape := Vector2(0, -7)
	_poligono(node, PackedVector2Array([lado, ponta + lado, ponta + lado + rodape, lado + rodape]), face.darkened(0.22))
	_poligono(node, PackedVector2Array([-lado + cima, ponta - lado + cima, ponta + lado + cima, lado + cima]), cores[1])
	if no_vao:
		_bloco(node, ponta * 0.86, MURETA_MEIA * 1.5, MURETA_ALTURA + 12.0, cores[1].darkened(0.3), BATENTE)

## Um pilar quadrado (na grade) de meia largura `meia`.
static func _bloco(node: Node2D, base: Vector2, meia: float, altura: float, cor: Color, capa: Color) -> void:
	var o := base + _na_casa(-meia, meia)
	var s := base + _na_casa(meia, meia)
	var l := base + _na_casa(meia, -meia)
	var n := base + _na_casa(-meia, -meia)
	var cima := Vector2(0, -altura)
	_poligono(node, PackedVector2Array([o, s, s + cima, o + cima]), cor)
	_poligono(node, PackedVector2Array([s, l, l + cima, s + cima]), cor.darkened(0.18))
	_poligono(node, PackedVector2Array([o + cima, s + cima, l + cima, n + cima]), capa)

# --- Móveis -----------------------------------------------------------------------

static func _movel(chao: Node2D, cena: Node2D, movel: Dictionary, g2w: Callable, manifesto: Dictionary) -> void:
	var casas := Mapa.casas_de(movel)
	var node := Node2D.new()
	node.position = (g2w.call(casas[0]) + g2w.call(casas[-1])) * 0.5
	node.z_index = int(g2w.call(casas[-1]).y)
	var id: String = movel.id
	var sprite: Sprite2D
	var pivo: Vector2
	if GENTE.has(id):
		pivo = Vector2(32, 60)
		sprite = PipelineAssets.make_prop_sprite(load(GENTE[id]), pivo, Vector2.ZERO, 0)
		sprite.region_enabled = true
		sprite.region_rect = Rect2(0, 0, 64, 64)
	else:
		var info := PipelineAssets.prop_info(id, manifesto)
		pivo = info.pivot
		sprite = PipelineAssets.make_prop_sprite(PipelineAssets.load_texture(info.path), pivo, Vector2.ZERO, 0)
	node.add_child(sprite)
	var altura := pivo.y
	if movel.has("em_cima"):
		var info := PipelineAssets.prop_info(movel.em_cima, manifesto)
		var topo: float = movel.topo
		node.add_child(PipelineAssets.make_prop_sprite(
			PipelineAssets.load_texture(info.path), info.pivot, Vector2(0, -topo), 0))
		altura = maxf(altura, topo + info.pivot.y)
	node.set_meta("movel", id)
	node.set_meta("casas", casas)
	node.set_meta("altura", altura)
	cena.add_child(node)
	var raio := 14.0 if GENTE.has(id) else minf(sprite.texture.get_width() * 0.42, 24.0)
	raio *= float(casas.size()) * 0.5 + 0.5
	chao.add_child(PipelineAssets.make_contact_shadow(node.position + Vector2(0, 1), raio, raio * 0.5, SOMBRA_Z))

# --- Miúdos -----------------------------------------------------------------------

static func _losango(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, -h * 0.5), Vector2(w * 0.5, 0), Vector2(0, h * 0.5), Vector2(-w * 0.5, 0)])

static func _poligono(pai: Node2D, pts: PackedVector2Array, cor: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = pts
	p.color = cor
	pai.add_child(p)
	return p
