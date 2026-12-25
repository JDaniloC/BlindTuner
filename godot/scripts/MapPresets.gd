extends Node
## Autoload — layouts dos 3 cômodos do MVP. Paredes listadas aqui são SÓ as internas;
## Playground._build_room adiciona a borda automaticamente via _border_walls.

const MapPresetRes := preload("res://scripts/MapPreset.gd")
const NovaHistoria := preload("res://scripts/NovaHistoria.gd")
const SinglePathRes := preload("res://scripts/SinglePath.gd")
const MapaLivre := preload("res://scripts/MapaLivre.gd")

var ALL: Array = []

func _ready() -> void:
    if ALL.is_empty():
        ALL = _build_all() + _historia_maps() + _livre_maps()

## A Prática Livre: um mapa grande só (MapaLivre), com um id por sequência para cada uma
## ter o seu começo e o seu fim.
func _livre_maps() -> Array:
    var out: Array = []
    for id: String in MapaLivre.SEQUENCIAS:
        var seq: Dictionary = MapaLivre.SEQUENCIAS[id]
        var walls: Array[Vector2i] = []
        walls.assign(MapaLivre.paredes())
        out.append(_make(id, "Prática livre", MapaLivre.TAMANHO, walls, seq.inicio, seq.fim, MapaLivre.TEMA))
    return out

## O cômodo de cada fase da história nova sai das notas: o trajeto, a parede e uma casa de folga
## de cada lado para os objetos do corredor.
func _historia_maps() -> Array:
    var out: Array = []
    for cena: Dictionary in NovaHistoria.CENAS:
        var notes: Array = NovaHistoria.notas(cena).map(func(n): return n["nota"])
        var cells: Array = SinglePathRes.path_cells(Vector2i.ZERO, notes, true)
        var low := Vector2i.ZERO
        var high := Vector2i.ZERO
        for cell: Vector2i in cells:
            low = low.min(cell)
            high = high.max(cell)
        var start := Vector2i(2, 2) - low
        out.append(_make(NovaHistoria.map_id(cena), cena["titulo"], high - low + Vector2i(5, 5),
            [] as Array[Vector2i], start, start + cells[-1], cena["tema"]))
    return out

