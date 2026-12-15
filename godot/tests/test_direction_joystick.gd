extends GutTest

const JoystickScene := preload("res://scenes/DirectionJoystick.tscn")

func _make_joystick():
	var j = JoystickScene.instantiate()
	add_child_autofree(j)
	return j

func before_each():
	ColorSchemeSettings.reset_to_defaults()
	CueSettings.set_level(0)

func after_each():
	# reset_to_defaults() religa o interruptor de pistas junto com a paleta: é o
	# contrato que impede um teste de contaminar o próximo.
	ColorSchemeSettings.reset_to_defaults()
	# CueSettings é autoload e não se reseta sozinho: sem isto, um teste que sobe
	# o nível de pista vaza para os seguintes (deste arquivo e dos próximos). O
	# joystick não consulta mais o nível, mas há teste aqui que o sobe justamente
	# para provar que ele deixou de mandar nas fatias.
	CueSettings.set_level(0)

func test_vector_to_note_snaps_to_north():
	# No Godot 2D, Y aponta pra baixo. "Norte" no joystick = thumb pra cima = y negativo.
	var note = _make_joystick().vector_to_note(Vector2(0, -50))
	assert_eq(note, "C4")

func test_vector_to_note_snaps_to_east():
	# East (90°) = D4 no novo mapeamento contíguo
	var note = _make_joystick().vector_to_note(Vector2(50, 0))
	assert_eq(note, "D4")

func test_vector_to_note_snaps_to_south():
	# South (180°) = E4 no novo mapeamento contíguo
	var note = _make_joystick().vector_to_note(Vector2(0, 50))
	assert_eq(note, "E4")

func test_vector_to_note_snaps_to_west():
	# West (270°) = Fs4 no novo mapeamento contíguo
	var note = _make_joystick().vector_to_note(Vector2(-50, 0))
	assert_eq(note, "Fs4")

func test_zero_vector_returns_empty():
	assert_eq(_make_joystick().vector_to_note(Vector2.ZERO), "")

func test_slice_index_for_angle_zero():
	assert_eq(_make_joystick().slice_index_for_angle(0.0), 0)

func test_slice_index_for_angle_30():
	# 30° → Cs4 (índice 1) no novo mapeamento
	assert_eq(_make_joystick().slice_index_for_angle(30.0), 1)

func test_slice_index_for_angle_180():
	# 180° = E4 (cardinal sul no novo mapeamento). Índice da fatia = 4.
	assert_eq(_make_joystick().slice_index_for_angle(180.0), 4)

func test_slice_index_for_angle_wraps_360():
	assert_eq(_make_joystick().slice_index_for_angle(360.0), 0)

func test_slice_index_for_angle_negative_wraps():
	# -30° = 330°: mais próximo de G4 (315°, 15° away) que C4 (360°, 30° away). G4 = índice 7.
	assert_eq(_make_joystick().slice_index_for_angle(-30.0), 7)

func test_slice_color_uses_note_color_when_control_cues_are_on():
	var j = _make_joystick()
	assert_eq(j.slice_display_color("C4"), NoteMapping.color_for("C4"))

func test_slice_color_is_neutral_when_control_cues_are_off():
	ColorSchemeSettings.set_control_cues(false)
	var j = _make_joystick()
	assert_eq(j.slice_display_color("C4"), j.NEUTRAL_SLICE)

func test_slices_recolor_when_the_control_cues_switch_flips():
	# Vira o interruptor com o joystick JÁ VIVO: é o caminho do sinal, e o único
	# que pega a conexão de control_cues_changed estar faltando.
	var j = _make_joystick()
	ColorSchemeSettings.set_control_cues(false)
	assert_eq(Color(j._slice_polygons[0].color.r, j._slice_polygons[0].color.g, j._slice_polygons[0].color.b), j.NEUTRAL_SLICE)

func test_the_cue_level_no_longer_touches_the_slices():
	# A inversão: o nível de pista governa só o que o HUD conta sobre a nota
	# TOCADA. No "só som" as fatias continuam coloridas e nomeadas -- parece bug,
	# é o ponto da mudança.
	var j = _make_joystick()
	var i: int = j._slice_note_keys.find("C4")
	CueSettings.set_level(3)
	var pintada: Color = j._slice_polygons[i].color
	var esperada: Color = NoteMapping.color_for("C4")
	assert_eq(Color(pintada.r, pintada.g, pintada.b), Color(esperada.r, esperada.g, esperada.b),
		"no 'só som' a fatia continua com a cor da nota")
	assert_eq(j._slice_labels[i].text, NoteMapping.label_for("C4"),
		"no 'só som' a fatia continua nomeada")

