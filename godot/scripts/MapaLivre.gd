extends RefCounted
## O mapa grande da Prática Livre: os ambientes das fases ligados por portas. Aqui só os
## dados (cômodos, portas, móveis, moradores, sequências); quem desenha é o
## MapaLivreDesenho. Sem class_name (usar por preload).
##
## Três fileiras de três cômodos de 6x6, separados por uma casa de mureta. Os cômodos de
## dentro ficam no fundo (paredes altas), a cidade na frente:
##            x 1..6      x 8..13    x 15..20
##  y 1..6    quarto      sala       consultório
##  y 8..13   banheiro    rua        padaria
##  y 15..20  cozinha     praça      estação

const TAMANHO := Vector2i(22, 22)
const TEMA := "quarto"

## Uma entrada por sequência: onde começa, onde termina e o som do objetivo. As três
## jogam no mesmo mapa; o id muda só para o início e o fim acompanharem.
const SEQUENCIAS := {
	"livre_curto": { "inicio": Vector2i(1, 6), "fim": Vector2i(6, 1), "som": "radio" },
	"livre_medio": { "inicio": Vector2i(6, 19), "fim": Vector2i(1, 12), "som": "drip" },
	"livre_longo": { "inicio": Vector2i(15, 13), "fim": Vector2i(6, 4), "som": "music_box" },
}

## `fundo`: tem parede alta atrás. `parede`: [pintura, lambri] dessa parede.
const COMODOS: Array = [
	{ "id": "quarto", "casas": Rect2i(1, 1, 6, 6), "fundo": true, "parede": [Color("#8E9C8A"), Color("#6E4A2C")] },
	{ "id": "sala", "casas": Rect2i(8, 1, 6, 6), "fundo": true, "parede": [Color("#C08E62"), Color("#6B4A30")] },
	{ "id": "consultorio", "casas": Rect2i(15, 1, 6, 6), "fundo": true, "parede": [Color("#AFC6C2"), Color("#5E7A7C")] },
	{ "id": "banheiro", "casas": Rect2i(1, 8, 6, 6), "fundo": true, "parede": [Color("#A8BECB"), Color("#56707F")] },
	{ "id": "rua", "casas": Rect2i(8, 8, 6, 6), "fundo": false },
	{ "id": "padaria", "casas": Rect2i(15, 8, 6, 6), "fundo": false },
	{ "id": "cozinha", "casas": Rect2i(1, 15, 6, 6), "fundo": true, "parede": [Color("#D2A86A"), Color("#7A5232")] },
	{ "id": "praca", "casas": Rect2i(8, 15, 6, 6), "fundo": false },
	{ "id": "estacao", "casas": Rect2i(15, 15, 6, 6), "fundo": false },
]

## Vãos de duas casas. Entre os lugares ao ar livre não há mureta: a passagem é aberta.
const PORTAS: Array = [
	[Vector2i(7, 4), Vector2i(7, 5)],    # quarto | sala
	[Vector2i(2, 7), Vector2i(3, 7)],    # quarto | banheiro
	[Vector2i(10, 7), Vector2i(11, 7)],  # sala | rua (a porta da frente)
	[Vector2i(17, 7), Vector2i(18, 7)],  # consultório | padaria
	[Vector2i(3, 14), Vector2i(4, 14)],  # banheiro | cozinha
	[Vector2i(7, 17), Vector2i(7, 18)],  # cozinha | praça (o quintal)
]

## Trechos retos de mureta (pontas inclusive). As portas abrem vãos neles.
const MURETAS: Array = [
	[Vector2i(7, 1), Vector2i(7, 20)],
	[Vector2i(14, 1), Vector2i(14, 7)],
	[Vector2i(1, 7), Vector2i(20, 7)],
	[Vector2i(1, 14), Vector2i(7, 14)],
]

## Janelas e portas desenhadas nas paredes altas: { casa do fundo: "janela" | "porta" }.
const VAOS := {
	Vector2i(3, 0): "janela", Vector2i(0, 5): "porta",        # quarto
	Vector2i(9, 0): "janela",                                  # sala
	Vector2i(17, 0): "janela", Vector2i(18, 0): "janela",      # consultório
	Vector2i(0, 11): "janela",                                 # banheiro
	Vector2i(0, 17): "janela", Vector2i(0, 20): "porta",       # cozinha
}

