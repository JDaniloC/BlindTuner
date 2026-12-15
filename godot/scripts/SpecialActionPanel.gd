extends Control
## Painel das 4 ações especiais (Gs4=interagir, A4=pegar, As4=correr, B4=pular): quatro
## botões redondos de 120, sem bandeja. Emite o mesmo sinal note_triggered do
## DirectionJoystick — Playground roteia.
##
## A stylebox do botão é o ARO, na cor da nota. Dentro dele, um miolo de 100 leva o ícone
## e, quando a cena permite nomes, a palavra da ação. O nome da nota vai num adesivo sobre
## o topo do aro e segue o interruptor de pistas. O alvo de toque é o quadrado de 120.

signal note_triggered(note_key: String)

const HudLayout := preload("res://scripts/HudLayout.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")
const ActionIconScript := preload("res://scripts/ActionIcon.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")
const TouchButton := preload("res://scripts/TouchButton.gd")

const ACTION_NOTES := ["Gs4", "A4", "As4", "B4"]
const ACTION_WORDS := {"interagir": "Usar", "pegar": "Pegar", "correr": "Correr", "pular": "Pular"}
const BUTTON_SIZE := Vector2(HudLayout.ACTION_SIDE, HudLayout.ACTION_SIDE)
## Aro com o interruptor de pistas desligado (#8C8C94). Espelha DirectionJoystick.NEUTRAL_SLICE.
const NEUTRAL_BUTTON := Color(0.55, 0.55, 0.58)
## Quanto o aro clareia com a ação armada, e a largura do anel âmbar em volta dele.
const ARMED_WHITEN := 0.55
const HALO_PX := 8
## Retângulos dentro do botão. A palavra fica na corda larga o bastante para "Correr".
const CORE_RECT := Rect2(10, 10, 100, 100)
const ICON_OVER_WORD := Rect2(45, 25, 30, 30)
const ICON_ALONE := Rect2(36, 36, 48, 48)
const WORD_RECT := Rect2(0, 50, 120, 36)
const STICKER_RECT := Rect2(22, -18, 76, 30)
## Quanto o botão afunda com o dedo em cima.
const PRESS_SINK := 4.0

## O botão redondo. O alvo de toque pega também o adesivo, que passa do topo do aro e é
## parte do botão que o jogador vê.
class ActionButton extends TouchButton:
	var sticker: Control

	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).has_point(point) \
				or (sticker != null and sticker.visible and STICKER_RECT.has_point(point))

	func _is_over(at: Vector2) -> bool:
		return _has_point(at)

var _buttons: Array[Button] = []
var _button_notes: Array[String] = []
# Paralelos a _buttons. A face (miolo e adesivo) é o que desce no toque.
var _faces: Array[Control] = []
var _halos: Array[Panel] = []
var _cores: Array[Panel] = []
var _icons: Array[Control] = []
var _labels: Array[Label] = []
var _stickers: Array[Panel] = []
var _sticker_labels: Array[Label] = []
# Paralelo a _buttons; true quando o flag correspondente está armado no Character.
# Atualizado por on_armed_state_changed (conectado pelo Playground).
var _armed: Array[bool] = [false, false, false, false]
var _active_tweens: Array = [null, null, null, null]
var _level_cues_allowed: bool = true
var _level_names_allowed: bool = true
var _night := false
var _core_rest: StyleBoxFlat
var _core_down: StyleBoxFlat
var _focus := FocusRing.new()

func _ready() -> void:
	# Os vãos entre os círculos não são de ninguém: o toque ali passa para o jogo.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus.radius = int(BUTTON_SIZE.x * 0.5)
	_focus.corner_detail = 16
	for i in range(ACTION_NOTES.size()):
		_build_button(ACTION_NOTES[i], HudLayout.ACTION_CORNERS[i])
	# Repinta na troca de esquema de cor, sem precisar reiniciar a fase.
	ColorSchemeSettings.scheme_changed.connect(_on_scheme_changed)
	# Quem manda nas pistas DO CONTROLE é o interruptor, não o nível de pista.
	ColorSchemeSettings.control_cues_changed.connect(_on_control_cues_changed)
	_apply_cue()

