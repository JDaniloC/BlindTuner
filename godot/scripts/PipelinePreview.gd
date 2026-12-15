extends Node2D
## Pré-visualização das artes do pipeline (tools/pixelpipe) na escala real do jogo.
## Piso 7x7 com o atlas novo (64x32), Arthur novo (64x64 @1x) e, para comparar, o
## personagem atual (32x32 @2x) numa tile vizinha. Setas esq/dir giram a direção
## (8 direções, as duas figuras juntas), L liga/desliga o atual, clique move o Arthur.
## Captura de tela: godot --path godot res://scenes/PipelinePreview.tscn -- --screenshot=<caminho abs>

const GRID_SIZE := 7
const TILE_WIDTH := 64
const TILE_HEIGHT := 32
const CAMERA_ZOOM := 1.6
const MOVE_DURATION := 0.25
const SCREENSHOT_ARG := "--screenshot="
const FACING_ARG := "--facing="
const SCREENSHOT_WAIT_FRAMES := 3

const PIPELINE_BASE := "res://assets/sprites/pipeline/"
const ARTHUR_SHEET := PIPELINE_BASE + "character/arthur_idle_64x320.png"
const FLOOR_ATLAS := PIPELINE_BASE + "tilemap/floor_wood_atlas_64x32.png"
const FLOOR_MANIFEST := PIPELINE_BASE + "manifest.json"
const OLD_SHEET := "res://assets/sprites/character/16x32_elderly/16x32 Idle-Sheet.png"
const PipelineAssets := preload("res://scripts/PipelineAssets.gd")

const FURNITURE_LAYOUT := {
	"coat_rack": Vector2i(0, 0),
	"wardrobe": Vector2i(2, 0),
	"dresser": Vector2i(4, 0),
	"armchair": Vector2i(5, 2),
	"mirror": Vector2i(0, 1),
	"blanket_folded": Vector2i(1, 1),
	"bed_single": Vector2i(0, 5),
	"radio": Vector2i(5, 5),
}

const ARTHUR_FRAME := Vector2i(64, 64)
## Pé do Arthur dentro do quadro (manifest: pivot x=32, y=60).
const ARTHUR_PIVOT := Vector2(32, 60)
const OLD_FRAME := Vector2i(32, 32)
const OLD_SCALE := 2.0
## Offset do sprite antigo (o que Character.tscn usava antes do Arthur novo), só para comparar.
const OLD_OFFSET := Vector2(0, -16)

## Ordem de giro (horário a partir do norte).
const DIRECTIONS: Array[String] = ["n", "ne", "e", "se", "s", "sw", "w", "nw"]
## Linha da folha (s, se, e, ne, n) e espelhamento; oeste = leste espelhado (flip_for do manifest).
const DIRECTION_FRAMES := {
	"s":  { "row": 0, "flip": false },
	"se": { "row": 1, "flip": false },
	"e":  { "row": 2, "flip": false },
	"ne": { "row": 3, "flip": false },
	"n":  { "row": 4, "flip": false },
	"sw": { "row": 1, "flip": true },
	"w":  { "row": 2, "flip": true },
	"nw": { "row": 3, "flip": true },
}
const FALLBACK_LIGHT_CLASS := "mid"

const CENTER_TILE := Vector2i(3, 3)
const ARTHUR_START_TILE := CENTER_TILE
const OLD_TILE := Vector2i(2, 4)

var facing_index: int = 4  # "s", como o personagem do jogo ao iniciar
var arthur_grid: Vector2i = ARTHUR_START_TILE
var floor_tile_count: int = 0

var _floor_node: Node2D
var _furniture_node: Node2D
var _arthur: Node2D
var _arthur_sprite: Sprite2D
var _arthur_frames: Array[AtlasTexture] = []
var _old_char: Node2D
var _old_sprite: Sprite2D
var _old_frames: Array[AtlasTexture] = []
var _camera: Camera2D
var _facing_label: Label
var _move_tween: Tween

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_floor()
	_build_furniture()
	_build_old_character()
	_build_arthur()
	_build_camera()
	_build_ui()
	set_facing(facing_index)
	var user_args := OS.get_cmdline_user_args()
	var forced_facing := parse_facing_arg(user_args)
	if forced_facing >= 0:
		set_facing(forced_facing)
	var shot_path := parse_screenshot_arg(user_args)
	if shot_path != "":
		_screenshot_and_quit(shot_path)

