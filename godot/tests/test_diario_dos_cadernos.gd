extends GutTest
## O Diário nos cadernos: uma linha por música, com as partes dela numa sanfona.

const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const TEST_SAVE_PATH := "user://test_diario_cadernos_save.json"

func before_each():
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	SceneManager.set("level_left", "")

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	SceneManager.set("level_left", "")

## O Diário num telefone de 720 x 1280, já na aba dos cadernos.
func _diario(aba := 1) -> Node:
	var telefone := SubViewport.new()
	telefone.size = Vector2i(720, 1280)
	add_child_autofree(telefone)
	var diario = LevelSelectScene.instantiate()
	telefone.add_child(diario)
	await wait_frames(2)
	if aba >= 0:
		# Como quem chega nos cadernos: na aba, com o foco na lembrança em que ela abre.
		diario._mostrar_aba(aba)
		diario._focus_initial_element()
	for i in 4:
		await get_tree().process_frame
	return diario

func _quadros() -> void:
	for i in 4:
		await get_tree().process_frame

func _afinar(id: String, estrelas := 2) -> void:
	SaveManager.record_level_completion(id, estrelas, 20.0, 0, 5)
	SaveManager.unlock_level(LevelCatalog.get_next_level(id).id)

func _textos(node: Node) -> Array:
	var achados: Array = []
	if node is Label or node is Button:
		achados.append(node.text)
	for filho in node.get_children():
		achados.append_array(_textos(filho))
	return achados

func _tocar(botao: Button) -> void:
	var tela: Viewport = botao.get_viewport()
	var em := botao.get_global_rect().get_center()
	for apertado in [true, false]:
		var toque := InputEventMouseButton.new()
		toque.button_index = MOUSE_BUTTON_LEFT
		toque.button_mask = MOUSE_BUTTON_MASK_LEFT if apertado else 0
		toque.pressed = apertado
		toque.position = em
		toque.global_position = em
		tela.push_input(toque)

func _itens(diario) -> Array:
	return diario._cards_container.get_children().filter(
		func(c): return c is Button and not c.is_queued_for_deletion())

func test_the_list_has_one_row_per_song_with_its_parts_and_how_many_are_tuned():
	_afinar("arcade_suzuki_1_1_1")
	var d = await _diario()
	assert_eq(d._linhas.size(), 31, "uma linha por música dos volumes 1 a 3")
	var textos := _textos(d._linhas["1_1"])
	assert_has(textos, "A Janela e as Estrelas da Noite")
	assert_has(textos, "2 partes · 1 afinada")
	assert_has(_textos(d._linhas["2_1"]), "4 partes · 0 afinadas")
	# A música ainda fechada também diz quantas partes tem e o que falta.
	var fechada: Button = d._linhas["1_2"]
	assert_eq(fechada.text, "S1.2 · 3 partes · Afine S1.1, parte 2, para abrir")
	var ordem := _itens(d)
	assert_lt(ordem.find(d._linhas["1_1"]), ordem.find(d._linhas["1_2"]))
	assert_lt(ordem.find(d._linhas["1_17"]), ordem.find(d._linhas["2_1"]))

func test_the_song_of_the_next_memory_starts_open_on_the_right_part():
	_afinar("arcade_suzuki_1_1_1")
	var d = await _diario()
	assert_eq(d._aberta, "1_1")
	var parte: Button = d.cartao_de("arcade_suzuki_1_1_2")
	assert_not_null(parte.etiqueta, "a PRÓXIMA")
	assert_eq(d._first_focusable, parte)
	assert_true(parte.has_focus())
	assert_true(d._scroll.get_global_rect().encloses(parte.get_global_rect()), "à vista")
	assert_null(d.cartao_de("arcade_suzuki_2_1_1"), "as outras ficam fechadas")
	var itens := _itens(d)
	var linha := itens.find(d._linhas["1_1"])
	assert_eq(itens.slice(linha + 1, linha + 3), [d.cartao_de("arcade_suzuki_1_1_1"), parte],
		"as partes logo abaixo da linha, em ordem")

