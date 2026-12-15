extends Control
## Joystick virtual circular com 8 fatias iguais (4 cardinais + 4 diagonais).
## Cada fatia ocupa 45° e mapeia para uma nota de movimento. As 4 notas de
## ação saíram do círculo (vão pro SpecialActionPanel).

signal note_triggered(note_key: String)
## A fatia sob o dedo mudou: a nota dela, ou "" quando não há nenhuma (soltar, cancelar,
## zona morta, roda escondida).
signal slice_hovered(note_key: String)

## ColorDistance é RefCounted, não autoload -- precisa de preload pra ser usado.
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")
const SpeakerGlyph := preload("res://scripts/SpeakerGlyph.gd")
const Vibracao := preload("res://scripts/Vibracao.gd")

## RADIUS é a raiz de toda a geometria. As três constantes abaixo já eram
## frações exatas dele, só que escritas como número fixo -- deixar a zona morta
## em pixels enquanto o raio cresce encolheria ela em proporção e faria um
## micro-arrasto disparar direção, que é o oposto do que o público precisa.
const RADIUS := 140.0
# Engordar o aro foi a alavanca ERRADA pra afastar o nome da borda, e a medição
# mostra por quê: com 0.24 o aro ia a 173,6 e a tinta do nome -- que o contorno
# de 6px engorda 12px em cada eixo -- chegava a 158,1. Ou seja, o nome não estava
# perto da borda, ele era pintado 18px DENTRO dela, e o aro precisava ser gordo
# justamente pra caber o nome que invadia. Desde que o disco virou opaco isso
# ficou pior: a banda deixou de ser sombra e virou anel sólido de 33,6px.
# A alavanca certa é recuar o rótulo (LABEL_RADIUS_FRAC); aqui o aro volta a ser
# só o contorno do controle.
const BACKDROP_OVERHANG := RADIUS * 0.10    # px que o disco/anel ultrapassam o raio das fatias
const DEAD_ZONE := RADIUS * 0.1875
const SLICE_COUNT := 8
const SLICE_ANGLE_DEG := 45.0
## 0.26 e não 0.35: com 0.35 o thumb tinha 49px de raio e as setas moravam a
## 47,6px do centro -- ou seja, DEBAIXO dele. Em repouso só as pontas escapavam
## do disco branco, e repouso é justamente quando se aprende qual direção é qual
## nota. Manter 0.35 obrigaria a empurrar o nome de volta pra 0,82 do raio pra
## caber seta e nome fora do thumb, desfazendo o afastamento da borda.
const THUMB_RADIUS := RADIUS * 0.26
const SLICE_VERTICES := 16  # vértices ao longo do arco
const BACKDROP_SEGMENTS := 64  # era 32: a 138px de raio, 32 lados leem como polígono
const NEUTRAL_SLICE := Color(0.55, 0.55, 0.58)  # aparência com o interruptor de pistas desligado