func _process(_delta: float) -> void:
	# Mantém a convenção do jogo (z = y + 1) enquanto o Arthur anda.
	if _arthur != null:
		_arthur.z_index = int(_arthur.position.y) + 1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT:
				rotate_facing(-1)
			KEY_RIGHT:
				rotate_facing(1)
			KEY_L:
				toggle_old_character()
			KEY_F:
				toggle_furniture()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var tile := world_to_grid(get_global_mouse_position())
		if is_tile_in_floor(tile):
			move_arthur_to(tile)

# ---------- API pública (usada pelos testes) ----------

## Lê `--screenshot=<caminho>` dos argumentos de usuário (depois do `--`). Vazio se ausente.
static func parse_screenshot_arg(args: PackedStringArray) -> String:
	for a in args:
		if a.begins_with(SCREENSHOT_ARG):
			return a.substr(SCREENSHOT_ARG.length())
	return ""

## Lê `--facing=<n|ne|e|se|s|sw|w|nw>` (opcional, para capturas por direção). -1 se ausente ou inválido.
static func parse_facing_arg(args: PackedStringArray) -> int:
	for a in args:
		if a.begins_with(FACING_ARG):
			return DIRECTIONS.find(a.substr(FACING_ARG.length()).to_lower())
	return -1

static func grid_to_world(g: Vector2i) -> Vector2:
	return Vector2(float(g.x - g.y) * TILE_WIDTH * 0.5, float(g.x + g.y) * TILE_HEIGHT * 0.5)

## Inverso de grid_to_world: tile cujo centro é o mais próximo do ponto do mundo.
static func world_to_grid(p: Vector2) -> Vector2i:
	var sx := p.x / (TILE_WIDTH * 0.5)
	var sy := p.y / (TILE_HEIGHT * 0.5)
	return Vector2i(roundi((sx + sy) * 0.5), roundi((sy - sx) * 0.5))

static func is_tile_in_floor(g: Vector2i) -> bool:
	return g.x >= 0 and g.y >= 0 and g.x < GRID_SIZE and g.y < GRID_SIZE

## Índice em DIRECTIONS da direção aproximada de um deslocamento de tiles. Desfaz o
## achatamento 2:1 da tela e arredonda para múltiplos de 45 graus.
static func facing_index_for_delta(delta: Vector2i) -> int:
	var screen := grid_to_world(delta)
	var angle_deg := rad_to_deg(atan2(screen.y * 2.0, screen.x))  # 0 = leste, 90 = sul
	return posmod(roundi(angle_deg / 45.0) + 2, DIRECTIONS.size())

## Variante do piso (coluna, linha no atlas) para a tile (x, y): hash determinístico que
## escolhe a classe de luz (1/5 escura, 2/5 média, 2/5 clara) e depois a variante.
static func floor_variant_for(x: int, y: int, pools: Dictionary) -> Vector2i:
	var h: int = ((x * 73856093) ^ (y * 19349663)) & 0x7fffffff
	var roll := h % 5
	var cls := "dark" if roll == 0 else ("mid" if roll < 3 else "light")
	var pool: Array = pools.get(cls, [])
	if pool.is_empty():
		pool = pools.get(FALLBACK_LIGHT_CLASS, [])
	if pool.is_empty():
		return Vector2i.ZERO
	return pool[(h >> 8) % pool.size()]

## Textura carregada pelo importador quando existe; senão direto do arquivo (cena funciona
## antes de o editor importar os PNGs novos).
static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	return load_texture_from_file(path)