func _build_all() -> Array:
    return [
        _make("quarto", "Quarto", Vector2i(8, 8),
            _quarto_walls(), Vector2i(1, 6), Vector2i(6, 1), "quarto"),
        _make("banheiro", "Banheiro", Vector2i(10, 10),
            _banheiro_walls(), Vector2i(8, 8), Vector2i(3, 1), "banheiro"),
        _make("sala", "Sala", Vector2i(12, 12),
            _sala_walls(), Vector2i(10, 10), Vector2i(1, 1), "sala"),
        _make("quarto_lullaby", "Quarto (Noite)", Vector2i(14, 10),
            _quarto_lullaby_walls(), Vector2i(2, 2), Vector2i(11, 7), "quarto"),
        _make("jardim_portao", "Jardim do Portão", Vector2i(12, 17),
            _jardim_portao_walls(), Vector2i(2, 14), Vector2i(9, 2), "quarto"),
        _make("padaria_calcada", "Calçada da Padaria", Vector2i(11, 9),
            _padaria_calcada_walls(), Vector2i(2, 6), Vector2i(8, 2), "sala"),
        _make("praca_chafariz", "Praça do Chafariz", Vector2i(10, 10),
            _praca_chafariz_walls(), Vector2i(3, 3), Vector2i(5, 7), "banheiro"),
        _make("largo_matriz", "Largo da Matriz", Vector2i(8, 10),
            _largo_matriz_walls(), Vector2i(5, 3), Vector2i(4, 6), "sala"),
        # Modo Arcade: Caderno Suzuki Volume 1 (17 Fases Canônicas)
_make("arcade_s1_twinkle", "A Janela e as Estrelas da Noite", Vector2i(10, 10),
            _arcade_s1_twinkle_walls(), Vector2i(3, 2), Vector2i(6, 3), "quarto"),
        # Só para o Laboratório (Laboratorio.gd): o mesmo cômodo, com o caminho de "Brilha, Brilha" em Dó.
        _make("arcade_s1_twinkle_do", "A Janela e as Estrelas da Noite (em Dó)", Vector2i(10, 10),
            _arcade_s1_twinkle_walls(), Vector2i(7, 4), Vector2i(5, 3), "quarto"),
        _make("arcade_s1_remo", "O Barquinho no Riacho", Vector2i(10, 10),
            _arcade_s1_remo_walls(), Vector2i(1, 6), Vector2i(7, 5), "sala"),
        _make("arcade_s1_vento", "A Janela Batendo no Vento", Vector2i(10, 10),
            _arcade_s1_vento_walls(), Vector2i(2, 3), Vector2i(7, 7), "sala"),
        _make("arcade_s1_rhody", "O Recado da Tia Rhody", Vector2i(10, 10),
            _arcade_s1_rhody_walls(), Vector2i(3, 7), Vector2i(6, 2), "sala"),
        _make("arcade_s1_criancas", "O Convite das Crianças", Vector2i(10, 10),
            _arcade_s1_criancas_walls(), Vector2i(1, 4), Vector2i(7, 5), "sala"),
        _make("arcade_s1_maio", "A Canção de Maio e as Flores", Vector2i(10, 10),
            _arcade_s1_maio_walls(), Vector2i(4, 3), Vector2i(6, 5), "sala"),
        _make("arcade_s1_lembrancas", "O Baú das Lembranças", Vector2i(10, 10),
            _arcade_s1_lembrancas_walls(), Vector2i(2, 6), Vector2i(7, 2), "quarto"),
        _make("arcade_s1_allegro", "O Passo Rápido pela Sala", Vector2i(10, 10),
            _arcade_s1_allegro_walls(), Vector2i(2, 1), Vector2i(6, 2), "sala"),
        _make("arcade_s1_perpetuo", "O Relógio de Movimento Perpétuo", Vector2i(10, 12),
            _arcade_s1_perpetuo_walls(), Vector2i(2, 9), Vector2i(8, 2), "sala"),
        _make("arcade_s1_allegretto", "A Dança Ligeira no Corredor", Vector2i(10, 10),
            _arcade_s1_allegretto_walls(), Vector2i(5, 4), Vector2i(2, 6), "sala"),
        _make("arcade_s1_andantino", "O Entardecer Calmo", Vector2i(10, 10),
            _arcade_s1_andantino_walls(), Vector2i(6, 2), Vector2i(5, 7), "quarto"),
        _make("arcade_s1_etude", "O Estudo da Destreza", Vector2i(10, 10),
            _arcade_s1_etude_walls(), Vector2i(4, 7), Vector2i(5, 2), "sala"),
        _make("arcade_s1_louca", "O Pão da Tarde e a Louça de Domingo", Vector2i(10, 10),
            _arcade_s1_louca_walls(), Vector2i(3, 7), Vector2i(5, 2), "sala"),
        _make("arcade_s1_minueto2", "O Brilho dos Candelabros", Vector2i(10, 10),
            _arcade_s1_minueto2_walls(), Vector2i(7, 7), Vector2i(1, 6), "sala"),
        _make("arcade_s1_minueto3", "A Harmonia das Três Vozes", Vector2i(10, 10),
            _arcade_s1_minueto3_walls(), Vector2i(5, 6), Vector2i(2, 4), "sala"),
        _make("arcade_s1_planta", "A Samambaia da Sala", Vector2i(10, 10),
            _arcade_s1_planta_walls(), Vector2i(4, 6), Vector2i(5, 4), "sala"),
        _make("arcade_s1_oculos", "Cadê os Meus Óculos?", Vector2i(10, 10),
            _arcade_s1_oculos_walls(), Vector2i(2, 5), Vector2i(1, 1), "sala"),
        # Modo Arcade: Caderno Suzuki Volume 2
        _make("arcade_s2_gato", "Sala de Estar do Mimi", Vector2i(10, 10),
            _arcade_s2_gato_walls(), Vector2i(2, 5), Vector2i(3, 7), "sala"),
        _make("arcade_s2_valsa", "Corredor Ensolarado", Vector2i(10, 10),
            _arcade_s2_valsa_walls(), Vector2i(2, 5), Vector2i(5, 5), "quarto"),
        _make("arcade_s2_chaves", "Aparador da Entrada", Vector2i(10, 10),
            _arcade_s2_chaves_walls(), Vector2i(2, 5), Vector2i(6, 4), "sala"),
        _make("arcade_s2_pendulo", "Corredor do Relógio Alto", Vector2i(10, 10),
            _arcade_s2_pendulo_walls(), Vector2i(2, 5), Vector2i(5, 5), "quarto"),
        # Modo Arcade: Caderno Suzuki Volume 3
        _make("arcade_s3_carteiro", "Calçada da Caixa de Correio", Vector2i(10, 10),
            _arcade_s3_carteiro_walls(), Vector2i(2, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s3_cha", "Cozinha da Caneca Noturna", Vector2i(10, 10),
            _arcade_s3_cha_walls(), Vector2i(2, 8), Vector2i(7, 3), "sala"),
        _make("arcade_s3_moedor", "Despensa do Café Torrado", Vector2i(10, 10),
            _arcade_s3_moedor_walls(), Vector2i(1, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s3_chaleira", "Cozinha da Chaleira Fumegante", Vector2i(10, 10),
            _arcade_s3_chaleira_walls(), Vector2i(2, 8), Vector2i(7, 2), "sala"),
        # Modo Arcade: Caderno Suzuki Volume 4
        _make("arcade_s4_vento", "Varanda das Partituras", Vector2i(10, 10),
            _arcade_s4_vento_walls(), Vector2i(2, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s4_duo", "Salão dos Dois Violinos", Vector2i(10, 10),
            _arcade_s4_duo_walls(), Vector2i(1, 8), Vector2i(8, 3), "sala"),
        _make("arcade_s4_patio", "Pátio das Laranjeiras", Vector2i(10, 10),
            _arcade_s4_patio_walls(), Vector2i(1, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s4_tear", "Ateliê do Tear Perpétuo", Vector2i(10, 10),
            _arcade_s4_tear_walls(), Vector2i(2, 8), Vector2i(8, 3), "quarto"),
        # Modo Arcade: Caderno Suzuki Volume 5
        _make("arcade_s5_flores", "Praça da Barraca de Flores", Vector2i(10, 10),
            _arcade_s5_flores_walls(), Vector2i(2, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s5_sanfona", "Taberna do Acordeão Ensolarado", Vector2i(10, 10),
            _arcade_s5_sanfona_walls(), Vector2i(2, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s5_castanholas", "Pátio das Arcadas e Castanholas", Vector2i(10, 10),
            _arcade_s5_castanholas_walls(), Vector2i(1, 8), Vector2i(6, 2), "sala"),
        _make("arcade_s5_ancoradouro", "Píer do Velho Faroleiro", Vector2i(10, 10),
            _arcade_s5_ancoradouro_walls(), Vector2i(2, 8), Vector2i(8, 2), "quarto"),
        # Modo Arcade: Caderno Suzuki Volume 6
        _make("arcade_s6_igreja", "Nave da Antiga Sé", Vector2i(10, 10),
            _arcade_s6_igreja_walls(), Vector2i(2, 8), Vector2i(7, 3), "quarto"),
        _make("arcade_s6_orgao", "Galeria do Grande Órgão", Vector2i(10, 10),
            _arcade_s6_orgao_walls(), Vector2i(2, 8), Vector2i(7, 2), "quarto"),
        _make("arcade_s6_tamborim", "Claustro do Tamborim Barroco", Vector2i(10, 10),
            _arcade_s6_tamborim_walls(), Vector2i(1, 8), Vector2i(7, 2), "sala"),
        _make("arcade_s6_catedral", "Nave Alta da Catedral Gótica", Vector2i(10, 10),
            _arcade_s6_catedral_walls(), Vector2i(2, 8), Vector2i(7, 2), "quarto"),
        # Modo História: Capítulo 3 — As Últimas Paisagens
        _make("praia_mirante", "Praia do Mirante", Vector2i(12, 12),
            _praia_mirante_walls(), Vector2i(2, 9), Vector2i(9, 3), "quarto"),
        _make("estacao_plataforma", "Plataforma da Estação", Vector2i(10, 10),
            _estacao_plataforma_walls(), Vector2i(2, 3), Vector2i(7, 7), "sala"),
        _make("estudio_conservatorio", "Estúdio do Conservatório", Vector2i(10, 8),
            _estudio_conservatorio_walls(), Vector2i(2, 4), Vector2i(6, 2), "sala"),
        _make("teatro_palco", "Palco do Grande Teatro", Vector2i(9, 14),
            _teatro_palco_walls(), Vector2i(5, 2), Vector2i(4, 10), "sala"),
        # Cenas 1.1 e 1.3: mapas só da campanha.
        _make("casa_estudio", "Sala de Ensaio", Vector2i(11, 12),
            [] as Array[Vector2i], Vector2i(4, 2), Vector2i(8, 9), "quarto"),
        _make("casa_cozinha", "Cozinha", Vector2i(8, 14),
            [] as Array[Vector2i], Vector2i(3, 2), Vector2i(3, 11), "sala"),
    ]

# Nas cenas da campanha não há parede interna: quem fecha o caminho é o corredor,
# com objetos baixos, e um bloco liso no meio da sala esconderia Arthur.
# 1.2: os móveis ficam no canto, fora do caminho.
func _quarto_lullaby_walls() -> Array[Vector2i]:
    return []

# Cama 2×3 no canto NW + criado-mudo.
func _quarto_walls() -> Array[Vector2i]:
    return [
        Vector2i(1,1), Vector2i(2,1),
        Vector2i(1,2), Vector2i(2,2),
        Vector2i(1,3), Vector2i(2,3),
        Vector2i(3,1), Vector2i(3,2),
    ]

# Pia L (3) + vaso (2) + lixeira (1). Total 6 tiles.
func _banheiro_walls() -> Array[Vector2i]:
    return [
        Vector2i(1,1), Vector2i(2,1), Vector2i(1,2),
        Vector2i(7,1), Vector2i(7,2),
        Vector2i(8,1),
    ]

# Sofá 3 + mesinha 1 + estante 4 + TV 1. Total 9 tiles.
func _sala_walls() -> Array[Vector2i]:
    return [
        Vector2i(3,8), Vector2i(4,8), Vector2i(5,8),
        Vector2i(4,6),
        Vector2i(10,2), Vector2i(10,3), Vector2i(10,4), Vector2i(10,5),
        Vector2i(1,4),
    ]

# Jardim do Portão: canteiros e frades, postos pelo corredor.
func _jardim_portao_walls() -> Array[Vector2i]:
    return []

# Calçada da Padaria: caixotes, sacos e barris, postos pelo corredor.
func _padaria_calcada_walls() -> Array[Vector2i]:
    return []

# Praça do Chafariz: canteiros, frades e lixeiras, postos pelo corredor.
func _praca_chafariz_walls() -> Array[Vector2i]:
    return []

# 3.1 Largo da Matriz.
func _largo_matriz_walls() -> Array[Vector2i]:
    return []

# arcade_suzuki_1_1 A Janela e as Estrelas da Noite
func _arcade_s1_twinkle_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_2 O Barquinho no Riacho
func _arcade_s1_remo_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_3 A Janela Batendo no Vento
func _arcade_s1_vento_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 1),
        Vector2i(1, 2), Vector2i(1, 3), Vector2i(7, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_4 O Recado da Tia Rhody
func _arcade_s1_rhody_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_5 O Convite das Crianças
func _arcade_s1_criancas_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_6 A Canção de Maio e as Flores
func _arcade_s1_maio_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_7 O Baú das Lembranças
func _arcade_s1_lembrancas_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_8 O Passo Rápido pela Sala
func _arcade_s1_allegro_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_9 O Relógio de Movimento Perpétuo
func _arcade_s1_perpetuo_walls() -> Array[Vector2i]:
    # O cômodo é mais alto (10x12): a melodia certa sobe 8 casas.
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 10), Vector2i(8, 10),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(1, 7), Vector2i(8, 3), Vector2i(8, 5), Vector2i(8, 7),
    ]

# arcade_suzuki_1_10 A Dança Ligeira no Corredor
func _arcade_s1_allegretto_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_11 O Entardecer Calmo
func _arcade_s1_andantino_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_12 O Estudo da Destreza
func _arcade_s1_etude_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_13 O Pão da Tarde e a Louça de Domingo
func _arcade_s1_louca_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 3), Vector2i(1, 4), Vector2i(1, 5), Vector2i(7, 4),
        Vector2i(7, 5), Vector2i(2, 2), Vector2i(5, 1), Vector2i(1, 2), Vector2i(7, 7),
    ]

# arcade_suzuki_1_14 O Brilho dos Candelabros
func _arcade_s1_minueto2_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_15 A Harmonia das Três Vozes
func _arcade_s1_minueto3_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 1), Vector2i(8, 1), Vector2i(1, 8), Vector2i(8, 8),
        Vector2i(1, 3), Vector2i(1, 5), Vector2i(8, 3), Vector2i(8, 5),
    ]

