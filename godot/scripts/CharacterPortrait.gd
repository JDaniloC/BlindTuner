class_name CharacterPortrait
extends PanelContainer

## Retrato reativo do protagonista no HUD (estilo Doom status bar).
## Reage a ações, pistas auditivas, colisões e resolução de notas.

enum State {
	IDLE,
	LISTENING,
	BUMP,
	CONFUSED,
	HAPPY,
}

const TEXTURES: Dictionary = {
	State.IDLE: preload("res://assets/sprites/pipeline/character/portrait_idle_98x98.png"),
	State.LISTENING: preload("res://assets/sprites/pipeline/character/portrait_listening_98x98.png"),
	State.BUMP: preload("res://assets/sprites/pipeline/character/portrait_bump_98x98.png"),
	State.CONFUSED: preload("res://assets/sprites/pipeline/character/portrait_confused_98x98.png"),
	State.HAPPY: preload("res://assets/sprites/pipeline/character/portrait_happy_98x98.png"),
}

## A confiança no rosto em repouso (Confianca.gd): 5 sorrindo, 4 como sempre, 3 em dúvida e, de
## 2 para baixo, triste (o choro ainda não foi desenhado).
const HUMORES: Dictionary = {
	5: preload("res://assets/sprites/pipeline/character/portrait_happy_98x98.png"),
	4: preload("res://assets/sprites/pipeline/character/portrait_idle_98x98.png"),
	3: preload("res://assets/sprites/pipeline/character/portrait_confused_98x98.png"),
	2: preload("res://assets/sprites/pipeline/character/portrait_triste_98x98.png"),
	1: preload("res://assets/sprites/pipeline/character/portrait_triste_98x98.png"),
	0: preload("res://assets/sprites/pipeline/character/portrait_triste_98x98.png"),
}

const SHAKE_OFFSET := 3.0
const SHAKE_DURATION := 0.2
# No escuro o cartão vai quase todo para o papel noturno e a moldura clareia; um resto
# da cor do estado continua nos dois.
const NIGHT := Color("#241c16")
const PAPER := Color("#f5efe4")
const CIRCLE_MASK := preload("res://shaders/circle_mask.gdshader")
# Medalhão: o miolo de 90 mostra a arte sem reduzi-la, só com as bordas cortadas.
const MEDALLION_SIDE := 96
# O medalhão é um quadrado de cantos arredondados, com o raio dos retângulos do jogo.
const MEDALLION_RADIUS := 16
# A arte é de 98x98, com o rosto de frente e centrado: o miolo de 90 mostra quase tudo.
const MEDALLION_ART_SHIFT := Vector2.ZERO
const FRAME_BORDER := 3
# No medalhão a arte cobre quase todo o cartão: à noite é ela que escurece.
const NIGHT_ART_DIM := 0.4

## No alto da partida o retrato é um medalhão quadrado de cantos redondos; nos bilhetes segue o
## cartão de 136.
@export var medallion := false

var current_state: State = State.IDLE
var persistent_state: State = State.IDLE

var _reaction_timer_id: int = 0
var _shake_tween: Tween
var _acoustic_tween: Tween
var _border_tween: Tween
var _happy_priority_until_ms: int = 0
var _night := false
var _mask: ShaderMaterial
var _humor := -1  # sem medidor

@onready var _texture_rect: TextureRect = $Margin/TextureRect

func _ready() -> void:
	set_process(medallion)
	if medallion:
		_make_medallion()
	_apply_state(current_state)

## O tremor e o salto mexem na arte: o recorte precisa saber onde ela está.
func _process(_delta: float) -> void:
	_mask.set_shader_parameter("moved", _texture_rect.position)
	_mask.set_shader_parameter("zoom", _texture_rect.scale.x)