## Geometria interna da fatia, toda em fração do raio: seta no anel de dentro,
## nome da nota no anel de fora. Frações em vez de pixels para o conteúdo
## acompanhar o joystick se o raio mudar.
##
## As cinco constantes daqui até LABEL_OUTLINE_SIZE foram escolhidas JUNTAS, por
## medição, e mexer numa só reabre um dos dois conflitos abaixo. Ambos têm teste.
##
## 1. COLISÃO RADIAL. O anel útil vai da ponta da seta até a borda da fatia, e a
##    tinta do nome quase o preenche. Recuar o nome sem recuar a seta faz um
##    passar por cima do outro (test_the_arrow_and_the_note_name_do_not_overlap).
## 2. INVASÃO DA FATIA VIZINHA. A fatia é uma CUNHA de 45°: a meia-largura
##    disponível é 0,414*raio e ENCOLHE conforme o nome se aproxima do centro.
##    Recuar o nome sem encolher a tinta joga os cantos pra dentro do vizinho
##    (test_labels_do_not_bleed_into_the_neighbouring_slice). Foi o que aconteceu
##    na primeira tentativa desta mudança.
##
## O teto do conflito 2 é o motivo de o recuo ter vindo junto com fonte e
## contorno menores: era a TINTA que precisava caber, não a caixa.
##
## 3. THUMB POR CIMA DA SETA. O anel começa na borda do thumb, não no centro --
##    foi o conflito que só a captura de tela revelou, porque nenhuma medição
##    olhava o thumb. A conta usa a TINTA da seta (ICON_SIDE *
##    ActionIcon.ICON_FRAC = 0,7), não a caixa: pela caixa acusa colisão onde
##    não há.
##
## O anel útil final tem 3 inquilinos em fila: thumb (36,4), seta (36,3 de tinta)
## e nome (44 de tinta), num raio de 140. Sobram ~23px pra dividir em folgas.
const ICON_RADIUS_FRAC := 0.42      # fora do thumb, com folga dos dois lados
const ICON_SIDE := RADIUS * 0.37    # inalterado de propósito: seta grossa é pedido explícito
const LABEL_RADIUS_FRAC := 0.75     # era 0.80, que pintava a tinta 18px pra dentro do aro
const LABEL_SIZE_FRAC := Vector2(0.42, 0.30)
const LABEL_FONT_FRAC := 0.19       # 26px com RADIUS=140 (era 31px)
const LABEL_COLOR := Color.WHITE
## O nome cai sobre fatia colorida translúcida e, mais além, sobre o cenário:
## nenhuma cor chapada contrasta com tudo isso. O contorno escuro resolve sem
## depender de qual esquema de cor está ativo.
const LABEL_OUTLINE_COLOR := Color(0.08, 0.07, 0.06, 0.95)
## 4 e não 6: o contorno engorda a tinta em 2x o seu valor em CADA eixo, então
## ele sozinho respondia por 12px da largura -- justamente o que impedia o nome
## de recuar sem invadir a fatia vizinha. A régua de contraste exige apenas
## MIN_OUTLINE_PX=2 pra tratar o halo como fundo, então 4 continua sendo halo de
## verdade e o rótulo segue legível sobre qualquer cor de fatia.
const LABEL_OUTLINE_SIZE := 4

## Disco de fundo OPACO. Era alfa 0,30, e as setas eram brancas fixas com a
## justificativa de que aqui havia "fundo escuro garantido". Não havia: com o
## disco translúcido, o que fica atrás da seta é o CENÁRIO, e o Banheiro tem chão
## #E8E4D8. Medido, seta branca sobre a fatia inativa por cima daquele chão:
## 2,19:1, abaixo dos 3:1 de elemento gráfico -- e 1,99:1 de disco contra chão,
## ou seja, nem a borda do controle se distinguia do piso.
##
## Opaco, a premissa vira verdadeira e o contraste da seta deixa de depender de
## em que cômodo a fase se passa. Foi a mesma lição que o piano e as placas já
## tinham aprendido, cada um por conta própria: tinta decidida contra um fundo
## SUPOSTO em vez do fundo pintado.
const BACKDROP_DISC := Color(0.12, 0.10, 0.09)
## Alfa da fatia em repouso e sob o dedo. Estavam escritos como números soltos em
## dois lugares; a tinta da seta é recalculada a partir deles, então precisam ter
## nome.
const SLICE_ALPHA_IDLE := 0.35
const SLICE_ALPHA_ACTIVE := 0.85
## No disco noturno (Ato III) a fatia é opaca, e a que está sob o dedo clareia isto rumo ao
## papel: 3:1 contra as vizinhas.
const NIGHT_ACTIVE_LIFT := 0.4
const SPOKE_COLOR := Color(0.12, 0.10, 0.09, 0.60)
const NIGHT_SPOKE_ALPHA := 0.5
## O aro da vez vai da borda das fatias (RADIUS) para fora, por cima do aro do disco.
const TURN_RING_PX := 18.0
const TURN_SEGMENTS := 128
## O ícone no miolo (o pegador), que diz o momento sem depender de cor.
const HUB_ICON_SIDE := 40.0

