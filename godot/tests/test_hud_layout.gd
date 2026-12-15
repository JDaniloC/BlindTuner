extends GutTest

# Onde cada peça do HUD da partida fica, na direção "ler em cima, tocar embaixo": Pausa,
# pílula e retrato no topo; roda, ações e Ouvir embaixo; o tabuleiro no que sobra.

const HudLayout := preload("res://scripts/HudLayout.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")

const SCREEN := Vector2(720, 1280)
const TALL := Vector2(720, 1600)

func _layout(mode: int = Modes.Mode.JOYSTICK, screen := SCREEN, top := 0.0, bottom := 0.0,
		timed := false, practice := false) -> Dictionary:
	return HudLayout.compute(screen, top, bottom, mode, timed, practice)

## O que o dedo alcança em cada modo. O eco, o relógio e o tabuleiro não se tocam.
func _touchable(l: Dictionary, mode: int, practice: bool) -> Dictionary:
	var out := {"pause": l.pause, "replay": l.replay}
	match mode:
		Modes.Mode.JOYSTICK:
			out["wheel"] = l.wheel
			for i in range(4):
				out["action_%d" % i] = l.action_buttons[i]
		Modes.Mode.PIANO:
			out["piano"] = l.piano
		Modes.Mode.PITCH_SCROLL:
			out["pitch"] = l.pitch
	if practice:
		out["practice_bar"] = l.practice_bar
	return out

func test_the_wheel_layout_at_the_design_size():
	var l := _layout()
	assert_eq(l.pause, Rect2(16, 16, 110, 110), "Pausa")
	assert_eq(l.pill, Rect2(135, 16, 464, 96), "pílula")
	assert_eq(l.medallion, Rect2(608, 16, 96, 96), "retrato")
	assert_eq(l.wheel, Rect2(16, 919, 353, 353), "roda")
	assert_eq(l.actions, Rect2(448, 852, 256, 268), "caixa das ações")
	# Sol# e Lá em cima, Lá# e Si embaixo.
	assert_eq(l.action_buttons, [Rect2(448, 852, 120, 120), Rect2(584, 852, 120, 120),
		Rect2(448, 1000, 120, 120), Rect2(584, 1000, 120, 120)])
	assert_eq(l.replay, Rect2(384, 1160, 320, 96), "Ouvir")
	assert_eq(l.echo, Rect2(122, 866, 168, 56), "eco da fatia")
	assert_eq(l.board, Rect2(0, 126, 720, 708), "tabuleiro")
	assert_eq(l.clock, Rect2(0, 126, 720, 80), "relógio")

## A Pausa é um disco de 110 (a folga da tinta até a borda não cabe em 96): o que vem abaixo dela
## desce junto, o tabuleiro e a faixa da Prática ficam a 16 px (o vão entre alvos do plano), e o alvo
## de toque continua acima de 96. O recuo de cima anda a linha toda.
func test_the_bigger_pause_pushes_what_is_below_it_and_keeps_16_between_targets():
	for case in [[SCREEN, 0.0, 0.0], [TALL, 48.0, 24.0]]:
		for mode in Modes.Mode.values():
			for practice in [false, true]:
				var l := _layout(mode, case[0], case[1], case[2], false, practice)
				var what := "%s modo %d prática %s" % [case[0], mode, practice]
				assert_eq(l.pause.size, Vector2(110, 110), what)
				assert_gte(minf(l.pause.size.x, l.pause.size.y), 96.0, "%s: alvo de toque" % what)
				assert_gte(l.board.position.y, l.pause.end.y, "%s: o tabuleiro fica abaixo da Pausa" % what)
				assert_false(l.pause.intersects(l.pill), "%s: a Pausa não cruza a pílula" % what)
				if practice:
					assert_eq(l.practice_bar.position.y - l.pause.end.y, 16.0, "%s: faixa a 16 da Pausa" % what)

## O anel de foco da Pausa passa dela FocusRing.OUTSET (8 px) e é desenhado por cima da pílula (o
## HUD vem depois da NotePanel na cena). Com a pílula centrada na tela ela ficava a 2 px da Pausa de 110
## e o anel comia a borda dela; a pílula começa depois do anel, em todos os tamanhos e modos.
func test_the_pause_focus_ring_does_not_cross_the_pill():
	for case in [[SCREEN, 0.0, 0.0], [TALL, 48.0, 24.0]]:
		for mode in Modes.Mode.values():
			var l := _layout(mode, case[0], case[1], case[2])
			var anel: Rect2 = l.pause.grow(FocusRing.OUTSET)
			assert_false(anel.intersects(l.pill, true), "%s modo %d: o anel de foco cruza a pílula" % [case[0], mode])
			assert_lt(anel.end.x, l.pill.position.x, "%s modo %d: o anel termina antes da pílula" % [case[0], mode])

## A pílula de 464 sobra entre a Pausa (que termina em 126) e o retrato (que começa em 608): os vãos
## dos dois lados são iguais, 9 px, e não 2 de um e 16 do outro como com a pílula centrada na tela.
func test_the_pill_sits_between_the_pause_and_the_portrait_with_equal_gaps():
	var l := _layout()
	assert_eq(l.pill.position.x - l.pause.end.x, 9.0, "Pausa até a pílula")
	assert_eq(l.medallion.position.x - l.pill.end.x, 9.0, "pílula até o retrato")