func _make_medallion() -> void:
	custom_minimum_size = Vector2.ONE * MEDALLION_SIDE
	for side in ["left", "top", "right", "bottom"]:
		$Margin.add_theme_constant_override("margin_" + side, 0)
	# Só se olha: nada aqui recebe toque.
	for node: Control in [self, $Margin, _texture_rect]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	# O recorte é o miolo de 90x90 do quadro, com o canto de dentro (raio do quadro menos o contorno).
	var half := Vector2.ONE * (MEDALLION_SIDE * 0.5 - FRAME_BORDER)
	_mask = ShaderMaterial.new()
	_mask.shader = CIRCLE_MASK
	_mask.set_shader_parameter("center", half)
	_mask.set_shader_parameter("half_size", half)
	_mask.set_shader_parameter("corner", float(MEDALLION_RADIUS - FRAME_BORDER))
	_mask.set_shader_parameter("shift", MEDALLION_ART_SHIFT)
	_texture_rect.material = _mask

## Atos II e III: o retrato escurece junto com o resto do HUD.
func set_night(night: bool) -> void:
	_night = night
	_update_frame_style(current_state)

## Define o estado de forma direta. Cancela reações temporárias ativas.
func set_state(state: State) -> void:
	_reaction_timer_id += 1
	persistent_state = state
	_apply_state(state)

## O rosto em repouso segue a confiança; -1 nas fases sem medidor.
func set_mood(confianca: int) -> void:
	_humor = confianca
	_apply_state(current_state)

## Dispara uma reação transitória que retorna ao estado persistente após duration segundos.
func trigger_reaction(state: State, duration: float = 0.8) -> void:
	var now := Time.get_ticks_msec()
	# Prioridade: não corta o sorriso de alívio imediatamente se um novo CALL chegar logo em seguida
	if now < _happy_priority_until_ms and state == State.LISTENING:
		return
	_apply_state(state)
	_reaction_timer_id += 1
	var current_id := _reaction_timer_id
	get_tree().create_timer(duration).timeout.connect(func():
		if _reaction_timer_id == current_id:
			_apply_state(persistent_state)
	)

## Define se o personagem está escutando ativamente a nota guia.
func set_listening(listening: bool) -> void:
	persistent_state = State.LISTENING if listening else State.IDLE
	_apply_state(persistent_state)

## Reação de colisão com a parede (Doom ouch face + micro tremor).
func on_wall_bump() -> void:
	trigger_reaction(State.BUMP, 0.9)
	_shudder()
	AccessibleAnnouncer.play_earcon("boundary")

## Reação de erro na nota ou dúvida.
func on_note_miss() -> void:
	trigger_reaction(State.CONFUSED, 1.0)
	AccessibleAnnouncer.play_earcon("error")

## Reação de acerto na nota.
func on_note_hit() -> void:
	_happy_priority_until_ms = Time.get_ticks_msec() + 450
	trigger_reaction(State.HAPPY, 0.8)
	_pop_happy()
	AccessibleAnnouncer.play_earcon("confirm")

## Reação de conclusão da sequência.
func on_victory() -> void:
	set_state(State.HAPPY)

## Reinicia para o estado neutro (IDLE).
func reset() -> void:
	set_state(State.IDLE)

## Reação acústica sutil sincronizada com o impacto da bengala no solo.
## Dispara uma microvibração tátil no retrato e pulso luminoso harmônico na moldura.
func on_cane_tap(pulse_color: Color = Color(0.92, 0.85, 0.65, 1.0)) -> void:
	if current_state == State.BUMP:
		return
	_vibrate_acoustic(pulse_color)

