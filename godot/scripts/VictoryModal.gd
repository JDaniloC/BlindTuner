extends Control
## A Vitória, numa folha de página: retrato, título e estrelas, a cena e a peça, a frase que
## fecha a cena, os três critérios (DEC-0005) e os números. O conteúdo rola e as ações ficam
## num rodapé fixo:
##   1. Memória Resgatada (conclusão do percurso)
##   2. Ouvido Fino (afinação melódica de 1ª sem desafinar)
##   3. Passo Firme (navegação limpa sem esbarrões)

signal next_level_requested
signal restart_requested
signal level_select_requested

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const PadScroll := preload("res://scripts/PadScroll.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const TextoPeca := preload("res://scripts/TextoPeca.gd")
const PORTRAIT_SCENE := preload("res://scenes/CharacterPortrait.tscn")

const VEU_ALFA := 0.80
const MARGEM := 48
const LARGURA_UTIL := 624
## A área que rola começa 28 abaixo do fio da folha e vai até a barra de rolagem.
const TOPO_DO_CONTEUDO := 28
const FIM_DA_BARRA := 708
## O fim do conteúdo esmaece nesta altura: há mais para ler embaixo.
const ESMAECIDO := 56
const FIM_DO_ESMAECIDO := 690

var _title_lbl: Label
var _scene_lbl: Label
var _song_lbl: Label
var _composer_lbl: Label
var _portrait: CharacterPortrait
var _stars_box: HBoxContainer
var _star_icons: Array = []
var _stars_lbl: Label
var _badges_container: VBoxContainer
var _story_panel: PanelContainer
var _story_lbl: Label
var _stats_lbl: Label
var _next_btn: BotaoLinha
var _retry_btn: BotaoLinha
var _menu_btn: BotaoLinha
var _sheet: PanelContainer
var _footer: PanelContainer
var _footer_margin: MarginContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _fade: TextureRect

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var veu := ColorRect.new()
	veu.color = Color(FolhaInferior.VEU, VEU_ALFA)
	veu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veu)

	var recuos := FolhaInferior.recuos(get_viewport_rect().size)
	_sheet = PanelContainer.new()
	_sheet.theme_type_variation = &"FolhaPagina"
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.offset_top = maxf(FolhaInferior.TOPO_LIVRE, recuos.x)
	add_child(_sheet)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	_sheet.add_child(page)
	_build_scrolling_area(page)
	_build_footer(page, recuos.y)

## O que se lê: rola pelo dedo, por PageUp/PageDown e pelo analógico direito.
func _build_scrolling_area(page: VBoxContainer) -> void:
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	page.add_child(area)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_left = MARGEM
	_scroll.offset_top = TOPO_DO_CONTEUDO
	_scroll.offset_right = FIM_DA_BARRA - FolhaInferior.LARGURA
	area.add_child(_scroll)
	_scroll.add_child(PadScroll.new(), false, Node.INTERNAL_MODE_BACK)

	var bar := int(_scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", FIM_DA_BARRA - MARGEM - LARGURA_UTIL - bar)
	# Rolado até o fim, o último texto sai de baixo do esmaecido.
	margin.add_theme_constant_override("margin_bottom", ESMAECIDO)
	_scroll.add_child(margin)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 16)
	margin.add_child(_content)
	_build_header()
	_build_scene()

	# A frase da cena vem antes dos critérios: embaixo deles ela ficaria atrás do rodapé em
	# 720x1280, e com a voz desligada de fábrica é lendo que ela chega.
	_story_panel = PanelContainer.new()
	_story_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_story_panel.theme_type_variation = &"CaixaFala"
	_content.add_child(_story_panel)
	_story_lbl = _text(_story_panel, &"Label")

	_badges_container = VBoxContainer.new()
	_badges_container.add_theme_constant_override("separation", 0)
	_content.add_child(_badges_container)
	_stats_lbl = _text(_content, &"LegendaForte")

	_fade = _build_fade()
	area.add_child(_fade)

## Medalhão com a cara de Arthur e, ao lado, a frase e as estrelas.
func _build_header() -> void:
	var header := _row(_content, 20)
	_portrait = PORTRAIT_SCENE.instantiate()
	_portrait.medallion = true
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(_portrait)

	var column := _column(header, 0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl = _text(column, &"TituloFolha")

	var line := _row(column, 16)
	_stars_box = _row(line, 8)
	for i in 3:
		var star := UiIcon.new(&"estrela_vazia", 44.0)
		star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_stars_box.add_child(star)
		_star_icons.append(star)
	_stars_lbl = Label.new()
	_stars_lbl.theme_type_variation = &"Apoio"
	line.add_child(_stars_lbl)

func _build_scene() -> void:
	var scene := _column(_content, 8)
	_scene_lbl = _text(scene, &"TituloCartao")
	var piece := _column(scene, 0)
	_song_lbl = _text(piece, &"LegendaForte")
	_composer_lbl = _text(piece, &"Legenda")

func _build_fade() -> TextureRect:
	var paper: Color = UI_THEME.get_stylebox("panel", "FolhaPagina").bg_color
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.85])
	gradient.colors = PackedColorArray([Color(paper, 0.0), paper])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = ESMAECIDO
	texture.fill_to = Vector2(0, 1)
	var fade := TextureRect.new()
	fade.texture = texture
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	fade.offset_top = -ESMAECIDO
	fade.offset_right = FIM_DO_ESMAECIDO - FolhaInferior.LARGURA
	return fade

