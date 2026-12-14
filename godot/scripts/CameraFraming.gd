extends RefCounted
## Para onde a câmera olha. Sem `class_name`, como PipelineAssets.

## Ponto do mundo que deve ficar no meio da janela livre. `room`: o desenho da sala;
## `view`: quanto do mundo cabe na janela. A sala que cabe num eixo fica centralizada
## nele; a que não cabe segue o personagem sem mostrar além da borda.
static func target(character: Vector2, room: Rect2, view: Vector2) -> Vector2:
	return Vector2(
		_axis(character.x, room.position.x, room.end.x, view.x),
		_axis(character.y, room.position.y, room.end.y, view.y))

static func _axis(at: float, from: float, to: float, visible: float) -> float:
	if to - from <= visible:
		return (from + to) * 0.5
	return clampf(at, from + visible * 0.5, to - visible * 0.5)