var _dragging := false
var _thumb_offset := Vector2.ZERO
var _slice_polygons: Array[Polygon2D] = []
var _slice_note_keys: Array[String] = []  # paralelo a _slice_polygons (8 entradas)
var _slice_icons: Array[Control] = []     # paralelo a _slice_note_keys (8 entradas)
var _slice_labels: Array[Label] = []      # paralelo a _slice_note_keys (8 entradas)
var _spokes: Array[Line2D] = []
var _active_slice_index: int = -1         # 0..7 (índice da fatia em _slice_polygons), ou -1
var _flash_tween: Tween
var _backdrop_disc: Polygon2D
var _backdrop_ring: Line2D
var _backdrop_bezel: Line2D
var _drag_line: Line2D
var _level_cues_allowed: bool = true
var _level_names_allowed: bool = true
var _turn: int = Conductor.Phase.IDLE
var _night := false
var _turn_band: Line2D
var _turn_inner: Line2D
var _turn_outer: Line2D
var _hub_border: Line2D
var _hub_icon: Control
var _hub_speaker: Control
var _hub_ink := HudPalette.INK

@onready var _slices_root: Node2D = $Slices
@onready var _thumb: Polygon2D = $Thumb

func _ready() -> void:
	# Uma fonte só para desenho e toque. Antes o tamanho vinha do .tscn (200x200)
	# e o centro do desenho de uma posição fixa gravada lá (100,100): coincidiam
	# só porque os números casavam com RADIUS=80. O alcance a cobrir é
	# RADIUS+THUMB_RADIUS, não RADIUS+BACKDROP_OVERHANG -- o thumb é clampado no
	# raio e ainda desenha o próprio raio além disso.
	custom_minimum_size = Vector2.ONE * 2.0 * (RADIUS + THUMB_RADIUS)
	size = custom_minimum_size
	# Como filho do CanvasLayer o tamanho real vem dos offsets da cena e só chega
	# depois daqui; sem reagir ao resize, o desenho ficaria fora do alvo de toque.
	resized.connect(_recenter)
	_recenter()
	_build_backdrop()
	_build_slices()
	_build_thumb()
	_apply_turn()
	_refresh_slice_alphas()
	# Repinta na troca de esquema de cor, sem precisar reiniciar a fase.
	ColorSchemeSettings.scheme_changed.connect(_on_scheme_changed)
	# Quem manda nas pistas DO CONTROLE é o interruptor, não o nível de pista:
	# aquele governa o que o HUD conta sobre a nota tocada (a dificuldade), este
	# aqui é material didático sobre onde cada nota mora.
	ColorSchemeSettings.control_cues_changed.connect(_on_control_cues_changed)
	_apply_cue()

## Centro do desenho colado no centro da caixa de toque, em qualquer tamanho.
func _recenter() -> void:
	var center := size / 2.0
	_slices_root.position = center
	_thumb.position = center + _thumb_offset

## Disco + anel circulares atrás das fatias (substitui o antigo NinePatchRect).
## Adicionados primeiro em _slices_root, logo desenhados atrás das fatias.
func _build_backdrop() -> void:
	var r := RADIUS + BACKDROP_OVERHANG
	var pts: Array[Vector2] = []
	var bezel_pts: Array[Vector2] = []
	for v in range(BACKDROP_SEGMENTS):
		var a := TAU * float(v) / float(BACKDROP_SEGMENTS)
		var dir := Vector2(cos(a), sin(a))
		pts.append(dir * r)
		bezel_pts.append(dir * (r + 2.0))
	_backdrop_disc = Polygon2D.new()
	_backdrop_disc.polygon = PackedVector2Array(pts)
	_backdrop_disc.color = BACKDROP_DISC
	_slices_root.add_child(_backdrop_disc)
	var ring_pts: Array[Vector2] = pts.duplicate()
	ring_pts.append(pts[0])
	_backdrop_ring = Line2D.new()
	_backdrop_ring.points = PackedVector2Array(ring_pts)
	_backdrop_ring.width = 2.5
	_backdrop_ring.default_color = Color(0.28, 0.22, 0.16, 0.85)
	_slices_root.add_child(_backdrop_ring)
	bezel_pts.append(bezel_pts[0])
	_backdrop_bezel = Line2D.new()
	_backdrop_bezel.points = PackedVector2Array(bezel_pts)
	_backdrop_bezel.width = 1.5
	_backdrop_bezel.default_color = Color(0.76, 0.60, 0.36, 0.45)
	_slices_root.add_child(_backdrop_bezel)

