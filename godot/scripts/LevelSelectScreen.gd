extends Control
## O Diário de memórias: duas abas, os capítulos da história e os cadernos, cada uma numa lista
## única com um cartão por lembrança. Abre nos capítulos, rolado até a próxima a afinar; quem
## volta de uma lembrança dos cadernos cai nos cadernos, no cartão dela. Nos cadernos, uma linha
## acima da lista diz o instrumento e abre a folha da escolha.
## Teclado, controle e voz andam pelos mesmos cartões.

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const MolduraEscura := preload("res://scripts/MolduraEscura.gd")
const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const Segmentado := preload("res://scripts/Segmentado.gd")
const CartaoMemoria := preload("res://scripts/CartaoMemoria.gd")
const CartaoFechado := preload("res://scripts/CartaoFechado.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const LinhaDeInstrumento := preload("res://scripts/LinhaDeInstrumento.gd")
const FolhaDeInstrumento := preload("res://scripts/FolhaDeInstrumento.gd")
const Instrumentos := preload("res://scripts/Instrumentos.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")

const TITULO := "Diário de memórias"
const ABAS: Array = ["Capítulos", "Cadernos", "Em teste"]
const ABA_DOS_CADERNOS := 1
const CAPITULOS_DA_ABA: Array = [[1, 2, 3], [101, 102, 103, 104, 105, 106], [4]]
## Nomes curtos dos cadernos (o título do catálogo é comprido).
const NOMES_DOS_CADERNOS := {
	101: "Suzuki 1: Primeiros Passos",
	102: "Suzuki 2: A Casa em Movimento",
	103: "Suzuki 3: Destreza e Encontros",
	104: "Suzuki 4: O Concerto e a Memória",
	105: "Suzuki 5: Danças e Romarias",
	106: "Suzuki 6: Ecos e Catedrais",
}
## As abas ficam a 16 da base do Voltar.
const ABAS_EM := Rect2(48, MolduraEscura.PRIMEIRO_BLOCO_EM, 624, 96)
## Onde o primeiro item da lista começa: 16 abaixo das abas.
const CONTEUDO_EM := ABAS_EM.end.y + MolduraEscura.VAO
## Nos cadernos, a linha do instrumento fica ali, e a lista começa 16 abaixo dela. 96, como na
## Prática: com mais, o que cabia sem rolar passa a rolar e o nome do caderno some.
const LINHA_EM := Rect2(48, CONTEUDO_EM, 624, 96)
## Quanto a etiqueta PRÓXIMA passa do cartão, com folga.
const SOBRA_DA_ETIQUETA := 26
## Marca o bloco do nome de um caderno na lista.
const NOME_DE_CADERNO := &"nome_de_caderno"

var _back_btn: Button
var _abas: Segmentado
var _linha: LinhaDeInstrumento
var _folha: Control = null
var _scroll: ListaArrastavel
## O topo da lista sem a linha do instrumento (o que a moldura pôs).
var _topo_da_lista := 0.0
var _cards_container: VBoxContainer
## O próximo a afinar da aba, ou o primeiro cartão: é quem recebe o foco ao abrir.
var _first_focusable: Button = null
var _proximo: LevelData = null

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var moldura := MolduraEscura.montar(self, TITULO, CONTEUDO_EM)
	_back_btn = moldura.voltar
	_back_btn.pressed.connect(_on_back_pressed)
	_scroll = moldura.lista
	_cards_container = _scroll.conteudo

	_abas = Segmentado.new(ABAS, ABAS.size(), &"Aba", 16)
	_abas.position = ABAS_EM.position
	_abas.size = ABAS_EM.size
	moldura.coluna.add_child(_abas)
	# Antes da lista: é a ordem do Tab.
	moldura.coluna.move_child(_abas, _scroll.get_index())
	_abas.escolhido.connect(_ao_escolher_aba)
	for i in ABAS.size():
		_abas.botoes[i].focus_entered.connect(_falar_aba.bind(i))

	_topo_da_lista = _scroll.offset_top
	_linha = LinhaDeInstrumento.new(LINHA_EM.size.y)
	_linha.position = LINHA_EM.position
	_linha.size = LINHA_EM.size
	_linha.pressed.connect(abrir_escolha)
	moldura.coluna.add_child(_linha)
	moldura.coluna.move_child(_linha, _scroll.get_index())

	var volta := _caderno_de_volta()
	var aba := 0
	if volta != null:
		aba = 2 if volta.chapter < 100 else 1
	_mostrar_aba(aba, volta)
	_apresentar.call_deferred()

## A lembrança dos cadernos de que se acabou de sair, ou null: quem vem da Capa, ou de uma
## cena da história, cai nos capítulos.
func _caderno_de_volta() -> LevelData:
	var lvl: LevelData = LevelCatalog.by_id(SceneManager.level_left)
	SceneManager.level_left = ""
	return lvl if lvl != null and lvl.chapter >= 4 else null

func _unhandled_input(event: InputEvent) -> void:
	if FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		_on_back_pressed()

func handle_go_back() -> void:
	_on_back_pressed()

## Ao abrir: o foco vai para a próxima lembrança, e a tela se apresenta por cima do aviso dele.
func _apresentar() -> void:
	_focus_initial_element()
	var titulo := TITULO if _abas.selecionado == 0 else "%s, %s" % [TITULO, ABAS[_abas.selecionado]]
	AccessibleAnnouncer.announce("focus", _resumo(titulo))

func _focus_initial_element() -> void:
	if _first_focusable != null:
		_scroll.focar_sem_rolar(_first_focusable)
	else:
		_back_btn.grab_focus()

func _resumo(titulo: String) -> String:
	var quantas := _cards_container.get_children().filter(func(c): return c is Button).size()
	var proxima := "" if _proximo == null \
		else "Próxima lembrança: %s. " % _proximo.numbered_title()
	return "%s. %s%d lembranças." % [titulo, proxima, quantas]

func _falar_aba(indice: int) -> void:
	AccessibleAnnouncer.announce("focus", "%s. Aba %d de %d%s." % [ABAS[indice], indice + 1,
		ABAS.size(), ", selecionada" if _abas.selecionado == indice else ""])

## O foco fica na aba: quem usa teclado desce para os cartões quando quiser.
func _ao_escolher_aba(indice: int) -> void:
	_mostrar_aba(indice)
	AccessibleAnnouncer.announce("confirm", _resumo(ABAS[indice]))

## `alvo`: a lembrança em que a aba abre; sem ele, a próxima a afinar.
func _mostrar_aba(indice: int, alvo: LevelData = null) -> void:
	_abas.selecionar(indice)
	_mostrar_linha(indice == ABA_DOS_CADERNOS)
	for child in _cards_container.get_children():
		_cards_container.remove_child(child)
		child.queue_free()
	_proximo = _proxima_de(indice)
	var foco := _proximo if alvo == null else alvo
	_first_focusable = null
	var primeiro: Button = null
	for capitulo: int in CAPITULOS_DA_ABA[indice]:
		var info: Dictionary = LevelCatalog.get_chapter_info(capitulo)
		_cabecalho(capitulo, info)
		var cartoes: Array = LevelCatalog.by_chapter(capitulo).map(_cartao)
		if cartoes.is_empty():
			cartoes = info.get("teasers", []).map(_cartao_em_breve)
			if cartoes.is_empty():
				_texto_solto("Novas memórias serão desbloqueadas em breve.", &"LegendaPapel80")
		if primeiro == null and not cartoes.is_empty():
			primeiro = cartoes[0]
		if foco != null and foco.chapter == capitulo:
			_first_focusable = cartoes[LevelCatalog.by_chapter(capitulo).find(foco)]
	if _first_focusable == null:
		_first_focusable = primeiro
	_scroll.margem.add_theme_constant_override("margin_bottom", FocusRing.OUTSET)
	_scroll.scroll_vertical = 0
	_rolar_ate_a_proxima()

func _mostrar_linha(visivel: bool) -> void:
	_linha.visible = visivel
	if visivel:
		_linha.mostrar(Instrumentos.dos_cadernos())
	_scroll.offset_top = LINHA_EM.end.y + MolduraEscura.VAO - FocusRing.OUTSET if visivel \
		else _topo_da_lista

## A folha da escolha, por cima do Diário. Fechada, o foco volta à linha.
func abrir_escolha() -> void:
	if _folha != null:
		return
	_folha = FolhaDeInstrumento.new(Instrumentos.dos_cadernos())
	_folha.escolhido.connect(func(_id: String): _linha.mostrar(Instrumentos.dos_cadernos()))
	_folha.fechada.connect(func():
		_folha = null
		_linha.grab_focus()
		AccessibleAnnouncer.announce("", "Instrumento: %s." % Instrumentos.NOMES[_linha.instrumento])
	)
	add_child(_folha)

## A primeira lembrança aberta e ainda sem estrela da aba, ou null.
func _proxima_de(aba: int) -> LevelData:
	for capitulo: int in CAPITULOS_DA_ABA[aba]:
		for lvl: LevelData in LevelCatalog.by_chapter(capitulo):
			if SaveManager.is_level_unlocked(lvl.id) and SaveManager.get_level_stars(lvl.id) == 0:
				return lvl
	return null

## Se a próxima não está à vista no alto da lista, ela vem para o meio. O layout dos cartões
## já está final no 1º quadro de desenho (medido, mesmo a 10 quadros por segundo); os dois
## quadros esperados são margem. Quem testa espera em quadros de desenho (process_frame), não
## em passos de física: depois de um quadro lento o motor roda vários passos de física antes
## do próximo quadro de desenho.
func _rolar_ate_a_proxima() -> void:
	var cartao := _first_focusable
	await get_tree().process_frame
	await get_tree().process_frame
	if cartao == null or cartao != _first_focusable or not is_instance_valid(cartao):
		return
	var topo := _cards_container.position.y + cartao.position.y
	if topo + cartao.size.y <= _scroll.size.y:
		return
	var rolagem := _comeco_de_item(int(topo - (_scroll.size.y - cartao.size.y) / 2.0), cartao)
	# Junto do fim, o começo do item passa do que dá para rolar: a lista ganha embaixo o que falta.
	var falta := rolagem - _alcance()
	if falta > 0:
		_scroll.margem.add_theme_constant_override("margin_bottom", FocusRing.OUTSET + falta)
		await get_tree().process_frame
		await get_tree().process_frame
		if cartao != _first_focusable:
			return
	_scroll.scroll_vertical = rolagem

## Quanto a lista rola até o último item. Pela posição dele: a altura de `_scroll.margem` só se
## acerta um quadro depois da dos cartões.
func _alcance() -> int:
	var ultimo: Control = _cards_container.get_child(-1)
	return int(_cards_container.position.y + ultimo.position.y + ultimo.size.y - _scroll.size.y) \
		+ FocusRing.OUTSET

## A lista rolada abre no começo de um item (o nome de um caderno ou um cartão), sem título nem cartão
## pela metade no alto. Dos começos que deixam `cartao` inteiro à vista, com a etiqueta e o anel de
## foco, vale o do nome do caderno dele, se couber; senão, o mais perto de `meio`, de preferência um
## que a lista já alcança.
func _comeco_de_item(meio: int, cartao: Control) -> int:
	var y := _cards_container.position.y + cartao.position.y
	var de := int(y + cartao.size.y) + FocusRing.OUTSET - int(_scroll.size.y)
	var ate := int(y) - maxi(FocusRing.OUTSET, int(cartao.get_meta(ListaArrastavel.SOBRA_EM_CIMA, 0)))
	var alcance := _alcance()
	var melhor := meio
	var perto := INF
	var nome := -1
	for item: Control in _cards_container.get_children():
		var comeco := int(_cards_container.position.y + item.position.y) - FocusRing.OUTSET
		if comeco > ate:
			break
		if item.has_meta(NOME_DE_CADERNO):
			nome = comeco
		# Depois do alcance só vale se nenhum antes servir, e então o primeiro deles.
		var longe := float(absi(comeco - mini(meio, alcance)))
		if comeco > alcance:
			longe += float(alcance)
		if comeco >= de and longe < perto:
			melhor = comeco
			perto = longe
	return nome if nome >= maxi(de, 0) and nome <= alcance else melhor

func _cabecalho(capitulo: int, info: Dictionary) -> void:
	var bloco := VBoxContainer.new()
	bloco.set_meta(NOME_DE_CADERNO, true)
	bloco.add_theme_constant_override("separation", 4)
	if _cards_container.get_child_count() > 0:
		var respiro := Control.new()
		respiro.custom_minimum_size = Vector2(0, 4)
		respiro.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bloco.add_child(respiro)
	_cards_container.add_child(bloco)
	var nome: String = NOMES_DOS_CADERNOS.get(capitulo,
		str(info.get("title", "")).replace(": ", " · "))
	_texto_solto(nome, &"RotuloPapel", bloco)
	var frase := str(info.get("subtitle", ""))
	if not frase.is_empty():
		_texto_solto("“%s”" % frase, &"LegendaPapel80", bloco).max_lines_visible = 2

func _texto_solto(texto: String, variacao: StringName, pai: Control = _cards_container) -> Label:
	var label := Label.new()
	label.text = texto
	label.theme_type_variation = variacao
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pai.add_child(label)
	return label

## A lembrança que libera esta é a que vem antes no catálogo.
func _anterior(lvl: LevelData) -> LevelData:
	var at: int = LevelCatalog.ALL.find(lvl)
	return LevelCatalog.ALL[at - 1] if at > 0 else null

func _cartao(lvl: LevelData) -> Button:
	var numero := lvl.number_label()
	if not SaveManager.is_level_unlocked(lvl.id):
		var falta := "Afine %s para abrir" % _anterior(lvl).number_label()
		return _fechado("%s · %s" % [numero, falta], "Memória %s bloqueada. %s." % [numero, falta])

	var estrelas := SaveManager.get_level_stars(lvl.id)
	var e_proxima := _proximo != null and lvl.id == _proximo.id
	var cartao := CartaoMemoria.new(numero, lvl.title, lvl.song_title, lvl.total_steps(),
		estrelas, e_proxima)
	cartao.accessibility_name = "Reviver Memória %s: %s" % [numero, lvl.title]
	if e_proxima:
		cartao.set_meta(ListaArrastavel.SOBRA_EM_CIMA, SOBRA_DA_ETIQUETA)
	var musica := "" if lvl.song_title.is_empty() \
		else " Música: %s de %s." % [lvl.song_title, lvl.composer]
	var fala := "Memória %s: %s.%s%s %s. %d notas. Pressione Enter ou A para reviver." % [
		numero, lvl.title, " Próxima lembrança." if e_proxima else "", musica,
		_stars_taxonomy_text(estrelas), lvl.total_steps()]
	cartao.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", fala))
	cartao.pressed.connect(func():
		AccessibleAnnouncer.announce("confirm", "Iniciando memória %s" % lvl.title)
		SceneManager.start_level(lvl.id)
	)
	_cards_container.add_child(cartao)
	return cartao

## Capítulo que ainda não tem cenas: o catálogo só anuncia os nomes.
func _cartao_em_breve(teaser: Dictionary) -> Button:
	var numero := str(teaser.get("num", ""))
	return _fechado("%s · Em breve" % numero, "Memória %s, em breve." % numero)

func _fechado(texto: String, fala: String) -> Button:
	var cartao := CartaoFechado.new(texto)
	cartao.accessibility_name = fala
	cartao.focus_entered.connect(func(): AccessibleAnnouncer.announce("locked", fala))
	cartao.pressed.connect(func(): AccessibleAnnouncer.announce("locked", fala))
	_cards_container.add_child(cartao)
	return cartao

func _stars_taxonomy_text(stars: int) -> String:
	match stars:
		3: return "3 de 3 estrelas: Memória Resgatada, Ouvido Fino e Passo Firme"
		2: return "2 de 3 estrelas: Memória Resgatada e Ouvido Fino"
		1: return "1 de 3 estrelas: Memória Resgatada"
		_: return "Nenhuma estrela conquistada ainda"

func _on_back_pressed() -> void:
	AccessibleAnnouncer.announce("cancel", "Retornando ao Menu Principal.")
	SceneManager.go_to_main_menu()
