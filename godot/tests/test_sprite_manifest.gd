extends GutTest

# Valida os PNGs gerados pelo pixelpipe (godot/assets/sprites/pipeline/) contra o
# manifest.json. As regras espelham tools/pixelpipe/pixelpipe/audit.py: contrato
# visual (alfa 0/255, paleta fechada, contorno #1A120C) e nome x tamanho.
# Os PNGs são lidos direto do disco (sem import), com Image.load_from_file.

const PIPELINE_DIR := "res://assets/sprites/pipeline"
const MANIFEST_PATH := PIPELINE_DIR + "/manifest.json"
const OUTLINE_RGB := 0x1A120C
const OUTLINE_MIN_FRACTION := 0.90  # mesmo limiar do auditor (OUTLINE_MIN_FRACTION)
## Retrato grande das falas ("bust"): paleta própria, da pessoa, só com limite de cores, e sem
## exigir o contorno comum.
const BUST_MAX_COLORS := 64
const NAME_PATTERN := "^[a-z][a-z0-9]*(_[a-z0-9]+)*_\\d+x\\d+\\.png$"

var _manifest: Dictionary = {}


func before_all() -> void:
	_manifest = _load_manifest()


# ---------------------------------------------------------------- helpers


func _load_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	return parsed if parsed is Dictionary else {}


func _assets() -> Dictionary:
	var assets: Variant = _manifest.get("assets", {})
	return assets if assets is Dictionary else {}


# Falha (em vez de passar no vazio) quando o manifest não existe ou não lista nada.
func _has_assets() -> bool:
	var ok := _assets().size() > 0
	assert_true(ok, "manifest ausente ou sem assets em " + MANIFEST_PATH)
	return ok


# PNG do asset como RGBA8, ou null (com falha registrada) se não carrega.
func _image_or_fail(id: Variant, asset: Dictionary) -> Image:
	var image := _load_rgba(asset)
	assert_true(image != null, "%s: PNG carrega" % id)
	return image


func _output_of(asset: Dictionary) -> Dictionary:
	var out: Variant = asset.get("output", {})
	return out if out is Dictionary else {}


func _png_path(asset: Dictionary) -> String:
	return PIPELINE_DIR + "/" + String(_output_of(asset).get("path", ""))


func _load_rgba(asset: Dictionary) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(_png_path(asset)))
	if image == null or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


func _palette_keys() -> Dictionary:
	var keys := {}
	var palette: Dictionary = _manifest.get("palette", {})
	for hex in palette.get("colors", []):
		keys[String(hex).trim_prefix("#").hex_to_int()] = true
	return keys


func _rgb_key(data: PackedByteArray, index: int) -> int:
	return (data[index] << 16) | (data[index + 1] << 8) | data[index + 2]


# Pixel visível com algum vizinho-4 transparente (fora da imagem não conta como transparente).
func _is_edge(data: PackedByteArray, width: int, height: int, x: int, y: int) -> bool:
	for step in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nx: int = x + step.x
		var ny: int = y + step.y
		if nx < 0 or ny < 0 or nx >= width or ny >= height:
			continue
		if data[(ny * width + nx) * 4 + 3] == 0:
			return true
	return false


# Última ocorrência de LxA no nome (sem extensão); Vector2i(-1, -1) se não há.
func _size_in_name(file_name: String) -> Vector2i:
	var regex := RegEx.create_from_string("(\\d+)x(\\d+)")
	var found := regex.search_all(file_name.get_basename())
	if found.is_empty():
		return Vector2i(-1, -1)
	var last: RegExMatch = found[found.size() - 1]
	return Vector2i(last.get_string(1).to_int(), last.get_string(2).to_int())


# ---------------------------------------------------------------- testes


func test_manifest_loads_and_lists_assets() -> void:
	assert_true(FileAccess.file_exists(MANIFEST_PATH), "manifest.json existe em " + MANIFEST_PATH)
	if not _has_assets():
		return
	var palette: Dictionary = _manifest.get("palette", {})
	assert_eq(palette.get("name", ""), "blindtuner_v1")
	assert_eq(palette.get("status", ""), "frozen", "só PNG de paleta congelada entra no jogo")
	var colors: Array = palette.get("colors", [])
	assert_gte(colors.size(), 8, "paleta tem ao menos os 8 slots de sistema")
	if colors.is_empty():
		return
	assert_eq(String(colors[0]).to_upper(), "#1A120C", "slot 0 é o contorno espresso")
	assert_eq(_palette_keys().size(), colors.size(), "cores da paleta são únicas")
	for id in _assets():
		var out := _output_of(_assets()[id])
		for key in ["path", "w", "h"]:
			assert_true(out.has(key), "%s: output.%s presente" % [id, key])
		assert_true(FileAccess.file_exists(_png_path(_assets()[id])), "%s: PNG existe em %s" % [id, _png_path(_assets()[id])])


