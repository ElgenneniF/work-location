shader_type spatial;
render_mode unshaded;

const int MAX_ONDAS = 8;

uniform vec4 sonar_pos_raio[8]; // xyz = origem, w = raio
uniform vec4 sonar_dados[8];    // x = intensidade, y = espessura

uniform vec4 cor_onda : source_color = vec4(0.1, 0.85, 1.0, 1.0);
uniform float multiplicador_rastro : hint_range(0.5, 6.0) = 2.2;
uniform float escala_grade = 2.0;

void fragment() {
	vec3 pos_mundo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	
	vec3 g = abs(fract(pos_mundo * escala_grade) - 0.5);
	float linha_x = smoothstep(0.46, 0.5, g.x);
	float linha_y = smoothstep(0.46, 0.5, g.y);
	float linha_z = smoothstep(0.46, 0.5, g.z);
	float grade = max(max(linha_x, linha_y), linha_z) * 0.6;
	float detalhe_superficie = 0.25 + fresnel + grade;
	
	float mascara_total = 0.0;
	
	for (int i = 0; i < MAX_ONDAS; i++) {
		float intensidade = sonar_dados[i].x;
		float ativa = step(0.001, intensidade);
		float espessura = max(sonar_dados[i].y, 0.04);
		
		float dist = distance(pos_mundo, sonar_pos_raio[i].xyz);
		float diferenca = sonar_pos_raio[i].w - dist;
		
		float anel = smoothstep(espessura, 0.0, abs(diferenca));
		
		float tamanho_rastro = max(espessura * multiplicador_rastro, 0.04);
		float dentro_rastro = step(0.0, diferenca) * step(diferenca, tamanho_rastro);
		float rastro = (1.0 - clamp(diferenca / tamanho_rastro, 0.0, 1.0)) * dentro_rastro;
		
		mascara_total += (anel + rastro * detalhe_superficie) * intensidade * ativa;
	}
	
	ALBEDO = cor_onda.rgb * clamp(mascara_total, 0.0, 1.5);
}