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
## em 96. Tudo o que vem abaixo dela, o tabuleiro e a faixa da Prática, sai de ROW_END, e não mais de
## 112: desce 14 px.
const PAUSE_SIDE := 110.0
const ROW_END := MARGIN + PAUSE_SIDE
## A pílula tem de ser tão larga quanto o mínimo da cena NotePanel (464, e quem muda isso é a frente
## da pílula). Centrada na tela ela ficaria a 2 px da Pausa de 110, e o anel de foco da Pausa (passa dela
## FocusRing.OUTSET, 8 px, e é desenhado por cima da pílula) comeria a borda dela: por isso a pílula
## começa 1 px depois do anel, PILL_GAP depois da Pausa. Em 720 isso dá 9 px de vão dos dois lados
## (a Pausa e o retrato); os 16 de antes voltam quando a pílula passar a 436 ou menos, e este valor a
## acompanha (test_hud_layout deixa pendente a conta dos 16).
const PILL_WIDTH := 464.0
const PILL_GAP := FocusRing.OUTSET + 1.0
const ACTION_SIDE := 120.0
## Caixa exata das quatro ações e o canto de cada uma dentro dela, na ordem de
## SpecialActionPanel.ACTION_NOTES: Sol# e Lá em cima, Lá# e Si embaixo.
const ACTIONS_SIZE := Vector2(256, 268)
const ACTION_CORNERS: Array[Vector2] = [Vector2(0, 0), Vector2(136, 0), Vector2(0, 148), Vector2(136, 148)]
const REPLAY_SIZE := Vector2(320, 96)
const ECHO_RECT := Rect2(122, 866, 168, 56)
const PRACTICE_HEIGHT := 112.0
const CLOCK_HEIGHT := 80.0

## `viewport`: o tamanho da tela em unidades do projeto. `top_inset` e `bottom_inset`: o que o
## aparelho reserva. `mode`: InputModeSettings.Mode. `timed`: cena com relógio. `practice`:
## Prática Livre, que tem a sua faixa de escolhas abaixo da pílula.
static func compute(viewport: Vector2, top_inset: float, bottom_inset: float, mode: int,
		timed := false, practice := false) -> Dictionary:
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
	var board_top := ROW_END
	var board_bottom := 834.0
	var board_right := width
	match mode:
		Modes.Mode.PIANO:
			replay_y = 828.0  # no canto de baixo ele bateria no teclado
			board_bottom = 828.0
		Modes.Mode.PITCH_SCROLL:
			board_top = 128.0
			board_bottom = 1144.0
			board_right = right - PitchScroll.BOARD_SIZE.x - MARGIN
	if timed:
		board_top = maxf(board_top, 136.0)  # o lugar do relógio
	if practice:
		board_top = maxf(board_top, ROW_END + MARGIN + PRACTICE_HEIGHT)  # a faixa de escolhas
	var board := Rect2(0.0, board_top + top_inset,
		board_right, board_bottom + drop - board_top - top_inset)

	return {
		"pause": Rect2(MARGIN, top_row, PAUSE_SIDE, PAUSE_SIDE),
		"pill": Rect2(pill_x, top_row, PILL_WIDTH, TARGET),
		"medallion": Rect2(right - TARGET, top_row, TARGET, TARGET),
		"wheel": Rect2(MARGIN, 919.0 + drop, wheel_side, wheel_side),
		"actions": actions,
		"action_buttons": action_buttons,
		"replay": Rect2(Vector2(right - REPLAY_SIZE.x, replay_y + drop), REPLAY_SIZE),
		"echo": Rect2(ECHO_RECT.position + Vector2(0.0, drop), ECHO_RECT.size),
		"pitch": Rect2(Vector2(right - PitchScroll.BOARD_SIZE.x, 332.0 + drop), PitchScroll.BOARD_SIZE),
		"piano": Rect2(Vector2((width - piano_size.x) * 0.5, 952.0 + drop), piano_size),
		"practice_bar": Rect2(MARGIN, ROW_END + MARGIN + top_inset, width - 2.0 * MARGIN, PRACTICE_HEIGHT),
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
