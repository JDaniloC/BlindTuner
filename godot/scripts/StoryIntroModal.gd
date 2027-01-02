extends Control
## O Bilhete: o cartão que sobe antes de uma cena da campanha, com a memória, a peça, a
## frase e o farol a seguir. Um toque em qualquer lugar, ou o botão, começa a ouvir.
## Se a cena tem falas "antes" (Roteiro.gd), elas vêm depois do bilhete e só então
## `started` é emitido. O Voltar é da partida: leva à tela de onde a cena foi aberta.

signal started
signal pause_requested ## pausa pedida durante as falas

const DIALOGUE_SCENE := preload("res://scenes/DialogueModal.tscn")

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const TextoPeca := preload("res://scripts/TextoPeca.gd")
## Folga, em unidades da tela de 720, para o dedo tremer num toque sem virar arrasto.
const TAP_SLOP := 24
## O toque que abriu o bilhete, ou a segunda batida dele, não começa a cena.
const TAP_GUARD_MS: int = preload("res://scripts/DialogueModal.gd").TAP_GUARD_MS
## O nome de cada nível de pistas, do 0 ao 3.
const NOMES_DA_PISTA := ["Tudo à vista", "Sem nomes", "Só cor", "Só som"]
const FADE_SEC := 0.22

var _folha: FolhaInferior
var _scroll: ScrollContainer
var _shown_at_ms: int = 0
var _pressed_at := Vector2.INF  ## onde o dedo encostou; INF quando o toque não vale
var _pressed_scroll: int = 0
var _list_stopped_at := -1  ## quadro de física em que a rolagem parou
var _chapter_tag_lbl: Label
var _title_lbl: Label
var _song_lbl: Label
var _composer_lbl: Label
var _story_lbl: Label
var _beacon_lbl: Label
var _config_lbl: Label
var _start_btn: BotaoLinha
var _is_closing: bool = false
var _level_data: Resource = null
## Falas abertas depois do bilhete; null enquanto o bilhete está na tela.
var dialogue: Control = null
## Com a Pausa (ou os Ajustes dela) por cima, o teclado e o controle não são do bilhete: sem
## isto a seta traria o foco de volta para o botão atrás do véu, e o Enter começaria a cena.
var paused := false:
	set(value):
		paused = value
		if _folha != null:
			_folha.set_process_input(not value)

func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_folha = FolhaInferior.new(0.80, 12)
	# O toque em qualquer lugar, véu inclusive, sobe até o bilhete: só o botão segura o seu.
	for control: Control in [_folha.veu, _folha.painel, _folha.rolagem]:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll = _folha.rolagem
	_scroll.scroll_deadzone = TAP_SLOP
	_scroll.scroll_ended.connect(func(): _list_stopped_at = Engine.get_physics_frames())

	_chapter_tag_lbl = _linha(&"Sobrelinha")
	_title_lbl = _linha(&"Titulo")
	_song_lbl = _linha(&"Label")
	_composer_lbl = _linha(&"Legenda")
	_montar_fio()
	_story_lbl = _linha(&"Fala")
	_montar_farol()
	_config_lbl = _linha(&"LegendaForte")

	_start_btn = BotaoLinha.new("Começar a ouvir", 120.0, &"BotaoPrincipal")
	_start_btn.icone = &"play"
	_start_btn.centralizado = true
	_start_btn.pressed.connect(_on_start_pressed)
	_folha.rodape.add_child(_start_btn)
	add_child(_folha)
	_start_btn.grab_focus()

	_shown_at_ms = Time.get_ticks_msec()
	if _level_data != null:
		_apply_data(_level_data)

## Uma linha do cartão, que quebra em vez de cortar.
func _linha(variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_folha.corpo.add_child(label)
	return label

func _montar_fio() -> void:
	var box := MarginContainer.new()
	box.add_theme_constant_override("margin_top", 4)
	box.add_theme_constant_override("margin_bottom", 4)
	_folha.corpo.add_child(box)
	var line := Panel.new()
	line.theme_type_variation = &"Fio"
	line.custom_minimum_size = Vector2(0, 3)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(line)

## A caixa do farol: o alto-falante e a dica do que seguir.
func _montar_farol() -> void:
	var box := PanelContainer.new()
	box.theme_type_variation = &"CaixaFarol"
	# Painéis param o toque por padrão: com PASS o arrasto sobre eles chega à rolagem.
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_folha.corpo.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var speaker := UiIcon.new(&"falante", 40.0)
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(speaker)
	_beacon_lbl = Label.new()
	_beacon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beacon_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_beacon_lbl)

## Preenche os campos do modal com as informações do LevelData fornecido.
func setup(level_data: Resource) -> void:
	_level_data = level_data
	if is_inside_tree() and _title_lbl != null:
		_apply_data(_level_data)

