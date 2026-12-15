extends GutTest
## A pílula de partitura: o que ela mostra em cada pista e em cada momento da partida, sem
## receber toque e sem nunca crescer. O botão de ouvir de novo mora fora dela
## (test_replay_button.gd).

const PanelScene := preload("res://scenes/NotePanel.tscn")
const ColorDistance := preload("res://scripts/ColorDistance.gd")

const PILL := Vector2(464, 112)
const INK := Color("#1a120c")
const PAPER := Color("#f5efe4")
const WINE := Color("#8e1b2c")

## Estado do jogador, salvo e devolvido inteiro. A suíte já apagou paleta de quem
## joga na mesma máquina: reset_to_defaults() zera as 12 cores personalizadas, e
## estes testes ainda por cima escrevem nelas.
var _scheme_antes: String = ""
var _cues_antes: bool = true
var _custom_antes: Array[Color] = []

func _panel() -> Node:
	var p = PanelScene.instantiate()
	add_child_autofree(p)
	p.size = PILL
	return p

func before_each():
	_scheme_antes = ColorSchemeSettings.scheme_id
	_cues_antes = ColorSchemeSettings.control_cues
	_custom_antes = ColorSchemeSettings.custom_colors()
	ColorSchemeSettings.reset_to_defaults()
	CueSettings.set_level(0)

func after_each():
	CueSettings.set_level(0)
	ColorSchemeSettings.reset_to_defaults()
	for i in range(_custom_antes.size()):
		ColorSchemeSettings.set_custom_color(i, _custom_antes[i])
	ColorSchemeSettings.set_scheme(_scheme_antes)
	ColorSchemeSettings.set_control_cues(_cues_antes)

func _box(p) -> StyleBoxFlat:
	return p.get_theme_stylebox("panel") as StyleBoxFlat

## Tudo que a pílula deixa à vista e que poderia dizer algo ao jogador: textos e
## superfícies de cor.
func _a_vista(p) -> Array:
	var vistos: Array = []
	for node in p.find_children("*", "", true, false):
		if not (node is CanvasItem and node.is_visible_in_tree()):
			continue
		if node is Label and node.text != "":
			vistos.append(node.text)
		elif node is ColorRect:
			vistos.append(node.color)
	return vistos

# --- Pistas, de 0 a 3 -----------------------------------------------------------

func test_level_zero_all_visible():
	var p = _panel()
	p.display_note("C4")
	assert_true(p.visible)
	assert_true(p._label.is_visible_in_tree())
	assert_true(p._freq.is_visible_in_tree())
	assert_true(p._color_chip.is_visible_in_tree())
	assert_true(p._chip_icon.is_visible_in_tree(), "a seta da direção")
	assert_not_null(p._chip_icon._texture)

func test_level_one_hides_name():
	CueSettings.set_level(1)
	var p = _panel()
	p.display_note("C4")
	assert_false(p._label.visible)
	assert_true(p._freq.visible)
	assert_true(p._color_chip.visible)

func test_level_two_only_chip():
	CueSettings.set_level(2)
	var p = _panel()
	p.display_note("C4")
	assert_false(p._label.visible)
	assert_false(p._freq.visible)
	assert_true(p._color_chip.visible)
	assert_true(p._chip_icon.is_visible_in_tree(), "a seta segue a pista de cor")

## "Só som" (Ato III): nada na pílula pode entregar a nota pedida, nem o sentido do erro.
## Sobram o estado da vez e a contagem.
func test_level_three_leaves_no_clue_on_the_pill():
	CueSettings.set_level(3)
	var p = _panel()
	p.set_phase(Conductor.Phase.CALL)
	p.set_progress(2, 5)
	p.display_note("C4")
	p.display_miss("D4", "G4")
	assert_false(p._chip_frame.is_visible_in_tree(), "nem a moldura vazia do chip")
	assert_false(p._chip_icon.is_visible_in_tree(), "nem a seta")
	var vistos := _a_vista(p)
	assert_eq(vistos.size(), 2, str(vistos))
	assert_has(vistos, "SUA VEZ")
	assert_has(vistos, "2 de 5")

func test_before_the_first_note_there_is_no_empty_chip():
	var p = _panel()
	assert_false(p._chip_frame.is_visible_in_tree())
	assert_eq(p._label.text, "")
	assert_eq(p._freq.text, "")

## A voz do narrador conta o mesmo que a tela: o nome só na pista 0, o sentido do
## erro só nas pistas 0 e 1.
func test_the_narrator_says_no_more_about_a_miss_than_the_screen():
	var p = _panel()
	var falas: Array = []
	for nivel in range(4):
		CueSettings.set_level(nivel)
		p.display_miss("D4", "G4")
		falas.append(AccessibleAnnouncer._last_announced_text)
	assert_eq(falas, [
		"Nota %s tocada. A afinação correta é mais aguda." % NoteMapping.label_for("D4"),
		"Nota errada. A afinação correta é mais aguda.",
		"Nota errada.",
		"Nota errada.",
	])

func test_going_to_sound_only_and_back_hides_and_returns_the_clues():
	var p = _panel()
	p.display_note("C4")
	p.display_miss("D4", "G4")
	CueSettings.set_level(3)  # sinal dispara com painel já vivo
	assert_eq(_a_vista(p), [], "o Suba/Desça já na tela também some")
	CueSettings.set_level(0)
	assert_true(p._label.visible)
	assert_true(p._freq.visible)
	assert_true(p._guide_lbl.is_visible_in_tree())
	assert_true(p._color_chip.is_visible_in_tree())

func test_chip_repaints_when_scheme_changes():
	# O defeito que motivou a correção e ficou sem teste: o chip guardava a cor do
	# esquema antigo enquanto o controle de input já mostrava a nova -- a MESMA
	# nota em duas cores ao mesmo tempo, num jogo cuja pista É a cor.
	var p = _panel()
	p.display_note("C4")
	var antes = p._color_chip.color
	ColorSchemeSettings.set_scheme("alto_contraste")
	assert_ne(p._color_chip.color, antes, "o chip precisa repintar sem reiniciar a fase")
	assert_eq(p._color_chip.color, Color("#0D4A74"), "e com a cor do esquema novo")

func test_chip_stays_put_when_the_scheme_changes_before_any_note():
	# Sem nota exibida não há o que repintar; repintar assim mesmo mostraria a cor
	# de uma nota que o jogador não recebeu.
	var p = _panel()
	var antes = p._color_chip.color
	ColorSchemeSettings.set_scheme("alto_contraste")
	assert_eq(p._color_chip.color, antes)