func test_only_eight_slices_built():
	var j = _make_joystick()
	assert_eq(j._slice_polygons.size(), 8, "4 fatias mortas (ações) saem do círculo")

func test_slice_note_keys_are_movement_only():
	var j = _make_joystick()
	for k in j._slice_note_keys:
		assert_true(NoteMapping.is_movement_note(k), "%s deveria ser movement" % k)
		assert_false(NoteMapping.is_action_note(k), "%s não é ação" % k)

func test_vector_to_note_at_30deg_snaps_to_cs4():
	# 30° no layout direcional: Cs4 (45°, 15° away) vence C4 (0°, 30° away).
	var j = _make_joystick()
	var rad := deg_to_rad(30.0)
	var v := Vector2(sin(rad), -cos(rad)) * 50.0
	assert_eq(j.vector_to_note(v), "Cs4")

func test_vector_to_note_at_120deg_snaps_to_ds4():
	# 120° → Ds4 (135°, 15° away) vence D4 (90°, 30° away).
	var j = _make_joystick()
	var rad := deg_to_rad(120.0)
	var v := Vector2(sin(rad), -cos(rad)) * 50.0
	assert_eq(j.vector_to_note(v), "Ds4")

func test_slice_index_for_angle_is_fatia_index_0_to_7():
	# Layout direcional: 8 fatias a 45°. slice_index_for_angle retorna 0..7
	# usando o mesmo snap que vector_to_note (consistência highlight ↔ emit).
	var j = _make_joystick()
	var expected = [0, 1, 2, 3, 4, 5, 6, 7]
	for i in range(8):
		assert_eq(j.slice_index_for_angle(float(i * 45)), expected[i],
			"ângulo %d deveria mapear para fatia %d" % [i*45, expected[i]])

func test_eight_slices_cover_full_circle():
	# Nenhuma das 8 fatias é "gap" — todas representam direções.
	var j = _make_joystick()
	assert_eq(j._slice_polygons.size(), 8)
	for i in range(8):
		assert_true(NoteMapping.is_movement_note(j._slice_note_keys[i]))
	assert_eq(j._slice_note_keys, ["C4","Cs4","D4","Ds4","E4","F4","Fs4","G4"])

func test_each_slice_has_a_direction_icon():
	var j = _make_joystick()
	assert_eq(j._slice_icons.size(), 8, "uma seta por fatia de movimento")
	for icon in j._slice_icons:
		assert_not_null(icon._texture, "fatia sem textura de seta")

func test_slice_icons_point_to_correct_screen_direction():
	# Regressão: direction em NoteMapping é vetor de GRID isométrico, não
	# bússola de tela -- ver comentário em ActionIcon.ICON_FOR_DIRECTION.
	# C4 fica na fatia norte do joystick (índice 0) e deve exibir a seta
	# "north" (reto pra cima na tela); E4 é a fatia oposta (índice 4, sul)
	# e deve exibir "south".
	var j = _make_joystick()
	var c4_index: int = j._slice_note_keys.find("C4")
	var e4_index: int = j._slice_note_keys.find("E4")
	assert_eq(j._slice_icons[c4_index]._texture.resource_path, "res://assets/ui/icons/north.svg",
		"fatia da C4 (norte do joystick) deveria exibir a seta north")
	assert_eq(j._slice_icons[e4_index]._texture.resource_path, "res://assets/ui/icons/south.svg",
		"fatia da E4 (sul do joystick, oposta à C4) deveria exibir a seta south")

func test_each_slice_has_a_note_label():
	var j = _make_joystick()
	assert_eq(j._slice_labels.size(), 8, "um rótulo por fatia de movimento")

func test_labels_show_note_names_when_control_cues_are_on():
	var j = _make_joystick()
	for i in range(j._slice_labels.size()):
		assert_eq(j._slice_labels[i].text, NoteMapping.label_for(j._slice_note_keys[i]))

func test_labels_are_empty_when_the_control_cues_switch_is_flipped_off():
	var j = _make_joystick()
	ColorSchemeSettings.set_control_cues(false)  # sinal dispara com o joystick já vivo
	for lbl in j._slice_labels:
		assert_eq(lbl.text, "", "o nome é pista e some com o interruptor")

func test_labels_are_empty_when_built_with_the_control_cues_already_off():
	# Complemento do teste acima: lá o interruptor vira com o joystick vivo
	# (caminho do sinal); aqui ele já está desligado quando o joystick nasce
	# (caminho do _ready).
	ColorSchemeSettings.set_control_cues(false)
	var j = _make_joystick()
	for lbl in j._slice_labels:
		assert_eq(lbl.text, "")

