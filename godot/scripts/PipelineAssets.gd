extends RefCounted
## Utilitários compartilhados para ler o manifest.json, o atlas de piso e os
## móveis gerados pelo pixelpipe (godot/assets/sprites/pipeline/).
## Sem `class_name` de propósito para manter compatibilidade com `preload` no GUT.

const PIPELINE_BASE := "res://assets/sprites/pipeline/"
const MANIFEST_PATH := PIPELINE_BASE + "manifest.json"
const FLOOR_ATLAS_PATH := PIPELINE_BASE + "tilemap/floor_wood_atlas_64x32.png"
const TILE_WIDTH := 64
const TILE_HEIGHT := 32
const FALLBACK_LIGHT_CLASS := "mid"


static func load_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	return parsed if parsed is Dictionary else {}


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


## { "dark": [Vector2i(col, row), ...], "mid": [...], "light": [...] } a partir do manifest.
static func floor_pools_from_manifest(manifest: Dictionary) -> Dictionary:
	var pools := {}
	var tiles: Array = manifest.get("assets", {}).get("floor_wood", {}).get("tiles", [])
	for t in tiles:
		var cls: String = t.get("light_class", FALLBACK_LIGHT_CLASS)
		if not pools.has(cls):
			pools[cls] = []
		pools[cls].append(Vector2i(int(t.col), int(t.row)))
	if pools.is_empty():
		pools[FALLBACK_LIGHT_CLASS] = [Vector2i.ZERO]
	return pools


## Variante do piso (coluna, linha no atlas) para a tile (x, y): hash determinístico.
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


## Metadados de um prop do manifest (`path`, `size`, `pivot`, `footprint`).
static func prop_info(prop_id: String, manifest: Dictionary) -> Dictionary:
	var entry: Dictionary = manifest.get("assets", {}).get(prop_id, {})
	var out: Dictionary = entry.get("output", {})
	var piv: Dictionary = entry.get("pivot", {})
	var size := Vector2i(int(out.get("w", 0)), int(out.get("h", 0)))
	var pivot := Vector2(
		float(piv.get("x", size.x * 0.5)),
		float(piv.get("y", maxi(size.y - 1, 0)))
	)
	var footprint := Vector2i(1, 1)
	var fp_raw: Variant = entry.get("footprint", null)
	if fp_raw is Array and fp_raw.size() >= 2:
		footprint = Vector2i(maxi(int(fp_raw[0]), 1), maxi(int(fp_raw[1]), 1))
	return {
		"path": PIPELINE_BASE + String(out.get("path", "")),
		"size": size,
		"pivot": pivot,
		"footprint": footprint,
	}


static func footprint_world_center(origin: Vector2i, footprint: Vector2i, grid_to_world_fn: Callable) -> Vector2:
	var far := origin + footprint - Vector2i.ONE
	return (grid_to_world_fn.call(origin) + grid_to_world_fn.call(far)) * 0.5


static func footprint_z_index(origin: Vector2i, footprint: Vector2i, grid_to_world_fn: Callable) -> int:
	var far := origin + footprint - Vector2i.ONE
	return int(grid_to_world_fn.call(far).y)


static func make_prop_sprite(texture: Texture2D, pivot: Vector2, world_center: Vector2, z_idx: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.offset = -pivot
	sprite.position = world_center
	sprite.z_index = z_idx
	return sprite


static func make_contact_shadow(world_pos: Vector2, rx: float, ry: float, z_idx: int, alpha: float = 0.30) -> Polygon2D:
	var sh := Polygon2D.new()
	var pts: Array[Vector2] = []
	for i in range(20):
		var a := TAU * float(i) / 20.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	sh.polygon = PackedVector2Array(pts)
	sh.color = Color(0.05, 0.03, 0.02, alpha)
	sh.position = world_pos
	sh.z_index = z_idx
	return sh