## Móveis. `lado`: casas que ocupa; `em_cima`: objeto pousado nele, a `topo` pixels do chão.
## Os de ANTIGAS vêm
## dos sprites antigos; "helena" é a personagem; os demais vêm do pipeline (manifest).
const MOVEIS: Array = [
	# quarto: armário e cabides na parede do fundo, cama encostada à esquerda
	{ "id": "wardrobe", "casa": Vector2i(1, 1) },
	{ "id": "mirror", "casa": Vector2i(2, 1) },
	{ "id": "coat_rack", "casa": Vector2i(4, 1) },
	{ "id": "dresser", "casa": Vector2i(5, 1), "em_cima": "radio", "topo": 30 },
	{ "id": "bed_single", "casa": Vector2i(1, 3), "lado": Vector2i(2, 1) },
	{ "id": "bau_antigo", "casa": Vector2i(6, 6), "em_cima": "blanket_folded", "topo": 17 },
	# sala de música
	{ "id": "telefone_mesa", "casa": Vector2i(8, 1) },
	{ "id": "piano_fechado", "casa": Vector2i(10, 1) },
	{ "id": "helena", "casa": Vector2i(11, 1) },
	{ "id": "estante_partituras", "casa": Vector2i(12, 1) },
	{ "id": "violoncelo_apoio", "casa": Vector2i(13, 1) },
	{ "id": "armchair", "casa": Vector2i(13, 4) },
	{ "id": "toca_fitas", "casa": Vector2i(8, 2) },
	{ "id": "obst_vaso", "casa": Vector2i(8, 6) },
	# consultório: espera à esquerda, exame no meio, a mesa no fundo
	{ "id": "obst_vaso", "casa": Vector2i(15, 1) },
	{ "id": "quadro_optometrico", "casa": Vector2i(16, 1) },
	{ "id": "mesa_medico", "casa": Vector2i(19, 1) },
	{ "id": "relogio_pedestal", "casa": Vector2i(20, 1) },
	{ "id": "cadeiras_espera", "casa": Vector2i(15, 3) },
	{ "id": "cadeiras_espera", "casa": Vector2i(15, 4) },
	{ "id": "foroptero", "casa": Vector2i(17, 3) },
	{ "id": "cadeira_exame", "casa": Vector2i(18, 3) },
	{ "id": "gaveta_laudo", "casa": Vector2i(18, 1) },
	# banheiro
	{ "id": "banheira", "casa": Vector2i(1, 9), "lado": Vector2i(1, 2) },
	{ "id": "obst_banqueta", "casa": Vector2i(1, 11) },
	{ "id": "pia", "casa": Vector2i(4, 8) },
	{ "id": "mirror", "casa": Vector2i(5, 8) },
	{ "id": "vaso_sanitario", "casa": Vector2i(6, 8) },
	{ "id": "obst_vaso", "casa": Vector2i(6, 13) },
	# cozinha: bancada na parede, mesa posta no meio
	{ "id": "relogio_pedestal", "casa": Vector2i(1, 15) },
	{ "id": "bancada_cozinha", "casa": Vector2i(1, 16) },
	{ "id": "bancada_cozinha", "casa": Vector2i(1, 17) },
	{ "id": "bancada_cozinha", "casa": Vector2i(1, 18) },
	{ "id": "cafeteira_xicara", "casa": Vector2i(1, 19) },
	{ "id": "obst_sacos", "casa": Vector2i(1, 20) },
	{ "id": "obst_cadeira", "casa": Vector2i(2, 18) },
	{ "id": "mesa_jantar", "casa": Vector2i(3, 18) },
	{ "id": "obst_cadeira", "casa": Vector2i(4, 18) },
	{ "id": "obst_vaso", "casa": Vector2i(6, 15) },
	# rua
	{ "id": "portao_casa", "casa": Vector2i(9, 8) },
	{ "id": "obst_canteiro", "casa": Vector2i(13, 8) },
	{ "id": "obst_lixeira", "casa": Vector2i(8, 12) },
	{ "id": "semaforo_sonoro", "casa": Vector2i(13, 12) },
	{ "id": "obst_frade", "casa": Vector2i(8, 13) },
	{ "id": "obst_frade", "casa": Vector2i(13, 13) },
	# padaria
	{ "id": "obst_sacos", "casa": Vector2i(15, 10) },
	{ "id": "balcao_padaria", "casa": Vector2i(16, 8) },
	{ "id": "banca_alberto", "casa": Vector2i(20, 8) },
	{ "id": "caixa_frutas", "casa": Vector2i(20, 9) },
	{ "id": "caixa_frutas", "casa": Vector2i(20, 10) },
	{ "id": "obst_barril", "casa": Vector2i(19, 8) },
	{ "id": "cafeteira_xicara", "casa": Vector2i(20, 12) },
	# praça
	{ "id": "obst_canteiro", "casa": Vector2i(8, 15) },
	{ "id": "banco_praca", "casa": Vector2i(10, 15) },
	{ "id": "banco_praca", "casa": Vector2i(11, 15) },
	{ "id": "obst_canteiro", "casa": Vector2i(13, 15) },
	{ "id": "chafariz", "casa": Vector2i(11, 18) },
	{ "id": "banco_praca", "casa": Vector2i(13, 18) },
	{ "id": "obst_canteiro", "casa": Vector2i(8, 20) },
	{ "id": "obst_canteiro", "casa": Vector2i(13, 20) },
	# estação: bancos virados para o trem
	{ "id": "banco_estacao", "casa": Vector2i(16, 15) },
	{ "id": "banco_estacao", "casa": Vector2i(17, 15) },
	{ "id": "relogio_estacao", "casa": Vector2i(20, 15) },
	{ "id": "placa_partidas", "casa": Vector2i(20, 17) },
	{ "id": "poste_altofalante", "casa": Vector2i(18, 15) },
	{ "id": "carrinho_bagagem", "casa": Vector2i(18, 18) },
	{ "id": "mala_viagem", "casa": Vector2i(19, 18) },
	{ "id": "vagao_porta", "casa": Vector2i(16, 20), "lado": Vector2i(3, 1) },
]

