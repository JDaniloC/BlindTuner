// A ilustração de uma cena animada: zoom que mantém o foco parado e a luz que fecha em volta dele. Fora da arte
// fica escuro; a arte que sobe desfaz a borda de baixo, e a que não alcança as bordas da tela desfaz os lados.
// A arte tem 570 x 320 px (os 180 do meio são o que um celular mostra) e é desenhada a qualquer escala; a amostragem "sharp bilinear" mantém os blocos
// nítidos sem tremer enquanto o zoom anda. A luz cai em cinco degraus pontilhados (Bayer 4 x 4), num
// quadriculado do tamanho do px de arte, como o resto do desenho.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D arte : filter_linear;
uniform sampler2D arte_antes : filter_linear;     // a ilustração de onde se vem, na fusão
uniform float mistura = 1.0;                      // 0 é a anterior, 1 é a nova
uniform float cor_dentro = 1.0;                   // quanto de cor sobra em volta do foco (0 é sépia)
uniform float cor_fora = 1.0;                     // idem, fora dos raios da luz
uniform vec2 quadro = vec2(720.0, 1280.0);        // tamanho do Control
uniform vec2 arte_origem = vec2(0.0);             // canto da arte no quadro; no celular, os lados ficam fora da tela
uniform vec2 arte_tamanho = vec2(720.0, 1280.0);  // tamanho da arte no quadro, sem zoom
uniform vec2 foco = vec2(0.5);                    // o que fica parado no zoom, em fração da arte
uniform float zoom = 1.0;
uniform float dentro = 1.2;
uniform float fora = 1.6;
uniform float altura = 1.0;
uniform float forca = 0.0;
uniform float beirada = 0.0;                      // fração da arte que se desfaz embaixo
uniform float beirada_lados = 0.0;                // idem, de cada lado, quando a arte não chega à borda da tela
uniform float base_da_luz = 720.0;                // a largura de que os raios da luz são fração: a do desenho no celular
uniform vec3 escuro : source_color = vec3(0.031, 0.024, 0.039);

float bayer(vec2 celula) {
	const float matriz[16] = float[16](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0);
	ivec2 p = ivec2(mod(celula, 4.0));
	return (matriz[p.y * 4 + p.x] + 0.5) / 16.0;
}

void fragment() {
	vec2 tela = UV * quadro;
	vec2 foco_na_tela = arte_origem + foco * arte_tamanho;
	vec2 uv = (foco_na_tela + (tela - foco_na_tela) / zoom - arte_origem) / arte_tamanho;

	vec2 texels = vec2(textureSize(arte, 0));
	vec2 pixel = uv * texels;
	vec2 emenda = floor(pixel + 0.5);
	pixel = emenda + clamp((pixel - emenda) / max(fwidth(pixel), vec2(0.0001)), -0.5, 0.5);
	vec3 cor = textureLod(arte, pixel / texels, 0.0).rgb;
	if (mistura < 1.0) {
		cor = mix(textureLod(arte_antes, pixel / texels, 0.0).rgb, cor, mistura);
	}
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		cor = escuro;
	}

	float bloco = arte_tamanho.x / texels.x;
	vec2 celula = floor(tela / bloco);
	vec2 centro = (celula + 0.5) * bloco;
	float d = length((centro - foco_na_tela) / vec2(base_da_luz, base_da_luz * altura));
	float a = clamp((d - dentro) / max(fora - dentro, 0.0001), 0.0, 1.0);
	a = clamp(floor(a * 5.0 + bayer(celula)) / 5.0, 0.0, 1.0);
	if (cor_dentro < 1.0 || cor_fora < 1.0) {
		float cinza = dot(cor, vec3(0.299, 0.587, 0.114));
		cor = mix(min(cinza * vec3(1.10, 0.97, 0.80), vec3(1.0)), cor, mix(cor_dentro, cor_fora, a));
	}
	a *= forca;
	if (beirada > 0.0) {
		float b = clamp((uv.y - 1.0 + beirada) / beirada, 0.0, 1.0);
		a = max(a, clamp(floor(b * 5.0 + bayer(celula)) / 5.0, 0.0, 1.0));
	}
	if (beirada_lados > 0.0) {
		float l = clamp((beirada_lados - min(uv.x, 1.0 - uv.x)) / beirada_lados, 0.0, 1.0);
		a = max(a, clamp(floor(l * 5.0 + bayer(celula)) / 5.0, 0.0, 1.0));
	}

	COLOR.rgb = mix(cor, escuro, a);  // o alfa que chega fica: é por ele que a cena some no fim
}