# arcade_suzuki_1_16 A Samambaia da Sala
func _arcade_s1_planta_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(2, 7), Vector2i(5, 6), Vector2i(6, 6),
        Vector2i(7, 4), Vector2i(4, 7), Vector2i(2, 4), Vector2i(1, 2), Vector2i(4, 1),
    ]

# arcade_suzuki_1_17 Cadê os Meus Óculos?
func _arcade_s1_oculos_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 4), Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 7),
        Vector2i(5, 6), Vector2i(7, 2), Vector2i(6, 3), Vector2i(3, 2), Vector2i(2, 2),
    ]

# S2.1 Sala de Estar do Mimi: sofá e mesas onde o gato se esconde
func _arcade_s2_gato_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 7), Vector2i(4, 7),
        Vector2i(4, 4), Vector2i(5, 3), Vector2i(5, 5),
        Vector2i(7, 4), Vector2i(7, 5),
    ]

# S2.2 Corredor Ensolarado: móveis laterais contornados pelo trajeto de varredura
func _arcade_s2_valsa_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(2, 7),
        Vector2i(3, 6), Vector2i(5, 6),
        Vector2i(6, 3), Vector2i(7, 2), Vector2i(7, 5),
        Vector2i(4, 2),
    ]

# S2.3 Aparador da Entrada: aparador, cabideiro e sapateira
func _arcade_s2_chaves_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6),
        Vector2i(3, 5), Vector2i(3, 6),
        Vector2i(4, 6),
        Vector2i(6, 5), Vector2i(6, 2),
        Vector2i(7, 4),
    ]