## Arte de fora do pipeline: [caminho, pivô no centro da pegada].
const ANTIGAS := {
	"banheira": ["res://assets/sprites/furniture/bathtub_retro_80x64.png", Vector2(40, 46)],
	"pia": ["res://assets/sprites/furniture/sink_bathroom_48x48.png", Vector2(24, 36)],
	"vaso_sanitario": ["res://assets/sprites/furniture/toilet_retro_32x48.png", Vector2(16, 38)],
	"balcao_padaria": ["res://assets/sprites/props/bakery_counter_64x48.png", Vector2(31, 28)],
	"chafariz": ["res://assets/sprites/props/fountain_stone_64x64.png", Vector2(32, 46)],
}

## Tapetes: só desenho, não bloqueiam. [casas, cor, cor da borda].
const TAPETES: Array = [
	[Rect2i(3, 3, 3, 3), Color("#7E4B3A"), Color("#D9B26A")],     # quarto
	[Rect2i(9, 2, 4, 4), Color("#35586B"), Color("#D8C08C")],     # sala
	[Rect2i(2, 17, 3, 4), Color("#8F5A3C"), Color("#E3C48B")],    # cozinha
]

## Miudezas rentes ao chão: [sprite, casa, escala].
const ENFEITES: Array = [
	["res://assets/sprites/obstacles/slippers_floor_36x32.png", Vector2i(3, 4), 0.55],
	["res://assets/sprites/obstacles/bath_mat_48x32.png", Vector2i(2, 10), 1.0],
]

## Moradores, no formato de `mobs_data` das fases. `escala`: os bichos das fases são
## desenhados grandes; num cômodo mobiliado eles precisam do tamanho dos móveis.
const MORADORES: Array = [
	{ "type": "cat", "grid": Vector2i(12, 4), "name": "Mimi", "escala": 0.625 },
	{ "type": "canary", "grid": Vector2i(2, 15), "name": "Piu", "escala": 0.72 },
	{ "type": "dog", "grid": Vector2i(9, 12), "name": "Thor", "escala": 0.67 },
	{ "type": "postman", "grid": Vector2i(10, 11), "name": "Tiago", "escala": 0.75 },
	{ "type": "baker", "grid": Vector2i(15, 8), "name": "Seu Alberto" },
	{ "type": "pedestrian", "grid": Vector2i(18, 11), "name": "Dona Rosa" },
	{ "type": "pigeon", "grid": Vector2i(10, 17), "name": "Pombo", "escala": 0.67 },
	{ "type": "pigeon", "grid": Vector2i(12, 19), "name": "Pombo", "escala": 0.67 },
	{ "type": "pigeon", "grid": Vector2i(9, 19), "name": "Pombo", "escala": 0.67 },
]

static func e_livre(map_id: String) -> bool:
	return SEQUENCIAS.has(map_id)

static func comodo(id: String) -> Dictionary:
	for c: Dictionary in COMODOS:
		if c.id == id:
			return c
	return {}

## O cômodo em que a casa está; "" nas muretas, portas e passagens abertas.
static func comodo_de(casa: Vector2i) -> String:
	for c: Dictionary in COMODOS:
		if c.casas.has_point(casa):
			return c.id
	return ""

static func portas() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for porta: Array in PORTAS:
		for casa: Vector2i in porta:
			out.append(casa)
	return out

static func muretas() -> Array[Vector2i]:
	var vaos := portas()
	var out: Array[Vector2i] = []
	for trecho: Array in MURETAS:
		var passo: Vector2i = (trecho[1] - trecho[0]).sign()
		var casa: Vector2i = trecho[0]
		while true:
			if not vaos.has(casa) and not out.has(casa):
				out.append(casa)
			if casa == trecho[1]:
				break
			casa += passo
	return out

static func casas_de(movel: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lado: Vector2i = movel.get("lado", Vector2i.ONE)
	for x in lado.x:
		for y in lado.y:
			out.append(movel.casa + Vector2i(x, y))
	return out

## Tudo que bloqueia por dentro do mapa (a borda o Playground já fecha).
static func paredes() -> Array:
	var out: Array = []
	out.append_array(muretas())
	for movel: Dictionary in MOVEIS:
		out.append_array(casas_de(movel))
	return out
