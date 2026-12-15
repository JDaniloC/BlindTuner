extends GutTest

const ModalScene := preload("res://scenes/NoteColorModal.tscn")
const CD := preload("res://scripts/ColorDistance.gd")

## Nunca o arquivo real do jogador -- ver test_color_scheme_settings.gd.
const TEST_PATH := "user://test_note_modal.cfg"

func before_each():
	ColorSchemeSettings.config_path = TEST_PATH
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)

func after_each():
	ColorSchemeSettings.reset_to_defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	ColorSchemeSettings.config_path = ColorSchemeSettings.CONFIG_PATH

func _make():
	var m = ModalScene.instantiate()
	add_child_autofree(m)
	return m

func test_open_for_shows_the_current_color_of_that_note():
	var m = _make()
	m.open_for(0)
	assert_eq(m._pending, NoteMapping.color_for("C4"))

func test_open_for_makes_it_visible():
	var m = _make()
	assert_false(m.visible, "começa escondido")
	m.open_for(0)
	assert_true(m.visible)

func test_open_for_out_of_range_does_not_open_or_crash():
	var m = _make()
	m.open_for(99)
	assert_false(m.visible, "índice inválido não abre o modal")

func test_open_for_syncs_the_hue_slider_with_the_note_color():
	# O slider é o ÚNICO controle de edição do modal e não era asseverado.
	var m = _make()
	m.open_for(0)
	assert_almost_eq(m._hue.value, NoteMapping.color_for("C4").h * 360.0, 1.0)

func test_hue_slider_is_a_large_touch_target():
	# A spec pede slider grande; o padrão do tema é um fio de ~8px com pegador
	# de 16x16, hostil pra baixa visão e motricidade reduzida.
	var m = _make()
	assert_gte(m._hue.custom_minimum_size.y, 44.0)

## O HSlider desenha o trilho com a altura mínima da stylebox, não com a do
## controle: sem margem de conteúdo ela é 0 e o espectro não aparece.
func test_the_hue_track_has_a_visible_height():
	var m = _make()
	var track: StyleBox = m._hue.get_theme_stylebox("slider")
	assert_eq(track.get_minimum_size().y, float(m.SLIDER_TRACK_H))
	assert_lte(track.get_minimum_size().y, m._hue.custom_minimum_size.y,
		"o trilho cabe na altura do slider")

func test_changing_hue_updates_the_preview():
	var m = _make()
	m.open_for(0)
	m._on_hue_changed(200.0)
	assert_eq(m._preview.color, m._pending, "o preview precisa acompanhar a cor pendente")

func test_changing_hue_keeps_saturation_and_value():
	var m = _make()
	m.open_for(0)
	var antes = m._pending
	m._on_hue_changed(200.0)
	assert_almost_eq(m._pending.s, antes.s, 0.02)
	assert_almost_eq(m._pending.v, antes.v, 0.02)

func test_no_warning_before_the_player_touches_anything():
	# O Alto Contraste repete matiz entre natural e sustenido DE PROPÓSITO, o
	# que acendia o aviso em 8 das 12 notas assim que o modal abria. O jogador
	# não é culpado por um conflito que veio de fábrica.
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme("alto_contraste")
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var m = _make()
	for i in range(12):
		m.open_for(i)
		assert_false(m._warning.visible,
			"nota %d não pode avisar antes de o jogador mexer" % i)

func test_conflict_warning_appears_for_a_near_duplicate():
	var m = _make()
	m.open_for(0)
	# Copia a cor da nota vizinha -- conflito garantido.
	m._set_pending(NoteMapping.color_for("Cs4"))
	assert_true(m._warning.visible, "deveria avisar que ficou parecida com outra nota")
	assert_true(m._warning_label.text.contains(NoteMapping.label_for("Cs4")),
		"o aviso precisa dizer COM QUAL nota conflita")

func test_no_warning_for_a_distinct_color():
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("C4"))
	assert_false(m._warning.visible, "a própria cor da nota não conflita consigo mesma")

func test_warning_never_blocks_confirmation():
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	assert_false(m._confirm_btn.disabled, "o aviso é não-bloqueante; a escolha é do jogador")

