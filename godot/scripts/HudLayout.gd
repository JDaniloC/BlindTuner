extends RefCounted
## Onde cada peça do HUD da partida fica, na direção "ler em cima, tocar embaixo": um
## retângulo por peça e o tabuleiro, a faixa de largura inteira que sobra para o cenário.
## Sem nós e sem class_name (usar por preload), como o CameraFraming.
##
## Os retângulos são os offsets exatos de cada nó: em filho direto do CanvasLayer o
## custom_minimum_size perde para os offsets, e a área de toque ficaria menor que o desenho.

const Joystick := preload("res://scripts/DirectionJoystick.gd")
const PitchScroll := preload("res://scripts/PitchScrollInput.gd")
const Piano := preload("res://scripts/PianoInput.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")

## Altura em que as medidas foram desenhadas. O que a tela tem a mais, menos o recuo de
## baixo, desloca as peças de baixo; o topo só anda o recuo de cima.
const DESIGN_HEIGHT := 1280.0
const MARGIN := 16.0
## Menor alvo de toque.
const TARGET := 96.0
## A Pausa é um disco de 110, maior que o alvo: a folga de 14 px da tinta até a borda curva não cabe
## em 96. Ela começa no topo da linha (o mesmo y do medalhão) e termina em 126.
const PAUSE_SIDE := 110.0
## A pílula tem de ser tão larga quanto o mínimo da cena NotePanel (464, e quem muda isso é a frente
## da pílula). Centrada na tela ela ficaria a 2 px da Pausa de 110, e o anel de foco da Pausa (passa dela
## FocusRing.OUTSET, 8 px, e é desenhado por cima da pílula) comeria a borda dela: por isso a pílula
## começa 1 px depois do anel, PILL_GAP depois da Pausa. Em 720 isso dá 9 px de vão dos dois lados
## (a Pausa e o retrato); os 16 de antes voltam quando a pílula passar a 436 ou menos, e este valor a
## acompanha (test_hud_layout deixa pendente a conta dos 16).
const PILL_WIDTH := 464.0
const PILL_GAP := FocusRing.OUTSET + 1.0
## A pílula tem 112 e o medalhão 96: dividem o centro, e a pílula sobe metade da diferença. O
## retângulo do medalhão não muda, e a Pausa (de 110) segue com o topo dele.
const PILL_HEIGHT := 112.0
const PILL_RISE := (PILL_HEIGHT - TARGET) / 2.0
## Onde a pílula termina, e onde a linha de cima termina: o ponto mais baixo entre a pílula (120) e a
## Pausa (126). Tudo o que vem abaixo da linha, o tabuleiro, o relógio e a faixa da Prática, sai de
## ROW_END (a Pausa maior empurra 6 px o que antes saía da pílula, e 14 o que saía de 112).
const PILL_END := MARGIN - PILL_RISE + PILL_HEIGHT
const ROW_END := maxf(MARGIN + PAUSE_SIDE, PILL_END)
const ACTION_SIDE := 120.0
## Caixa exata das quatro ações e o canto de cada uma dentro dela, na ordem de
## SpecialActionPanel.ACTION_NOTES: Sol# e Lá em cima, Lá# e Si embaixo.
const ACTIONS_SIZE := Vector2(256, 268)
const ACTION_CORNERS: Array[Vector2] = [Vector2(0, 0), Vector2(136, 0), Vector2(0, 148), Vector2(136, 148)]
const REPLAY_SIZE := Vector2(320, 96)
const ECHO_RECT := Rect2(122, 866, 168, 56)
## A faixa da Prática Livre: três linhas de 96 com 8 de vão (o instrumento, o caminho com a pista e o
## controle com o Começar), a 16 do fim da linha de cima (a base da Pausa, que é a mais baixa dela).
const PRACTICE_GAP := 16.0
const PRACTICE_VAO := 8.0
const PRACTICE_ROWS := 3
const PRACTICE_HEIGHT := PRACTICE_ROWS * TARGET + (PRACTICE_ROWS - 1) * PRACTICE_VAO
## A menor altura útil (a da tela menos os recuos) em que a linha inteira do instrumento cabe: 2:1.
## Abaixo dela, como em 16:9, ela esconderia os móveis do fundo: o instrumento vira um botão na linha
## do Caminho e a faixa fica com duas.
const TALL_HEIGHT := 1440.0
const CLOCK_HEIGHT := 80.0
## A fileira da ajuda (ouvir a frase, dica, passo), na faixa de baixo do tabuleiro, e o medidor
## da confiança: o medalhão e as cinco marcas debaixo dele.
const HELP_HEIGHT := 104.0
## Folga grande embaixo dela: errar o passo pode encerrar a fase, e ele não fica colado no
## que se toca sem medo (o Ouvir, os adesivos das ações).
const HELP_GAP := 24.0
const METER_HEIGHT := 140.0

