extends RefCounted
## Os objetos de que a história de cada fase fala: cada um aparece uma vez, junto da chegada
## (o primeiro da lista fica mais perto).
## Fase sem entrada aqui só tem os obstáculos do cenário. Sem class_name (usar por preload).

const DA_FASE := {
	"hist_plim_plim": ["piano_adesivos"],
	"hist_primeira_aula": ["piano_adesivos"],
	"hist_de_novo": ["violoncelo_apoio"],
	"hist_sapo_passarinho": ["piano_adesivos"],
	"hist_de_venda": ["estante_partituras"],
	"hist_larga_o_pano": ["armchair"],
	"hist_tres_sinos": ["relogio_pedestal"],
	"hist_volta_da_mesa": ["mesa_jantar"],
	"hist_cade_o_chinelo": ["armchair"],
	"hist_perto_e_longe": ["violoncelo_apoio"],
	"hist_bolo_na_janela": ["bancada_cozinha"],
	"hist_a_batuta": ["piano_fechado", "batuta"],
	"hist_cafe_quente": ["cafeteira_xicara"],
	"hist_sal_ou_acucar": ["bancada_cozinha"],
	"hist_a_gaveta": ["gaveta_laudo"],
	"hist_papel_no_chao": ["gaveta_laudo"],
	"hist_o_cancelamento": ["mala_viagem", "celular"],
	"hist_bengala_no_cabide": ["coat_rack"],
	"hist_caixa_de_fitas": ["bau_antigo"],
	"hist_mao_no_teclado": ["piano_fechado"],
	"hist_gira_a_cravelha": ["violoncelo_apoio"],
	"hist_corda_nova": ["gaveta_laudo"],
	"hist_estojo_nas_costas": ["estojo_cello"],
	"hist_concerto_para_uma_gata": ["piano_fechado"],
	"hist_sala_de_espera": ["cadeiras_espera"],
	"hist_o_exame": ["cadeira_exame", "foroptero", "quadro_optometrico", "mesa_medico"],
	"hist_no_bolso": ["laudo_papel"],
	"hist_sem_baba": ["portao_casa"],
	"hist_a_campainha": ["portao_casa"],
	"hist_banca_do_alberto": ["banca_alberto"],
	"hist_sinal_que_canta": ["semaforo_sonoro"],
	"hist_a_sala_inteira": ["banco_praca"],
	"hist_atras_da_arvore": ["banco_praca"],
	"hist_a_fita": ["toca_fitas"],
	"hist_rosa_nao_para": ["caixa_frutas"],
	"hist_telefone_de_disco": ["telefone_mesa"],
	"hist_a_ligacao": ["telefone_mesa"],
	"hist_escada_da_estacao": ["relogio_estacao"],
	"hist_malas_malas": ["carrinho_bagagem"],
	"hist_no_saguao": ["placa_partidas"],
	"hist_ultima_chamada": ["poste_altofalante", "banco_estacao"],
	"hist_porta_do_vagao": ["vagao_porta"],
	"hist_epilogo": ["banco_estacao"],
	# Cartas da Turnê (o violoncelo foi com Helena: nenhum deles fica em casa).
	"hist_alo_daqui": ["telefone_mesa"],
	"hist_meio_tom": ["telefone_mesa"],
	"hist_vejam_so": ["caixa_frutas"],
	"hist_o_adesivo": ["piano_adesivos"],
	"hist_dorme_gata": ["piano_adesivos"],
	"hist_gata_no_piano": ["piano_adesivos"],
	"hist_bolo_da_rosa": ["bancada_cozinha"],
	"hist_sova_a_massa": ["banca_alberto"],
	"hist_tecla_por_tecla": ["piano_adesivos"],
	"hist_o_recital": ["piano_adesivos"],
}

## Objetos mais largos que uma casa precisam de um lugar em que o desenho todo não cubra o caminho.
const LARGO_PX := 64

## O desenho de `size` px posto em `cell` cobre algum ponto onde Arthur pisa?
static func tapa(cell: Vector2i, watched: Dictionary, size: Vector2) -> bool:
	return watched.keys().any(func(other: Vector2i):
		var d := other - cell
		var x := (d.x - d.y) * 32
		var y := (d.x + d.y) * 16
		return y <= 0 and y > -size.y and absi(x) < size.x * 0.5 + 20)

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
