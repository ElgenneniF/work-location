shader_type spatial;
render_mode unshaded;

const int MAX_SLOTS_SONAR = 64; // 8 emissores x 8 ondas cada

uniform int total_ondas_ativas = 0;
uniform vec4 sonar_pos_raio[64];
uniform vec4 sonar_dados[64];

uniform vec4 cor_onda : source_color = vec4(0.85, 0.97, 1.0, 1.0); // Branco-ciano mais clean
uniform float largura_linha : hint_range(0.005, 0.12) = 0.025;     // Espessura nítida da linha frontal
uniform float suavidade_borda : hint_range(0.5, 3.0) = 1.2;        // Apenas anti-aliasing (menor = mais seco)
uniform float multiplicador_rastro : hint_range(0.5, 8.0) = 3.0;   // Quanto tempo o contorno fica visível atrás da linha

uniform float forca_quinas : hint_range(0.0, 2.0) = 1.1;           // Destaca cantos de paredes, mesas e caixas
uniform float forca_silhueta : hint_range(0.0, 2.0) = 0.85;        // Contorno em objetos redondos/orgânicos
uniform float preenchimento_base : hint_range(0.0, 0.2) = 0.0;     // 0.0 = preto absoluto (zero névoa)

void fragment() {
	vec3 pos_mundo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// 1. Detecção nítida de quinas/arestas da geometria (paredes, degraus, móveis)
	float variacao_normal = length(fwidth(NORMAL));
	float quinas = smoothstep(0.12, 0.35, variacao_normal) * forca_quinas;

	// 2. Contorno de silhueta recortado (para objetos curvos como bolas, canecas, pilares)
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float silhueta = smoothstep(0.52, 0.22, ndotv) * forca_silhueta;

	// Combina apenas linhas de contorno (sem mancha borrada no meio das faces)
	float contorno_limpo = clamp(max(quinas, silhueta) + preenchimento_base, 0.0, 1.2);

	float mascara_linha = 0.0;
	float mascara_contorno = 0.0;
	int limite = min(total_ondas_ativas, MAX_SLOTS_SONAR);

	for (int i = 0; i < limite; i++) {
		float intensidade = sonar_dados[i].x;
		if (intensidade <= 0.001) continue;

		float espessura_onda = max(sonar_dados[i].y, 0.04);
		float tamanho_rastro = max(espessura_onda * multiplicador_rastro, 0.25);

		float dist = distance(pos_mundo, sonar_pos_raio[i].xyz);
		float diferenca = sonar_pos_raio[i].w - dist;

		// Largura da linha frontal escala levemente com o tom (grave = um pouco mais grossa, agudo = bem fina)
		float meia_largura = largura_linha * clamp(espessura_onda * 2.5, 0.6, 2.2);
		float aa = max(fwidth(diferenca) * suavidade_borda, 0.002);

		if (diferenca < -(meia_largura + aa) || diferenca > tamanho_rastro) continue;

		// Linha frontal sólida e recortada (sem blur)
		float linha = 1.0 - smoothstep(meia_largura, meia_largura + aa, abs(diferenca));

		// Janela atrás da linha que revela apenas os contornos dos objetos e apaga suavemente
		float dentro_rastro = step(0.0, diferenca);
		float fade_rastro = pow(1.0 - clamp(diferenca / tamanho_rastro, 0.0, 1.0), 1.6) * dentro_rastro;

		mascara_linha += linha * intensidade;
		mascara_contorno += fade_rastro * contorno_limpo * intensidade;
	}

	float brilho_final = clamp(mascara_linha + mascara_contorno, 0.0, 1.35);
	ALBEDO = cor_onda.rgb * brilho_final;
}