func test_every_png_matches_manifest_dimensions() -> void:
	if not _has_assets():
		return
	for id in _assets():
		var asset: Dictionary = _assets()[id]
		var out := _output_of(asset)
		var image := _image_or_fail(id, asset)
		if image == null:
			continue
		assert_eq(Vector2i(image.get_width(), image.get_height()), Vector2i(int(out["w"]), int(out["h"])), "%s: tamanho do arquivo = manifest" % id)


func test_no_semitransparent_pixels() -> void:
	if not _has_assets():
		return
	for id in _assets():
		var image := _image_or_fail(id, _assets()[id])
		if image == null:
			continue
		var data := image.get_data()
		var semi := 0
		for i in range(3, data.size(), 4):
			if data[i] != 0 and data[i] != 255:
				semi += 1
		assert_eq(semi, 0, "%s: pixels com alfa entre 1 e 254" % id)


func test_all_opaque_colors_in_manifest_palette() -> void:
	if not _has_assets():
		return
	var palette := _palette_keys()
	assert_gt(palette.size(), 0, "manifest traz palette.colors")
	for id in _assets():
		var image := _image_or_fail(id, _assets()[id])
		if image == null:
			continue
		var data := image.get_data()
		var proprias: bool = _assets()[id].get("kind", "") in ["bust", "scene"]
		var outside := {}
		for i in range(0, data.size(), 4):
			if data[i + 3] != 0 and (proprias or not palette.has(_rgb_key(data, i))):
				outside["#%06X" % _rgb_key(data, i)] = true
		if proprias:
			assert_lte(outside.size(), BUST_MAX_COLORS, "%s: cores de quem tem paleta própria" % id)
		else:
			assert_eq(outside.size(), 0, "%s: cores opacas fora da paleta: %s" % [id, str(outside.keys().slice(0, 5))])


func test_outline_color_present() -> void:
	if not _has_assets():
		return
	for id in _assets():
		if _assets()[id].get("kind", "") in ["bust", "scene"]:
			continue
		var image := _image_or_fail(id, _assets()[id])
		if image == null:
			continue
		var data := image.get_data()
		var width := image.get_width()
		var height := image.get_height()
		var any_outline := false
		var edge := 0
		var edge_outline := 0
		for y in height:
			for x in width:
				var index := (y * width + x) * 4
				if data[index + 3] == 0:
					continue
				var is_outline := _rgb_key(data, index) == OUTLINE_RGB
				any_outline = any_outline or is_outline
				if _is_edge(data, width, height, x, y):
					edge += 1
					if is_outline:
						edge_outline += 1
		assert_true(any_outline, "%s: tem pixel #1A120C" % id)
		assert_gt(edge, 0, "%s: tem borda visível" % id)
		if edge > 0:
			var fraction := float(edge_outline) / float(edge)
			assert_gte(fraction, OUTLINE_MIN_FRACTION, "%s: fração da borda com contorno #1A120C (%.0f%%)" % [id, fraction * 100.0])


func test_names_follow_pattern() -> void:
	if not _has_assets():
		return
	var pattern := RegEx.create_from_string(NAME_PATTERN)
	for id in _assets():
		var asset: Dictionary = _assets()[id]
		var out := _output_of(asset)
		var file_name := String(out.get("path", "")).get_file()
		assert_not_null(pattern.search(file_name), "%s: '%s' segue <nome>_<L>x<A>.png" % [id, file_name])
		var named := _size_in_name(file_name)
		var size := Vector2i(int(out.get("w", -1)), int(out.get("h", -1)))
		var frames := int(out.get("frames", 1))
		var frame := Vector2i(int(out.get("frame_w", named.x)), int(out.get("frame_h", named.y)))
		match String(asset.get("kind", "")):
			"floor_atlas":
				# ladrilho no nome; o atlas é um múltiplo inteiro dele
				var tile := Vector2i(int(out.get("tile_w", named.x)), int(out.get("tile_h", named.y)))
				assert_eq(named, tile, "%s: nome diz o ladrilho do manifest" % id)
				assert_eq(size.x % tile.x, 0, "%s: largura múltipla do ladrilho" % id)
				assert_eq(size.y % tile.y, 0, "%s: altura múltipla do ladrilho" % id)
			"character_sheet":
				# folha de personagem: nome = tamanho do arquivo = quadro x quadros/linhas
				assert_eq(named, size, "%s: nome diz o tamanho do arquivo" % id)
				assert_eq(Vector2i(frame.x * frames, frame.y * int(out.get("rows", 1))), size, "%s: quadros x linhas = arquivo" % id)
			_:
				if frames > 1:
					# tira: nome = quadro; o arquivo é quadros x linhas
					assert_eq(named, frame, "%s: nome diz o quadro do manifest" % id)
					assert_eq(Vector2i(frame.x * frames, frame.y * int(out.get("rows", 1))), size, "%s: quadros x linhas = arquivo" % id)
				else:
					assert_eq(named, size, "%s: nome diz o tamanho do arquivo" % id)