func test_reacts_to_cue_level_changed_after_instantiation():
	var p = _panel()
	p.display_note("C4")
	assert_true(p._label.visible)
	CueSettings.set_level(2)  # sinal dispara com painel já vivo
	assert_false(p._label.visible)
	assert_false(p._freq.visible)
	assert_true(p._color_chip.visible)

# --------------------------------------------------------------------------
# Moldura do chip
#
# Na pista 2 o chip é a tela inteira: nome e frequência somem (é o contrato de
# test_level_two_only_chip) e sobra um quadrado de cor sobre o painel. Sem
# moldura, 28 das 36 combinações nota x esquema ficavam abaixo dos 3:1 do WCAG
# 1.4.11 -- Ré do Clássico e Ré# do Pedagógico em 1,06:1.
#
# O que estes testes cobram é a PROPRIEDADE (o quadrado é achável contra o
# painel, em qualquer nota, em qualquer esquema, e num painel de qualquer cor),
# não o mecanismo. Por isso medem a caixa que está DESENHADA em volta do chip --
# stylebox composta com modulate, e a espessura tirada da geometria depois do
# passe de layout -- em vez de conferir que existe um override chamado X.
# --------------------------------------------------------------------------

## Source-over. Moldura translúcida é a moldura que o olho vê, não a declarada:
## `modulate` se propaga pros filhos e `self_modulate` tinge o próprio desenho,
## e medir a StyleBox sem os dois já mentiu neste projeto.
func _sobre(fg: Color, bg: Color) -> Color:
	if fg.a >= 1.0:
		return Color(fg.r, fg.g, fg.b, 1.0)
	return Color(
		fg.r * fg.a + bg.r * (1.0 - fg.a),
		fg.g * fg.a + bg.g * (1.0 - fg.a),
		fg.b * fg.a + bg.b * (1.0 - fg.a),
		1.0)

func _pixel_central(tex: Texture2D) -> Color:
	var img := tex.get_image()
	# Precondição, e reprova alto de propósito: sem pixel não há medição
	# nenhuma, e uma textura que não carrega (os .import são gitignored) faria a
	# régua devolver transparente e aprovar tudo em silêncio.
	assert_not_null(img, "a textura do painel não devolveu imagem")
	if img == null:
		return Color(0, 0, 0, 0)
	if img.is_compressed():
		img.decompress()
	var c := img.get_pixel(int(img.get_width() / 2), int(img.get_height() / 2))
	assert_almost_eq(c.a, 1.0, 0.001, "o miolo do painel precisa ser opaco pra servir de fundo")
	return c

## Cor que o painel pinta atrás do chip, calculada aqui e não perguntada ao
## NotePanel: perguntar moveria o alvo junto com o código medido.
func _fundo_do_painel(p) -> Color:
	var sb: StyleBox = p.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		return (sb as StyleBoxFlat).bg_color
	if sb is StyleBoxTexture and (sb as StyleBoxTexture).texture != null:
		return _pixel_central((sb as StyleBoxTexture).texture)
	assert_true(false, "o painel do NotePanel não pinta fundo: não há contra o que medir")
	return Color(0, 0, 0, 0)

## Cor efetivamente pintada em volta do chip -- o desenho do nó que ENVOLVE o
## chip, seja ele qual for. Transparente quando não há moldura nenhuma, que é o
## que faz o teste ficar vermelho se alguém tirar a caixa.
func _moldura_pintada(p) -> Color:
	var frame := (p._color_chip as Control).get_parent() as Control
	if frame == null:
		return Color(0, 0, 0, 0)
	var fill := Color(0, 0, 0, 0)
	if frame is Panel or frame is PanelContainer:
		var sb: StyleBox = frame.get_theme_stylebox("panel")
		if sb is StyleBoxFlat:
			var flat := sb as StyleBoxFlat
			fill = flat.bg_color if flat.draw_center else Color(0, 0, 0, 0)
		elif sb is StyleBoxTexture and (sb as StyleBoxTexture).texture != null:
			fill = _pixel_central((sb as StyleBoxTexture).texture) * (sb as StyleBoxTexture).modulate_color
	elif frame is ColorRect:
		fill = (frame as ColorRect).color
	var tint := frame.self_modulate
	var walker: Node = frame
	while walker is CanvasItem:
		tint *= (walker as CanvasItem).modulate
		walker = walker.get_parent()
	return fill * tint

## Espessura da TINTA da moldura: a menor das quatro folgas entre a caixa que
## desenha e o chip, medida na geometria já resolvida. Ler a margem declarada
## deixaria passar uma moldura de 0px com a cor certinha.
func _espessura_da_moldura(p) -> float:
	var chip := p._color_chip as Control
	var frame := chip.get_parent() as Control
	if frame == null:
		return 0.0
	var c := chip.get_global_rect()
	var f := frame.get_global_rect()
	return minf(
		minf(c.position.x - f.position.x, c.position.y - f.position.y),
		minf(f.end.x - c.end.x, f.end.y - c.end.y))

func test_a_moldura_acha_o_chip_nas_12_notas_dos_3_esquemas():
	# Pista 2: o chip é o único portador de informação da tela.
	CueSettings.set_level(2)
	var p = _panel()
	# O await é obrigatório: custom_minimum_size só vira size no passe de layout.
	await wait_frames(1)
	var fundo := _fundo_do_painel(p)

	var pior := INF
	var pior_caso := ""
	var pior_chip := INF
	var pior_chip_caso := ""
	var medidos := 0
	for esquema in ColorSchemes.SCHEME_IDS:
		ColorSchemeSettings.set_scheme(esquema)
		for key in NoteMapping.NOTES:
			p.display_note(key)
			var moldura := _sobre(_moldura_pintada(p), fundo)
			var r := ColorDistance.contrast_ratio(moldura, fundo)
			if r < pior:
				pior = r
				pior_caso = "%s/%s moldura %s" % [esquema, key, moldura.to_html(false)]
			var chip := ColorDistance.contrast_ratio(p._color_chip.color, fundo)
			if chip < pior_chip:
				pior_chip = chip
				pior_chip_caso = "%s/%s" % [esquema, key]
			medidos += 1

	# Sem isto, um esquema removido ou um dicionário vazio aprovariam por vacuidade.
	assert_eq(medidos, 36, "a varredura tem que medir as 12 notas dos 3 esquemas")
	assert_gte(pior, ColorDistance.GRAPHIC_MIN,
		"moldura a %.2f:1 contra o painel (%s) -- o chip sozinho fica em %.2f:1 no %s" \
			% [pior, pior_caso, pior_chip, pior_chip_caso])
	# O chip só aparece a partir da primeira nota: a caixa se resolve no quadro seguinte.
	await wait_frames(1)
	assert_gte(_espessura_da_moldura(p), 2.0,
		"moldura mais fina que 2px não é moldura, é serrilhado")

