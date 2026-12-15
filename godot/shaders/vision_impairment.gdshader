shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec2 character_screen_uv = vec2(0.5, 0.5);
uniform float aspect_ratio = 0.5625; // Largura / Altura (ex.: 720 / 1280)
uniform float vignette_radius : hint_range(0.0, 2.0) = 1.0;
uniform float vignette_softness : hint_range(0.01, 1.0) = 0.45;
uniform float blur_amount : hint_range(0.0, 5.0) = 0.0;
uniform float desaturation : hint_range(0.0, 1.0) = 0.0;
uniform float darkness : hint_range(0.0, 1.0) = 0.0;
uniform float contour_strength : hint_range(0.0, 1.0) = 0.55;
uniform float motion_clarity : hint_range(0.0, 1.0) = 0.0;
uniform bool is_effect_enabled = true;
// Cone frontal (Ato II): ângulos em radianos, "facing" em direção de tela.
uniform bool cone_enabled = false;
uniform vec2 facing = vec2(1.0, 0.0);
uniform float cone_half_angle = 0.52;
uniform float cone_motion_boost = 0.0;
uniform float cone_softness = 0.18;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	
	if (!is_effect_enabled) {
		COLOR = texture(screen_texture, uv);
	} else {
		// Corrige o aspecto para manter o círculo de foco perfeitamente simétrico
		vec2 dist_uv = uv - character_screen_uv;
		dist_uv.x *= aspect_ratio;
		float dist_from_center = length(dist_uv);

		// Raio de acuidade visual direta ao redor do personagem:
		// Totalmente NÍTIDO perto do corpo (blur = 0.0).
		// Ao se movimentar (motion_clarity > 0.0), a percepção se expande e os objetos
		// próximos tornam-se ainda mais nítidos e num raio maior.
		float base_clarity_radius = max(0.12, vignette_radius * 0.28);
		float dynamic_clarity_radius = base_clarity_radius * (1.0 + motion_clarity * 0.65);
		float blur_transition = max(0.14, vignette_softness * 0.75);

		// Fator de desfoque periférico: 0.0 no raio próximo ao personagem, subindo suavemente até 1.0
		float blur_factor = smoothstep(dynamic_clarity_radius, dynamic_clarity_radius + blur_transition, dist_from_center);
		
		// Enquanto se move, o blur nas proximidades é atenuado para revelar detalhes com nitidez
		float effective_blur = blur_amount * blur_factor * (1.0 - motion_clarity * 0.25);

		vec4 col = vec4(0.0);
		if (effective_blur > 0.04) {
			vec2 texel = SCREEN_PIXEL_SIZE * effective_blur * 1.5;
			col += texture(screen_texture, uv + vec2(-texel.x, -texel.y)) * 0.12;
			col += texture(screen_texture, uv + vec2( texel.x, -texel.y)) * 0.12;
			col += texture(screen_texture, uv + vec2(-texel.x,  texel.y)) * 0.12;
			col += texture(screen_texture, uv + vec2( texel.x,  texel.y)) * 0.12;
			col += texture(screen_texture, uv + vec2(0.0, -texel.y * 1.4)) * 0.13;
			col += texture(screen_texture, uv + vec2(0.0,  texel.y * 1.4)) * 0.13;
			col += texture(screen_texture, uv + vec2(-texel.x * 1.4, 0.0)) * 0.13;
			col += texture(screen_texture, uv + vec2( texel.x * 1.4, 0.0)) * 0.13;
		} else {
			col = texture(screen_texture, uv);
		}

		// Perda de cor / dessaturação com leve tom sépia-quente de memória
		if (desaturation > 0.0) {
			float gray = luma(col.rgb);
			vec3 warm_memory = vec3(gray * 1.04, gray * 0.99, gray * 0.91);
			col.rgb = mix(col.rgb, warm_memory, desaturation);
		}

		// Vinheta suave de campo visual periférico (índigo-sépia em vez de preto chapado)
		float v_start = dynamic_clarity_radius * 1.25;
		float v_end = max(v_start + 0.15, vignette_radius + vignette_softness);
		float vignette = smoothstep(v_start, v_end, dist_from_center);
		vec3 fog_tint = vec3(0.06, 0.05, 0.09);
		// Limita o escurecimento para que o cenário nunca fique um breu 100% preto,
		// mantendo o piso e objetos percebidos através da névoa borrada
		float max_darkness = clamp(darkness * 0.60, 0.0, 0.68);
		col.rgb = mix(col.rgb, fog_tint, vignette * max_darkness);

		// Traço 2D de contorno de memória (preserva silhuetas ilustradas de móveis e paredes na névoa periférica)
		if (contour_strength > 0.0 && (darkness > 0.05 || blur_amount > 0.2)) {
			vec2 step_px = SCREEN_PIXEL_SIZE * 1.5;
			float l_n = luma(texture(screen_texture, uv + vec2(0.0, -step_px.y)).rgb);
			float l_s = luma(texture(screen_texture, uv + vec2(0.0,  step_px.y)).rgb);
			float l_w = luma(texture(screen_texture, uv + vec2(-step_px.x, 0.0)).rgb);
			float l_e = luma(texture(screen_texture, uv + vec2( step_px.x, 0.0)).rgb);
			float edge = clamp((abs(l_e - l_w) + abs(l_s - l_n)) * 2.4, 0.0, 1.0);
			float sketch_mask = edge * blur_factor * contour_strength * clamp(darkness + blur_amount * 0.25, 0.0, 1.0);
			vec3 sketch_ink = vec3(0.92, 0.82, 0.60);
			col.rgb = mix(col.rgb, sketch_ink, sketch_mask * 0.45);
		}

		// Cone frontal: fora do recorte à frente não se vê nada, salvo o próprio corpo.
		if (cone_enabled) {
			// O pivô de Arthur são os pés; o corpo está um pouco acima. Medidas para a câmera em 2x.
			vec2 body = dist_uv + vec2(0.0, 0.0375);
			float near = 1.0 - smoothstep(0.069, 0.094, length(body));
			float angle = acos(clamp(dot(normalize(dist_uv + vec2(0.00001)), facing), -1.0, 1.0));
			float half_angle = cone_half_angle + cone_motion_boost * motion_clarity;
			float in_cone = 1.0 - smoothstep(half_angle, half_angle + cone_softness, angle);
			col.rgb = mix(vec3(0.02, 0.018, 0.028), col.rgb, max(in_cone, near));
		}

		COLOR = col;
	}
}
