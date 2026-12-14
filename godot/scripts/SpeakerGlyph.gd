extends RefCounted
## O alto-falante com duas ondas, desenhado em código: a fonte do motor não traz o sinal.
## Aparece no selo OUÇA da pílula, no "Ouvir de novo" e no miolo da roda. Sem class_name
## (usar por preload).

## Desenha no quadrado `rect` de `canvas`, chamado de dentro do desenho dele.
static func draw(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	var unit := rect.size.y / 48.0  # as coordenadas abaixo são de um quadro de 48
	var horn := PackedVector2Array([Vector2(5, 18), Vector2(14, 18), Vector2(25, 9),
		Vector2(25, 39), Vector2(14, 30), Vector2(5, 30)])
	for i in horn.size():
		horn[i] = rect.position + horn[i] * unit
	canvas.draw_colored_polygon(horn, color)
	for wave: Array in [[Vector2(31, 17), Vector2(37, 24), Vector2(31, 31)],
			[Vector2(36, 11), Vector2(47, 24), Vector2(36, 37)]]:
		var points := PackedVector2Array()
		for k in range(9):
			var t := k / 8.0
			var a: Vector2 = wave[0].lerp(wave[1], t)
			var b: Vector2 = wave[1].lerp(wave[2], t)
			points.append(rect.position + a.lerp(b, t) * unit)
		canvas.draw_polyline(points, color, 4.2 * unit, true)