func test_a_moldura_e_decidida_contra_o_painel_em_que_cai():
	# Cor fixa aposta no fundo. Se o painel escurecer -- outro tema, outra tela --
	# uma moldura escura chapada some, e some calada: é o mesmo modo de falha que
	# ela veio consertar.
	var p = _panel()
	await wait_frames(1)
	p.display_note("C4")
	var medidos := 0
	for fundo in [Color("#ADB7C4"), Color("#101014"), Color.WHITE, Color("#7F7F7F"), Color("#0D4A74")]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = fundo
		p.add_theme_stylebox_override("panel", sb)
		await wait_frames(1)
		var moldura := _sobre(_moldura_pintada(p), fundo)
		var r := ColorDistance.contrast_ratio(moldura, fundo)
		assert_gte(r, ColorDistance.GRAPHIC_MIN,
			"moldura %s a %.2f:1 sobre painel %s" % [moldura.to_html(false), r, fundo.to_html(false)])
		medidos += 1
	assert_eq(medidos, 5, "a varredura de fundos precisa rodar")

func test_a_moldura_cresce_pra_fora_e_nao_come_a_area_de_cor():
	# A cor É a informação. Uma moldura grossa o bastante para reduzir o chip a um
	# ponto passaria em contraste e reprovaria no olho do jogador.
	CueSettings.set_level(2)
	var p = _panel()
	p.display_note("C4")
	await wait_frames(1)
	var chip := p._color_chip as Control
	var frame := chip.get_parent() as Control
	assert_gte(chip.size.x, 28.0, "a área de cor não pode encolher para pagar a moldura")
	assert_gte(chip.size.y, 28.0, "a área de cor não pode encolher para pagar a moldura")
	assert_gte(chip.get_rect().get_area() / maxf(frame.get_rect().get_area(), 1.0), 0.5,
		"a moldura ficou maior que o miolo colorido")

func test_a_moldura_vale_pra_paleta_do_jogador():
	# A paleta personalizada é do jogador: pode ter QUALQUER cor, inclusive a do
	# próprio painel. Nenhuma delas pode deixar o chip sem contorno achável.
	var extremos: Array[Color] = [
		Color("#ADB7C4"),  # a cor exata do painel: o chip sozinho fica em 1,00:1
		Color.WHITE, Color.BLACK, Color("#7F7F7F"),
		Color("#FFF200"), Color("#00ECA6"), Color("#F686C5"), Color("#0D4A74"),
		Color("#FF00FF"), Color("#00FF00"), Color("#1A1A1A"), Color("#FDFDF0"),
	]
	CueSettings.set_level(2)
	var p = _panel()
	await wait_frames(1)
	var fundo := _fundo_do_painel(p)
	ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	for i in range(extremos.size()):
		ColorSchemeSettings.set_custom_color(i, extremos[i])

	var pior := INF
	var pior_chip := INF
	var medidos := 0
	for key in NoteMapping.NOTES:
		p.display_note(key)
		var moldura := _sobre(_moldura_pintada(p), fundo)
		pior = minf(pior, ColorDistance.contrast_ratio(moldura, fundo))
		pior_chip = minf(pior_chip, ColorDistance.contrast_ratio(p._color_chip.color, fundo))
		medidos += 1

	assert_eq(medidos, 12, "a paleta do jogador tem 12 cores")
	assert_lt(pior_chip, ColorDistance.GRAPHIC_MIN,
		"fixture frouxa: se todo chip já se acha sozinho, a moldura não está sendo testada")
	assert_gte(pior, ColorDistance.GRAPHIC_MIN,
		"pior moldura da paleta livre: %.2f:1 (chip sozinho chega a %.2f:1)" % [pior, pior_chip])

# --- O selo do estado -------------------------------------------------------------

func test_the_badge_names_the_moment():
	var p = _panel()
	var esperado := {Conductor.Phase.PREVIEW: "OUÇA", Conductor.Phase.CALL: "SUA VEZ",
		Conductor.Phase.REPLAY: "PASSOS"}
	for phase in esperado:
		p.set_phase(phase)
		assert_true(p._badge.is_visible_in_tree(), esperado[phase])
		assert_eq(p._badge_label.text, esperado[phase])
	for phase in [Conductor.Phase.IDLE, Conductor.Phase.DONE]:
		p.set_phase(phase)
		assert_false(p._badge.is_visible_in_tree(), "sem selo na fase %d" % phase)

func test_only_the_listening_badge_has_the_speaker():
	var p = _panel()
	p.set_phase(Conductor.Phase.PREVIEW)
	assert_true(p._badge_speaker.is_visible_in_tree())
	p.set_phase(Conductor.Phase.CALL)
	assert_false(p._badge_speaker.is_visible_in_tree())

## OUÇA é contorno e SUA VEZ é cheio: separam-se também em tons de cinza.
func test_your_turn_badge_is_the_filled_one():
	var p = _panel()
	for night in [false, true]:
		p.set_night(night)
		var paper := _box(p).bg_color
		p.set_phase(Conductor.Phase.PREVIEW)
		var outline := p._badge.get_theme_stylebox("panel") as StyleBoxFlat
		assert_eq(outline.bg_color, paper, "OUÇA: o miolo é o papel da pílula")
		assert_eq(outline.border_width_left, 2)
		p.set_phase(Conductor.Phase.CALL)
		var filled := p._badge.get_theme_stylebox("panel") as StyleBoxFlat
		assert_gte(ColorDistance.contrast_ratio(filled.bg_color, paper), 7.0, "SUA VEZ: cheio")
		assert_gte(ColorDistance.contrast_ratio(p._badge_label.get_theme_color("font_color"),
			filled.bg_color), 7.0)

func test_each_phase_is_announced():
	var p = _panel()
	for pair in [[Conductor.Phase.PREVIEW, "Fase de escuta"], [Conductor.Phase.CALL, "Sua vez"],
			[Conductor.Phase.REPLAY, "Revivendo"]]:
		AccessibleAnnouncer._last_announced_text = ""
		p.set_phase(pair[0])
		assert_string_contains(AccessibleAnnouncer._last_announced_text, pair[1])

# --- As cabeças e a contagem ------------------------------------------------------