# S3.1 Calçada da Caixa de Correio: cerca viva e pedras
func _arcade_s3_carteiro_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 5),
        Vector2i(4, 7), Vector2i(5, 4),
        Vector2i(6, 6), Vector2i(7, 5),
    ]

# S3.2 Cozinha da Caneca Noturna: mesa de jantar e cadeiras
func _arcade_s3_cha_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 7), Vector2i(3, 8),
        Vector2i(4, 6), Vector2i(5, 3),
        Vector2i(6, 5),
    ]

# S4.1 Varanda das Partituras: jardineiras e porta da varanda
func _arcade_s4_vento_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 5),
        Vector2i(4, 5), Vector2i(5, 7),
        Vector2i(6, 6), Vector2i(6, 3), Vector2i(7, 4),
    ]

# S4.2 Salão dos Dois Violinos: estantes de partituras e poltronas
func _arcade_s4_duo_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 5), Vector2i(3, 4),
        Vector2i(4, 7), Vector2i(5, 3),
        Vector2i(6, 6), Vector2i(7, 5),
    ]

# S5.1 Praça da Barraca de Flores: caixotes e barracas de madeira
func _arcade_s5_flores_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(4, 7),
        Vector2i(4, 3), Vector2i(5, 6),
        Vector2i(6, 2), Vector2i(7, 4),
    ]