static func load_texture_from_file(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			return ImageTexture.create_from_image(img)
	return null

func facing_name() -> String:
	return DIRECTIONS[facing_index]

func set_facing(index: int) -> void:
	facing_index = posmod(index, DIRECTIONS.size())
	var info: Dictionary = DIRECTION_FRAMES[DIRECTIONS[facing_index]]
	var row: int = info.row
	_arthur_sprite.texture = _arthur_frames[row]
	_arthur_sprite.flip_h = info.flip
	_old_sprite.texture = _old_frames[row]
	_old_sprite.flip_h = info.flip
	_update_facing_label(row, info.flip)

func rotate_facing(step: int) -> void:
	set_facing(facing_index + step)

func toggle_old_character() -> void:
	_old_char.visible = not _old_char.visible

func toggle_furniture() -> void:
	if _furniture_node != null:
		_furniture_node.visible = not _furniture_node.visible

func move_arthur_to(tile: Vector2i) -> void:
	if tile == arthur_grid:
		return
	set_facing(facing_index_for_delta(tile - arthur_grid))
	arthur_grid = tile
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_property(_arthur, "position", grid_to_world(tile), MOVE_DURATION)

# ---------- construção ----------

func _build_floor() -> void:
	_floor_node = Node2D.new()
	_floor_node.name = "Floor"
	add_child(_floor_node)
	var atlas := load_texture(FLOOR_ATLAS)
	var pools := _floor_pools_from_manifest()
	for x in range(GRID_SIZE):
		for y in range(GRID_SIZE):
			var cell := floor_variant_for(x, y, pools)
			var tile := Sprite2D.new()
			tile.name = "Tile_%d_%d" % [x, y]
			tile.texture = atlas
			tile.region_enabled = true
			tile.region_rect = Rect2(cell.x * TILE_WIDTH, cell.y * TILE_HEIGHT, TILE_WIDTH, TILE_HEIGHT)
			tile.position = grid_to_world(Vector2i(x, y))
			tile.z_index = -100
			_floor_node.add_child(tile)
			floor_tile_count += 1

func _build_furniture() -> void:
	_furniture_node = Node2D.new()
	_furniture_node.name = "Furniture"
	add_child(_furniture_node)
	var manifest := PipelineAssets.load_manifest()
	for prop_id in FURNITURE_LAYOUT:
		var origin: Vector2i = FURNITURE_LAYOUT[prop_id]
		var info := PipelineAssets.prop_info(prop_id, manifest)
		var tex := PipelineAssets.load_texture(info.path)
		if tex == null:
			continue
		var center := PipelineAssets.footprint_world_center(origin, info.footprint, grid_to_world)
		var z_idx := PipelineAssets.footprint_z_index(origin, info.footprint, grid_to_world)
		var rx := 26.0 if prop_id == "bed_single" else (10.0 if prop_id == "radio" else 18.0)
		_furniture_node.add_child(PipelineAssets.make_contact_shadow(center + Vector2(0, 1), rx, rx * 0.5, -95))
		var sprite := PipelineAssets.make_prop_sprite(tex, info.pivot, center, z_idx)
		sprite.name = prop_id
		_furniture_node.add_child(sprite)

## { "dark": [Vector2i(col, row), ...], "mid": [...], "light": [...] } a partir do manifest.
func _floor_pools_from_manifest() -> Dictionary:
	var pools := {}
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(FLOOR_MANIFEST))
	if manifest is Dictionary:
		var tiles: Array = manifest.get("assets", {}).get("floor_wood", {}).get("tiles", [])
		for t in tiles:
			var cls: String = t.get("light_class", FALLBACK_LIGHT_CLASS)
			if not pools.has(cls):
				pools[cls] = []
			pools[cls].append(Vector2i(int(t.col), int(t.row)))
	if pools.is_empty():
		push_warning("PipelinePreview: manifest do piso ilegível; usando só a primeira variante do atlas.")
		pools[FALLBACK_LIGHT_CLASS] = [Vector2i.ZERO]
	return pools

func _build_arthur() -> void:
	var sheet := load_texture(ARTHUR_SHEET)
	for row in range(5):
		_arthur_frames.append(_frame_texture(sheet, row, ARTHUR_FRAME))
	_arthur = _make_character_node("Arthur", ARTHUR_START_TILE, "Novo\n64x64 @1x", 66.0)
	_arthur_sprite = Sprite2D.new()
	_arthur_sprite.name = "Sprite"
	_arthur_sprite.centered = false
	_arthur_sprite.offset = -ARTHUR_PIVOT
	_arthur.add_child(_arthur_sprite)
	_arthur.move_child(_arthur_sprite, 1)  # entre a sombra e o rótulo

func _build_old_character() -> void:
	var sheet := load_texture(OLD_SHEET)
	for row in range(5):
		_old_frames.append(_frame_texture(sheet, row, OLD_FRAME))
	_old_char = _make_character_node("AtualCharacter", OLD_TILE, "Atual\n32x32 @2x", 66.0)
	_old_sprite = Sprite2D.new()
	_old_sprite.name = "Sprite"
	_old_sprite.offset = OLD_OFFSET
	_old_sprite.scale = Vector2(OLD_SCALE, OLD_SCALE)
	_old_char.add_child(_old_sprite)
	_old_char.move_child(_old_sprite, 1)