func test_icons_stay_visible_even_when_the_control_cues_are_off():
	# Ícone é afordância, não pista: a seta diz a mesma coisa que a posição da
	# fatia já dizia, então não revela nada e fica sempre.
	ColorSchemeSettings.set_control_cues(false)
	var j = _make_joystick()
	for icon in j._slice_icons:
		assert_not_null(icon._texture)

func test_labels_do_not_steal_the_drag():
	var j = _make_joystick()
	for lbl in j._slice_labels:
		assert_eq(lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)

func test_labels_draw_on_top_of_the_icons():
	# Em Node2D a ordem de filho é a ordem de desenho: o rótulo precisa entrar
	# depois do ícone, senão a seta cobre o nome.
	var j = _make_joystick()
	for i in range(8):
		assert_gt(j._slice_labels[i].get_index(), j._slice_icons[i].get_index(),
			"rótulo da fatia %d desenha antes do ícone" % i)

func test_label_sits_outside_the_icon_box():
	# Regressão de leitura: plantado no mesmo raio do ícone, o nome sairia por
	# cima da seta. O rótulo mora num anel mais externo que a caixa do ícone.
	var j = _make_joystick()
	for i in range(8):
		var lbl: Label = j._slice_labels[i]
		var icon: Control = j._slice_icons[i]
		var raio_do_rotulo := (lbl.position + lbl.size * 0.5).length()
		var raio_do_icone := (icon.position + icon.size * 0.5).length()
		assert_gt(raio_do_rotulo, raio_do_icone + icon.size.y * 0.5,
			"o nome da fatia %d cai dentro da caixa da seta" % i)

## Os 4 cantos da caixa do rótulo, em coordenadas de _slices_root (centro = 0,0).
## Medir o centro, ou a aresta radial, é medir onde o rótulo NÃO corta primeiro:
## numa caixa de 60x37 plantada a 45°, o canto chega 24px mais longe que a aresta
## que os testes antigos olhavam.
## Cantos do que é PINTADO, não da caixa do Label. O contorno é desenhado fora
## dos limites do nó e não entra no mínimo dele, então uma caixa inteiramente
## dentro do disco ainda pode ter halo por cima do aro ou da fatia vizinha.
## Medido: com a caixa como régua, um contorno de 12px passava limpo nos dois
## testes abaixo enquanto a tinta chegava a 29,2° -- numa cunha de ±22,5°.
##
## União, e não só a tinta: a caixa pode ser mais larga que o texto (é o caso
## hoje) e a tinta pode ser mais larga que a caixa (contorno grosso). Quem manda
## é a maior das duas em cada eixo.
func _cantos_do_rotulo(lbl: Label) -> Array[Vector2]:
	var centro: Vector2 = lbl.position + lbl.size * 0.5
	var contorno: float = lbl.get_theme_constant("outline_size")
	var tinta: Vector2 = lbl.get_theme_font("font").get_string_size(
		lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl.get_theme_font_size("font_size")
	) + Vector2(contorno, contorno) * 2.0
	var meio := Vector2(maxf(lbl.size.x, tinta.x), maxf(lbl.size.y, tinta.y)) * 0.5
	return [
		centro - meio,
		centro + Vector2(meio.x, -meio.y),
		centro + Vector2(-meio.x, meio.y),
		centro + meio,
	]

func test_labels_are_centred_on_their_slice_anchor():
	# A caixa DECLARADA é 60x36, mas o Label é clampado no mínimo combinado
	# (linha de fonte + contorno) e mede 60x37: centrar por LABEL_SIZE_FRAC em vez
	# de pelo tamanho real deixava o rótulo meio pixel fora de centro, e o desvio
	# cresce em (size - box)/2 a cada aumento de RADIUS, de LABEL_FONT_FRAC ou da
	# fonte do sistema por acessibilidade.
	var j = _make_joystick()
	for i in range(8):
		var lbl: Label = j._slice_labels[i]
		var centro: Vector2 = lbl.position + lbl.size * 0.5
		var ancora: Vector2 = j._slice_anchor(i, j.LABEL_RADIUS_FRAC)
		assert_almost_eq((centro - ancora).length(), 0.0, 0.001,
			"o nome da fatia %d nasce %.2fpx fora do centro da âncora" % [i, (centro - ancora).length()])

