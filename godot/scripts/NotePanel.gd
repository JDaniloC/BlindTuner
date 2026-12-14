extends PanelContainer
## A pílula de partitura no alto da partida: a nota pedida, o estado da vez, o avanço na
## melodia e os avisos da linha de baixo (erro, ação armada, tempo esgotado). Só se lê:
## nada aqui recebe toque. Nome, frequência e cor seguem CueSettings, e o tamanho é fixo.
## O botão de ouvir de novo mora fora (ReplayButton).

## ColorDistance é RefCounted, não autoload -- precisa de preload pra ser usado.
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const NoteHeadsScript := preload("res://scripts/NoteHeads.gd")
const ActionIconScript := preload("res://scripts/ActionIcon.gd")
const SpeakerGlyph := preload("res://scripts/SpeakerGlyph.gd")

## Quanto o título da cena e o aviso de erro ficam na pílula.
const TITLE_SEC := 2.5
const MISS_SEC := 2.0

## As medidas são por dentro do contorno de 3 px: um miolo de 458x90 com pontas de raio 45.
const INNER_RADIUS := 45.0
const STAFF_LINES: Array[int] = [27, 39, 51, 63, 75]
const LINE_LEFT := 24.0
const LINE_WIDTH := 410.0
const CHIP_SIDE := 48.0
const CHIP_RADIUS := 8
## Corpo do título que não cabe numa linha e vai em duas.
const TITLE_WRAPPED_SIZE := 26
const BADGE_RECT := Rect2(313, 14, 124, 36)
const BADGE_TEXT := {
	Conductor.Phase.PREVIEW: "OUÇA",
	Conductor.Phase.CALL: "SUA VEZ",
	Conductor.Phase.REPLAY: "PASSOS",
}

## Tintas, [papel claro, papel noturno].
const INK: Array[Color] = [Color("#1a120c"), Color("#f5efe4")]
const INK_2: Array[Color] = [Color("#4e3d30"), Color("#cfc4b2")]
const PAPER: Array[Color] = [Color("#f5efe4"), Color("#241c16")]
const WARN: Array[Color] = [Color("#8e1b2c"), Color("#ffb3a6")]
const STAFF: Array[Color] = [Color("#d8cfc0"), Color("#3a2d23")]

## Espessura da moldura em volta do chip, em px de cada lado.
##
## Por que o chip precisa de moldura: na pista 2 ele é o ÚNICO portador de
## informação da tela -- _refresh() esconde nome e frequência -- e sem moldura
## ele some dentro do painel. Medido contra o miolo do painel antigo (#ADB7C4), 28
## das 36 combinações nota x esquema ficavam abaixo dos 3:1 do WCAG 1.4.11 para
## elemento gráfico; no papel de hoje as notas claras continuam sumindo.
##
## É a terceira vez que o projeto esbarra neste modo de falha, e a saída é a
## mesma das outras duas: a moldura escura dos swatches em ColorSchemeScreen e a
## TAPE_EDGE das fitinhas em PitchScrollInput. Mexer na COR do chip está fora de
## questão -- ela é o código de cores que o piano, o joystick e o braço usam para
## a MESMA nota, o sistema didático inteiro do jogo.
##
## A moldura cresce PARA FORA do miolo: a área de cor é a informação.
const CHIP_BORDER_PX := 3

var _night := false
## Última nota exibida, para repintar o chip quando o esquema de cor muda.
## Sem isso, o chip ficava com a cor do esquema antigo enquanto o controle de
## input já mostrava a nova -- a MESMA nota em duas cores ao mesmo tempo.
var _last_note := ""
var _phase: int = Conductor.Phase.IDLE
var _total := 0
var _armed_action := ""
var _time_up := false
var _title_on := false
var _chip_tween: Tween
var _miss_tween: Tween
var _title_tween: Tween