func test_keep_anyway_dismisses_the_warning_without_changing_the_color():
	# A spec exige uma saída que preserve a escolha do jogador, não só a que
	# "corrige" pra ele.
	var m = _make()
	m.open_for(0)
	var escolhida = NoteMapping.color_for("Cs4")
	m._set_pending(escolhida)
	assert_true(m._warning.visible)
	m._on_keep_pressed()
	assert_false(m._warning.visible, "o aviso some")
	assert_eq(m._pending, escolhida, "mas a cor escolhida continua intacta")

func test_auto_adjust_resolves_the_conflict():
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_auto_adjust_pressed()
	assert_false(m._warning.visible, "depois do ajuste automático não deveria haver conflito")

func test_auto_adjust_syncs_the_slider():
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_auto_adjust_pressed()
	assert_almost_eq(m._hue.value, m._pending.h * 360.0, 1.0,
		"o slider precisa acompanhar o ajuste automático")

func test_confirm_applies_the_color_to_the_scheme():
	var m = _make()
	m.open_for(0)
	m._set_pending(Color("#123456"))
	m._on_confirm_pressed()
	assert_eq(NoteMapping.color_for("C4"), Color("#123456"))

func test_cancel_does_not_apply():
	var m = _make()
	var antes = NoteMapping.color_for("C4")
	m.open_for(0)
	m._set_pending(Color("#123456"))
	m._on_cancel_pressed()
	assert_eq(NoteMapping.color_for("C4"), antes, "cancelar não pode alterar a paleta")

func test_a_factory_conflict_is_not_blamed_on_the_player_after_one_slider_step():
	# O flag "já mexeu" só adiava o problema um passo: no Alto Contraste, 8 das 12
	# notas já nascem em conflito (o sustenido é a natural com L* +10), e um grau
	# de slider acendia o aviso acusando o jogador por isso.
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme("alto_contraste")
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var m = _make()
	m.open_for(0)  # Dó, que conflita de fábrica com o Dó#
	assert_false(CD.conflicts_for(m._pending, ColorSchemeSettings.active_palette(), 0).is_empty(),
		"pré-condição: a cor de fábrica do Dó conflita mesmo com outra nota")
	m._on_hue_changed(m._hue.value + 1.0)
	assert_false(m._warning.visible,
		"um grau de slider não pode fazer o jogo acusar um conflito de fábrica")

func test_the_warning_still_appears_when_the_player_creates_the_conflict():
	# A contrapartida do teste acima: o aviso não pode ter virado decorativo.
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.set_scheme("alto_contraste")
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))  # copiou a cor da vizinha
	assert_true(m._warning.visible, "agravar um conflito até a cor idêntica precisa avisar")

func test_reopening_a_note_the_player_broke_keeps_warning_about_it():
	# Regressão: a linha de base saía da cor ATUAL da nota. Quem confirmasse (por
	# engano, ou depois de "Manter assim mesmo") uma cor idêntica à do Dó# e
	# reabrisse o Dó justamente para consertar recebia {Dó#: ~0} como linha de
	# base -- e como ΔE nunca é negativo, "atuais >= antes - AGRAVO_MIN" ficava
	# sempre verdadeiro. O conflito que o jogador criou virava desculpa para si
	# mesmo, e o editor cegava justamente na nota que ele já tinha errado.
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_confirm_pressed()

	m.open_for(0)
	assert_true(m._warning.visible, "reabrir a nota errada tem que continuar avisando")
	assert_true(m._warning_label.text.contains(NoteMapping.label_for("Cs4")),
		"o aviso precisa nomear o Dó#, que é com quem a cor gravada colide")