func _build_slices() -> void:
	_slice_polygons.clear()
	_slice_note_keys.clear()
	# 8 notas de movimento em ordem de inserção do dicionário ocupam
	# 0°, 45°, 90°, ..., 315° (N, NE, E, SE, S, SW, W, NW).
	var idx := 0
	for k in NoteMapping.NOTES.keys():
		var key: String = k
		if NoteMapping.is_action_note(key):
			continue
		var slice := Polygon2D.new()
		slice.polygon = _build_slice_polygon(idx)
		slice.color = slice_display_color(key)
		_slices_root.add_child(slice)
		_slice_polygons.append(slice)
		_slice_note_keys.append(key)
		idx += 1
	_build_slice_dividers()
	_build_turn_ring()
	_build_slice_icons()
	# Depois dos ícones de propósito: em Node2D a ordem de filho é a ordem de
	# desenho, e o nome precisa ficar por cima da seta se um dia encostarem.
	_build_slice_labels()

## Divisórias radiais 2D entre as 8 fatias, anel de zona morta e linha vetorial de arrasto.
func _build_slice_dividers() -> void:
	for i in range(SLICE_COUNT):
		var edge_deg := i * SLICE_ANGLE_DEG - SLICE_ANGLE_DEG * 0.5
		var rad := deg_to_rad(edge_deg)
		var dir := Vector2(sin(rad), -cos(rad))
		var spoke := Line2D.new()
		spoke.points = PackedVector2Array([dir * DEAD_ZONE, dir * RADIUS])
		spoke.width = 1.5
		spoke.default_color = SPOKE_COLOR
		_slices_root.add_child(spoke)
		_spokes.append(spoke)
	var dz_pts: Array[Vector2] = []
	var outer_pts: Array[Vector2] = []
	for v in range(BACKDROP_SEGMENTS + 1):
		var a := TAU * float(v) / float(BACKDROP_SEGMENTS)
		var dir := Vector2(cos(a), sin(a))
		dz_pts.append(dir * DEAD_ZONE)
		outer_pts.append(dir * RADIUS)
	var dz_ring := Line2D.new()
	dz_ring.points = PackedVector2Array(dz_pts)
	dz_ring.width = 1.5
	dz_ring.default_color = Color(0.85, 0.76, 0.60, 0.40)
	_slices_root.add_child(dz_ring)
	var slice_rim := Line2D.new()
	slice_rim.points = PackedVector2Array(outer_pts)
	slice_rim.width = 2.0
	slice_rim.default_color = Color(0.85, 0.76, 0.60, 0.45)
	_slices_root.add_child(slice_rim)
	_drag_line = Line2D.new()
	_drag_line.points = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	_drag_line.width = 3.0
	_drag_line.default_color = Color(1.0, 0.92, 0.68, 0.80)
	_drag_line.visible = false
	_slices_root.add_child(_drag_line)