func _build_footer(page: VBoxContainer, recuo: float) -> void:
	_footer = PanelContainer.new()
	_footer.theme_type_variation = &"RodapeFolha"
	page.add_child(_footer)
	_footer_margin = MarginContainer.new()
	for side: Array in [["left", MARGEM], ["right", MARGEM], ["top", 24], ["bottom", 24 + int(recuo)]]:
		_footer_margin.add_theme_constant_override("margin_" + side[0], side[1])
	_footer.add_child(_footer_margin)
	var actions := _column(_footer_margin, 16)

	_next_btn = _button("Próxima lembrança", 120.0, &"BotaoPrincipal",
		"Seguir para a próxima lembrança. Botão principal.", next_level_requested)
	_next_btn.icone = &"play"
	actions.add_child(_next_btn)

	var row := _row(actions, 16)
	_retry_btn = _button("Tocar de novo", 96.0, &"BotaoSecundario",
		"Tocar de novo. Repete esta memória para aperfeiçoar afinação e passos.", restart_requested)
	_menu_btn = _button("Diário", 96.0, &"BotaoSecundario",
		"Diário. Retorna à lista de memórias e capítulos.", level_select_requested)
	for button: BotaoLinha in [_retry_btn, _menu_btn]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)

func _button(title: String, height: float, variation: StringName, speech: String,
		asked: Signal) -> BotaoLinha:
	var button := BotaoLinha.new(title, height, variation)
	button.centralizado = true
	button.pressed.connect(func(): asked.emit())
	button.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", speech))
	return button

func display_result(level_data, summary: Dictionary) -> void:
	var stars: int = int(summary.get("stars", 1))
	var hits: int = int(summary.get("first_try_hits", 0))
	var trips: int = int(summary.get("trips", 0))
	var wall_bumps: int = int(summary.get("wall_bumps", trips))
	var pitch_misses: int = int(summary.get("pitch_misses", 0))
	var elapsed: float = float(summary.get("elapsed_sec", 0.0))
	var has_next: bool = bool(summary.get("has_next_level", false))

	var total_notes: int = hits
	var max_bumps: int = 0
	if level_data != null:
		total_notes = level_data.total_steps()
		max_bumps = level_data.max_trips_for_three_stars

	var has_ear: bool = (total_notes > 0 and hits >= total_notes) if level_data != null else (stars >= 2)
	var has_step: bool = (wall_bumps <= max_bumps) if level_data != null else (stars >= 3)

	# A frase não concorda com títulos como "O Cancelamento": a cena tem linha própria.
	_title_lbl.text = "Memória Afinada com Afeto!" if stars == 3 else "Memória Guardada no Coração!"
	var scene_name: String = level_data.numbered_title() if level_data != null else ""
	_set_line(_scene_lbl, scene_name)
	var song_title: String = level_data.song_title if level_data != null else ""
	var composer: String = level_data.composer if level_data != null else ""
	_set_line(_song_lbl, TextoPeca.sem_quebra(song_title))
	_set_line(_composer_lbl, composer)
	_show_stars(stars)
	_portrait.on_victory()

	for child in _badges_container.get_children():
		_badges_container.remove_child(child)
		child.queue_free()
	# Chegar ao fim sempre conquista a estrela de conclusão.
	_add_criterion("Memória Resgatada",
		"Alcançou o objetivo final e completou o percurso.", true, "")
	_add_criterion("Ouvido Fino",
		"Afinação melódica de 1ª tentativa sem desafinar nenhuma nota.", has_ear,
		"%d nota(s) desafinada(s)" % pitch_misses if pitch_misses > 0
		else "%d/%d de 1ª" % [hits, total_notes])
	_add_criterion("Passo Firme",
		"Caminhada segura com a bengala sem esbarrar nas paredes ou quinas.", has_step,
		"%d tropeço(s)" % wall_bumps)

	var outro_text: String = level_data.story_outro if level_data != null else ""
	_story_lbl.text = "“%s”" % outro_text
	_story_panel.visible = not outro_text.is_empty()
	_stats_lbl.text = "Afinação de 1ª: %d de %d · Tempo: %ds" % [hits, total_notes, roundi(elapsed)]

	_next_btn.visible = has_next
	_link_focus(has_next)
	_scroll.scroll_vertical = 0

	# Narração: o resumo da cena e a ação que ficou em foco.
	var song_extra: String = (" Peça musical: %s de %s." % [song_title, composer]) if not song_title.is_empty() else ""
	var outro_speech: String = (" Memória resgatada: %s." % outro_text) if not outro_text.is_empty() else ""
	var primary := _next_btn if has_next else _retry_btn
	var speech := "Vitória! %s %s.%s %s%s Foco em %s." % [_title_lbl.text, scene_name, song_extra,
		_narrate_stars(stars, has_ear, has_step), outro_speech, primary.text]
	_open.call_deferred(primary, speech)