## Nó do personagem em pé sobre o centro da tile: [sombra de contato, (sprite), rótulo].
func _make_character_node(node_name: String, tile: Vector2i, caption: String, caption_height: float) -> Node2D:
	var node := Node2D.new()
	node.name = node_name
	node.position = grid_to_world(tile)
	node.z_index = int(node.position.y) + 1
	add_child(node)
	node.add_child(_make_contact_shadow())
	node.add_child(_make_caption(caption, caption_height))
	return node

## Elipse igual à do Character.gd (raios 15 x 7.5, ligeiramente acima do pé).
func _make_contact_shadow() -> Polygon2D:
	var shadow := Polygon2D.new()
	shadow.name = "ContactShadow"
	var pts: Array[Vector2] = []
	for i in range(24):
		var a := TAU * float(i) / 24.0
		pts.append(Vector2(cos(a) * 15.0, sin(a) * 7.5))
	shadow.polygon = PackedVector2Array(pts)
	shadow.color = Color(0.05, 0.03, 0.02, 0.36)
	shadow.position = Vector2(0.0, -1.0)
	return shadow

func _make_caption(text: String, height: float) -> Label:
	var label := Label.new()
	label.name = "Caption"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_constant_override("line_spacing", 0)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 3)
	# Caixa do tamanho do texto, centrada em x sobre o pé e com a base `height` px acima dele.
	var box := label.get_combined_minimum_size()
	label.size = box
	label.position = Vector2(-box.x * 0.5, -height - box.y)
	return label

func _frame_texture(sheet: Texture2D, row: int, frame: Vector2i) -> AtlasTexture:
	var tex := AtlasTexture.new()
	tex.atlas = sheet
	tex.region = Rect2(0, row * frame.y, frame.x, frame.y)
	return tex

func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.name = "Camera2D"
	_camera.zoom = Vector2(CAMERA_ZOOM, CAMERA_ZOOM)
	_camera.position = grid_to_world(CENTER_TILE)
	add_child(_camera)

func _build_ui() -> void:
	var backdrop_layer := CanvasLayer.new()
	backdrop_layer.name = "BackdropLayer"
	backdrop_layer.layer = -10
	add_child(backdrop_layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.11, 0.10, 0.12)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_layer.add_child(backdrop)

	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)
	_facing_label = Label.new()
	_facing_label.name = "FacingLabel"
	_facing_label.position = Vector2(16, 24)
	_facing_label.size = Vector2(688, 90)
	_facing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facing_label.add_theme_font_size_override("font_size", 22)
	# Sobre o fundo escuro: sem isto herdaria a tinta do tema do projeto.
	_facing_label.add_theme_color_override("font_color", Color.WHITE)
	_facing_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_facing_label.add_theme_constant_override("outline_size", 4)
	ui.add_child(_facing_label)
	var help := Label.new()
	help.name = "HelpLabel"
	help.text = "← / → gira   |   L atual   |   F móveis   |   clique numa tile move o Arthur"
	help.position = Vector2(16, 1200)
	help.size = Vector2(688, 60)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_theme_font_size_override("font_size", 18)
	help.add_theme_color_override("font_color", Color.WHITE)
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	help.add_theme_constant_override("outline_size", 4)
	ui.add_child(help)

func _update_facing_label(row: int, flipped: bool) -> void:
	if _facing_label == null:
		return
	var name_up := facing_name().to_upper()
	var detail := "linha %d da folha" % row
	if flipped:
		detail += ", espelhada"
	_facing_label.text = "Direção: %s  (%s)" % [name_up, detail]

# ---------- captura de tela ----------

func _screenshot_and_quit(path: String) -> void:
	for i in range(SCREENSHOT_WAIT_FRAMES):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := image.save_png(path)
	if err == OK:
		print("PipelinePreview: captura salva em %s (%dx%d)" % [path, image.get_width(), image.get_height()])
	else:
		push_error("PipelinePreview: falha ao salvar captura em %s (erro %d)" % [path, err])
	get_tree().quit(0 if err == OK else 1)