func test_before_the_first_note_the_pill_counts_the_melody():
	var p = _panel()
	p.set_progress(0, 14)
	assert_eq(p._counter.text, "14 notas")
	assert_eq(p._heads.total, 14)
	assert_eq(p._heads.current, -1, "nenhuma é a da vez ainda")

func test_the_counter_runs_from_one_to_the_total():
	var p = _panel()
	for i in range(1, 7):
		p.set_progress(i, 6)
		assert_eq(p._counter.text, "%d de 6" % i)
		assert_eq(p._heads.current, i - 1)
	assert_true(p._heads.is_visible_in_tree())

func test_line_two_is_empty_without_a_melody():
	var p = _panel()
	assert_false(p._heads.is_visible_in_tree())
	assert_false(p._counter.is_visible_in_tree())

## A maior melodia tem 19 notas: o passo encolhe até caber, sem as cabeças se fundirem.
func test_nineteen_heads_fit_inside_the_pill():
	var p = _panel()
	p.set_progress(19, 19)
	await wait_frames(2)
	assert_true(p.get_global_rect().encloses(p._heads.get_global_rect()))
	assert_lte(p._heads.drawn_width(), p._heads.size.x)
	assert_gt(p._heads.step(), 12.8, "as cabeças vazadas têm 12,8 de largura")
	assert_lt(p._heads.step(), 18.0, "com 19 o passo encolhe")
	# A contagem é alinhada à direita: o texto começa na largura dele, da borda para dentro.
	var texto_comeca: float = p._counter.get_global_rect().end.x - p._counter.get_minimum_size().x
	assert_lte(p._heads.global_position.x + p._heads.drawn_width(), texto_comeca,
		"a contagem fica livre")
	p.set_progress(3, 6)
	assert_eq(p._heads.step(), 18.0, "com poucas, o passo de 18")

# --- O título na entrada da cena --------------------------------------------------

func test_the_scene_title_takes_the_pill_for_two_and_a_half_seconds():
	var p = _panel()
	p.set_progress(0, 9)
	p.display_note("C4")
	p.show_title("Memória 1.2", "A Gaveta Trancada")
	assert_true(p._title_box.is_visible_in_tree())
	assert_eq(p._title_memory.text, "Memória 1.2")
	assert_eq(p._title_name.text, "A Gaveta Trancada")
	assert_false(p._label.is_visible_in_tree(), "o título toma o lugar da nota")
	assert_false(p._heads.is_visible_in_tree())
	await wait_seconds(2.2)
	assert_true(p._title_box.is_visible_in_tree(), "ainda aos 2,2 s")
	await wait_seconds(0.6)
	assert_false(p._title_box.is_visible_in_tree(), "saiu depois dos 2,5 s")
	assert_true(p._label.is_visible_in_tree())
	assert_true(p._heads.is_visible_in_tree())

func test_a_notebook_shows_only_its_title():
	var p = _panel()
	p.show_title("", "Brilha, Brilha")
	assert_false(p._title_memory.is_visible_in_tree())
	assert_true(p._title_name.is_visible_in_tree())

func _title_width(p) -> float:
	var label: Label = p._title_name
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x