## O foco vem antes da fala: a do botão seria cortada pelo resumo, e não o contrário.
func _open(primary: Button, speech: String) -> void:
	primary.grab_focus()
	AccessibleAnnouncer.announce("confirm", speech)

func _show_stars(stars: int) -> void:
	for i in 3:
		_star_icons[i].glifo = &"estrela" if i < stars else &"estrela_vazia"
	_stars_lbl.text = "%d de 3" % stars
	_stars_box.scale = Vector2.ONE
	if is_inside_tree() and stars >= 2 and CueSettings.vision_effects_enabled:
		_stars_box.pivot_offset = _stars_box.get_combined_minimum_size() * 0.5
		var tween := create_tween()
		tween.tween_property(_stars_box, "scale", Vector2(1.22, 1.22), 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_stars_box, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE)

## Uma linha de critério: estrela, nome, estado por extenso e o que ele pede; quando não
## foi desta vez, também o porquê.
func _add_criterion(badge: String, requirement: String, earned: bool, detail: String) -> void:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.theme_type_variation = &"LinhaCriterio"
	_badges_container.add_child(card)
	var row := _row(card, 16)
	var star := UiIcon.new(&"estrela" if earned else &"estrela_vazia", 40.0)
	star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(star)

	var column := _column(row, 0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := _row(column, 16)
	var name_lbl := _text(line, &"Label")
	name_lbl.text = badge
	var state := Label.new()
	state.theme_type_variation = &"EstadoFeito" if earned else &"EstadoFalhou"
	state.text = "Conquistada" if earned else "Não desta vez"
	line.add_child(state)
	_text(column, &"Legenda").text = requirement
	if not earned:
		_text(column, &"LegendaForte").text = detail

## Teclado e controle andam só entre as ações: o que ficou atrás da folha não recebe foco.
func _link_focus(has_next: bool) -> void:
	var lower := [_retry_btn, _menu_btn]
	for i in 2:
		var button: BotaoLinha = lower[i]
		var other: BotaoLinha = lower[1 - i]
		var above: Button = _next_btn if has_next else button
		_neighbors(button, above, above, other, other)
	if has_next:
		_neighbors(_next_btn, _retry_btn, _retry_btn, _next_btn, _next_btn)
	var ring: Array = [_next_btn, _retry_btn, _menu_btn] if has_next else lower
	for i in ring.size():
		ring[i].focus_next = ring[i].get_path_to(ring[(i + 1) % ring.size()])
		ring[i].focus_previous = ring[i].get_path_to(ring[i - 1])

func _neighbors(button: Control, top: Control, bottom: Control, left: Control, right: Control) -> void:
	button.focus_neighbor_top = button.get_path_to(top)
	button.focus_neighbor_bottom = button.get_path_to(bottom)
	button.focus_neighbor_left = button.get_path_to(left)
	button.focus_neighbor_right = button.get_path_to(right)

func _narrate_stars(stars: int, has_ear: bool, has_step: bool) -> String:
	if stars == 3:
		return "Todas as 3 estrelas conquistadas: Memória Resgatada, Ouvido Fino e Passo Firme."
	if stars == 2:
		var earned: Array[String] = ["Memória Resgatada"]
		if has_ear:
			earned.append("Ouvido Fino")
		if has_step:
			earned.append("Passo Firme")
		return "2 de 3 estrelas conquistadas: %s. Tente outra vez para conquistar %s." % [
			" e ".join(earned), "Passo Firme" if not has_step else "Ouvido Fino"]
	return "1 de 3 estrelas conquistada: Memória Resgatada. Tente outra vez para conquistar Ouvido Fino e Passo Firme."

func _set_line(label: Label, text: String) -> void:
	label.text = text
	label.visible = not text.is_empty()

## Texto que quebra em linhas e ocupa a largura que houver.
func _text(parent: Control, variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _row(parent: Control, separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box

func _column(parent: Control, separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()

## A cena já foi gravada: voltar leva ao Diário.
func handle_go_back() -> void:
	level_select_requested.emit()