func test_a_broken_note_still_warns_when_the_player_slides_back_onto_the_conflict():
	# O mesmo beco dentro de UMA sessão de edição: com a linha de base
	# contaminada, o aviso funcionava nos outros matizes e emudecia justamente
	# quando o jogador voltava para a cor que colide.
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_confirm_pressed()

	m.open_for(0)
	m._on_hue_changed(150.0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	assert_true(m._warning.visible, "voltar para a cor que colide não pode emudecer o aviso")

func test_reopening_a_note_edited_to_a_distinct_color_stays_quiet():
	# A contrapartida: tirar o álibi da cor gravada não pode transformar o modal
	# num acusador que abre gritando. Cor sem conflito nenhum continua sem aviso.
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_auto_adjust_pressed()
	m._on_confirm_pressed()

	m.open_for(0)
	assert_false(m._warning.visible, "cor sem conflito não pode avisar ao reabrir")

func test_no_scheme_opens_the_editor_already_accusing_the_player():
	# Contrapartida do achado acima, nos TRÊS esquemas e nas 12 notas: a linha de
	# base passou a exigir cor de fábrica, e o risco de conserto era o modal virar
	# acusador e abrir gritando em cima de uma paleta que o jogador nem tocou.
	# O Clássico entra de propósito -- é a paleta reconhecidamente ruim (Ré e Lá a
	# ΔE ~8), e nem ela pode ser cobrada de quem só a escolheu.
	for id in ColorSchemes.SCHEME_IDS:
		ColorSchemeSettings.reset_to_defaults()
		ColorSchemeSettings.set_scheme(id)
		ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
		var m = _make()
		for i in range(12):
			m.open_for(i)
			assert_false(m._warning.visible,
				"%s: nota %d acusada sem o jogador ter mexido em nada" % [id, i])

func test_auto_adjust_still_works_on_a_note_reopened_in_conflict():
	# Caminho novo criado pelo conserto: o aviso agora aparece já na abertura de
	# uma nota que o jogador estragou. A saída oferecida ali não pode ser um botão
	# que não resolve nada.
	var m = _make()
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	m._on_confirm_pressed()

	m.open_for(0)
	assert_true(m._warning.visible, "pré-condição: reabre avisando")
	m._on_auto_adjust_pressed()
	assert_false(m._warning.visible, "'Ajustar automaticamente' precisa resolver o conflito")
	assert_true(CD.conflicts_for(m._pending, ColorSchemeSettings.active_palette(), 0).is_empty(),
		"e resolver de verdade, não só esconder o aviso")

func test_warning_text_is_readable_against_the_warning_panel():
	# O painel ganhou fundo próprio, mas o Label herdava a fonte escura do tema:
	# 1,53:1, abaixo até do piso de 3:1 de texto grande. É a única frase que
	# explica por que o aviso apareceu.
	var m = _make()
	var fundo = m._warning.get_theme_stylebox("panel").bg_color
	var texto = m._warning_label.get_theme_color("font_color")
	var razao = CD.contrast_ratio(texto, fundo)
	assert_gte(razao, 4.5,
		"texto do aviso a %.2f:1 sobre o painel -- ilegível para o público do jogo" % razao)

## O aviso é a mesma faixa do aviso da Pausa: fundo próprio, contorno e letra de tinta.
func test_the_warning_is_the_warning_strip_of_the_theme():
	var m = _make()
	assert_eq(m._warning.theme_type_variation, &"FaixaAviso")
	assert_false(m._warning.has_theme_stylebox_override("panel"))
	assert_false(m._warning_label.has_theme_color_override("font_color"))
	var estilo := m._warning.get_theme_stylebox("panel") as StyleBoxFlat
	var tinta: Color = m._warning_label.get_theme_color("font_color")
	assert_gte(estilo.border_width_top, 2)
	assert_eq(estilo.border_color, tinta)

## O trilho do matiz tem 3 px de tinta em volta, que não esticam com ele: sem contorno, o
## amarelo e o ciano somem no papel.
func test_the_hue_track_has_an_ink_outline():
	var m = _make()
	var box := m._hue.get_theme_stylebox("slider") as StyleBoxTexture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		assert_eq(box.get_texture_margin(side), 3.0, "lado %d" % side)
	var image: Image = box.texture.get_image()
	var w := image.get_width()
	var h := image.get_height()
	for at: Vector2i in [Vector2i(0, 0), Vector2i(w / 2, 2), Vector2i(w / 2, h - 3),
			Vector2i(2, h / 2), Vector2i(w - 3, h / 2), Vector2i(w - 1, h - 1)]:
		var pixel := image.get_pixelv(at)
		for canal in 3:
			assert_almost_eq(pixel[canal], m.BORDER[canal], 0.01, "tinta em %s" % at)
	for x: int in [3, w / 2, w - 4]:
		assert_gt(image.get_pixel(x, h / 2).s, 0.8, "espectro em x=%d" % x)

## A prévia é a fatia da roda, de 45 graus, com contorno de tinta sobre o papel: é o que
## segura as cores claras, como a moldura fazia.
func test_the_preview_is_a_wheel_slice_with_an_ink_outline():
	var m = _make()
	assert_eq(m._preview.ABERTURA, 45.0)
	assert_eq(m._preview.contorno, m.BORDER)
	assert_gte(m._preview.ESPESSURA, 3.0)
	var card: Node = m._preview.get_parent()
	while card != m and not card is PanelContainer:
		card = card.get_parent()
	assert_true(card is PanelContainer, "a fatia fica num cartão de papel")
	var paper: Color = card.get_theme_stylebox("panel").bg_color
	assert_gte(CD.contrast_ratio(m._preview.contorno, paper), 3.0)

func test_the_hue_grabber_is_56():
	var m = _make()
	for icon in ["grabber", "grabber_highlight"]:
		assert_eq(m._hue.get_theme_icon(icon).get_size(), Vector2(56, 56), icon)

## O HSlider não tem anel de foco: quem mostra onde o teclado está é o pegador destacado.
func test_the_focused_hue_slider_is_told_apart():
	var m = _make()
	var normal: Image = m._hue.get_theme_icon("grabber").get_image()
	var focused: Image = m._hue.get_theme_icon("grabber_highlight").get_image()
	var middle := Vector2i(28, 28)
	assert_ne(focused.get_pixelv(middle), normal.get_pixelv(middle))
	assert_gte(CD.contrast_ratio(focused.get_pixelv(middle), m.BORDER), 3.0)

## Menos e mais andam 5 graus, só no matiz, e dão a volta no círculo.
func test_minus_and_plus_step_the_hue_by_five_degrees():
	var m = _make()
	m.open_for(0)
	m._hue.value = 100.0
	var before: Color = m._pending
	m._plus_btn.pressed.emit()
	assert_eq(m._hue.value, 105.0)
	assert_almost_eq(m._pending.h * 360.0, 105.0, 1.0)
	assert_almost_eq(m._pending.s, before.s, 0.02)
	assert_almost_eq(m._pending.v, before.v, 0.02)
	m._minus_btn.pressed.emit()
	m._minus_btn.pressed.emit()
	assert_eq(m._hue.value, 95.0)
	m._hue.value = 2.0
	m._minus_btn.pressed.emit()
	assert_eq(m._hue.value, 357.0, "o matiz é um círculo")
	m._plus_btn.pressed.emit()
	assert_eq(m._hue.value, 2.0)

func test_the_editor_controls_are_large():
	var phone := SubViewport.new()
	phone.size = Vector2i(720, 1280)
	add_child_autofree(phone)
	var m = ModalScene.instantiate()
	phone.add_child(m)
	m.open_for(0)
	m._set_pending(NoteMapping.color_for("Cs4"))
	await wait_frames(4)
	for button: Button in [m._minus_btn, m._plus_btn]:
		assert_eq(button.size, Vector2(96, 96), button.accessibility_name)
	assert_eq(m._confirm_btn.size, Vector2(624, 120))
	assert_eq(m._cancel_btn.size, Vector2(624, 96))
	for button: Button in [m._auto_btn, m._keep_btn]:
		assert_true(button.is_visible_in_tree())
		assert_gte(button.size.y, 96.0, button.text)
	assert_gte(m._preview.size.y, 200.0, "a fatia continua grande com o aviso")
	assert_true(Rect2(0, 0, 720, 1280).encloses(m._cancel_btn.get_global_rect()))

func test_hue_track_spectrum_is_not_covered_by_the_default_grabber_area():
	# O tema do projeto não define HSlider: sem override, o "grabber_area" padrão
	# da engine desenha por cima do trilho, da borda esquerda até o pegador, e
	# lava o pedaço do espectro para onde o jogador arrasta.
	var m = _make()
	assert_true(m._hue.get_theme_stylebox("grabber_area") is StyleBoxEmpty,
		"o espectro do trilho não pode ficar coberto")
	assert_true(m._hue.get_theme_stylebox("slider") is StyleBoxTexture,
		"o trilho precisa continuar sendo o espectro de matiz")