func test_labels_stay_inside_the_joystick_disc():
	# Fora do disco o nome fica sobre o cenário e some. Mede os 4 CANTOS: a versão
	# anterior comparava `raio + altura/2` (114) contra o disco (138) enquanto o
	# canto real chegava a 130,9 -- 24px de folga fantasma. Com LABEL_RADIUS_FRAC
	# em 0,87 o canto sai do disco e aquele teste continuava verde.
	var j = _make_joystick()
	var limite: float = j.RADIUS + j.BACKDROP_OVERHANG
	for i in range(8):
		for canto in _cantos_do_rotulo(j._slice_labels[i]):
			assert_lte(canto.length(), limite,
				"o canto %s do nome da fatia %d cai a %.1fpx do centro, fora do disco de %.1f" % [
					canto, i, canto.length(), limite])

func test_labels_do_not_bleed_into_the_neighbouring_slice():
	# A fatia é uma cunha de 45° e a caixa do rótulo é alinhada à TELA, não à
	# cunha: nas 4 fatias diagonais ela entra torta, e quem encosta na fronteira é
	# um canto, não a meia-largura no raio do centro (o que a versão anterior
	# media, concedendo folga fantasma pelo mesmo motivo do teste acima).
	var j = _make_joystick()
	var meia_cunha: float = j.SLICE_ANGLE_DEG * 0.5
	for i in range(8):
		var ang_do_centro: float = i * j.SLICE_ANGLE_DEG
		for canto in _cantos_do_rotulo(j._slice_labels[i]):
			# Mesma convenção de _slice_anchor: 0° = Norte da tela (-y).
			var ang: float = rad_to_deg(atan2(canto.x, -canto.y))
			var desvio: float = absf(wrapf(ang - ang_do_centro, -180.0, 180.0))
			assert_lte(desvio, meia_cunha,
				"o canto %s do nome da fatia %d está a %.1f° do eixo, fora da cunha de ±%.1f°" % [
					canto, i, desvio, meia_cunha])

func test_the_thumb_does_not_cover_the_arrows_at_rest():
	# Defeito que NENHUMA medição pegou e só apareceu numa captura de tela: com o
	# thumb em 0,35 do raio (49px) e as setas a 0,34 (47,6px), o disco branco
	# ficava POR CIMA das setas e só as pontas escapavam. Em repouso -- que é
	# exatamente quando o jogador aprende qual direção é qual nota.
	#
	# O thumb só sai do centro enquanto se arrasta, então "em repouso" é o caso a
	# fixar, não o caso raro.
	var j = _make_joystick()
	var IconScript = load("res://scripts/ActionIcon.gd")
	var seta_dentro: float = j.RADIUS * j.ICON_RADIUS_FRAC - (j.ICON_SIDE * IconScript.ICON_FRAC) * 0.5
	assert_gt(seta_dentro, j.THUMB_RADIUS,
		"a seta começa a %.1fpx do centro e o thumb vai até %.1fpx" % [
			seta_dentro, j.THUMB_RADIUS])

func test_the_arrow_and_the_note_name_do_not_overlap():
	# ICON_RADIUS_FRAC, LABEL_RADIUS_FRAC, LABEL_FONT_FRAC e LABEL_OUTLINE_SIZE
	# dividem o MESMO anel: da ponta da seta até a borda da fatia. Mexer em um só
	# faz o nome subir por cima da seta, e nada mais no arquivo acusa isso -- os
	# outros testes de rótulo olham o disco e a cunha, não o vizinho de dentro.
	#
	# Mede a TINTA dos dois, não as caixas: a seta pinta ICON_FRAC (0,7) do
	# próprio rect, então a caixa acusa colisão onde não existe nenhuma.
	var j = _make_joystick()
	var IconScript = load("res://scripts/ActionIcon.gd")
	var seta_fora: float = j.RADIUS * j.ICON_RADIUS_FRAC + (j.ICON_SIDE * IconScript.ICON_FRAC) * 0.5
	var font: Font = j._slice_labels[0].get_theme_font("font")
	var fs: int = int(j.RADIUS * j.LABEL_FONT_FRAC)
	var mais_alto := 0.0
	for k in j._slice_note_keys:
		var h: float = font.get_string_size(
			NoteMapping.label_for(k), HORIZONTAL_ALIGNMENT_CENTER, -1, fs).y
		mais_alto = maxf(mais_alto, h + j.LABEL_OUTLINE_SIZE * 2.0)
	var nome_dentro: float = j.RADIUS * j.LABEL_RADIUS_FRAC - mais_alto * 0.5
	assert_gt(nome_dentro, seta_fora,
		"o nome começa a %.1fpx do centro e a seta só termina em %.1fpx" % [
			nome_dentro, seta_fora])

func test_labels_repaint_when_scheme_changes():
	# O texto some/volta pelo mesmo caminho que repinta as fatias; trocar o
	# esquema não pode zerar o nome de tabela.
	var j = _make_joystick()
	ColorSchemeSettings.set_scheme("alto_contraste")
	for i in range(j._slice_labels.size()):
		assert_eq(j._slice_labels[i].text, NoteMapping.label_for(j._slice_note_keys[i]))