## Todo título do catálogo cabe inteiro: o que não cabe numa linha a 32, nos cadernos,
## encolhe para 26 e, se preciso, vai em duas.
func test_no_title_of_the_catalog_is_cut():
	var p = _panel()
	var wrapped := 0
	for lvl in LevelCatalog.ALL:
		var memory := "Memória %d.%d" % [lvl.chapter, lvl.level_number] if lvl.chapter <= 3 else ""
		p.show_title(memory, lvl.title)
		await wait_frames(2)
		var label: Label = p._title_name
		var lines := label.get_line_count()
		assert_lte(lines, 2, lvl.title)
		assert_eq(label.get_visible_line_count(), lines, "linhas escondidas: " + lvl.title)
		var long := label.get_theme_font("font").get_string_size(lvl.title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x > 400.0
		assert_eq(label.get_theme_font_size("font_size"), 26 if long else 32, lvl.title)
		if lines == 1:
			assert_lte(_title_width(p), label.size.x, "cortado: " + lvl.title)
		else:
			wrapped += 1
		assert_true(p.get_global_rect().encloses(label.get_global_rect()), "fora da pílula: " + lvl.title)
		assert_eq(p.size, PILL, lvl.title)
	assert_gt(wrapped, 0, "pré-condição: há título que não cabe numa linha")

## Depois de um título em duas linhas, o curto volta ao tamanho de sempre.
func test_a_short_title_after_a_long_one_is_back_to_one_big_line():
	var p = _panel()
	p.show_title("", "Um título de caderno mais comprido que uma linha")
	await wait_frames(2)
	assert_eq(p._title_name.get_line_count(), 2, "pré-condição")
	p.show_title("Memória 1.2", "A Gaveta")
	await wait_frames(2)
	assert_eq(p._title_name.get_line_count(), 1)
	assert_eq(p._title_name.get_theme_font_size("font_size"), 32)
	assert_true(p._title_memory.is_visible_in_tree())

# --- A linha 2: ação armada, erro e tempo esgotado --------------------------------

func test_an_armed_action_takes_line_two():
	var p = _panel()
	p.set_progress(3, 8)
	p.on_armed_state_changed(true, false)
	assert_true(p._armed_lbl.is_visible_in_tree())
	assert_eq(p._armed_lbl.text, "Correr: escolha a direção")
	assert_not_null(p._armed_icon._texture)
	assert_false(p._heads.is_visible_in_tree())
	p.on_armed_state_changed(false, true)
	assert_eq(p._armed_lbl.text, "Pular: escolha a direção")
	p.on_armed_state_changed(true, true)
	assert_eq(p._armed_lbl.text, "Pular: escolha a direção", "o salto leva a corrida junto")
	p.on_armed_state_changed(false, false)
	assert_false(p._armed_lbl.is_visible_in_tree())
	assert_true(p._heads.is_visible_in_tree())

## Fora da vez quem anda é a melodia: não se manda o jogador escolher nada.
func test_an_armed_action_is_only_written_when_the_player_can_act():
	var p = _panel()
	p.set_progress(3, 8)
	for phase in [Conductor.Phase.PREVIEW, Conductor.Phase.REPLAY, Conductor.Phase.DONE]:
		p.set_phase(phase)
		p.on_armed_state_changed(true, false)
		assert_false(p._armed_row.visible, "fase %d" % phase)
		assert_true(p._heads.visible, "fase %d: a contagem continua" % phase)
		p.on_armed_state_changed(false, false)
	for phase in [Conductor.Phase.CALL, Conductor.Phase.IDLE]:
		p.set_phase(phase)
		p.on_armed_state_changed(false, true)
		assert_true(p._armed_row.visible, "fase %d" % phase)
		p.on_armed_state_changed(false, false)

func test_display_miss_shows_relative_pitch_guidance():
	var p = _panel()
	p.set_progress(3, 8)
	# Tocando D4 (294 Hz) quando o alvo é G4 (392 Hz) -> alvo é mais agudo
	p.display_miss("D4", "G4")
	assert_true(p._guide_lbl.is_visible_in_tree())
	assert_eq(p._guide_lbl.text, "Suba: mais agudo")
	assert_eq(_box(p).border_color, WINE, "a borda avisa junto")
	assert_eq(p._guide_lbl.get_theme_color("font_color"), WINE)
	assert_false(p._heads.is_visible_in_tree())
	# Tocando B4 (494 Hz) quando o alvo é E4 (330 Hz) -> alvo é mais grave
	p.display_miss("B4", "E4")
	assert_eq(p._guide_lbl.text, "Desça: mais grave")
	p.clear_guide()
	assert_false(p._guide_lbl.is_visible_in_tree())
	assert_eq(p._guide_lbl.text, "")
	assert_eq(_box(p).border_color, INK)
	assert_true(p._heads.is_visible_in_tree())

func test_a_miss_says_nothing_on_screen_with_only_color_or_sound():
	for level in [2, 3]:
		CueSettings.set_level(level)
		var p = _panel()
		p.set_progress(3, 8)
		p.display_miss("D4", "G4")
		assert_false(p._guide_lbl.is_visible_in_tree(), "pista %d" % level)
		assert_eq(_box(p).border_color, INK, "pista %d: nem a borda" % level)
		assert_true(p._heads.is_visible_in_tree(), "pista %d" % level)

func test_the_error_line_leaves_after_two_seconds():
	var p = _panel()
	p.display_miss("D4", "G4")
	await wait_seconds(1.6)
	assert_true(p._guide_lbl.is_visible_in_tree(), "ainda aos 1,6 s")
	await wait_seconds(0.7)
	assert_false(p._guide_lbl.is_visible_in_tree(), "saiu depois dos 2 s")
	assert_eq(_box(p).border_color, INK)

func test_a_miss_outranks_the_armed_action():
	var p = _panel()
	p.on_armed_state_changed(true, false)
	p.display_miss("D4", "G4")
	assert_true(p._guide_lbl.is_visible_in_tree())
	assert_false(p._armed_lbl.is_visible_in_tree())
	p.clear_guide()
	assert_true(p._armed_lbl.is_visible_in_tree())

func test_time_up_is_written_on_line_two_in_wine():
	var p = _panel()
	p.set_progress(3, 8)
	p.set_phase(Conductor.Phase.DONE)
	p.show_time_up()
	assert_true(p._timeup_lbl.is_visible_in_tree())
	assert_eq(p._timeup_lbl.text, "Tempo esgotado")
	assert_eq(p._timeup_lbl.get_theme_color("font_color"), WINE)
	assert_eq(_box(p).border_color, WINE)
	assert_false(p._heads.is_visible_in_tree())
	p.set_phase(Conductor.Phase.PREVIEW)
	assert_false(p._timeup_lbl.is_visible_in_tree(), "o aviso sai no recomeço")

func test_reset_forgets_the_last_scene():
	var p = _panel()
	p.set_progress(3, 8)
	p.display_note("C4")
	p.set_phase(Conductor.Phase.CALL)
	p.on_armed_state_changed(true, false)
	p.display_miss("D4", "G4")
	p.show_title("Memória 1.1", "Tempo de Partitura")
	p.reset()
	assert_eq(_a_vista(p), [])

# --- Tamanho, toque e noite ---------------------------------------------------------

## Nenhum texto passa da pílula, e ela não cresce com o texto mais longo.
func test_the_pill_never_grows():
	var p = _panel()
	p.set_progress(19, 19)
	p.display_note("Gs4")
	p.set_phase(Conductor.Phase.CALL)
	var longest := func():
		await wait_frames(2)
		assert_eq(p.size, PILL)
		assert_eq(p.get_combined_minimum_size(), PILL)
		for node in p.find_children("*", "Label", true, false):
			if node.is_visible_in_tree():
				assert_true(p.get_global_rect().encloses(node.get_global_rect()),
					"'%s' passa da pílula: %s" % [node.text, node.get_global_rect()])
	await longest.call()
	p.on_armed_state_changed(true, false)
	await longest.call()
	p.display_miss("B4", "C4")
	await longest.call()
	p.show_title("Memória 3.3", "Um título de cena muito mais comprido do que a pílula comporta")
	await longest.call()

func test_nothing_on_the_pill_takes_a_touch():
	var p = _panel()
	var nodes: Array = [p] + p.find_children("*", "Control", true, false)
	assert_gt(nodes.size(), 12, "pré-condição: a pílula está montada")
	for node in nodes:
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, str(node.name))

func test_the_pill_turns_into_night_paper_and_back():
	var p = _panel()
	p.display_note("C4")
	p.set_progress(1, 5)
	assert_eq(_box(p).bg_color, PAPER)
	assert_eq(_box(p).border_color, INK)
	assert_eq(_box(p).corner_radius_top_left, 56)
	p.set_night(true)
	assert_lt(_box(p).bg_color.get_luminance(), 0.2)
	assert_eq(_box(p).border_color, PAPER)
	for label: Label in [p._label, p._freq, p._counter]:
		assert_gt(label.get_theme_color("font_color").get_luminance(), 0.6, label.text)
	assert_gt(p._heads.ink.get_luminance(), 0.6)
	p.display_miss("D4", "G4")
	assert_gte(ColorDistance.contrast_ratio(_box(p).border_color, _box(p).bg_color), 4.5,
		"a borda de erro se vê no escuro")
	p.set_night(false)
	assert_eq(_box(p).bg_color, PAPER)
	assert_eq(_box(p).border_color, WINE, "o erro continua de dia")

# --- A pílula de 112: padding de verdade ------------------------------------------------
#
# A pílula é uma cápsula de 464x112 (raio 56). Os filhos nascem sem posição fixa de y: o
# NotePanel os centra numa regra só (_arrange). Com duas linhas o chip fica a 16 px do topo e
# a tinta de baixo a ~16 px do fundo; com uma linha só, ela fica no meio. De cada lado são 32
# px, e nada chega a menos de 9 px da curva. As medidas abaixo são em coordenadas EXTERNAS da
# pílula (a borda de 3 px conta).