## `viewport`: o tamanho da tela em unidades do projeto. `top_inset` e `bottom_inset`: o que o
## aparelho reserva. `mode`: InputModeSettings.Mode. `timed`: cena com relógio. `practice`:
## Prática Livre, que tem a sua faixa de escolhas abaixo da linha de cima. `helps`: fase com a
## fileira da ajuda (Confianca.gd).
static func compute(viewport: Vector2, top_inset: float, bottom_inset: float, mode: int,
		timed := false, practice := false, helps := false) -> Dictionary:
	var width := viewport.x
	var drop := viewport.y - DESIGN_HEIGHT - bottom_inset
	var right := width - MARGIN
	var top_row := MARGIN + top_inset
	var pill_x := maxf((width - PILL_WIDTH) * 0.5, MARGIN + PAUSE_SIDE + PILL_GAP)

	var wheel_side := ceilf(2.0 * (Joystick.RADIUS + Joystick.THUMB_RADIUS))
	var piano_size := Vector2(7.0 * Piano.WHITE_KEY_WIDTH, Piano.WHITE_KEY_HEIGHT)
	var actions := Rect2(Vector2(right - ACTIONS_SIZE.x, 852.0 + drop), ACTIONS_SIZE)
	var action_buttons: Array[Rect2] = []
	for corner in ACTION_CORNERS:
		action_buttons.append(Rect2(actions.position + corner, Vector2.ONE * ACTION_SIDE))

	# O que muda com o modo: onde o Ouvir fica e quanto sobra para o tabuleiro.
	var replay_y := 1160.0
	# O tabuleiro começa onde a linha de cima termina.
	var board_top := ROW_END
	var board_bottom := 834.0
	var board_right := width
	match mode:
		Modes.Mode.PIANO:
			replay_y = 828.0  # no canto de baixo ele bateria no teclado
			board_bottom = 828.0
		Modes.Mode.PITCH_SCROLL:
			board_top = ROW_END + MARGIN
			board_bottom = 1144.0
			board_right = right - PitchScroll.BOARD_SIZE.x - MARGIN
	if timed:
		board_top = maxf(board_top, ROW_END + 24.0)  # o lugar do relógio
	# A faixa de escolhas (o recuo de cima ela soma ao compor) e o tabuleiro abaixo dela.
	var practice_top := ROW_END + PRACTICE_GAP
	var practice_bar := Rect2(MARGIN, practice_top + top_inset, width - 2.0 * MARGIN, PRACTICE_HEIGHT)
	# O braço sai da faixa: na Prática ele começa 16 abaixo dela.
	var pitch_y := 332.0 + drop
	var vao := PRACTICE_VAO
	var compacta := practice and viewport.y - top_inset - bottom_inset < TALL_HEIGHT
	if practice:
		var linhas := PRACTICE_ROWS - (1 if compacta else 0)
		var vao_do_braco := MARGIN
		if mode == Modes.Mode.PITCH_SCROLL:
			# Com recuos enormes o braço não tem para onde descer: os vãos da faixa e o dele
			# encolhem juntos, o bastante para ele caber.
			var livre := viewport.y - bottom_inset - PitchScroll.BOARD_SIZE.y - practice_bar.position.y
			var sobra := maxf(0.0, livre - linhas * TARGET)
			vao = minf(vao, floorf(sobra / linhas))
			vao_do_braco = minf(vao_do_braco, sobra - (linhas - 1) * vao)
		practice_bar.size.y = linhas * TARGET + (linhas - 1) * vao
		board_top = maxf(board_top, practice_bar.end.y - top_inset)
		pitch_y = maxf(pitch_y, practice_bar.end.y + vao_do_braco)
	var board := Rect2(0.0, board_top + top_inset,
		board_right, board_bottom + drop - board_top - top_inset)
	var help := Rect2()
	if helps:
		board.size.y -= HELP_HEIGHT + HELP_GAP
		help = Rect2(MARGIN, board.end.y, board_right - 2.0 * MARGIN, HELP_HEIGHT)
	# O braço tem 780 e não encolhe (menos que isso o semitom do agudo fica abaixo de 44). Na Prática,
	# com recuos, ele desce até o Ouvir: então o Ouvir passa para o lado livre, à esquerda do braço,
	# onde o tabuleiro termina. Onde o braço cabe, o Ouvir fica no canto de sempre.
	var replay_x := right - REPLAY_SIZE.x
	if mode == Modes.Mode.PITCH_SCROLL and pitch_y + PitchScroll.BOARD_SIZE.y > replay_y + drop:
		replay_x = board_right - REPLAY_SIZE.x

	return {
		"pause": Rect2(MARGIN, top_row, PAUSE_SIDE, PAUSE_SIDE),
		"pill": Rect2(pill_x, top_row - PILL_RISE, PILL_WIDTH, PILL_HEIGHT),
		"medallion": Rect2(right - TARGET, top_row, TARGET, TARGET),
		"meter": Rect2(right - TARGET, top_row, TARGET, METER_HEIGHT),
		"help": help,
		"wheel": Rect2(MARGIN, 919.0 + drop, wheel_side, wheel_side),
		"actions": actions,
		"action_buttons": action_buttons,
		"replay": Rect2(Vector2(replay_x, replay_y + drop), REPLAY_SIZE),
		"echo": Rect2(ECHO_RECT.position + Vector2(0.0, drop), ECHO_RECT.size),
		"pitch": Rect2(Vector2(right - PitchScroll.BOARD_SIZE.x, pitch_y), PitchScroll.BOARD_SIZE),
		"piano": Rect2(Vector2((width - piano_size.x) * 0.5, 952.0 + drop), piano_size),
		"practice_bar": practice_bar,
		"practice_vao": vao,
		"practice_compact": compacta,
		"board": board,
		"clock": Rect2(0.0, board.position.y, width, CLOCK_HEIGHT),
	}

## Recuo de cima (x) e de baixo (y), em unidades do viewport, a partir da área segura que o
## aparelho informa em pixels da janela. Sem área informada, nada recua.
static func insets_from(safe: Rect2i, window: Vector2i, viewport: Vector2) -> Vector2:
	if safe.size.y <= 0 or window.y <= 0:
		return Vector2.ZERO
	var scale := viewport.y / float(window.y)
	return Vector2(maxi(safe.position.y, 0), maxi(window.y - safe.end.y, 0)) * scale
