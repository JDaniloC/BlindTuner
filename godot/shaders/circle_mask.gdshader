// Recorte da arte no medalhão do retrato: a caixa arredondada do miolo (um quadrado de cantos
// redondos, não mais um círculo). As contas são no lugar da moldura: `moved` e `zoom` desfazem o
// tremor e o salto da arte, e o recorte fica parado.
// `shift` anda só com a arte, para enquadrar o rosto dentro da janela.
shader_type canvas_item;

// O meio do miolo, a metade da largura e da altura dele, e o raio do canto.
uniform vec2 center = vec2(45.0, 45.0);
uniform vec2 half_size = vec2(45.0, 45.0);
uniform float corner = 13.0;
uniform vec2 moved = vec2(0.0, 0.0);
uniform float zoom = 1.0;
uniform vec2 shift = vec2(0.0, 0.0);

varying vec2 in_frame;

// Distância assinada a uma caixa arredondada: negativa dentro, positiva fora.
float rounded_box(vec2 p, vec2 half_extent, float r) {
	vec2 q = abs(p) - half_extent + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void vertex() {
	VERTEX += shift;
	in_frame = center + (VERTEX - center) * zoom + moved;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(-0.5, 0.5, rounded_box(in_frame - center, half_size, corner));
}