func test_tapping_a_song_opens_its_parts_and_tapping_again_closes_it():
	var d = await _diario()
	assert_eq(d._aberta, "1_1")
	d._scroll.scroll_vertical = 0
	await _quadros()
	_tocar(d._linhas["1_1"])
	await _quadros()
	assert_eq(d._aberta, "")
	assert_null(d.cartao_de("arcade_suzuki_1_1_1"))
	assert_not_null(d._linhas["1_1"].etiqueta, "fechada, a linha leva a PRÓXIMA")
	d._linhas["2_1"].pressed.emit()
	await _quadros()
	assert_eq(d._aberta, "2_1")
	assert_eq(range(1, 5).map(func(n): return d.cartao_de("arcade_suzuki_2_1_%d" % n) != null),
		[true, true, true, true])
	assert_true(d._linhas["2_1"].has_focus(), "o foco fica na linha")
	assert_true(d._scroll.get_global_rect().encloses(d.cartao_de("arcade_suzuki_2_1_1").get_global_rect()),
		"as partes vêm para a vista")
	# Uma aberta por vez.
	d._linhas["3_1"].pressed.emit()
	await _quadros()
	assert_null(d.cartao_de("arcade_suzuki_2_1_1"))
	assert_not_null(d.cartao_de("arcade_suzuki_3_1_12"))

func test_every_row_and_part_is_a_big_target_that_speaks():
	_afinar("arcade_suzuki_1_1_1")
	var d = await _diario()
	var parte: Button = d.cartao_de("arcade_suzuki_1_1_1")
	for alvo: Button in [d._linhas["1_1"], parte, d.cartao_de("arcade_suzuki_1_1_2"), d._linhas["1_2"]]:
		assert_gte(alvo.size.y, 96.0, alvo.accessibility_name)
		assert_gte(alvo.size.x, 560.0, alvo.accessibility_name)
		assert_eq(alvo.focus_mode, Control.FOCUS_ALL)
		assert_false(alvo.accessibility_name.is_empty())
	assert_gt(parte.global_position.x, d._linhas["1_1"].global_position.x, "as partes recuadas")
	assert_eq(parte.get_global_rect().end.x, d._linhas["1_1"].get_global_rect().end.x)
	parte.grab_focus()
	var fala: String = AccessibleAnnouncer._last_announced_text
	for trecho in ["Parte 1 de 2", "A Janela e as Estrelas da Noite", "14 notas", "2 de 3 estrelas"]:
		assert_string_contains(fala, trecho)
	d._linhas["1_1"].grab_focus()
	fala = AccessibleAnnouncer._last_announced_text
	for trecho in ["S1.1", "2 partes, 1 afinada", "Aberta"]:
		assert_string_contains(fala, trecho)
	d._linhas["1_1"].pressed.emit()
	await _quadros()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "fechada")
	d._linhas["1_1"].pressed.emit()
	await _quadros()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "aberta, 2 partes")
	d._linhas["1_2"].grab_focus()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "bloqueada")
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "3 partes")

func test_a_part_still_closed_says_which_one_opens_it():
	var d = await _diario()
	var fechada: Button = d.cartao_de("arcade_suzuki_1_1_2")
	assert_eq(fechada.text, "Parte 2 · Afine a parte 1 para abrir")
	fechada.grab_focus()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Memória S1.1, parte 2, bloqueada")

func test_coming_back_from_a_part_reopens_the_song_on_it():
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
		SaveManager.unlock_level(level.id)
	SceneManager.set("level_left", "arcade_suzuki_2_3_4")
	var d = await _diario(-1)
	assert_eq(d._abas.selecionado, 1)
	assert_eq(d._aberta, "2_3")
	var parte: Button = d.cartao_de("arcade_suzuki_2_3_4")
	assert_eq(d._first_focusable, parte)
	assert_true(parte.has_focus())
	assert_true(d._scroll.get_global_rect().encloses(parte.get_global_rect()), "à vista")

## Numa parte adiantada a linha da música fica fora da tela: cada cartão diz de que música é.
func test_every_part_card_says_which_song_it_belongs_to():
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
		SaveManager.unlock_level(level.id)
	SceneManager.set("level_left", "arcade_suzuki_3_7_13")
	var d = await _diario(-1)
	var parte: Button = d.cartao_de("arcade_suzuki_3_7_13")
	assert_false(d._scroll.get_global_rect().intersects(d._linhas["3_7"].get_global_rect()),
		"pré-condição: a linha da música está fora da tela")
	assert_eq(parte.numero_lbl.text, "S3.7")
	assert_eq(parte.titulo_lbl.text, "Parte 13 de 26")

func test_the_notebooks_count_songs_and_name_the_next_part():
	var d = await _diario(0)
	d._abas.botoes[1].button_pressed = true
	await _quadros()
	assert_eq(AccessibleAnnouncer._last_announced_text,
		"Cadernos. Próxima lembrança: S1.1 A Janela e as Estrelas da Noite, parte 1 de 2. 43 músicas.")

func test_the_volumes_4_to_6_keep_one_card_each():
	var d = await _diario()
	var cartao: Button = d.cartao_de("arcade_suzuki_4_1")
	assert_not_null(cartao)
	assert_eq(cartao.titulo_lbl.text, "O Vento Espalhou as Partituras")
	assert_eq(cartao.size.x, 624.0)