func _apply_data(data: Resource) -> void:
	var ch: int = int(data.get("chapter"))
	var number: String = data.number_label()
	var title := str(data.get("title"))
	var story := str(data.get("story_intro"))
	var song := str(data.get("song_title"))
	var composer := str(data.get("composer"))
	var hint := str(data.get("beacon_hint"))
	if hint.is_empty():
		hint = "Siga o som guia no espaço para alcançar o objetivo."
	var cue := clampi(int(data.get("default_cue_level")), 0, NOMES_DA_PISTA.size() - 1)
	var cue_name: String = NOMES_DA_PISTA[cue]

	# A história e os cadernos dizem só a memória; a primeira versão, também o capítulo.
	_chapter_tag_lbl.text = "MEMÓRIA %s" % number if ch >= 4 \
		else "CAPÍTULO %d · MEMÓRIA %s" % [ch, number]
	_title_lbl.text = title
	_song_lbl.text = TextoPeca.sem_quebra(song)
	_song_lbl.visible = not song.is_empty()
	_composer_lbl.text = composer
	_composer_lbl.visible = not song.is_empty() and not composer.is_empty()
	_story_lbl.text = "“%s”" % story
	# As partes do meio de uma música dos cadernos não têm texto de cena.
	_story_lbl.visible = not story.is_empty()
	_beacon_lbl.text = hint

	var clock := int(data.get("time_limit_sec"))
	_config_lbl.text = cue_name if clock <= 0 else \
		"%s · o relógio de %d:%02d corre só na sua vez" % [cue_name, clock / 60, clock % 60]

	var spoken := ["Memória %s: %s" % [number, title]]
	if not song.is_empty():
		spoken.append("Música: %s de %s" % [song, composer])
	if not story.is_empty():
		spoken.append(story)
	spoken.append_array([hint, cue_name, "Toque na tela para começar a ouvir"])
	AccessibleAnnouncer.announce("focus", " ".join(spoken.map(_frase)))

## Com um ponto no fim, para a voz separar uma informação da outra.
static func _frase(text: String) -> String:
	return text if text.right(1) in [".", "!", "?", "…"] else text + "."

func _unhandled_input(event: InputEvent) -> void:
	# Com as falas abertas o teclado é delas. Esc e o B não começam nada: voltam.
	if _is_closing or dialogue != null or paused:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		_on_start_pressed()
		get_viewport().set_input_as_handled()

## Vale ao levantar o dedo perto de onde encostou, sem o bilhete ter rolado: quem arrasta
## está lendo. O gesto de voltar também começa com um toque, que o sistema cancela
## (is_released() é falso nesse caso).
func _gui_input(event: InputEvent) -> void:
	if _is_closing or not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		# O toque que parou o embalo da rolagem também não conta.
		var counts := Time.get_ticks_msec() - _shown_at_ms >= TAP_GUARD_MS \
				and _list_stopped_at != Engine.get_physics_frames()
		_pressed_at = event.global_position if counts else Vector2.INF
		_pressed_scroll = _scroll.scroll_vertical
	elif event.is_released():
		var tapped: bool = event.global_position.distance_to(_pressed_at) <= TAP_SLOP \
				and _scroll.scroll_vertical == _pressed_scroll
		_pressed_at = Vector2.INF
		if tapped:
			_on_start_pressed()
			accept_event()

func _on_start_pressed() -> void:
	if _is_closing or dialogue != null:
		return
	var lines: Array = []
	if _level_data != null and _level_data.get("dialogue_before") != null:
		lines = _level_data.get("dialogue_before")
	if lines.is_empty():
		_begin()
		return
	# O bilhete sai da frente: atrás das falas fica a cena.
	_folha.visible = false
	dialogue = DIALOGUE_SCENE.instantiate()
	dialogue.setup(lines)
	dialogue.finished.connect(_begin)
	dialogue.pause_requested.connect(func(): pause_requested.emit())
	add_child(dialogue)

## Fecha a abertura: é aqui que a cena começa.
func _begin() -> void:
	if _is_closing:
		return
	_is_closing = true
	# Sumindo, o bilhete já não puxa o foco: o teclado é do que `started` abrir.
	_folha.set_process_input(false)
	started.emit()
	# Fica na frente mais um instante, à vista ou não, para segurar o toque repetido. As
	# falas são filhas do bilhete e pedem a guarda delas.
	var hold: float = dialogue.TAP_GUARD_MS / 1000.0 if dialogue != null else FADE_SEC
	var tw := create_tween()
	if CueSettings.vision_effects_enabled:
		tw.tween_property(self, "modulate:a", 0.0, FADE_SEC)
		hold -= FADE_SEC
	else:
		modulate.a = 0.0
	if hold > 0.0:
		tw.tween_interval(hold)
	tw.finished.connect(queue_free)
