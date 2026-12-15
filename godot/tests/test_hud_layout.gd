extends GutTest

# Onde cada peça do HUD da partida fica, na direção "ler em cima, tocar embaixo": Pausa,
# pílula e retrato no topo; roda, ações e Ouvir embaixo; o tabuleiro no que sobra.

const HudLayout := preload("res://scripts/HudLayout.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")

const SCREEN := Vector2(720, 1280)
const TALL := Vector2(720, 1600)
## Tela, recuo de cima e recuo de baixo. Os de 1280 são os que apertam o braço de 780: 24 e 24 é a
## barra de navegação do Android em 16:9, 42 e 0 e 64 e 0 são entalhes.
const ARM_CASES := [[SCREEN, 0.0, 0.0], [TALL, 48.0, 24.0], [SCREEN, 24.0, 24.0],
	[SCREEN, 42.0, 0.0], [SCREEN, 48.0, 0.0], [SCREEN, 64.0, 0.0]]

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
	assert_eq(l.pause, Rect2(16, 16, 96, 96), "Pausa")
	assert_eq(l.pill, Rect2(128, 8, 464, 112), "pílula")
	assert_eq(l.medallion, Rect2(608, 16, 96, 96), "retrato")
	assert_eq(l.wheel, Rect2(16, 919, 353, 353), "roda")
	assert_eq(l.actions, Rect2(448, 852, 256, 268), "caixa das ações")
	# Sol# e Lá em cima, Lá# e Si embaixo.
	assert_eq(l.action_buttons, [Rect2(448, 852, 120, 120), Rect2(584, 852, 120, 120),
		Rect2(448, 1000, 120, 120), Rect2(584, 1000, 120, 120)])
	assert_eq(l.replay, Rect2(384, 1160, 320, 96), "Ouvir")
	assert_eq(l.echo, Rect2(122, 866, 168, 56), "eco da fatia")
	assert_eq(l.board, Rect2(0, 120, 720, 714), "tabuleiro")
	assert_eq(l.clock, Rect2(0, 120, 720, 80), "relógio")

func test_a_timed_scene_keeps_room_for_the_clock():
	var l := _layout(Modes.Mode.JOYSTICK, SCREEN, 0.0, 0.0, true)
	assert_eq(l.board, Rect2(0, 144, 720, 690))
	assert_eq(l.clock, Rect2(0, 144, 720, 80))

## A faixa da Prática: duas linhas de 96 com 8 de vão, a 16 da pílula, e o tabuleiro logo abaixo.
func test_the_practice_strip_is_two_rows_of_96_below_the_pill():
	for mode in Modes.Mode.values():
		var l := _layout(mode, SCREEN, 0.0, 0.0, false, true)
		assert_eq(l.practice_bar, Rect2(16, 136, 688, 200), "modo %d" % mode)
		assert_eq(l.practice_bar.position.y, l.pill.end.y + 16.0, "16 de vão até a pílula, modo %d" % mode)
		assert_eq(l.board.position.y, l.practice_bar.end.y, "modo %d" % mode)
		assert_eq(l.board.position.y, 336.0, "modo %d" % mode)
	assert_eq(_layout(Modes.Mode.JOYSTICK, SCREEN, 0.0, 0.0, false, true).board, Rect2(0, 336, 720, 498))
	assert_eq(_layout(Modes.Mode.PIANO, SCREEN, 0.0, 0.0, false, true).board, Rect2(0, 336, 720, 492))
	assert_eq(_layout(Modes.Mode.PITCH_SCROLL, SCREEN, 0.0, 0.0, false, true).board, Rect2(0, 336, 538, 808))
	# Em 1600 só o que é de baixo desce 320: a faixa e a pílula ficam onde estão.
	var tall := _layout(Modes.Mode.JOYSTICK, TALL, 0.0, 0.0, false, true)
	assert_eq(tall.practice_bar, Rect2(16, 136, 688, 200))
	assert_eq(tall.pill, Rect2(128, 8, 464, 112))

## No braço, a faixa de 200 chegaria ao braço (que começava em 332): na Prática ele desce.
func test_the_arm_in_practice_never_starts_inside_the_strip():
	for case in ARM_CASES:
		var l := _layout(Modes.Mode.PITCH_SCROLL, case[0], case[1], case[2], false, true)
		assert_gte(l.pitch.position.y, l.practice_bar.end.y + 16.0, "braço, %s" % [case])
		assert_false(l.pitch.intersects(l.practice_bar), "braço cruza a faixa, %s" % [case])
		assert_false(l.pitch.intersects(l.replay), "braço cruza o Ouvir, %s" % [case])
	var l := _layout(Modes.Mode.PITCH_SCROLL, SCREEN, 0.0, 0.0, false, true)
	assert_eq(l.pitch, Rect2(554, 352, 150, 780))
	assert_false(l.pitch.intersects(l.replay), "o Ouvir fica livre: a faixa do braço termina em 1132")
	assert_eq(l.replay, Rect2(384, 1160, 320, 96))
	# Fora da Prática o braço segue onde estava.
	assert_eq(_layout(Modes.Mode.PITCH_SCROLL).pitch.position.y, 332.0)