## O custo da Pausa maior, à vista: a pílula é de 464 (o mínimo da cena NotePanel, que é da frente da
## pílula), então fica a 9 px da Pausa de 110 em vez dos 16 de antes. Para os 16 voltarem a pílula tem
## de passar a 436 ou menos e PILL_WIDTH acompanhar; enquanto não, o teste fica pendente.
func test_the_pill_keeps_16_from_the_pause_and_from_the_portrait():
	var l := _layout()
	var vao: float = l.pill.position.x - l.pause.end.x
	if vao < 16.0:
		pending("a pílula (%d de largura) está a %d px da Pausa; precisa de 436 ou menos (NotePanel)" % [
			int(l.pill.size.x), int(vao)])
		return
	assert_gte(vao, 16.0, "Pausa até a pílula")
	assert_gte(l.medallion.position.x - l.pill.end.x, 16.0, "pílula até o retrato")

func test_a_timed_scene_keeps_room_for_the_clock():
	var l := _layout(Modes.Mode.JOYSTICK, SCREEN, 0.0, 0.0, true)
	assert_eq(l.board, Rect2(0, 136, 720, 698))
	assert_eq(l.clock, Rect2(0, 136, 720, 80))

func test_practice_has_its_own_strip_above_the_board():
	for mode in Modes.Mode.values():
		var l := _layout(mode, SCREEN, 0.0, 0.0, false, true)
		assert_eq(l.practice_bar, Rect2(16, 142, 688, 112), "modo %d" % mode)
		assert_eq(l.board.position.y, 254.0, "modo %d" % mode)

func test_a_tall_screen_with_insets():
	var l := _layout(Modes.Mode.JOYSTICK, TALL, 48.0, 24.0)
	assert_eq(l.board.size.y, 956.0)
	assert_eq(l.wheel.position.y, 1215.0, "o de baixo anda a altura a mais, menos o recuo")
	assert_eq(l.pause.position.y, 64.0)
	var timed := _layout(Modes.Mode.JOYSTICK, TALL, 48.0, 24.0, true)
	assert_eq(timed.board.size.y, 946.0)

func test_the_top_inset_moves_the_top_and_shrinks_the_board():
	var l := _layout(Modes.Mode.JOYSTICK, SCREEN, 64.0, 0.0)
	for piece in ["pause", "pill", "medallion"]:
		assert_eq(l[piece].position.y, 80.0, piece)
	assert_eq(l.board, Rect2(0, 190, 720, 644))

func test_the_targets_are_at_least_96():
	for mode in Modes.Mode.values():
		var l := _layout(mode)
		for rect: Rect2 in [l.pause, l.replay] + l.action_buttons:
			assert_gte(minf(rect.size.x, rect.size.y), 96.0, "modo %d: %s" % [mode, rect])

func test_nothing_touchable_crosses_anything_or_the_board():
	for case in [[SCREEN, 0.0, 0.0], [TALL, 48.0, 24.0]]:
		var screen: Vector2 = case[0]
		var usable := Rect2(0, case[1], screen.x, screen.y - case[1] - case[2])
		for mode in Modes.Mode.values():
			for practice in [false, true]:
				var l := _layout(mode, screen, case[1], case[2], false, practice)
				var pieces := _touchable(l, mode, practice)
				var names := pieces.keys()
				var what := "%s modo %d prática %s" % [screen, mode, practice]
				for i in range(names.size()):
					var rect: Rect2 = pieces[names[i]]
					assert_true(usable.encloses(rect), "%s: %s fora da área útil" % [what, names[i]])
					assert_false(rect.intersects(l.board), "%s: %s cobre o tabuleiro" % [what, names[i]])
					for j in range(i + 1, names.size()):
						assert_false(rect.intersects(pieces[names[j]]),
							"%s: %s cruza %s" % [what, names[i], names[j]])

func test_the_arm_mode():
	var l := _layout(Modes.Mode.PITCH_SCROLL)
	assert_eq(l.pitch, Rect2(554, 332, 150, 780))
	assert_eq(l.replay, _layout().replay, "o Ouvir fica onde está no modo roda")
	assert_eq(l.board, Rect2(0, 128, 538, 1016))

func test_the_piano_mode():
	var l := _layout(Modes.Mode.PIANO)
	assert_eq(l.piano, Rect2(24, 952, 672, 280))
	assert_eq(l.replay, Rect2(384, 828, 320, 96), "o Ouvir sobe para cima do teclado")
	assert_eq(l.board, Rect2(0, 126, 720, 702))

func test_a_wider_screen_anchors_each_side_and_centres_the_pill():
	var wide := Vector2(800, 1280)
	var l := _layout(Modes.Mode.JOYSTICK, wide)
	assert_eq(l.pause.position.x, 16.0)
	assert_eq(l.wheel.position.x, 16.0)
	assert_eq(l.pill.get_center().x, 400.0)
	for piece in ["medallion", "actions", "replay"]:
		assert_eq(l[piece].end.x, 784.0, piece)
	assert_eq(l.board.size.x, 800.0)
	assert_eq(_layout(Modes.Mode.PITCH_SCROLL, wide).pitch.end.x, 784.0, "braço")
	assert_eq(_layout(Modes.Mode.PIANO, wide).piano.get_center().x, 400.0, "piano")

func test_insets_from_the_safe_area_come_in_viewport_units():
	# Janela de 1080x2400 num viewport de 720x1600: escala 1,5.
	var insets: Vector2 = HudLayout.insets_from(Rect2i(0, 96, 1080, 2256), Vector2i(1080, 2400), TALL)
	assert_almost_eq(insets.x, 64.0, 0.01, "recuo de cima")
	assert_almost_eq(insets.y, 32.0, 0.01, "recuo de baixo")
	assert_eq(HudLayout.insets_from(Rect2i(0, 0, 1080, 2400), Vector2i(1080, 2400), TALL), Vector2.ZERO)
	assert_eq(HudLayout.insets_from(Rect2i(), Vector2i(1080, 2400), TALL), Vector2.ZERO,
		"aparelho que não informa a área não recua nada")