const NotePanelScript := preload("res://scripts/NotePanel.gd")
const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const CAPSULE_RADIUS := 56.0
const MIN_CURVE_GAP := 9.0

## Já com o layout resolvido e o salto do chip parado (a escala dele passa de 1 por 0,17 s).
func _settle(p) -> void:
	if p._chip_tween != null:
		p._chip_tween.kill()
	p._chip_frame.scale = Vector2.ONE
	await wait_frames(2)

## O retângulo de um nó em coordenadas externas da pílula.
func _ext(p, node: Control) -> Rect2:
	return Rect2(node.get_global_rect().position - p.get_global_rect().position, node.get_size())

## A tinta de um texto: a largura da palavra e 73% do corpo (a altura das maiúsculas), no lugar
## que o alinhamento da caixa lhe dá.
func _ink(p, label: Label) -> Rect2:
	var box := _ext(p, label)
	var size := label.get_theme_font_size("font_size")
	var width := label.get_theme_font("font").get_string_size(label.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var height := 0.73 * size
	# Texto que quebra em linhas ocupa a largura da caixa: a medida é a pior (a de fora).
	if label.get_line_count() > 1:
		width = box.size.x
	var x := box.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = box.end.x - width
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x = box.get_center().x - width * 0.5
	return Rect2(x, box.get_center().y - height * 0.5, width, height)

## Folga de um ponto interno até a borda externa da cápsula (as pontas são semicírculos).
func _curve_gap(point: Vector2) -> float:
	if point.x < CAPSULE_RADIUS:
		return CAPSULE_RADIUS - point.distance_to(Vector2(CAPSULE_RADIUS, CAPSULE_RADIUS))
	if point.x > PILL.x - CAPSULE_RADIUS:
		return CAPSULE_RADIUS - point.distance_to(Vector2(PILL.x - CAPSULE_RADIUS, CAPSULE_RADIUS))
	return minf(point.y, PILL.y - point.y)

func _rect_gap(rect: Rect2) -> float:
	var gap := INF
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y),
			Vector2(rect.position.x, rect.end.y), rect.end]:
		gap = minf(gap, _curve_gap(corner))
	return gap

func _circle_gap(center: Vector2, radius: float) -> float:
	return _curve_gap(center) - radius

## Cada peça visível da pílula e a folga dela até a curva. A primeira cabeça de nota leva o aro.
func _gaps(p) -> Dictionary:
	var gaps := {}
	if p._chip_frame.visible:
		gaps["chip"] = _rect_gap(_ext(p, p._chip_frame))
	if p._badge.visible:
		gaps["selo"] = _rect_gap(_ext(p, p._badge))
	for pair in [["nome", p._label], ["hz", p._freq], ["dica", p._hint], ["contador", p._counter],
			["erro", p._guide_lbl], ["armada", p._armed_lbl], ["tempo", p._timeup_lbl],
			["memória", p._title_memory], ["título", p._title_name]]:
		var label: Label = pair[1]
		if label.is_visible_in_tree() and label.text != "":
			gaps[pair[0]] = _rect_gap(_ink(p, label))
	if p._heads.visible:
		var heads := _ext(p, p._heads)
		gaps["cabeças"] = _circle_gap(Vector2(heads.position.x + 13.0, heads.get_center().y), 13.25)
	for pair in [["ícone do erro", p._error_icon, p._error_row],
			["ícone da ação", p._armed_icon, p._armed_row]]:
		if (pair[2] as Control).visible:
			gaps[pair[0]] = _circle_gap(_ext(p, pair[1]).get_center(), 14.0)
	return gaps

func test_the_pill_is_464_by_112_with_a_56_radius():
	var p = _panel()
	await wait_frames(2)
	assert_eq(p.size, Vector2(464, 112))
	assert_eq(p.get_combined_minimum_size(), Vector2(464, 112))
	assert_eq(p._body.size, Vector2(458, 106), "o miolo, por dentro do contorno de 3 px")
	for type in [&"Pilula", &"PilulaNoturna", &"PilulaErro", &"PilulaErroNoturna"]:
		var box := UI_THEME.get_stylebox("panel", type) as StyleBoxFlat
		assert_eq(box.corner_radius_top_left, 56, str(type))
		assert_eq(box.corner_radius_bottom_right, 56, str(type))
		assert_eq(box.border_width_left, 3, str(type))
		for margin in [box.content_margin_left, box.content_margin_top,
				box.content_margin_right, box.content_margin_bottom]:
			assert_eq(margin, 3.0, str(type))

## Duas linhas: o chip a 16 px do topo, a tinta de baixo a ~16 px do fundo.
func test_two_lines_have_16_px_of_padding_at_the_top_and_the_bottom():
	for phase in [Conductor.Phase.PREVIEW, Conductor.Phase.CALL, Conductor.Phase.REPLAY]:
		var p = _panel()
		p.set_progress(2, 6)
		p.display_note("C4")
		p.set_phase(phase)
		await _settle(p)
		var chip := _ext(p, p._chip_frame)
		assert_eq(chip, Rect2(32, 16, 48, 48), "chip, fase %d" % phase)
		var heads := _ext(p, p._heads)
		var ink_bottom := heads.get_center().y + 13.25
		assert_almost_eq(PILL.y - ink_bottom, 15.75, 1.0, "base das cabeças, fase %d" % phase)
		assert_lte(absf(chip.position.y - (PILL.y - ink_bottom)), 1.5, "topo e base iguais, fase %d" % phase)
		assert_almost_eq(chip.end.y + 5.75, heads.get_center().y - 13.25, 1.0, "vão do chip ao aro")
	# Erro e ação armada: a linha de baixo é de texto, que termina um pouco antes da caixa.
	for aviso in ["erro", "armada"]:
		var p = _panel()
		p.set_progress(2, 6)
		p.display_note("C4")
		p.set_phase(Conductor.Phase.CALL)
		if aviso == "erro":
			p.display_miss("D4", "G4")
		else:
			p.on_armed_state_changed(true, false)
		await _settle(p)
		assert_eq(_ext(p, p._chip_frame), Rect2(32, 16, 48, 48), aviso)
		var row: Control = p._error_row if aviso == "erro" else p._armed_row
		var line_two := _ext(p, row)
		assert_almost_eq(line_two.get_center().y, 83.0, 0.5, aviso)
		var base := PILL.y - line_two.get_center().y - 0.5 * 0.73 * 26.0
		assert_gte(base, 12.0, "%s: a tinta não encosta no fundo" % aviso)
		assert_lte(base, 20.0, "%s: nem sobra demais" % aviso)

