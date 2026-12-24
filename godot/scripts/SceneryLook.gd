extends RefCounted
## Material de cada lugar (docs/story.md) e o que se abre nas paredes do fundo.
## Por mapa, e não por cena: cada cena da campanha tem o seu, e a sala é montada
## antes de o preset carregar. Sem `class_name`, como PipelineAssets.

## Piso liso por lugar. Quartos e sala de ensaio usam a tábua do pipeline.
const FLOOR := {
	"sala": Color("#D9C7A3"),
	"casa_cozinha": Color("#D9C7A3"),           # 1.3: ladrilho
	"jardim_portao": Color("#B9AE9C"),          # 2.1: calçada
	"estudio_conservatorio": Color("#A88A62"),  # 2.2: assoalho gasto
	"praca_chafariz": Color("#C6BBA6"),         # 2.3: pedra da praça
	"padaria_calcada": Color("#C9A989"),        # 2.4: cerâmica da varanda
	"largo_matriz": Color("#A9A39A"),           # 3.1: paralelepípedo
	"estacao_plataforma": Color("#B7B9BC"),     # 3.2: plataforma
	"teatro_palco": Color("#B39266"),           # 3.3: deque do vagão
}

## [parede, rodapé/lambri]
const WALLS := {
	"quarto": [Color("#8E9C8A"), Color("#6E4A2C")],
	"casa_estudio": [Color("#8E9C8A"), Color("#6E4A2C")],
	"quarto_lullaby": [Color("#77889A"), Color("#5E4030")],
	"sala": [Color("#C08E62"), Color("#6B4A30")],
	"casa_cozinha": [Color("#C08E62"), Color("#6B4A30")],
	"jardim_portao": [Color("#C9B28F"), Color("#7C6A57")],
	"estudio_conservatorio": [Color("#7D6A58"), Color("#4B3A2C")],
	"praca_chafariz": [Color("#A9866B"), Color("#6F625A")],
	"padaria_calcada": [Color("#C79F77"), Color("#74503A")],
	"largo_matriz": [Color("#9A8B7C"), Color("#5F564E")],
	"estacao_plataforma": [Color("#8D97A1"), Color("#545B63")],
	"teatro_palco": [Color("#7E4A40"), Color("#4A2E28")],
}

## { casa do fundo: "janela" | "porta" }
const OPENINGS := {
	"quarto": { Vector2i(3, 0): "janela", Vector2i(0, 4): "porta" },
	"casa_estudio": { Vector2i(3, 0): "janela", Vector2i(6, 0): "janela", Vector2i(0, 7): "porta" },
	"quarto_lullaby": { Vector2i(5, 0): "janela", Vector2i(10, 0): "janela", Vector2i(0, 4): "porta" },
	"sala": { Vector2i(3, 0): "janela", Vector2i(7, 0): "janela", Vector2i(0, 1): "porta" },
	# 1.3: a porta de entrada fica ao lado do objetivo
	"casa_cozinha": { Vector2i(3, 0): "janela", Vector2i(0, 5): "janela", Vector2i(0, 11): "porta" },
	"jardim_portao": { Vector2i(0, 14): "porta", Vector2i(0, 11): "janela", Vector2i(0, 7): "janela" },
	"estudio_conservatorio": { Vector2i(0, 4): "janela", Vector2i(5, 0): "porta" },
	"praca_chafariz": { Vector2i(2, 0): "porta", Vector2i(3, 0): "janela", Vector2i(6, 0): "janela" },
	"padaria_calcada": { Vector2i(0, 6): "porta", Vector2i(4, 0): "janela", Vector2i(6, 0): "janela" },
}

static func floor_color(map_id: String, fallback: Color) -> Color:
	if map_id.begins_with("mapa_hist_"):
		return preload("res://scripts/NovaHistoria.gd").piso(map_id, fallback)
	return FLOOR.get(map_id, fallback)

static func wall_colors(map_id: String, theme) -> Array:
	return WALLS.get(map_id, [theme.wall_front, theme.wall_outline])

static func opening(map_id: String, cell: Vector2i) -> String:
	return OPENINGS.get(map_id, {}).get(cell, "")
