// Recorte redondo da arte no medalhão do retrato. As contas são no lugar da moldura:
// `moved` e `zoom` desfazem o tremor e o salto da arte, e o círculo fica parado.
shader_type canvas_item;

uniform vec2 center = vec2(45.0, 45.0);
uniform float radius = 45.0;
uniform vec2 moved = vec2(0.0, 0.0);
uniform float zoom = 1.0;

varying vec2 in_frame;

void vertex() {
	in_frame = center + (VERTEX - center) * zoom + moved;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(radius - 0.5, radius + 0.5, distance(in_frame, center));
}
