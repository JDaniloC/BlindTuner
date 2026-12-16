extends GutTest
## O ícone do app (diapasão com ondas de som), gerado por tools/icone/desenha_icone.py.
## Trava o que o Android exige do ícone adaptativo e o que o export precisa apontar. As imagens são
## lidas como arquivo (sem importar), do mesmo jeito que o exportador do Android as lê.

const PASTA := "res://assets/icon/"
const PROJETO := "res://assets/icon/icon_512.png"
const LEGADO := "res://assets/icon/launcher_main_192.png"
const FUNDO := "res://assets/icon/launcher_adaptive_background_432.png"
const SIMBOLO := "res://assets/icon/launcher_adaptive_foreground_432.png"
const MONO := "res://assets/icon/launcher_adaptive_monochrome_432.png"

## O Android recorta o ícone adaptativo por uma máscara de 72 dp dentro da tela de 108 dp; o que
## precisa aparecer sempre fica no círculo de 66 dp. Em pixels de 432: diâmetro 264.
const ZONA_SEGURA_RAIO := 132.0


func _imagem(caminho: String) -> Image:
	var img := Image.load_from_file(caminho)
	assert_not_null(img, "não consegui ler %s" % caminho)
	return img


func test_the_five_icon_images_have_the_sizes_android_asks_for() -> void:
	var esperado := {PROJETO: 512, LEGADO: 192, FUNDO: 432, SIMBOLO: 432, MONO: 432}
	for caminho: String in esperado:
		var img := _imagem(caminho)
		if img == null:
			continue
		assert_eq(img.get_width(), esperado[caminho], "largura de %s" % caminho)
		assert_eq(img.get_height(), esperado[caminho], "altura de %s" % caminho)


func test_the_project_icon_is_the_generated_png_not_the_placeholder() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/icon"), PROJETO)
	assert_false(FileAccess.file_exists("res://icon.svg"), "o placeholder BT não deve voltar")


func test_the_android_preset_points_at_the_four_launcher_images() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	assert_eq(cfg.get_value("preset.1", "platform"), "Android")
	var opcoes := "preset.1.options"
	assert_eq(cfg.get_value(opcoes, "launcher_icons/main_192x192", ""), LEGADO)
	assert_eq(cfg.get_value(opcoes, "launcher_icons/adaptive_foreground_432x432", ""), SIMBOLO)
	assert_eq(cfg.get_value(opcoes, "launcher_icons/adaptive_background_432x432", ""), FUNDO)
	assert_eq(cfg.get_value(opcoes, "launcher_icons/adaptive_monochrome_432x432", ""), MONO)


func test_the_export_does_not_filter_the_icon_folder_out() -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")
	var filtro := str(cfg.get_value("preset.1", "exclude_filter", ""))
	assert_false(filtro.contains("assets/icon"), "o filtro de exclusão não pode tirar o ícone do pacote")


func test_the_adaptive_background_is_fully_opaque() -> void:
	# Uma camada de fundo com furo deixaria o papel de parede aparecer pelo ícone.
	var img := _imagem(FUNDO)
	if img == null:
		return
	var furos := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a < 1.0:
				furos += 1
	assert_eq(furos, 0, "pixels não opacos no fundo")


func test_the_symbol_has_content_and_stays_inside_the_safe_zone() -> void:
	var img := _imagem(SIMBOLO)
	if img == null:
		return
	var centro := Vector2(img.get_width() / 2.0, img.get_height() / 2.0)
	var opacos := 0
	var fora := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				opacos += 1
				if Vector2(x + 0.5, y + 0.5).distance_to(centro) > ZONA_SEGURA_RAIO:
					fora += 1
	assert_gt(opacos, 10000, "o símbolo não pode estar vazio")
	assert_eq(fora, 0, "pixels do símbolo fora do círculo seguro (a máscara do launcher cortaria)")


func test_the_monochrome_layer_is_the_symbol_silhouette_in_one_color() -> void:
	var simbolo := _imagem(SIMBOLO)
	var mono := _imagem(MONO)
	if simbolo == null or mono == null:
		return
	var diferentes := 0
	var nao_brancos := 0
	for y in mono.get_height():
		for x in mono.get_width():
			var m := mono.get_pixel(x, y)
			var a_simbolo := simbolo.get_pixel(x, y).a > 0.0
			if (m.a > 0.0) != a_simbolo:
				diferentes += 1
			if m.a > 0.0 and (m.r < 1.0 or m.g < 1.0 or m.b < 1.0):
				nao_brancos += 1
	assert_eq(diferentes, 0, "a silhueta tem de coincidir com o símbolo")
	assert_eq(nao_brancos, 0, "o Android tinge a camada monocromática: só pode ter branco e transparência")


func test_the_legacy_and_project_icons_have_rounded_corners_and_a_solid_middle() -> void:
	for caminho: String in [LEGADO, PROJETO]:
		var img := _imagem(caminho)
		if img == null:
			continue
		assert_eq(img.get_pixel(0, 0).a, 0.0, "canto transparente em %s" % caminho)
		assert_eq(img.get_pixel(img.get_width() - 1, img.get_height() - 1).a, 0.0, "canto transparente em %s" % caminho)
		assert_eq(img.get_pixel(img.get_width() / 2, img.get_height() / 2).a, 1.0, "meio opaco em %s" % caminho)