# S6.1 Nave da Antiga Sé: colunas de pedra e pia batismal
func _arcade_s6_igreja_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 5),
        Vector2i(5, 6), Vector2i(6, 2),
        Vector2i(7, 5),
    ]

# S2.4 Corredor do Relógio Alto: relógio de pêndulo, aparadores e poltrona
func _arcade_s2_pendulo_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(2, 7),
        Vector2i(3, 7), Vector2i(4, 7),
        Vector2i(6, 3), Vector2i(7, 4),
        Vector2i(8, 3), Vector2i(4, 2),
    ]

# S3.3 Despensa do Café Torrado: moedor manual, balcões e sacas de grãos
func _arcade_s3_moedor_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 6), Vector2i(2, 5),
        Vector2i(3, 7), Vector2i(4, 5),
        Vector2i(5, 6), Vector2i(6, 4),
        Vector2i(7, 4), Vector2i(7, 1),
    ]

# S3.4 Cozinha da Chaleira Fumegante: fogão a lenha, mesa e bancada do bule
func _arcade_s3_chaleira_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 8),
        Vector2i(4, 6), Vector2i(5, 4),
        Vector2i(5, 6), Vector2i(7, 3),
        Vector2i(7, 4),
    ]

# S4.3 Pátio das Laranjeiras: pérgola, vasos de barro e canteiros
func _arcade_s4_patio_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 6), Vector2i(2, 5),
        Vector2i(3, 7), Vector2i(4, 4),
        Vector2i(5, 6), Vector2i(6, 5),
        Vector2i(7, 3), Vector2i(8, 2),
    ]