func test_derived_constants_track_the_radius():
	# Regressão: com DEAD_ZONE fixa, crescer o raio encolhe a zona morta em
	# proporção e um micro-arrasto passa a disparar direção -- justo o que o
	# público de baixa visão não aguenta.
	var J = load("res://scripts/DirectionJoystick.gd")
	assert_almost_eq(J.BACKDROP_OVERHANG / J.RADIUS, 0.10, 0.01)
	assert_almost_eq(J.DEAD_ZONE / J.RADIUS, 0.1875, 0.01)
	assert_almost_eq(J.THUMB_RADIUS / J.RADIUS, 0.26, 0.01)

func test_minimum_size_covers_the_drawn_reach():
	# O alcance desenhado é RADIUS+THUMB_RADIUS (o thumb é clampado no raio e
	# desenha o próprio raio além disso), não RADIUS+BACKDROP_OVERHANG.
	var j = _make_joystick()
	#
	# A tolerância não é frouxidão: Vector2 guarda float32 e a conta aqui é
	# float64, então custom_minimum_size.x volta como 352,799987... contra 352,8.
	# Enquanto o alcance era 378 (exato em binário) isso nunca apareceu -- é uma
	# armadilha latente que só acorda quando as constantes deixam de dar um
	# número redondo, e comparar float32 com float64 no fio é sempre errado.
	var alcance: float = (j.RADIUS + j.THUMB_RADIUS) * 2.0
	var epsilon := 0.001
	assert_gte(j.custom_minimum_size.x, alcance - epsilon)
	assert_gte(j.custom_minimum_size.y, alcance - epsilon)

func test_slices_root_is_centered_on_the_actual_size():
	# A geometria de toque usa size/2 e a de desenho usava uma posição fixa no
	# .tscn; coincidiam por acidente. Agora ambas saem da mesma fonte.
	var j = _make_joystick()
	assert_eq(j._slices_root.position, j.size / 2.0)
	assert_eq(j._thumb.position, j.size / 2.0)

func test_geometry_follows_a_resize_from_the_layout_pass():
	# Como filho do CanvasLayer, o tamanho real vem dos offsets do Playground.tscn
	# e só chega DEPOIS do _ready(). Centro congelado no valor do _ready deixaria
	# o desenho fora do alvo de toque.
	var j = _make_joystick()
	j.size = Vector2(400, 400)
	assert_eq(j._slices_root.position, Vector2(200, 200))
	assert_eq(j._thumb.position, Vector2(200, 200))

func test_icons_scale_with_the_radius():
	var j = _make_joystick()
	for icon in j._slice_icons:
		assert_gt(icon.size.x, 30.0, "ícone de tamanho fixo não acompanha o joystick maior")
		assert_gt(icon.size.y, 30.0)

func test_slices_repaint_when_scheme_changes():
	# A versão anterior lia slice_display_color(), que é função PURA (consulta o
	# esquema ativo na hora): passava mesmo com a conexão de scheme_changed
	# apagada, ou seja, com o defeito que ela deveria cobrir presente. Agora lê a
	# cor do polígono DESENHADO.
	var j = _make_joystick()
	var i: int = j._slice_note_keys.find("C4")
	assert_gte(i, 0, "pré-condição: o Dó ocupa uma fatia do joystick")
	var antes: Color = j._slice_polygons[i].color
	ColorSchemeSettings.set_scheme("alto_contraste")
	var depois: Color = j._slice_polygons[i].color
	# O alfa é gerido por _refresh_slice_alphas (fatia ativa/inativa); só o RGB
	# vem do esquema de cor.
	var esperado: Color = ColorSchemes.colors_for("alto_contraste")[0]
	assert_ne(Color(antes.r, antes.g, antes.b), Color(depois.r, depois.g, depois.b),
		"a fatia desenhada precisa mudar de cor com o esquema")
	assert_almost_eq(depois.r, esperado.r, 0.001)
	assert_almost_eq(depois.g, esperado.g, 0.001)
	assert_almost_eq(depois.b, esperado.b, 0.001)

## O disco de fundo é OPACO, e isso não é cosmético: as setas são desenhadas em
## branco fixo, com a justificativa (escrita no código) de que aqui havia "fundo
## escuro garantido". Com o disco em alfa 0,30 não havia -- o que ficava atrás da
## seta era o CENÁRIO, e o Banheiro tem chão #E8E4D8. Medido, seta branca sobre
## fatia inativa por cima daquele chão: 2,19:1, abaixo dos 3:1 de elemento
## gráfico. Opaco, a premissa vira verdadeira.
func test_backdrop_disc_is_opaque_so_the_arrows_do_not_depend_on_the_scenery():
	var j = _make_joystick()
	assert_eq(j._backdrop_disc.color.a, 1.0,
		"disco translúcido devolve o fundo da seta pro cenário, que é imprevisível")