## O braço não encolhe (780 de altura é o que dá 44 de semitom e 96 de alvo): quando os recuos o
## empurram até o Ouvir, é o Ouvir que passa para o lado livre, à esquerda do braço, sem sair
## da área útil nem cobrir o tabuleiro. Onde o braço cabe, o Ouvir fica onde sempre esteve.
func test_the_listen_button_makes_way_for_the_arm_in_practice():
	for case in ARM_CASES:
		var screen: Vector2 = case[0]
		var l := _layout(Modes.Mode.PITCH_SCROLL, screen, case[1], case[2], false, true)
		var what := "%s" % [case]
		var usable := Rect2(0, case[1], screen.x, screen.y - case[1] - case[2])
		assert_eq(l.pitch.size, Vector2(150, 780), "o braço não encolhe, %s" % what)
		assert_false(l.replay.intersects(l.pitch), "o Ouvir cruza o braço, %s" % what)
		assert_false(l.replay.intersects(l.board), "o Ouvir cobre o tabuleiro, %s" % what)
		assert_false(l.replay.intersects(l.practice_bar), "o Ouvir cruza a faixa, %s" % what)
		assert_true(usable.encloses(l.replay), "o Ouvir fora da área útil, %s" % what)
		assert_eq(l.replay.size, Vector2(320, 96), "o Ouvir mantém o alvo, %s" % what)
	# Cabe: o Ouvir não se mexe.
	assert_eq(_layout(Modes.Mode.PITCH_SCROLL, SCREEN, 0.0, 0.0, false, true).replay,
		Rect2(384, 1160, 320, 96))
	assert_eq(_layout(Modes.Mode.PITCH_SCROLL, TALL, 48.0, 24.0, false, true).replay.end.x, 704.0)
	# Aperta: o Ouvir fica à esquerda do braço, 16 de vão, na mesma altura de sempre.
	var tight := _layout(Modes.Mode.PITCH_SCROLL, SCREEN, 24.0, 24.0, false, true)
	assert_eq(tight.replay, Rect2(218, 1136, 320, 96))
	assert_eq(tight.pitch.position.x - tight.replay.end.x, 16.0, "16 de vão até o braço")
	# Fora da Prática o braço sobe até 332 e nunca precisa do desvio, com ou sem recuo.
	for inset in [[0.0, 0.0], [64.0, 0.0], [24.0, 24.0]]:
		var l := _layout(Modes.Mode.PITCH_SCROLL, SCREEN, inset[0], inset[1])
		assert_eq(l.replay.end.x, 704.0, "fora da Prática, recuos %s" % [inset])
		assert_false(l.replay.intersects(l.pitch))

func test_a_tall_screen_with_insets():
	var l := _layout(Modes.Mode.JOYSTICK, TALL, 48.0, 24.0)
	assert_eq(l.board.size.y, 962.0)
	assert_eq(l.wheel.position.y, 1215.0, "o de baixo anda a altura a mais, menos o recuo")
	assert_eq(l.pause.position.y, 64.0)
	var timed := _layout(Modes.Mode.JOYSTICK, TALL, 48.0, 24.0, true)
	assert_eq(timed.board.size.y, 938.0)

func test_the_top_inset_moves_the_top_and_shrinks_the_board():
	var l := _layout(Modes.Mode.JOYSTICK, SCREEN, 64.0, 0.0)
	for piece in ["pause", "medallion"]:
		assert_eq(l[piece].position.y, 80.0, piece)
	assert_eq(l.pill.position.y, 72.0, "a pílula, 8 px mais alta que a Pausa")
	assert_eq(l.board, Rect2(0, 184, 720, 650))

## A pílula tem 112 e a Pausa e o medalhão 96: dividem o centro, e só a pílula cresce.
func test_the_pill_shares_its_centre_with_the_pause_and_the_medallion():
	for inset in [0.0, 64.0]:
		var l := _layout(Modes.Mode.JOYSTICK, SCREEN, inset)
		var centre: float = 64.0 + inset
		assert_eq(l.pill.size, Vector2(464, 112))
		assert_eq(l.pill.get_center().y, centre, "pílula, recuo %d" % inset)
		assert_eq(l.pause.get_center().y, centre, "Pausa, recuo %d" % inset)
		assert_eq(l.medallion.get_center().y, centre, "retrato, recuo %d" % inset)
		assert_eq(l.pause.size, Vector2(96, 96))
		assert_eq(l.medallion.size, Vector2(96, 96))
		assert_false(l.pill.intersects(l.pause), "a pílula cruza a Pausa")
		assert_false(l.pill.intersects(l.medallion), "a pílula cruza o retrato")
	var l := _layout()
	assert_eq(l.pause, Rect2(16, 16, 96, 96))
	assert_eq(l.medallion, Rect2(608, 16, 96, 96))

func test_the_targets_are_at_least_96():
	for mode in Modes.Mode.values():
		var l := _layout(mode)
		for rect: Rect2 in [l.pause, l.replay] + l.action_buttons:
			assert_gte(minf(rect.size.x, rect.size.y), 96.0, "modo %d: %s" % [mode, rect])

func test_nothing_touchable_crosses_anything_or_the_board():
	for case in ARM_CASES:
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
	assert_eq(l.board, Rect2(0, 136, 538, 1008))

func test_the_piano_mode():
	var l := _layout(Modes.Mode.PIANO)
	assert_eq(l.piano, Rect2(24, 952, 672, 280))
	assert_eq(l.replay, Rect2(384, 828, 320, 96), "o Ouvir sobe para cima do teclado")
	assert_eq(l.board, Rect2(0, 120, 720, 708))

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