func _build_button(note_key: String, corner: Vector2) -> void:
	var index := _buttons.size()
	var btn := ActionButton.new()
	btn.position = corner
	btn.size = BUTTON_SIZE
	btn.pivot_offset = BUTTON_SIZE * 0.5
	btn.add_theme_stylebox_override("focus", _focus)
	btn.pressed.connect(_emit_note.bind(note_key))
	btn.draw.connect(_sync_press.bind(index))
	add_child(btn)

	var halo := _passive(Panel.new(), btn, Rect2(Vector2.ZERO, BUTTON_SIZE).grow(HALO_PX)) as Panel
	# Atrás do botão: o aro e o anel de foco continuam por cima.
	halo.show_behind_parent = true
	var ring := _flat(HudPalette.AMBER, HudPalette.AMBER, HALO_PX, int(BUTTON_SIZE.x * 0.5) + HALO_PX)
	ring.draw_center = false
	halo.add_theme_stylebox_override("panel", ring)
	halo.visible = false

	var face := _passive(Control.new(), btn, Rect2(Vector2.ZERO, BUTTON_SIZE)) as Control
	var core := _passive(Panel.new(), face, CORE_RECT) as Panel
	var icon := ActionIconScript.new()
	icon.frac = 1.0
	_passive(icon, core, Rect2())
	icon.set_action(NoteMapping.action_id_for(note_key))
	var word := _passive(_centered_label(), core,
		Rect2(WORD_RECT.position - CORE_RECT.position, WORD_RECT.size)) as Label

	var sticker := _passive(Panel.new(), face, STICKER_RECT) as Panel
	btn.sticker = sticker
	sticker.add_theme_stylebox_override("panel", _flat(HudPalette.PAPER, HudPalette.INK, 2, 15))
	var note_name := _passive(_centered_label(), sticker, Rect2()) as Label
	# Mais alto que o adesivo: cresce por igual para cima e para baixo.
	note_name.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	note_name.grow_vertical = Control.GROW_DIRECTION_BOTH
	note_name.add_theme_color_override("font_color", HudPalette.INK)

	_buttons.append(btn)
	_button_notes.append(note_key)
	_faces.append(face)
	_halos.append(halo)
	_cores.append(core)
	_icons.append(icon)
	_labels.append(word)
	_stickers.append(sticker)
	_sticker_labels.append(note_name)

## Põe um filho que só desenha: o toque é do botão.
func _passive(node: Control, parent: Control, rect: Rect2) -> Control:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size
	return node

func _centered_label() -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PilulaForte"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _flat(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.corner_detail = 16
	return box

## O aro. De dia tem sombra, menos armado (ela morderia o anel âmbar); apertado, desce sem
## mudar a área de toque.
func _ring_box(color: Color, armed: bool, pressed: bool) -> StyleBoxFlat:
	var box := _flat(color, HudPalette.PAPER if _night else HudPalette.INK, 3, int(BUTTON_SIZE.x * 0.5))
	if not armed and not _night and not pressed:
		box.shadow_color = Color(HudPalette.INK, 0.4)
		box.shadow_size = 1
		box.shadow_offset = Vector2(0, PRESS_SINK)
	if pressed:
		box.expand_margin_top = -PRESS_SINK
		box.expand_margin_bottom = PRESS_SINK
	return box

func _emit_note(note_key: String) -> void:
	note_triggered.emit(note_key)
	var idx := ACTION_NOTES.find(note_key)
	if idx == 0 or idx == 1:
		_pulse_action_button(idx, 2.5)
	elif idx == 2 or idx == 3:
		_pulse_action_button(idx, 0.55)

func _pulse_action_button(idx: int, duration: float) -> void:
	if idx < 0 or idx >= _buttons.size():
		return
	var btn := _buttons[idx]
	if _active_tweens[idx] != null and _active_tweens[idx].is_valid():
		_active_tweens[idx].kill()
	var tw := create_tween()
	_active_tweens[idx] = tw
	tw.tween_property(btn, "scale", Vector2(1.08, 1.08), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.05, duration - 0.45))
	tw.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_SINE)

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

