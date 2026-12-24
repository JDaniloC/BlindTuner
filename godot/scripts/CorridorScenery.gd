extends RefCounted
## Que objeto ocupa cada casa fechada do corredor. Cada cenário tem o seu conjunto
## (o campo "Cenário" de docs/story.md); a escolha sai da própria casa, então o lugar é
## o mesmo toda vez. Sem `class_name`, como PipelineAssets.
##
## Os nomes são ids do manifest.json do pipeline. O bueiro não entra em conjunto nenhum:
## é o perigo que se salta e quem o põe é a melodia.

## As casas da frente só levam os baixos: com dois deles o piso vira um xadrez. No quarto e
## na sala, o cobertor dobrado (um móvel do pipeline) é o terceiro, e o menos claro.
## Estudo, corredor e escritório: partituras, banquinho com metrônomo, programas.
const ESTUDO := ["obst_partituras", "obst_caixa", "blanket_folded", "obst_banqueta", "obst_cadeira"]
## Cozinha e entrada ao entardecer (a pasta de partituras onde a receita caiu), com as
## compras ainda no chão.
const COZINHA := ["obst_caixa", "obst_caixote", "obst_partituras", "obst_sacos", "obst_vaso",
	"obst_cadeira"]
## Os cadernos usam o conjunto da casa conforme o tema do cômodo (cobertor dobrado: toalha).
const SALA := ["obst_caixa", "blanket_folded", "obst_partituras", "obst_vaso", "obst_cadeira"]
const BANHEIRO := ["blanket_folded", "obst_caixa", "obst_vaso", "obst_banqueta"]
const CALCADA := ["obst_canteiro", "obst_frade", "obst_lixeira", "obst_vaso"]
const PORAO := ["obst_caixa", "obst_partituras", "obst_sacos", "obst_fitas", "obst_banqueta",
	"obst_cadeira"]
const PRACA := ["obst_canteiro", "obst_frade", "obst_lixeira"]
const MERCEARIA := ["obst_caixote", "obst_sacos", "obst_barril"]

const BY_MAP := {
	"casa_estudio": ESTUDO,            # 1.1
	"quarto_lullaby": ESTUDO,          # 1.2
	"casa_cozinha": COZINHA,           # 1.3
	# Prática Livre
	"quarto": ESTUDO,
	"sala": COZINHA,
	"jardim_portao": CALCADA,          # 2.1
	"estudio_conservatorio": PORAO,    # 2.2
	"praca_chafariz": PRACA,           # 2.3
	"padaria_calcada": MERCEARIA,      # 2.4
	# Ato III: tela preta. Só aparecem com os efeitos de visão desligados.
	"largo_matriz": CALCADA,
	"estacao_plataforma": PRACA,
	"teatro_palco": PORAO,
}
const BY_THEME := { "quarto": ESTUDO, "sala": SALA, "banheiro": BANHEIRO }

## Casas logo atrás, na tela, de uma casa: acima dela e nos dois lados de cima.
const BEHIND := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1)]
## Altura em px acima do centro da casa. Até LOW_PX não tapa quem está logo atrás;
## até FLAT_PX também não tapa a boca de um bueiro.
const LOW_PX := 27
const FLAT_PX := 22
## Redondos, de borda cinza: colados no bueiro, disputam o olho com a boca.
const LIKE_THE_MOUTH := ["obst_canteiro"]
## Baixos, mas largos: logo à frente de um bueiro, a beirada entra na boca.
const WIDE := ["obst_partituras"]
## Vizinhas na tela e quanto pesa repetir nelas o mesmo objeto: as que encostam mais,
## mais; as da mesma linha ficam a uma casa inteira de distância.
const NEIGHBOURS := {
	Vector2i(1, 0): 4, Vector2i(-1, 0): 4, Vector2i(0, 1): 4, Vector2i(0, -1): 4,
	Vector2i(1, 1): 4, Vector2i(-1, -1): 4, Vector2i(1, -1): 1, Vector2i(-1, 1): 1,
}

static func ids_for(map) -> Array:
	return BY_MAP.get(map.id, BY_THEME.get(map.theme_id, ESTUDO))

## O mais alto que cabe em `cell`. `watched`: casas onde Arthur pisa ou há um bicho.
static func height_limit(cell: Vector2i, watched: Dictionary, holes: Dictionary) -> float:
	var limit := INF
	for offset: Vector2i in BEHIND:
		if holes.has(cell + offset):
			return FLAT_PX
		if watched.has(cell + offset):
			limit = LOW_PX
	return limit

## { casa: id }. `heights`: { id: altura acima do centro da casa }, na ordem do conjunto.
static func choose(cells: Array, watched: Dictionary, holes: Dictionary, heights: Dictionary) -> Dictionary:
	var order := _walk_order(cells)
	var chosen := {}
	# A primeira volta distribui; as outras só trocam onde ainda sobrou repetição.
	for _round in range(3):
		for cell: Vector2i in order:
			var pool := _pool(cell, watched, holes, heights)
			var turn: int = ((cell.x * 73856093) ^ (cell.y * 19349663)) & 0x7fffffff
			var best: String = chosen.get(cell, "")
			var best_score := 1000 if best.is_empty() else _repetition(cell, best, chosen)
			for i in range(pool.size()):
				var id: String = pool[((turn >> 8) + i) % pool.size()]
				var score := _repetition(cell, id, chosen)
				if score < best_score:
					best = id
					best_score = score
			chosen[cell] = best
	return chosen

## Cada trecho contíguo de uma vez, de vizinha em vizinha: assim a alternância fecha.
## Começa de trás para a frente na tela, e a ordem não depende da melodia.
static func _walk_order(cells: Array) -> Array:
	var sorted := cells.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i):
		return a.x + a.y < b.x + b.y or (a.x + a.y == b.x + b.y and a.x < b.x))
	var pending := {}
	for cell: Vector2i in sorted:
		pending[cell] = true
	var order: Array = []
	for first: Vector2i in sorted:
		if not pending.erase(first):
			continue
		var queue: Array = [first]
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_front()
			order.append(cell)
			for offset in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				if pending.erase(cell + offset):
					queue.append(cell + offset)
	return order

static func _repetition(cell: Vector2i, id: String, chosen: Dictionary) -> int:
	var score := 0
	for offset: Vector2i in NEIGHBOURS:
		if chosen.get(cell + offset, "") == id:
			score += NEIGHBOURS[offset]
	return score

## Os que servem na casa: o que cabe no limite de altura; se nada couber (na calçada,
## à frente do bueiro), o que ainda não tapa quem está atrás; por fim, o mais baixo.
static func _pool(cell: Vector2i, watched: Dictionary, holes: Dictionary, heights: Dictionary) -> Array:
	var ids: Array = heights.keys()
	if holes.keys().any(func(hole: Vector2i): return maxi(absi(hole.x - cell.x), absi(hole.y - cell.y)) == 1):
		ids = ids.filter(func(id): return not LIKE_THE_MOUTH.has(id))
	if BEHIND.any(func(offset: Vector2i): return holes.has(cell + offset)):
		ids = ids.filter(func(id): return not WIDE.has(id))
	for limit in [height_limit(cell, watched, holes), float(LOW_PX)]:
		var pool: Array = ids.filter(func(id): return heights[id] <= limit)
		if not pool.is_empty():
			return pool
	var lowest: String = heights.keys()[0]
	for id in heights:
		if heights[id] < heights[lowest]:
			lowest = id
	return [lowest]