# S4.4 Ateliê do Tear Perpétuo: tear de madeira, rolos de linho e estantes
func _arcade_s4_tear_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 7), Vector2i(3, 6),
        Vector2i(4, 6), Vector2i(5, 7),
        Vector2i(5, 4), Vector2i(7, 4),
        Vector2i(7, 2), Vector2i(8, 4),
    ]

# S5.2 Taberna do Acordeão Ensolarado: mesas de madeira, bancos e balcão
func _arcade_s5_sanfona_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 5),
        Vector2i(3, 8), Vector2i(5, 5),
        Vector2i(5, 3), Vector2i(6, 5),
        Vector2i(7, 4), Vector2i(8, 3),
    ]

# S5.3 Pátio das Arcadas e Castanholas: pilastras em arco e balustradas
func _arcade_s5_castanholas_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 6), Vector2i(2, 6),
        Vector2i(3, 5), Vector2i(4, 7),
        Vector2i(5, 5), Vector2i(5, 3),
        Vector2i(7, 3), Vector2i(6, 4),
    ]

# S5.4 Píer do Velho Faroleiro: mourões de amarração, caixotes de pesca e balsa
func _arcade_s5_ancoradouro_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 5),
        Vector2i(4, 7), Vector2i(5, 5),
        Vector2i(6, 6), Vector2i(7, 4),
        Vector2i(7, 2), Vector2i(8, 3),
    ]

# S6.2 Galeria do Grande Órgão: tubos de chumbo, guarda-corpo e fole
func _arcade_s6_orgao_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(2, 7),
        Vector2i(4, 6), Vector2i(4, 4),
        Vector2i(5, 5), Vector2i(6, 3),
        Vector2i(7, 4), Vector2i(8, 2),
    ]

# S6.3 Claustro do Tamborim Barroco: arcadas de pedra e pilares do claustro
func _arcade_s6_tamborim_walls() -> Array[Vector2i]:
    return [
        Vector2i(1, 6), Vector2i(2, 5),
        Vector2i(3, 7), Vector2i(4, 5),
        Vector2i(5, 6), Vector2i(6, 4),
        Vector2i(7, 3), Vector2i(8, 2),
    ]

# S6.4 Nave Alta da Catedral Gótica: contrafortes de pedra e coro alto
func _arcade_s6_catedral_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 6), Vector2i(3, 6),
        Vector2i(4, 5), Vector2i(5, 7),
        Vector2i(6, 5), Vector2i(6, 3),
        Vector2i(7, 4), Vector2i(8, 2),
    ]

# 3.1 Praia do Mirante: rochedos do quebra-mar e cercado
func _praia_mirante_walls() -> Array[Vector2i]:
    return [
        Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 8),
        Vector2i(5, 6), Vector2i(6, 7), Vector2i(7, 6),
        Vector2i(8, 5), Vector2i(9, 4), Vector2i(9, 5),
    ]

# 3.2 Plataforma da Estação.
func _estacao_plataforma_walls() -> Array[Vector2i]:
    return []

# 2.2 Estúdio do Conservatório.
func _estudio_conservatorio_walls() -> Array[Vector2i]:
    return []

# 3.3 Porta do vagão.
func _teatro_palco_walls() -> Array[Vector2i]:
    return []

func _make(p_id: String, p_label: String, p_size: Vector2i,
        p_walls: Array[Vector2i], p_start: Vector2i, p_goal: Vector2i,
        p_theme_id: String) -> Resource:
    var m := MapPresetRes.new()
    m.id = p_id
    m.label = p_label
    m.size = p_size
    m.walls = p_walls
    m.start_grid = p_start
    m.goal_grid = p_goal
    m.theme_id = p_theme_id
    return m

func by_id(p_id: String) -> Resource:
    for m in ALL:
        if m.id == p_id:
            return m
    return null