func test_a_single_line_is_centred_in_the_pill():
	var p = _panel()
	p.display_note("C4")
	await _settle(p)
	assert_eq(_ext(p, p._chip_frame), Rect2(32, 32, 48, 48), "chip no meio")
	assert_almost_eq(_ext(p, p._chip_frame).get_center().y, PILL.y * 0.5, 0.5)
	assert_false(p._heads.visible)
	assert_false(p._counter.visible)
	# Sem nome (pista 1) e só com a cor (pista 2): a linha continua sozinha, no meio.
	for level in [1, 2]:
		CueSettings.set_level(level)
		await _settle(p)
		assert_almost_eq(_ext(p, p._chip_frame).get_center().y, PILL.y * 0.5, 0.5, "pista %d" % level)
	# Só som: uma melodia, e as cabeças sozinhas ficam no meio.
	CueSettings.set_level(3)
	p.set_progress(1, 6)
	await _settle(p)
	assert_false(p._chip_frame.visible)
	assert_almost_eq(_ext(p, p._heads).get_center().y, PILL.y * 0.5, 0.5)

func test_left_and_right_padding_match():
	for phase in [Conductor.Phase.PREVIEW, Conductor.Phase.CALL, Conductor.Phase.REPLAY,
			Conductor.Phase.IDLE]:
		var p = _panel()
		p.set_free_play(phase == Conductor.Phase.IDLE)
		p.set_progress(3, 6)
		p.display_note("C4")
		p.set_phase(phase)
		await _settle(p)
		var what := "fase %d" % phase
		assert_almost_eq(_ext(p, p._chip_frame).position.x, 32.0, 0.5, what + ": esquerda")
		assert_almost_eq(_ext(p, p._heads).position.x, 32.0, 0.5, what + ": cabeças")
		assert_almost_eq(PILL.x - _ext(p, p._counter).end.x, 32.0, 0.5, what + ": contador")
		assert_true(p._badge.visible, what + ": pré-condição, há selo")
		assert_almost_eq(PILL.x - _ext(p, p._badge).end.x, 32.0, 0.5, what + ": selo")
		assert_eq(_ext(p, p._badge).size, Vector2(124, 36), what)

func test_nothing_comes_closer_than_9_px_to_the_curved_edge():
	var casos := {}
	casos["nota e melodia"] = func(p): p.set_progress(2, 6); p.display_note("Gs4"); p.set_phase(Conductor.Phase.CALL)
	casos["dezenove"] = func(p): p.set_progress(19, 19); p.display_note("Gs4"); p.set_phase(Conductor.Phase.PREVIEW)
	casos["erro"] = func(p): p.set_progress(2, 6); p.display_note("C4"); p.display_miss("D4", "G4")
	casos["armada"] = func(p): p.set_progress(2, 6); p.display_note("C4"); p.on_armed_state_changed(true, false)
	casos["tempo"] = func(p): p.set_progress(2, 6); p.display_note("C4"); p.show_time_up()
	casos["título"] = func(p): p.show_title("Memória 1.1", "O Tempo da Partitura")
	casos["título longo"] = func(p): p.show_title("", "Um título de caderno mais comprido que uma linha")
	casos["livre"] = func(p): p.set_free_play(true)
	casos["livre com nota"] = func(p): p.set_free_play(true); p.display_note("Gs4")
	var medidos := 0
	for nome in casos:
		var p = _panel()
		casos[nome].call(p)
		await _settle(p)
		var gaps := _gaps(p)
		assert_gt(gaps.size(), 0, "%s: pré-condição, há o que medir" % nome)
		for peca in gaps:
			assert_gte(gaps[peca], MIN_CURVE_GAP, "%s: '%s' a %.1f px da curva" % [nome, peca, gaps[peca]])
			medidos += 1
	assert_gt(medidos, 20, "a varredura mediu poucas peças")

