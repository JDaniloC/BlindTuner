extends GutTest

const CharacterPortraitScript := preload("res://scripts/CharacterPortrait.gd")
const PORTRAIT_SCENE := preload("res://scenes/CharacterPortrait.tscn")

var _portrait: CharacterPortraitScript

func before_each() -> void:
	_portrait = PORTRAIT_SCENE.instantiate()
	add_child_autofree(_portrait)

func test_initial_state_is_idle() -> void:
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.IDLE)
	assert_not_null(_portrait._texture_rect.texture)

func test_set_state_updates_current_and_persistent() -> void:
	_portrait.set_state(CharacterPortraitScript.State.HAPPY)
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.HAPPY)
	assert_eq(_portrait.persistent_state, CharacterPortraitScript.State.HAPPY)
	assert_eq(_portrait._texture_rect.texture, CharacterPortraitScript.TEXTURES[CharacterPortraitScript.State.HAPPY])

func test_set_listening_updates_persistent_and_current_when_idle() -> void:
	_portrait.set_listening(true)
	assert_eq(_portrait.persistent_state, CharacterPortraitScript.State.LISTENING)
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.LISTENING)
	_portrait.set_listening(false)
	assert_eq(_portrait.persistent_state, CharacterPortraitScript.State.IDLE)
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.IDLE)

func test_trigger_reaction_returns_to_persistent_state() -> void:
	_portrait.set_state(CharacterPortraitScript.State.IDLE)
	_portrait.trigger_reaction(CharacterPortraitScript.State.BUMP, 0.05)
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.BUMP)
	await get_tree().create_timer(0.08).timeout
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.IDLE)

func test_on_wall_bump_triggers_bump_reaction() -> void:
	_portrait.on_wall_bump()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.BUMP)

func test_on_note_miss_triggers_confused_reaction() -> void:
	_portrait.on_note_miss()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.CONFUSED)

func test_on_note_hit_triggers_happy_reaction() -> void:
	_portrait.on_note_hit()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.HAPPY)

func test_on_victory_sets_happy_permanently() -> void:
	_portrait.on_victory()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.HAPPY)
	assert_eq(_portrait.persistent_state, CharacterPortraitScript.State.HAPPY)

func test_reset_restores_idle() -> void:
	_portrait.on_victory()
	_portrait.reset()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.IDLE)
	assert_eq(_portrait.persistent_state, CharacterPortraitScript.State.IDLE)

func test_on_note_hit_protects_happy_against_immediate_listening() -> void:
	_portrait.on_note_hit()
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.HAPPY)
	# Um novo CALL que chegue imediatamente (< 450ms) não deve cortar o sorriso de acerto
	_portrait.trigger_reaction(CharacterPortraitScript.State.LISTENING, 0.8)
	assert_eq(_portrait.current_state, CharacterPortraitScript.State.HAPPY, "o alívio/sorriso deve ser protegido")

# --- O medalhão do HUD --------------------------------------------------------

## O mesmo retrato como o Playground o usa: um quadrado de cantos arredondados, em 96, com a
## arte sem reescala.
func _medallion() -> CharacterPortraitScript:
	var m: CharacterPortraitScript = PORTRAIT_SCENE.instantiate()
	m.set("medallion", true)
	add_child_autofree(m)
	m.size = Vector2(96, 96)
	return m

func test_the_medallion_is_a_96_rounded_square_in_every_state() -> void:
	var m := _medallion()
	await wait_frames(1)
	assert_eq(m.get_combined_minimum_size(), Vector2(96, 96))
	assert_eq(m.size, Vector2(96, 96))
	for state in CharacterPortraitScript.State.values():
		m.set_state(state)
		var box := m.get_theme_stylebox("panel") as StyleBoxFlat
		for corner in [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_RIGHT, CORNER_BOTTOM_LEFT]:
			assert_eq(box.get_corner_radius(corner), 16, "estado %d: o raio dos retângulos" % state)
		assert_eq(box.border_width_left, 3, "estado %d" % state)
		assert_eq(box.corner_detail, 8, "estado %d" % state)