## A tinta da seta segue a mesma regra do glifo da tecla e da placa, e precisa
## acompanhar o ALFA da fatia: sob o dedo ela pula de 0,35 pra 0,85, e aí o que
## está atrás da seta deixa de ser o disco escuro e passa a ser quase a cor da
## nota. Nas notas claras (o Mi do Pedagógico é #FFF200) uma seta branca fixa
## cairia a 1,6:1 justamente na fatia que o jogador escolheu.
func test_arrow_tint_clears_the_graphic_minimum_idle_and_under_the_finger():
	var ColorDistance = load("res://scripts/ColorDistance.gd")
	ColorSchemeSettings.set_control_cues(true)
	var j = _make_joystick()
	for esquema in ["classico", "pedagogico", "alto_contraste"]:
		ColorSchemeSettings.set_scheme(esquema)
		for ativa in [-1, 0, 3, 7]:
			j._active_slice_index = ativa
			j._refresh_slice_alphas()
			for i in range(j._slice_icons.size()):
				var fundo: Color = j._slice_backdrop(i)
				var razao: float = ColorDistance.contrast_ratio(j._slice_icons[i]._tint, fundo)
				assert_gte(razao, 3.0,
					"%s: a seta da fatia %d dá %.2f:1 (ativa=%d)" % [esquema, i, razao, ativa])
	j._active_slice_index = -1
	j._refresh_slice_alphas()

# --- O aro da vez e o miolo -------------------------------------------------------

const HudPalette := preload("res://scripts/HudPalette.gd")
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")

## [raio de dentro, raio de fora] do que um traço circular pinta.
func _band(line: Line2D) -> Vector2:
	var r: float = line.points[0].length()
	return Vector2(r - line.width * 0.5, r + line.width * 0.5)

func _assert_band(line: Line2D, color: Color, inner: float, outer: float, what: String) -> void:
	assert_true(line.visible, what + ": visível")
	assert_eq(line.default_color, color, what + ": cor")
	assert_almost_eq(_band(line).x, inner, 0.01, what + ": por dentro")
	assert_almost_eq(_band(line).y, outer, 0.01, what + ": por fora")

func test_the_turn_ring_says_whose_turn_it_is():
	var j = _make_joystick()
	assert_true(j.has_method("set_turn"), "a roda mostra a vez")
	if not j.has_method("set_turn"):
		return
	# Na vez do jogador: âmbar entre dois filetes de tinta.
	j.set_turn(Conductor.Phase.CALL)
	# O corpo fica sob os filetes: com as bordas rentes, a suavização do âmbar vazava
	# para fora do aro em pontos soltos.
	_assert_band(j._turn_band, HudPalette.AMBER, 141.0, 157.0, "CALL, corpo")
	_assert_band(j._turn_inner, HudPalette.INK, 140.0, 143.0, "CALL, filete de dentro")
	_assert_band(j._turn_outer, HudPalette.INK, 155.0, 158.0, "CALL, filete de fora")
	assert_gt(j._turn_inner.get_index(), j._turn_band.get_index())
	assert_gt(j._turn_outer.get_index(), j._turn_band.get_index())
	# Na escuta e nos passos: tinta com um fio de papel.
	for phase in [Conductor.Phase.PREVIEW, Conductor.Phase.REPLAY]:
		j.set_turn(phase)
		_assert_band(j._turn_band, HudPalette.INK, 140.0, 158.0, "fase %d, corpo" % phase)
		assert_false(j._turn_inner.visible, "fase %d" % phase)
		assert_true(j._turn_outer.visible, "fase %d" % phase)
		assert_eq(j._turn_outer.default_color, HudPalette.PAPER, "fase %d" % phase)
		assert_eq(j._turn_outer.width, 2.0, "fase %d" % phase)
		assert_lte(_band(j._turn_outer).y, 158.0)
	# Sem partida em curso, só a borda de sempre.
	for phase in [Conductor.Phase.IDLE, Conductor.Phase.DONE]:
		j.set_turn(phase)
		for line: Line2D in [j._turn_band, j._turn_inner, j._turn_outer]:
			assert_false(line.visible, "fase %d sem aro de vez" % phase)
		assert_true(j._backdrop_ring.visible)