func _vibrate_acoustic(pulse_color: Color) -> void:
	if _texture_rect == null or not is_inside_tree():
		return
	_texture_rect.pivot_offset = _texture_rect.size * 0.5
	if _acoustic_tween:
		_acoustic_tween.kill()
	_acoustic_tween = create_tween()
	_acoustic_tween.tween_property(_texture_rect, "position:y", -1.5, 0.04).set_trans(Tween.TRANS_SINE)
	_acoustic_tween.parallel().tween_property(_texture_rect, "scale", Vector2(1.025, 1.025), 0.04)
	_acoustic_tween.tween_property(_texture_rect, "position:y", 0.0, 0.07).set_trans(Tween.TRANS_SINE)
	_acoustic_tween.parallel().tween_property(_texture_rect, "scale", Vector2.ONE, 0.07)

	var current_sb: StyleBoxFlat = get_theme_stylebox("panel") as StyleBoxFlat
	if current_sb != null:
		var target_border := _get_target_border_color(current_state)
		if _border_tween:
			_border_tween.kill()
		_border_tween = create_tween()
		current_sb.border_color = pulse_color
		_border_tween.tween_property(current_sb, "border_color", target_border, 0.2).set_trans(Tween.TRANS_SINE)

func _pop_happy() -> void:
	if _texture_rect == null or not is_inside_tree():
		return
	_texture_rect.pivot_offset = _texture_rect.size * 0.5
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_property(_texture_rect, "scale", Vector2(1.06, 1.06), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(_texture_rect, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)

func _shudder() -> void:
	if _texture_rect == null:
		return
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween()
	var orig_pos := Vector2.ZERO
	_shake_tween.tween_property(_texture_rect, "position", orig_pos + Vector2(-SHAKE_OFFSET, 1.0), SHAKE_DURATION * 0.25)
	_shake_tween.tween_property(_texture_rect, "position", orig_pos + Vector2(SHAKE_OFFSET, -1.0), SHAKE_DURATION * 0.25)
	_shake_tween.tween_property(_texture_rect, "position", orig_pos + Vector2(-SHAKE_OFFSET * 0.5, 0.0), SHAKE_DURATION * 0.25)
	_shake_tween.tween_property(_texture_rect, "position", orig_pos, SHAKE_DURATION * 0.25)

func _apply_state(state: State) -> void:
	current_state = state
	if _texture_rect and TEXTURES.has(state):
		_texture_rect.texture = HUMORES[_humor] \
			if state == State.IDLE and HUMORES.has(_humor) else TEXTURES[state]
	_update_frame_style(state)

func _update_frame_style(state: State) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(FRAME_BORDER)
	sb.set_corner_radius_all(MEDALLION_RADIUS if medallion else 4)
	sb.corner_detail = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	match state:
		State.LISTENING:
			sb.bg_color = Color(0.90, 0.94, 0.97, 1.0)
		State.HAPPY:
			sb.bg_color = Color(0.91, 0.96, 0.89, 1.0)
		State.BUMP:
			sb.bg_color = Color(0.96, 0.89, 0.86, 1.0)
		State.CONFUSED:
			sb.bg_color = Color(0.95, 0.91, 0.84, 1.0)
		_:
			sb.bg_color = Color(0.933, 0.902, 0.843, 1.0)
	if _night:
		sb.bg_color = sb.bg_color.lerp(NIGHT, 0.85)
	sb.border_color = _get_target_border_color(state)
	add_theme_stylebox_override("panel", sb)
	if medallion and _texture_rect != null:
		_texture_rect.self_modulate = Color.WHITE.lerp(NIGHT, NIGHT_ART_DIM) if _night else Color.WHITE

func _get_target_border_color(state: State) -> Color:
	var color := _day_border_color(state)
	return color.lerp(PAPER, 0.5) if _night else color

func _day_border_color(state: State) -> Color:
	match state:
		State.LISTENING:
			return Color(0.12, 0.38, 0.58, 1.0)
		State.HAPPY:
			return Color(0.16, 0.46, 0.22, 1.0)
		State.BUMP:
			return Color(0.58, 0.18, 0.12, 1.0)
		State.CONFUSED:
			return Color(0.54, 0.32, 0.08, 1.0)
		_:
			return Color(0.24, 0.176, 0.125, 1.0)