## Atos II e III: escurece junto com o resto do HUD.
func set_night(night: bool) -> void:
	if _night == night:
		return
	_night = night
	_apply_cue()

func _effective_show_cues() -> bool:
	return ColorSchemeSettings.shows_control_cues() and _level_cues_allowed

## Nunca há nome de nota sem pista: o interruptor desligado continua tirando tudo.
func _effective_show_names() -> bool:
	return _effective_show_cues() and _level_names_allowed

func _on_scheme_changed(_id: String) -> void:
	_apply_cue()

func _on_control_cues_changed(_enabled: bool) -> void:
	_apply_cue()

func _apply_cue() -> void:
	# O nível de PISTA não mexe nas ações: ele governa o que o HUD conta sobre a nota
	# tocada. Já a CENA da campanha manda aqui (docs/story.md): do Ato II em diante sem
	# nome, no Ato III também sem cor. O interruptor tira a cor e o nome da nota, não a
	# palavra da ação, que é da cena.
	var show_cues := _effective_show_cues()
	var show_names := _effective_show_names()
	var show_words := _level_names_allowed
	var colorless_night := _night and not _level_cues_allowed  # Ato III
	var ink: Color = HudPalette.PAPER if _night else HudPalette.INK
	var core_border: Color = HudPalette.SOFT_PAPER if colorless_night else ink
	_core_rest = _flat(HudPalette.NIGHT if _night else HudPalette.PAPER, core_border, 2, 50)
	_core_down = _flat(HudPalette.NIGHT_PRESSED if _night else HudPalette.PAPER_PRESSED,
		core_border, 2, 50)
	for i in range(_buttons.size()):
		var note_key := _button_notes[i]
		# A cor vai na stylebox, não no modulate: modulate se PROPAGA pros filhos.
		var color: Color = NoteMapping.color_for(note_key) if show_cues else NEUTRAL_BUTTON
		if colorless_night:
			color = HudPalette.NIGHT_PRESSED
		if _armed[i]:
			color = armed_shade(color)
		var rest := _ring_box(color, _armed[i], false)
		var down := _ring_box(color, _armed[i], true)
		for state in ["normal", "hover", "disabled"]:
			_buttons[i].add_theme_stylebox_override(state, rest)
		_buttons[i].add_theme_stylebox_override("pressed", down)
		_buttons[i].add_theme_stylebox_override("hover_pressed", down)

		var icon_rect := ICON_OVER_WORD if show_words else ICON_ALONE
		_icons[i].position = icon_rect.position - CORE_RECT.position
		_icons[i].size = icon_rect.size
		_icons[i].set_tint(ink)
		_labels[i].text = ACTION_WORDS[NoteMapping.action_id_for(note_key)] if show_words else ""
		_labels[i].visible = show_words
		_labels[i].add_theme_color_override("font_color", ink)
		_halos[i].visible = _armed[i]
		_stickers[i].visible = show_names
		_sticker_labels[i].text = NoteMapping.label_for(note_key) if show_names else ""
		_sync_press(i)

## A face e o anel acompanham o aro: descem (e o miolo escurece) enquanto o dedo está em cima.
func _sync_press(i: int) -> void:
	var down := _buttons[i].get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]
	_faces[i].position.y = PRESS_SINK if down else 0.0
	_halos[i].position.y = _faces[i].position.y - HALO_PX
	var box := _core_down if down else _core_rest
	if box != null and (not _cores[i].has_theme_stylebox_override("panel")
			or _cores[i].get_theme_stylebox("panel") != box):
		_cores[i].add_theme_stylebox_override("panel", box)

## Cor do aro com a ação ARMADA: clareada com branco, sem sair do gamut.
static func armed_shade(base: Color) -> Color:
	return base.lerp(Color.WHITE, ARMED_WHITEN)

## Conectado pelo Playground ao sinal armed_state_changed do Character.
## Acende os botões de correr (índice 2) e pular (índice 3).
func on_armed_state_changed(running: bool, jumping: bool) -> void:
	_armed[2] = running
	_armed[3] = jumping
	_apply_cue()