func test_time_up_alone_is_centred_both_ways():
	CueSettings.set_level(3)
	var p = _panel()
	p.show_time_up()
	await _settle(p)
	assert_true(p._timeup_lbl.visible)
	var box := _ext(p, p._timeup_lbl)
	assert_almost_eq(box.get_center().y, PILL.y * 0.5, 1.0, "no meio da altura")
	assert_almost_eq(box.get_center().x, PILL.x * 0.5, 1.0, "no meio da largura")
	assert_eq(p._timeup_lbl.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	# Com a nota (pista 0), o aviso desce para a linha 2 e a linha 1 fica em cima.
	CueSettings.set_level(0)
	p.display_note("C4")
	await _settle(p)
	assert_almost_eq(_ext(p, p._timeup_lbl).get_center().y, 83.0, 1.0, "linha 2")
	assert_almost_eq(_ext(p, p._chip_frame).get_center().y, 40.0, 1.0, "linha 1")

func test_the_scene_title_is_centred_in_the_pill():
	for title in [["Memória 1.1", "O Tempo da Partitura"], ["", "Brilha, Brilha"],
			["", "Um título de caderno mais comprido que uma linha"]]:
		var p = _panel()
		p.show_title(title[0], title[1])
		await _settle(p)
		var box := _ext(p, p._title_box)
		# São 80 de caixa; com "Memória N.N" e o nome juntos as duas linhas medem 81 e o
		# VBox cresce 1 px para baixo: o centro anda meio pixel.
		assert_between(box.size.y, 80.0, 82.0, title[1])
		assert_almost_eq(box.get_center().y, PILL.y * 0.5, 1.0, title[1])
		assert_gte(box.position.y, 15.0, title[1])
		assert_gte(PILL.y - box.end.y, 15.0, title[1])
		assert_almost_eq(box.position.x, 32.0, 0.5, title[1])

func test_the_staff_is_centred_in_the_pill():
	var p = _panel()
	await wait_frames(2)
	var lines: Array = NotePanelScript.STAFF_LINES
	assert_eq(lines, [29, 41, 53, 65, 77])
	assert_eq(float(lines[2]), p._body.size.y * 0.5, "a do meio no meio do miolo")
	assert_almost_eq(float(lines[0]), p._body.size.y - float(lines[4]) - 1.0, 1.0, "equidistam das pontas")
	for i in range(1, 5):
		assert_eq(lines[i] - lines[i - 1], 12, "passo de 12")

## O grupo da esquerda (chip, nome e Hz) cabe antes do selo: 400 - 124 - 8 de respiro.
func test_the_left_cluster_fits_before_the_badge():
	var p = _panel()
	await wait_frames(1)
	var name_font: Font = p._label.get_theme_font("font")
	var name_size: int = p._label.get_theme_font_size("font_size")
	var hz_font: Font = p._freq.get_theme_font("font")
	var budget := NotePanelScript.LINE_WIDTH - 124.0 - 8.0
	assert_eq(budget, 268.0)
	var worst := 0.0
	for key in NoteMapping.NOTES:
		var hz := "%d Hz" % NoteMapping.frequency_for(key)
		var with_name: float = 48.0 + 12.0 \
			+ name_font.get_string_size(NoteMapping.label_for(key), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x \
			+ 12.0 + hz_font.get_string_size(hz, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var without_name: float = 48.0 + 12.0 + hz_font.get_string_size(hz, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		worst = maxf(worst, with_name)
		assert_lte(with_name, budget, "%s com o nome" % key)
		assert_lte(without_name, budget, "%s sem o nome, o Hz de 32" % key)
	assert_gt(worst, 240.0, "pré-condição: o pior caso é o que se mede")

# --- A Prática Livre: LIVRE e a dica ---------------------------------------------------

func test_free_practice_pill_says_livre_and_hints_before_the_first_note():
	var p = _panel()
	p.set_free_play(true)
	await _settle(p)
	assert_true(p._badge.visible)
	assert_eq(p._badge_label.text, "LIVRE")
	assert_false(p._badge_speaker.visible, "sem alto-falante")
	assert_eq(p._badge.theme_type_variation, &"Selo", "selo de contorno, como o OUÇA")
	assert_eq(_ext(p, p._badge).size, Vector2(124, 36))
	assert_true(p._hint.visible)
	assert_eq(p._hint.text, "Toque uma nota")
	assert_false(p._chip_frame.visible)
	assert_false(p._label.visible and p._label.text != "")
	# A dica e o selo são a linha única: no meio da altura.
	assert_almost_eq(_ext(p, p._badge).get_center().y, PILL.y * 0.5, 0.5)
	assert_almost_eq(_ext(p, p._hint).get_center().y, PILL.y * 0.5, 0.5)
	# Ao tocar: a dica some, o chip e o nome entram e o selo continua LIVRE.
	p.display_note("Ds4")
	await _settle(p)
	assert_false(p._hint.visible)
	assert_true(p._chip_frame.visible)
	assert_eq(p._label.text, "Ré#")
	assert_eq(p._freq.text, "311 Hz")
	assert_true(p._badge.visible)
	assert_eq(p._badge_label.text, "LIVRE")
	assert_eq(_ext(p, p._chip_frame), Rect2(32, 32, 48, 48), "o chip no meio")
	# Começar: a fase vira PREVIEW e o selo OUÇA toma o lugar.
	p.set_phase(Conductor.Phase.PREVIEW)
	assert_eq(p._badge_label.text, "OUÇA")
	assert_true(p._badge_speaker.visible)
	# Ao recomeçar a cena a dica volta, e a pílula continua da Prática.
	p.reset()
	assert_true(p._hint.visible)
	assert_eq(p._badge_label.text, "LIVRE")

## A dica tem a linha só para ela, sem o nome nem o Hz vazios (que ainda ocupariam vão): termina
## longe do selo, e começa na borda de dentro do padding de 32.
func test_the_hint_stays_clear_of_the_livre_seal_and_starts_at_the_padding():
	var p = _panel()
	p.set_free_play(true)
	await _settle(p)
	var ink := _ink(p, p._hint)
	var seal := _ext(p, p._badge)
	assert_lte(ink.end.x, seal.position.x - 12.0, "a dica termina 12 antes do selo")
	assert_false(ink.intersects(seal))
	assert_almost_eq(ink.position.x, 32.0, 6.0, "e começa onde começa a linha útil, a 32 da borda")
	assert_gte(_rect_gap(ink), 9.0)

func test_free_practice_pill_has_no_livre_after_the_sequence_ends():
	var p = _panel()
	p.set_free_play(true)
	p.set_progress(6, 6)
	p.set_phase(Conductor.Phase.DONE)
	assert_false(p._badge.visible, "o fim não tem selo")
	assert_false(p._hint.visible)

func test_the_hint_is_secondary_ink_and_follows_the_night():
	var p = _panel()
	p.set_free_play(true)
	assert_eq(p._hint.theme_type_variation, &"Apoio")
	assert_eq(p._hint.get_theme_color("font_color"), Color("#4e3d30"))
	p.set_night(true)
	assert_eq(p._hint.get_theme_color("font_color"), Color("#cfc4b2"))
	assert_gte(p._hint.get_theme_font_size("font_size"), 26)

func test_the_campaign_pill_never_says_livre():
	var p = _panel()
	for note in ["", "C4"]:
		if note != "":
			p.display_note(note)
		for phase in [Conductor.Phase.IDLE, Conductor.Phase.DONE]:
			p.set_phase(phase)
			assert_false(p._badge.visible, "campanha, fase %d, nota '%s'" % [phase, note])
			assert_false(p._hint.visible, "campanha, fase %d, nota '%s'" % [phase, note])

func test_no_text_touches_the_pill_contour():
	var casos := {}
	casos["duas linhas"] = func(p): p.set_progress(2, 6); p.display_note("Gs4"); p.set_phase(Conductor.Phase.CALL)
	casos["erro"] = func(p): p.set_progress(2, 6); p.display_note("Gs4"); p.display_miss("D4", "G4")
	casos["armada"] = func(p): p.set_progress(2, 6); p.on_armed_state_changed(true, true)
	casos["tempo"] = func(p): p.set_progress(2, 6); p.display_note("C4"); p.show_time_up()
	casos["título"] = func(p): p.show_title("Memória 3.3", "Um título de cena muito mais comprido do que a pílula comporta")
	casos["livre"] = func(p): p.set_free_play(true)
	var seen := 0
	for nome in casos:
		var p = _panel()
		casos[nome].call(p)
		await _settle(p)
		var inside := Rect2(Vector2.ZERO, PILL).grow(-4.0)
		for node in p.find_children("*", "Label", true, false):
			var label: Label = node
			if label.is_visible_in_tree() and label.text != "":
				assert_true(inside.encloses(_ext(p, label)),
					"%s: '%s' toca o contorno (%s)" % [nome, label.text, _ext(p, label)])
				seen += 1
	assert_gt(seen, 8)
