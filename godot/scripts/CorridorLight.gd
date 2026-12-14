extends RefCounted
## Quanto cada casa do chão aparece: o caminho aceso, o resto escurecido. Não entrega
## nada de novo, porque toda casa vizinha do caminho já é fechada (SinglePath).
## Sem `class_name`, como PipelineAssets.

## Fator sobre a cor das casas fechadas, por capítulo (os cadernos são 101 em diante).
const BY_CHAPTER := { 1: 0.45, 2: 0.4, 3: 0.4 }
const DEFAULT_FACTOR := 0.55

static func factor_for(chapter: int) -> float:
	return BY_CHAPTER.get(chapter, DEFAULT_FACTOR)

## Luminância relativa média (WCAG) do piso das casas acesas ou das fechadas.
## `floor_at`: { casa: nó do piso }; `lit`: { casa: true }.
static func average_luminance(floor_at: Dictionary, lit: Dictionary, want_lit: bool) -> float:
	var total := 0.0
	var count := 0
	for cell in floor_at:
		if lit.has(cell) == want_lit:
			total += _luminance_of(floor_at[cell])
			count += 1
	return total / count if count > 0 else 0.0

static func _luminance_of(node: CanvasItem) -> float:
	var color := Color.BLACK
	if node is Polygon2D:
		color = node.color
	elif node is Sprite2D:
		color = _average_color(node.texture, Rect2i(node.region_rect))
	return (color * node.modulate).srgb_to_linear().get_luminance()

static func _average_color(texture: Texture2D, region: Rect2i) -> Color:
	var image := texture.get_image()
	var sum := Color(0, 0, 0, 0)
	var opaque := 0
	for x in range(region.position.x, region.end.x):
		for y in range(region.position.y, region.end.y):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += pixel
				opaque += 1
	return sum / opaque if opaque > 0 else Color.BLACK