## O aro fica por cima do disco sem cobrir nomes nem setas, e nada passa da caixa de toque,
## nem com o miolo levado até a borda.
func test_nothing_drawn_leaves_the_box():
	var j = _make_joystick()
	if not j.has_method("set_turn"):
		fail_test("a roda mostra a vez")
		return
	var half: float = j.size.x * 0.5
	var medidos := 0
	for phase in [Conductor.Phase.CALL, Conductor.Phase.PREVIEW]:
		j.set_turn(phase)
		for degrees in [0, 45, 90, 180, 270]:
			j._update_thumb(Vector2(0, -400).rotated(deg_to_rad(degrees)))
			for node: Node in j.find_children("*", "", true, false):
				if not (node is Line2D or node is Polygon2D):
					continue
				var at := Vector2.ZERO
				var walker: Node = node
				while walker != j:
					at += walker.position
					walker = walker.get_parent()
				var points: PackedVector2Array = node.points if node is Line2D else node.polygon
				var width: float = node.width * 0.5 if node is Line2D else 0.0
				for point in points:
					medidos += 1
					# Folga de um centésimo: Vector2 é float32 e o miolo na borda fecha exato.
					assert_lte((at + point - j.size * 0.5).length() + width, half + 0.01,
						"%s sai da caixa (fase %d, %d graus)" % [node.name, phase, degrees])
	assert_gt(medidos, 1000, "a varredura precisa ter olhado os traços")

## Nó criado só para calcular pontos e nunca pendurado na árvore fica vivo para sempre.
func test_building_the_wheel_leaves_no_loose_node_behind():
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var j = JoystickScene.instantiate()
	add_child(j)
	j.free()
	assert_eq(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), before)

func test_the_hub_shows_the_moment_with_an_icon():
	var j = _make_joystick()
	if not j.has_method("set_turn"):
		fail_test("a roda mostra a vez")
		return
	var cases := {Conductor.Phase.IDLE: "back_hand", Conductor.Phase.CALL: "back_hand",
		Conductor.Phase.REPLAY: "directions_run", Conductor.Phase.PREVIEW: ""}
	for phase in cases:
		j.set_turn(phase)
		var name: String = cases[phase]
		assert_eq(j._hub_speaker.visible, name == "", "fase %d: alto-falante na escuta" % phase)
		assert_eq(j._hub_icon.visible, name != "", "fase %d" % phase)
		if name != "":
			assert_eq(j._hub_icon._texture.resource_path, "res://assets/ui/icons/%s.svg" % name, "fase %d" % phase)
	for piece: Control in [j._hub_icon, j._hub_speaker]:
		assert_eq(piece.size, Vector2(40, 40))
		assert_eq(piece.position, Vector2(-20, -20), "no centro do miolo")
		assert_eq(piece.get_parent(), j._thumb, "acompanha o miolo")
		assert_eq(piece.mouse_filter, Control.MOUSE_FILTER_IGNORE, "não rouba o arrasto")
	assert_eq(j._hub_icon.frac, 1.0)

func test_the_hub_is_paper_by_day_and_night_paper_in_the_dark():
	var j = _make_joystick()
	if not j.has_method("set_night"):
		fail_test("a roda escurece com o HUD")
		return
	for night in [false, true]:
		j.set_night(night)
		var paper := HudPalette.NIGHT if night else HudPalette.PAPER
		var ink := HudPalette.PAPER if night else HudPalette.INK
		assert_eq(j._thumb.color, paper, "noite %s" % night)
		assert_eq(j._hub_border.default_color, ink, "noite %s" % night)
		assert_eq(j._hub_border.width, 3.0, "noite %s" % night)
		assert_eq(j._hub_icon._tint, ink, "noite %s" % night)
		assert_eq(j._hub_ink, ink, "noite %s: alto-falante" % night)
		assert_gte(ColorDistance.contrast_ratio(ink, paper), 7.0)

func test_a_real_touch_on_the_wheel_still_plays_its_slice():
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	var j = JoystickScene.instantiate()
	screen.add_child(j)
	await wait_frames(2)
	if j.has_method("set_turn"):
		j.set_turn(Conductor.Phase.CALL)
	watch_signals(j)
	var at: Vector2 = j.get_global_rect().get_center() + Vector2(0, -90)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		screen.push_input(event)
	assert_signal_emitted_with_parameters(j, "note_triggered", ["C4"])

