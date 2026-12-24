extends RefCounted
## O objeto de que a história de cada fase fala: ele aparece uma vez, junto da chegada.
## Fase sem entrada aqui só tem os obstáculos do cenário. Sem class_name (usar por preload).

const DA_FASE := {
	"hist_plim_plim": "piano_adesivos",
	"hist_primeira_aula": "piano_adesivos",
	"hist_de_novo": "violoncelo_apoio",
	"hist_sapo_passarinho": "piano_adesivos",
	"hist_de_venda": "estante_partituras",
	"hist_larga_o_pano": "armchair",
	"hist_tres_sinos": "relogio_pedestal",
	"hist_volta_da_mesa": "mesa_jantar",
	"hist_cade_o_chinelo": "armchair",
	"hist_perto_e_longe": "violoncelo_apoio",
	"hist_bolo_na_janela": "bancada_cozinha",
	"hist_a_batuta": "piano_fechado",
	"hist_cafe_quente": "cafeteira_xicara",
	"hist_sal_ou_acucar": "bancada_cozinha",
	"hist_a_gaveta": "gaveta_laudo",
	"hist_papel_no_chao": "gaveta_laudo",
	"hist_o_cancelamento": "mala_viagem",
	"hist_bengala_no_cabide": "coat_rack",
	"hist_caixa_de_fitas": "radio",
	"hist_mao_no_teclado": "piano_fechado",
	"hist_gira_a_cravelha": "violoncelo_apoio",
	"hist_corda_nova": "gaveta_laudo",
	"hist_estojo_nas_costas": "violoncelo_apoio",
	"hist_concerto_para_uma_gata": "piano_fechado",
}

## A casa fechada mais perto da chegada em que o marco cabe sem tapar a vista, ou null.
## `tall`: o objeto é alto demais para ficar na frente de onde Arthur pisa.
static func casa(cells: Array, goal: Vector2i, watched: Dictionary, holes: Dictionary, tall: bool) -> Variant:
	var best: Variant = null
	var best_distance := INF
	for cell: Vector2i in cells:
		var covers_path: bool = tall and [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1)].any(
			func(offset: Vector2i): return watched.has(cell + offset))
		var near_hole: bool = holes.keys().any(
			func(hole: Vector2i): return maxi(absi(hole.x - cell.x), absi(hole.y - cell.y)) <= 2)
		if covers_path or near_hole:
			continue
		var distance := Vector2(cell - goal).length()
		if distance < best_distance:
			best = cell
			best_distance = distance
	return best