var _body: Control
var _line1: HBoxContainer
var _chip_frame: PanelContainer
var _color_chip: ColorRect
var _chip_icon: Control
var _label: Label
var _freq: Label
var _badge: PanelContainer
var _badge_speaker: Control
var _badge_label: Label
var _title_box: VBoxContainer
var _title_memory: Label
var _title_name: Label
var _heads: Control
var _counter: Label
var _error_row: HBoxContainer
var _error_icon: Control
var _guide_lbl: Label
var _armed_row: HBoxContainer
var _armed_icon: Control
var _armed_lbl: Label
var _timeup_lbl: Label

func _ready() -> void:
	_build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node: Control in find_children("*", "Control", true, false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CueSettings.cue_level_changed.connect(_on_cue_changed)
	ColorSchemeSettings.scheme_changed.connect(_on_scheme_changed)
	set_night(false)
	_paint_chip_frame()

# --- O que a partida diz à pílula ----------------------------------------------

func display_note(note_key: String) -> void:
	_last_note = note_key
	_label.text = NoteMapping.label_for(note_key)
	_freq.text = "%d Hz" % NoteMapping.frequency_for(note_key)
	_chip_icon.set_note(note_key)
	_paint_chip()
	_refresh()
	if _chip_frame.visible and is_inside_tree():
		_chip_frame.pivot_offset = _chip_frame.size * 0.5
		if _chip_tween != null and _chip_tween.is_valid():
			_chip_tween.kill()
		_chip_tween = create_tween()
		_chip_tween.tween_property(_chip_frame, "scale", Vector2(1.14, 1.14), 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_chip_tween.tween_property(_chip_frame, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)

## O número da nota da vez, o mesmo que o contador mostra; 0 antes da primeira.
var note_index := 0

## `index`: o número da nota da vez, de 1 a `total`; 0 antes da primeira.
func set_progress(index: int, total: int) -> void:
	note_index = index
	_total = total
	if index <= 0:
		_counter.text = "%d nota%s" % [total, "" if total == 1 else "s"]
	else:
		_counter.text = "%d de %d" % [index, total]
	_heads.size.x = LINE_WIDTH - _counter.get_minimum_size().x - 12.0
	_heads.show_heads(total, index - 1)
	_refresh()

## Troca o selo do estado e anuncia a transição para acessibilidade.
func set_phase(phase: int) -> void:
	_phase = phase
	if phase == Conductor.Phase.PREVIEW:
		_time_up = false
		clear_guide()
	elif phase == Conductor.Phase.CALL:
		_end_title()  # na vez do jogador a nota pedida precisa estar à vista
	_refresh()
	match phase:
		Conductor.Phase.PREVIEW:
			AccessibleAnnouncer.announce("focus", "Fase de escuta. Ouça a memória com atenção.")
		Conductor.Phase.CALL:
			AccessibleAnnouncer.announce("confirm", "Sua vez de tocar. Repita as notas.")
		Conductor.Phase.REPLAY:
			AccessibleAnnouncer.announce("focus", "Revivendo os passos até o objetivo.")

## O relógio zerou: a rodada acabou sem a cena ser concluída.
func show_time_up() -> void:
	_time_up = true
	_end_title()
	_refresh()

func display_miss(played_note: String, target_note: String) -> void:
	var played_freq := NoteMapping.frequency_for(played_note)
	var target_freq := NoteMapping.frequency_for(target_note)
	var is_lower := played_freq < target_freq
	var shows_direction := CueSettings.shows_name() or CueSettings.shows_freq()

	_guide_lbl.text = "Suba: mais agudo" if is_lower else "Desça: mais grave"
	_error_icon.set_icon_name("north" if is_lower else "south")
	if _miss_tween != null:
		_miss_tween.kill()
	_miss_tween = create_tween()
	_miss_tween.tween_interval(MISS_SEC)
	_miss_tween.tween_callback(clear_guide)
	_end_title()
	_refresh()

	# O narrador conta o mesmo que a tela: o nome e o sentido somem com a pista.
	var speech := "Nota errada."
	if CueSettings.shows_name():
		speech = "Nota %s tocada." % NoteMapping.label_for(played_note)
	if shows_direction:
		speech += " A afinação correta é %s." % ("mais aguda" if is_lower else "mais grave")
	AccessibleAnnouncer.announce("miss", speech)

func clear_guide() -> void:
	if _miss_tween != null:
		_miss_tween.kill()
		_miss_tween = null
	_guide_lbl.text = ""
	_refresh()

## Ligado a Character.armed_state_changed.
func on_armed_state_changed(running: bool, jumping: bool) -> void:
	# O salto leva a corrida junto (Character.leap): com os dois, o que se pede é o pulo.
	_armed_action = "pular" if jumping else ("correr" if running else "")
	if _armed_action != "":
		_armed_lbl.text = "%s: escolha a direção" % _armed_action.capitalize()
		_armed_icon.set_action(_armed_action)
		_end_title()
	_refresh()

## Entrada da cena: o título toma a pílula por 2,5 s. `memory` fica vazio nos cadernos.
func show_title(memory: String, title: String) -> void:
	_title_memory.text = memory
	_title_name.text = title
	_fit_title(memory == "")
	_title_on = true
	if _title_tween != null:
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.tween_interval(TITLE_SEC)
	_title_tween.tween_callback(_end_title)
	_refresh()

## Cena nova: esquece a nota, os avisos, o título e a contagem.
func reset() -> void:
	_last_note = ""
	_label.text = ""
	_freq.text = ""
	_phase = Conductor.Phase.IDLE
	_time_up = false
	_armed_action = ""
	_end_title()
	clear_guide()
	set_progress(0, 0)

## Atos II e III: a pílula escurece junto com a visão do Arthur.
func set_night(night: bool) -> void:
	_night = night
	var paper := 1 if night else 0
	for pair: Array in [[_label, INK], [_title_name, INK], [_title_memory, INK_2],
			[_counter, INK_2], [_guide_lbl, WARN], [_armed_lbl, INK], [_timeup_lbl, WARN]]:
		(pair[0] as Label).add_theme_color_override("font_color", pair[1][paper])
	_error_icon.set_tint(WARN[paper])
	_armed_icon.set_tint(INK[paper])
	_heads.set_colors(INK[paper], PAPER[paper])
	_body.queue_redraw()
	_badge_speaker.queue_redraw()
	_refresh()

# --- Montagem --------------------------------------------------------------------

func _build() -> void:
	# O miolo é um Control comum: o que vai nele não engorda a pílula.
	_body = Control.new()
	add_child(_body)
	_body.draw.connect(_draw_staff)

	# Linha 1, centrada na altura do selo (y 32 do miolo).
	_line1 = _row(Rect2(LINE_LEFT, -1, LINE_WIDTH, 66), 12)
	_chip_frame = PanelContainer.new()
	_chip_frame.custom_minimum_size = Vector2.ONE * CHIP_SIDE
	_chip_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_line1.add_child(_chip_frame)
	_color_chip = ColorRect.new()
	_color_chip.color = Color(0.3, 0.3, 0.3, 1.0)
	_chip_frame.add_child(_color_chip)
	_chip_icon = ActionIconScript.new()
	_color_chip.add_child(_chip_icon)
	_chip_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label = _text(_line1, &"TituloFolha")
	_freq = _text(_line1, &"Legenda")

	_badge = PanelContainer.new()
	_place(_badge, BADGE_RECT)
	var badge_row := HBoxContainer.new()
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 6)
	_badge.add_child(badge_row)
	_badge_speaker = Control.new()
	_badge_speaker.custom_minimum_size = Vector2(24, 24)
	_badge_speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge_speaker.draw.connect(_draw_speaker)
	badge_row.add_child(_badge_speaker)
	_badge_label = _text(badge_row, &"PilulaForte")

	_title_box = VBoxContainer.new()
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_box.add_theme_constant_override("separation", 0)
	_place(_title_box, Rect2(LINE_LEFT, 3, LINE_WIDTH, 84))
	_title_memory = _text(_title_box, &"PilulaForte")
	_title_name = _text(_title_box, &"Label")
	_title_name.clip_text = true
	_title_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_name.max_lines_visible = 2

	# Linha 2: as cabeças e a contagem, ou um dos três avisos.
	_heads = NoteHeadsScript.new()
	_place(_heads, Rect2(LINE_LEFT, 58, LINE_WIDTH - 118.0, 32))
	_counter = _text(_body, &"PilulaForte")
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_counter.position = Vector2(LINE_LEFT, 56)
	_counter.size = Vector2(LINE_WIDTH, 36)

	_error_row = _row(Rect2(LINE_LEFT, 56, LINE_WIDTH, 36), 10)
	_error_icon = _icon(_error_row)
	_guide_lbl = _text(_error_row, &"PilulaForte")
	_armed_row = _row(Rect2(LINE_LEFT, 56, LINE_WIDTH, 36), 10)
	_armed_icon = _icon(_armed_row)
	_armed_lbl = _text(_armed_row, &"PilulaForte")
	_timeup_lbl = _text(_body, &"PilulaForte")
	_timeup_lbl.text = "Tempo esgotado"
	_timeup_lbl.position = Vector2(LINE_LEFT, 56)
	_timeup_lbl.size = Vector2(LINE_WIDTH, 36)

func _place(control: Control, rect: Rect2) -> void:
	_body.add_child(control)
	control.position = rect.position
	control.size = rect.size

func _row(rect: Rect2, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	_place(row, rect)
	return row

func _text(parent: Node, type: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = type
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func _icon(row: HBoxContainer) -> Control:
	var icon: Control = ActionIconScript.new()
	icon.custom_minimum_size = Vector2(32, 32)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	return icon

# --- Estado -> o que aparece -----------------------------------------------------

func _refresh() -> void:
	var paper := 1 if _night else 0
	var has_note := _last_note != ""
	var shows_name := CueSettings.shows_name()
	_title_box.visible = _title_on
	_title_memory.visible = _title_memory.text != ""
	_line1.visible = not _title_on

	# Os dois juntos: esconder só o chip deixaria a moldura sozinha, um quadrado
	# escuro vazio; esconder só a moldura deixaria o chip sem borda de novo.
	_chip_frame.visible = has_note and CueSettings.shows_color()
	_color_chip.visible = _chip_frame.visible
	_label.visible = shows_name
	_freq.visible = CueSettings.shows_freq()
	# Sem o nome, a frequência é o que se lê: cresce e ganha a tinta cheia.
	_freq.add_theme_font_size_override("font_size", 26 if shows_name else 32)
	_freq.add_theme_color_override("font_color", INK_2[paper] if shows_name else INK[paper])
	_refresh_badge()

	# A linha 2 é de um só: tempo esgotado, erro, ação armada ou as cabeças, nesta ordem.
	var free := not _title_on and not _time_up
	var miss := free and _guide_lbl.text != "" and (shows_name or CueSettings.shows_freq())
	# Fora da vez quem anda é a melodia (os passos armam o personagem): nada a escolher.
	var can_act := _phase == Conductor.Phase.CALL or _phase == Conductor.Phase.IDLE
	var armed := free and not miss and can_act and _armed_action != ""
	var counting := free and not miss and not armed and _total > 0
	_timeup_lbl.visible = _time_up and not _title_on
	_error_row.visible = miss
	_guide_lbl.visible = miss
	_armed_row.visible = armed
	_armed_lbl.visible = armed
	_heads.visible = counting
	_counter.visible = counting

	if miss or _timeup_lbl.visible:
		theme_type_variation = &"PilulaErroNoturna" if _night else &"PilulaErro"
	else:
		theme_type_variation = &"PilulaNoturna" if _night else &"Pilula"

func _refresh_badge() -> void:
	var paper := 1 if _night else 0
	var text: String = BADGE_TEXT.get(_phase, "")
	var filled := _phase == Conductor.Phase.CALL
	_badge.visible = text != "" and not _title_on and not _time_up
	_badge_label.text = text
	_badge_speaker.visible = _phase == Conductor.Phase.PREVIEW
	if filled:
		_badge.theme_type_variation = &"SeloVezNoturno" if _night else &"SeloVez"
	else:
		_badge.theme_type_variation = &"SeloNoturno" if _night else &"Selo"
	_badge_label.add_theme_color_override("font_color", PAPER[paper] if filled else INK[paper])

## Sozinho na caixa (os cadernos, sem "Memória N.N"), o título que não cabe numa linha
## quebra em duas, menor, e ocupa a altura toda.
func _fit_title(alone: bool) -> void:
	_title_name.remove_theme_font_size_override("font_size")
	var width := _title_name.get_theme_font("font").get_string_size(_title_name.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, _title_name.get_theme_font_size("font_size")).x
	var wraps := alone and width > LINE_WIDTH
	if wraps:
		_title_name.add_theme_font_size_override("font_size", TITLE_WRAPPED_SIZE)
	_title_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wraps else TextServer.AUTOWRAP_OFF
	_title_name.size_flags_vertical = Control.SIZE_EXPAND_FILL if wraps else Control.SIZE_FILL

func _end_title() -> void:
	if _title_tween != null:
		_title_tween.kill()
		_title_tween = null
	if _title_on:
		_title_on = false
		_refresh()

# --- Desenho ----------------------------------------------------------------------

## Cinco linhas de pauta, cortadas nas pontas redondas.
func _draw_staff() -> void:
	var color: Color = STAFF[1 if _night else 0]
	for y in STAFF_LINES:
		var rise := absf(float(y) + 0.5 - _body.size.y * 0.5)
		var inset := INNER_RADIUS - sqrt(maxf(0.0, INNER_RADIUS * INNER_RADIUS - rise * rise))
		_body.draw_rect(Rect2(inset, y, _body.size.x - 2.0 * inset, 1.0), color)

## Alto-falante do selo OUÇA.
func _draw_speaker() -> void:
	SpeakerGlyph.draw(_badge_speaker, Rect2(Vector2.ZERO, _badge_speaker.size), INK[1 if _night else 0])

# --- Chip -------------------------------------------------------------------------

## A moldura é decidida sobre o fundo do painel, então precisa ser refeita quando
## esse fundo muda -- não basta pintar uma vez no boot.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_paint_chip_frame()

## Tinta da moldura pelo fundo em que ela CAI (o painel), pela mesma regra das
## outras duas correções. Cor fixa aposta no fundo: se o quadro do tema escurecer
## um dia, esta aqui vira clara sozinha em vez de reabrir o buraco calada.
##
## Decidida contra o PAINEL e não contra o chip, de propósito. Não existe cor
## única que alcance 3:1 dos dois lados. Só que um chip escuro já se acha sozinho
## contra o papel claro; quem precisa de ajuda é o chip claro, e para esse a
## moldura escura separa os dois. O que a moldura garante é que o QUADRADO INTEIRO
## é achável contra o painel, e é assim que ele deve ser medido.
func _paint_chip_frame() -> void:
	var frame := StyleBoxFlat.new()
	frame.bg_color = ColorDistance.icon_tint_for(_panel_backdrop())
	frame.set_corner_radius_all(CHIP_RADIUS)
	frame.set_content_margin_all(CHIP_BORDER_PX)
	_chip_frame.add_theme_stylebox_override("panel", frame)

## Cor que o painel realmente pinta atrás do chip. Fundo translúcido não é fundo:
## medir a moldura contra ele daria um número que o olho nunca vê.
func _panel_backdrop() -> Color:
	var box := get_theme_stylebox("panel") as StyleBoxFlat
	if box != null and box.draw_center and box.bg_color.a >= 1.0:
		return box.bg_color
	return PAPER[1 if _night else 0]

func _paint_chip() -> void:
	_color_chip.color = NoteMapping.color_for(_last_note)
	_chip_icon.set_tint(ColorDistance.icon_tint_for(_color_chip.color))

func _on_cue_changed(_level: int) -> void:
	_refresh()

func _on_scheme_changed(_id: String) -> void:
	if _last_note != "":
		_paint_chip()