## Na cena: o aro acompanha o condutor e o miolo escurece nos Atos II e III.
func test_in_the_match_the_wheel_follows_the_conductor_and_the_night():
	var level_before = LevelManager.current_level
	var sandbox_before := LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	var j = p._joystick
	var c = p._conductor
	if j.has_method("set_turn"):
		p._begin_preset("ch1_tempo_partitura", 0)
		assert_eq(c.phase, c.Phase.PREVIEW, "pré-condição: ouvindo")
		assert_eq(j._turn_band.default_color, HudPalette.INK, "escuta")
		assert_true(j._hub_speaker.visible)
		assert_eq(j._thumb.color, HudPalette.PAPER, "Ato I")
		while c.phase == c.Phase.PREVIEW:
			c._advance()
		assert_eq(j._turn_band.default_color, HudPalette.AMBER, "sua vez")
		assert_eq(j._hub_icon._texture.resource_path, "res://assets/ui/icons/back_hand.svg")
		p._begin_preset("ch2_sem_baba", 0)
		assert_eq(j._thumb.color, HudPalette.NIGHT, "Ato II")
		assert_eq(j._turn_band.default_color, HudPalette.INK, "cena nova, escuta")
	else:
		fail_test("a roda mostra a vez")
	LevelManager.current_level = level_before
	LevelManager.is_sandbox = sandbox_before
	CueSettings.set_level(0)

func test_joystick_has_2d_tactile_thumb_details_and_drag_line():
	var j = _make_joystick()
	assert_not_null(j._backdrop_bezel, "Joystick deve possuir bisel externo 2D no backdrop")
	assert_not_null(j._drag_line, "Joystick deve possuir linha vetorial 2D de arrasto")
	assert_false(j._drag_line.visible, "Linha de arrasto começa invisível em repouso")
	assert_gte(j._thumb.get_child_count(), 3, "Thumb deve possuir anéis concêntricos táteis 2D")
	j._update_thumb(Vector2(0.0, -80.0))
	assert_true(j._drag_line.visible, "Linha de arrasto fica visível fora da zona morta")
	j._reset_thumb()
	assert_false(j._drag_line.visible, "Linha de arrasto some ao soltar o thumb")

# --- Ato III: o disco é o papel noturno ---------------------------------------------

## Noite sem as cores da cena, na ordem que o Playground usa ou na contrária.
func _night_disc(night_first: bool) -> Control:
	var j = _make_joystick()
	if night_first:
		j.set_night(true)
		j.set_level_cues_allowed(false)
	else:
		j.set_level_cues_allowed(false)
		j.set_night(true)
	return j

func test_the_colorless_night_wheel_is_night_paper_in_any_order():
	for night_first in [false, true]:
		var j = _night_disc(night_first)
		for i in range(j._slice_polygons.size()):
			assert_eq(j._slice_polygons[i].color, HudPalette.NIGHT, "fatia %d" % i)
			assert_eq(j._slice_icons[i]._tint, HudPalette.SOFT_PAPER, "seta %d" % i)
		assert_eq(j._spokes.size(), 8)
		for spoke in j._spokes:
			assert_eq(Color(spoke.default_color, 1.0), HudPalette.SOFT_PAPER, "raio")

func test_the_slice_under_the_finger_still_shows_in_the_night_wheel():
	var j = _night_disc(false)
	j._update_thumb(Vector2(0, -90))
	var i: int = j._active_slice_index
	var lit: Color = j._slice_backdrop(i)
	assert_gte(ColorDistance.contrast_ratio(lit, HudPalette.NIGHT), 3.0, "a fatia sob o dedo")
	assert_gte(ColorDistance.contrast_ratio(j._slice_icons[i]._tint, lit), 3.0, "a seta dela")
	j._reset_thumb()
	assert_eq(j._slice_polygons[i].color, HudPalette.NIGHT, "solta, volta ao papel")

## O clarão da escolha escreve a cor por fora: tem de terminar no papel, não numa fatia
## clara deixada translúcida.
func test_after_the_flash_the_night_slice_is_paper_again():
	var j = _night_disc(false)
	j._update_thumb(Vector2(0, -90))
	var i: int = j._active_slice_index
	j._emit_for_offset(j._thumb_offset)
	j._reset_thumb()
	await get_tree().create_timer(0.4).timeout
	assert_eq(j._slice_polygons[i].color, HudPalette.NIGHT)
	assert_eq(j._slice_icons[i]._tint, HudPalette.SOFT_PAPER)

func test_the_wheel_gets_its_colors_and_spokes_back_after_the_night():
	var day = _make_joystick()
	var spoke_color: Color = day._spokes[0].default_color
	var j = _night_disc(false)
	j.set_level_cues_allowed(true)
	for i in range(j._slice_polygons.size()):
		var expected: Color = NoteMapping.color_for(j._slice_note_keys[i])
		expected.a = j.SLICE_ALPHA_IDLE
		assert_eq(j._slice_polygons[i].color, expected, "fatia %d" % i)
	assert_eq(j._spokes[0].default_color, spoke_color)