## Pontos de um círculo centrado na origem.
func _circle_points(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for v in range(TURN_SEGMENTS):
		points.append(Vector2.from_angle(TAU * v / TURN_SEGMENTS) * radius)
	return points

## Traço circular fechado.
func _circle(radius: float, width: float) -> Line2D:
	var line := Line2D.new()
	line.points = _circle_points(radius)
	line.closed = true
	line.width = width
	line.antialiased = true
	return line

## O corpo do aro e os dois traços de borda; _apply_turn() decide as cores.
func _build_turn_ring() -> void:
	_turn_band = _circle(RADIUS + TURN_RING_PX * 0.5, TURN_RING_PX)
	_turn_inner = _circle(RADIUS + 1.5, 3.0)
	_turn_outer = _circle(RADIUS + TURN_RING_PX - 1.5, 3.0)
	for line in [_turn_band, _turn_inner, _turn_outer]:
		_slices_root.add_child(line)

## `phase` é Conductor.Phase: de quem é a vez agora.
func set_turn(phase: int) -> void:
	_turn = phase
	_apply_turn()

## Atos II e III: o miolo escurece junto com o resto do HUD; no III, o disco também.
func set_night(night: bool) -> void:
	_night = night
	_apply_turn()
	_apply_cue()

## Noite sem as cores da cena (Ato III): o disco inteiro é o papel noturno.
func _is_night_disc() -> bool:
	return _night and not _level_cues_allowed

func _apply_turn() -> void:
	var calling := _turn == Conductor.Phase.CALL
	var listening := _turn == Conductor.Phase.PREVIEW or _turn == Conductor.Phase.REPLAY
	# Na vez do jogador, âmbar entre filetes de tinta; na escuta e nos passos, tinta com
	# um fio de papel; fora da partida, só a borda do disco.
	_turn_band.visible = calling or listening
	_turn_band.default_color = HudPalette.AMBER if calling else HudPalette.INK
	# Sob os filetes: com as bordas rentes, a suavização do âmbar vazaria do aro.
	_turn_band.width = TURN_RING_PX - 2.0 if calling else TURN_RING_PX
	_turn_inner.visible = calling
	_turn_inner.default_color = HudPalette.INK
	_turn_outer.visible = calling or listening
	_turn_outer.default_color = HudPalette.INK if calling else HudPalette.PAPER
	_turn_outer.width = 3.0 if calling else 2.0

	# Miolo: alto-falante no OUÇA, mão no SUA VEZ (e sem partida), correr nos passos.
	var speaker := _turn == Conductor.Phase.PREVIEW
	_hub_ink = HudPalette.PAPER if _night else HudPalette.INK
	_thumb.color = HudPalette.NIGHT if _night else HudPalette.PAPER
	_hub_border.default_color = _hub_ink
	_hub_speaker.visible = speaker
	_hub_speaker.queue_redraw()
	_hub_icon.visible = not speaker
	_hub_icon.set_icon_name("directions_run" if _turn == Conductor.Phase.REPLAY else "back_hand")
	_hub_icon.set_tint(_hub_ink)

## Centro do conteúdo da fatia i, num raio dado em fração do raio do joystick.
## 0° aponta pro Norte da tela (-y), igual a _build_slice_polygon.
func _slice_anchor(slice_index: int, radius_frac: float) -> Vector2:
	var rad := deg_to_rad(slice_index * SLICE_ANGLE_DEG)
	return Vector2(sin(rad), -cos(rad)) * (RADIUS * radius_frac)

## Uma seta por fatia, no anel interno, apontando na direção que a nota daquela
## fatia representa.
func _build_slice_icons() -> void:
	var IconScript := load("res://scripts/ActionIcon.gd")
	_slice_icons.clear()
	for i in range(_slice_note_keys.size()):
		var icon: Control = IconScript.new()
		icon.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
		icon.size = Vector2(ICON_SIDE, ICON_SIDE)
		icon.position = _slice_anchor(i, ICON_RADIUS_FRAC) - icon.size * 0.5
		_slices_root.add_child(icon)
		icon.set_note(_slice_note_keys[i])
		_slice_icons.append(icon)

## Um rótulo por fatia, no anel externo. O texto em si é preenchido por
## _apply_cue(): é pista da nota, então segue o interruptor de pistas e a cena.
## A seta não segue -- ela é afordância e só repete o que a posição da fatia já
## dizia.
func _build_slice_labels() -> void:
	_slice_labels.clear()
	var box := LABEL_SIZE_FRAC * RADIUS
	for i in range(_slice_note_keys.size()):
		var lbl := Label.new()
		lbl.theme_type_variation = &"TextoPartida"
		# O padrão de Label já é IGNORE, mas explícito aqui porque um rótulo que
		# capture o ponteiro engole o arrasto do joystick inteiro.
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = box
		lbl.add_theme_font_size_override("font_size", int(RADIUS * LABEL_FONT_FRAC))
		lbl.add_theme_color_override("font_color", LABEL_COLOR)
		lbl.add_theme_color_override("font_outline_color", LABEL_OUTLINE_COLOR)
		lbl.add_theme_constant_override("outline_size", LABEL_OUTLINE_SIZE)
		_slices_root.add_child(lbl)
		_slice_labels.append(lbl)
		_place_label(i)

## Planta o rótulo da fatia centrado na âncora, medindo o tamanho REAL em vez de
## confiar na caixa declarada em LABEL_SIZE_FRAC.
##
## O Label é clampado no mínimo combinado (linha de fonte + contorno): com
## RADIUS=120 a caixa pedida é 60x36 e ele mede 60x37, então centrar por
## `box * 0.5` deixava meio pixel de desvio. Meio pixel é cosmético; o que não é
## cosmético é que o desvio cresce em (size - box)/2 a cada aumento de RADIUS, de
## LABEL_FONT_FRAC ou da fonte do sistema por acessibilidade -- ou seja, a
## invariância de escala que motivou escrever a geometria toda em frações do raio
## não valia justamente para o rótulo.
##
## Chamado também depois de trocar o texto: o texto entra no mínimo do Label, e
## um nome mais largo que a caixa a empurraria para fora do centro de novo.
func _place_label(slice_index: int) -> void:
	var lbl := _slice_labels[slice_index]
	lbl.size = LABEL_SIZE_FRAC * RADIUS  # o setter já sobe pro mínimo combinado
	lbl.position = _slice_anchor(slice_index, LABEL_RADIUS_FRAC) - lbl.size * 0.5

func set_level_cues_allowed(allowed: bool) -> void:
	if _level_cues_allowed == allowed:
		return
	_level_cues_allowed = allowed
	_apply_cue()

## A cena pode tirar só os nomes (Ato II); a cor continua.
func set_level_names_allowed(allowed: bool) -> void:
	if _level_names_allowed == allowed:
		return
	_level_names_allowed = allowed
	_apply_cue()

func _effective_show_cues() -> bool:
	return ColorSchemeSettings.shows_control_cues() and _level_cues_allowed

## Nunca há nome sem pista: o interruptor desligado continua tirando tudo.
func _effective_show_names() -> bool:
	return _effective_show_cues() and _level_names_allowed

## O que as fatias mostram agora: o eco repete isto.
func shows_colors() -> bool:
	return _effective_show_cues()

func shows_names() -> bool:
	return _effective_show_names()

func slice_display_color(note_key: String) -> Color:
	if _effective_show_cues():
		return NoteMapping.color_for(note_key)
	return HudPalette.NIGHT if _is_night_disc() else NEUTRAL_SLICE

## O que a fatia `i` pinta, em repouso ou sob o dedo.
func _slice_fill(i: int, active: bool) -> Color:
	var color := slice_display_color(_slice_note_keys[i])
	if _is_night_disc():
		return color.lerp(HudPalette.PAPER, NIGHT_ACTIVE_LIFT) if active else color
	color.a = SLICE_ALPHA_ACTIVE if active else SLICE_ALPHA_IDLE
	return color

func _on_scheme_changed(_id: String) -> void:
	_apply_cue()

func _on_control_cues_changed(_enabled: bool) -> void:
	_apply_cue()

## Aplica o interruptor de pistas na fatia inteira: cor no polígono, nome no
## rótulo. Para o jogador os dois são uma chave só, de propósito (seis chaves numa
## tela para quem tem baixa visão custam mais do que a granularidade entrega); só
## a cena da campanha separa os dois.
func _apply_cue() -> void:
	var show_names := _effective_show_names()
	for i in range(_slice_polygons.size()):
		_slice_labels[i].text = NoteMapping.label_for(_slice_note_keys[i]) if show_names else ""
		# Depois do texto: ele entra no mínimo do Label e pode mudar o tamanho.
		_place_label(i)
	for spoke in _spokes:
		spoke.default_color = Color(HudPalette.SOFT_PAPER, NIGHT_SPOKE_ALPHA) \
				if _is_night_disc() else SPOKE_COLOR
	_refresh_slice_alphas()

func _build_slice_polygon(slice_index: int) -> PackedVector2Array:
	var points: Array[Vector2] = [Vector2.ZERO]
	# ângulo 0° aponta pra Norte (-y); fatia começa metade do passo antes
	# (centro alinhado com a direção da nota).
	var start_deg := slice_index * SLICE_ANGLE_DEG - SLICE_ANGLE_DEG * 0.5
	for v in range(SLICE_VERTICES + 1):
		var t := float(v) / SLICE_VERTICES
		var deg := start_deg + t * SLICE_ANGLE_DEG
		var rad := deg_to_rad(deg)
		# 0°=Norte (sentido horário): x = sin(rad), y = -cos(rad)
		var x := sin(rad) * RADIUS
		var y := -cos(rad) * RADIUS
		points.append(Vector2(x, y))
	return PackedVector2Array(points)

## O pegador é o miolo da roda: disco com borda de 3 e o ícone do momento.
func _build_thumb() -> void:
	_thumb.polygon = _circle_points(THUMB_RADIUS - 1.0)
	_hub_border = _circle(THUMB_RADIUS - 1.5, 3.0)
	_thumb.add_child(_hub_border)

	_hub_icon = load("res://scripts/ActionIcon.gd").new()
	_hub_icon.frac = 1.0
	_hub_speaker = Control.new()
	# Um Control que parasse o toque aqui engoliria o arrasto da roda.
	_hub_speaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hub_speaker.draw.connect(func():
		SpeakerGlyph.draw(_hub_speaker, Rect2(Vector2.ZERO, _hub_speaker.size), _hub_ink))
	for piece: Control in [_hub_icon, _hub_speaker]:
		_thumb.add_child(piece)
		piece.size = Vector2.ONE * HUB_ICON_SIDE
		piece.position = -piece.size * 0.5

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			_dragging = true
			_update_thumb(_local_pointer(event))
			accept_event()
		else:
			# Cancelado é o sistema tomando o dedo (gesto de voltar), não uma escolha.
			if _dragging and not event.is_canceled():
				_emit_for_offset(_thumb_offset)
			_dragging = false
			_reset_thumb()
			accept_event()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _dragging:
			_update_thumb(_local_pointer(event))
			accept_event()

func _local_pointer(event: InputEvent) -> Vector2:
	return event.position - size / 2.0

func _update_thumb(offset: Vector2) -> void:
	_thumb_offset = offset.limit_length(RADIUS)
	var center := size / 2.0
	_thumb.position = center + _thumb_offset
	if _drag_line != null:
		_drag_line.visible = _thumb_offset.length() >= DEAD_ZONE
		_drag_line.points = PackedVector2Array([Vector2.ZERO, _thumb_offset])
	var prev_slice := _active_slice_index
	_active_slice_index = slice_index_for_offset(_thumb_offset)
	if prev_slice != _active_slice_index and _active_slice_index >= 0:
		if OS.has_feature("mobile"):
			Vibracao.vibrar(15)
	_refresh_slice_alphas()
	if prev_slice != _active_slice_index:
		slice_hovered.emit(_slice_note_keys[_active_slice_index] if _active_slice_index >= 0 else "")

func _reset_thumb() -> void:
	_thumb_offset = Vector2.ZERO
	var center := size / 2.0
	_thumb.position = center
	if _drag_line != null:
		_drag_line.visible = false
	var had_slice := _active_slice_index >= 0
	_active_slice_index = -1
	_refresh_slice_alphas()
	if had_slice:
		slice_hovered.emit("")

## Escondida no meio de um arrasto (troca de modo), a roda larga o dedo.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and not is_visible_in_tree():
		_dragging = false
		_reset_thumb()

## Cor e alfa de cada fatia e, atrás delas, a tinta de cada seta.
func _refresh_slice_alphas() -> void:
	for i in range(_slice_polygons.size()):
		_slice_polygons[i].color = _slice_fill(i, i == _active_slice_index)
	_retint_slice_icons()

## Cor REALMENTE pintada atrás da seta da fatia `i`: a fatia translúcida composta
## sobre o disco opaco.
func _slice_backdrop(i: int) -> Color:
	var slice := _slice_polygons[i].color
	return Color(
		slice.r * slice.a + BACKDROP_DISC.r * (1.0 - slice.a),
		slice.g * slice.a + BACKDROP_DISC.g * (1.0 - slice.a),
		slice.b * slice.a + BACKDROP_DISC.b * (1.0 - slice.a))

## A seta segue a mesma regra do glifo da tecla e da placa. Precisa rodar a cada
## mudança de ALFA, não só de cor: a fatia sob o dedo pula de 0,35 pra 0,85, e aí
## o que está atrás da seta deixa de ser o disco escuro e passa a ser quase a cor
## da nota. Nas notas claras (o Mi do Pedagógico é #FFF200) uma seta branca fixa
## cairia pra 1,6:1 justamente na fatia que o jogador escolheu.
func _retint_slice_icons() -> void:
	for i in range(_slice_icons.size()):
		var tint: Color = ColorDistance.icon_tint_for(_slice_backdrop(i))
		# No disco noturno as setas em repouso são de papel suave; sob o dedo vale a régua.
		if _is_night_disc() and i != _active_slice_index:
			tint = HudPalette.SOFT_PAPER
		_slice_icons[i].set_tint(tint)

## A régua de contraste dos testes pergunta aqui o que este controle pinta atrás
## de cada filho: as fatias são IRMÃS das setas e dos nomes num Node2D, então
## nenhuma caminhada por ancestrais acha esse fundo sozinha.
func contrast_backdrop_for(child: Node) -> Variant:
	# Guarda de tipo antes do find(): Array.find() em array TIPADO dispara erro
	# quando recebe um objeto de outra classe, e a régua pergunta por todo filho
	# (o thumb é um Polygon2D).
	if not (child is Control):
		return null
	var i: int = _slice_labels.find(child) if child is Label else _slice_icons.find(child)
	return _slice_backdrop(i) if i >= 0 else null

func _emit_for_offset(offset: Vector2) -> void:
	var note := vector_to_note(offset)
	if note != "":
		_flash_active_slice()
		note_triggered.emit(note)

func _flash_active_slice() -> void:
	if _active_slice_index < 0 or _active_slice_index >= _slice_polygons.size():
		return
	if _flash_tween:
		_flash_tween.kill()
	var slice := _slice_polygons[_active_slice_index]
	var bright := _slice_fill(_active_slice_index, true)
	bright.a = 1.0
	var dim := _slice_fill(_active_slice_index, false)
	_flash_tween = create_tween()
	_flash_tween.tween_property(slice, "color", bright, 0.06)
	_flash_tween.tween_property(slice, "color", dim, 0.16)
	# O tween escreve slice.color direto, por fora de _refresh_slice_alphas():
	# sem isto a seta terminava o flash com a tinta calculada pra fatia ACESA.
	_flash_tween.tween_callback(_refresh_slice_alphas)

## Converte um vetor 2D (relativo ao centro) em uma chave de nota.
## Só retorna notas de movimento (snap em layout direcional 8x45°).
func vector_to_note(v: Vector2) -> String:
	if v.length() < DEAD_ZONE:
		return ""
	var angle_rad := atan2(v.x, -v.y)
	var angle_deg := rad_to_deg(angle_rad)
	return NoteMapping.snap_angle_to_note(angle_deg, true)

## Índice da fatia (0..7) correspondente ao ângulo em graus. 0°=N, 45°=NE, etc.
## Consistente com vector_to_note: usa o mesmo snap para resolver empates exatos.
func slice_index_for_angle(angle_deg: float) -> int:
	var note := NoteMapping.snap_angle_to_note(angle_deg, true)
	return _slice_note_keys.find(note)

func slice_index_for_offset(offset: Vector2) -> int:
	if offset.length() < DEAD_ZONE:
		return -1
	return slice_index_for_angle(rad_to_deg(atan2(offset.x, -offset.y)))