## A textura de 128 é desenhada em 128: centrada no miolo de 90, começa em -19.
func test_the_medallion_keeps_the_art_at_1_to_1() -> void:
	var m := _medallion()
	await wait_frames(1)
	var art: TextureRect = m._texture_rect
	assert_eq(art.texture.get_size(), Vector2(128, 128))
	assert_eq(art.stretch_mode, TextureRect.STRETCH_KEEP_CENTERED, "sem reescala")
	assert_eq(art.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(art.global_position - m.global_position, Vector2(3, 3), "dentro do contorno")
	assert_eq(art.size, Vector2(90, 90), "o miolo")
	assert_eq(art.scale, Vector2.ONE)
	var mask := art.material as ShaderMaterial
	assert_not_null(mask, "a arte é recortada na caixa arredondada do miolo")
	if mask != null:
		assert_eq(mask.get_shader_parameter("corner"), 13.0)
		assert_eq(mask.get_shader_parameter("half_size"), Vector2(45, 45))

## O recorte é a caixa arredondada do miolo (90x90, canto de 16 - 3): sem raio de círculo, e com
## o mesmo canto do quadro.
func test_the_medallion_mask_is_a_rounded_square() -> void:
	var m := _medallion()
	await wait_frames(1)
	var mask := m._texture_rect.material as ShaderMaterial
	assert_not_null(mask)
	if mask == null:
		return
	var uniforms: Array = []
	for u: Dictionary in mask.shader.get_shader_uniform_list():
		uniforms.append(u.name)
	for name in ["center", "half_size", "corner", "moved", "zoom", "shift"]:
		assert_has(uniforms, name)
	assert_does_not_have(uniforms, "radius", "o círculo saiu")
	assert_eq(mask.get_shader_parameter("center"), Vector2(45, 45))
	assert_eq(mask.get_shader_parameter("half_size"), Vector2(45, 45))
	assert_eq(mask.get_shader_parameter("corner"), 13.0)
	assert_eq(mask.get_shader_parameter("corner"),
		float(CharacterPortraitScript.MEDALLION_RADIUS - CharacterPortraitScript.FRAME_BORDER),
		"a máscara e o quadro têm o mesmo canto")
	assert_string_contains(mask.shader.code, "rounded_box")
	assert_false(mask.shader.code.contains("distance("), "a distância ao centro era a do círculo")

## O rosto está de três quartos, fora do meio da arte: centrado, o corte comia um olho.
func test_the_medallion_frames_the_whole_face() -> void:
	var m := _medallion()
	await wait_frames(1)
	var mask := m._texture_rect.material as ShaderMaterial
	var shift: Variant = mask.get_shader_parameter("shift")
	assert_eq(shift, Vector2(12, -4), "a arte anda, o círculo não")
	if shift == null:
		return
	# A arte de 128, centrada no miolo de 90 e deslocada, ainda cobre o miolo inteiro.
	var art := Rect2(Vector2(-19, -19) + shift, Vector2(128, 128))
	assert_true(art.encloses(Rect2(0, 0, 90, 90)), str(art))

## O tremor do esbarrão anda a arte SHAKE_OFFSET para cada lado: o que sobra dela ainda cobre a
## janela, senão um canto de papel apareceria no meio do tremor. Vale para a arte antiga (128,
## deslocada) e vale para a nova (98x98, sem deslocamento: -1..91 cobre 0..90).
func test_the_art_still_covers_the_square_window_while_it_shakes() -> void:
	var m := _medallion()
	await wait_frames(1)
	var shift: Vector2 = (m._texture_rect.material as ShaderMaterial).get_shader_parameter("shift")
	var size: Vector2 = m._texture_rect.texture.get_size()
	var art := Rect2(Vector2(-19, -19) + shift, size).grow(-CharacterPortraitScript.SHAKE_OFFSET)
	assert_true(art.encloses(Rect2(0, 0, 90, 90)), "a arte encolhida pelo tremor: %s" % art)
	var future := Rect2(Vector2(-4, -4), Vector2(98, 98)).grow(-CharacterPortraitScript.SHAKE_OFFSET)
	assert_true(future.encloses(Rect2(0, 0, 90, 90)), "o contrato da arte de 98x98: %s" % future)

## O tremor e o salto mexem na arte; o recorte redondo não sai do lugar da moldura.
func test_the_round_cut_stays_put_while_the_art_moves() -> void:
	var m := _medallion()
	await wait_frames(1)
	var mask := m._texture_rect.material as ShaderMaterial
	assert_not_null(mask)
	if mask == null:
		return
	m._texture_rect.position = Vector2(3, -1)
	m._texture_rect.scale = Vector2(1.06, 1.06)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(mask.get_shader_parameter("moved"), Vector2(3, -1))
	assert_almost_eq(float(mask.get_shader_parameter("zoom")), 1.06, 0.001)

## O recorte cobre quase todo o papel do cartão: à noite é a própria arte que escurece.
func test_the_medallion_art_dims_at_night_and_comes_back() -> void:
	var m := _medallion()
	await wait_frames(1)
	assert_eq(m._texture_rect.self_modulate, Color.WHITE, "de dia")
	m.set_night(true)
	for state in CharacterPortraitScript.State.values():
		m.set_state(state)
		var light: float = m._texture_rect.self_modulate.get_luminance()
		assert_lt(light, 0.75, "estado %d escurecido" % state)
		assert_gt(light, 0.5, "estado %d: o rosto continua legível" % state)
	m.set_night(false)
	assert_eq(m._texture_rect.self_modulate, Color.WHITE, "de dia outra vez")

func test_the_medallion_takes_no_touch() -> void:
	var m := _medallion()
	await wait_frames(1)
	assert_eq(m.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var inside := m.find_children("*", "Control", true, false)
	assert_gt(inside.size(), 1, "pré-condição")
	for node: Control in inside:
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, str(node.name))

## Nos bilhetes de introdução e vitória o retrato continua o cartão de 136.
func test_outside_the_hud_the_portrait_is_still_the_square_card() -> void:
	await wait_frames(1)
	assert_eq(_portrait.get_combined_minimum_size(), Vector2(136, 136))
	assert_eq((_portrait.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_left, 4)
	assert_null(_portrait._texture_rect.material)
