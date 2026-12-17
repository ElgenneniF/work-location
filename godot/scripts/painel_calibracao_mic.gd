extends VBoxContainer

signal calibracao_concluida

enum Estado {
	INICIO,
	PREPARO_SILENCIO,
	MEDINDO_SILENCIO,
	PREPARO_FALA,
	MEDINDO_FALA,
	CONCLUIDO,
	ERRO
}

const DURACAO_PREPARO_SILENCIO: float = 0.5
const DURACAO_MEDICAO: float = 3.0
const DURACAO_PREPARO_FALA: float = 0.8

var estado: Estado = Estado.INICIO
var tempo_etapa: float = 0.0

var amostras_silencio: PackedFloat32Array = PackedFloat32Array()
var amostras_fala: PackedFloat32Array = PackedFloat32Array()
var media_silencio_atual: float = 0.0
var desvio_silencio_atual: float = 0.0
var escala_barra: float = 0.02

var label_titulo: Label
var label_status: Label
var label_timer: Label
var barra_nivel: ProgressBar
var marcador_limiar: ColorRect
var linha_ajuste: HBoxContainer
var btn_menos_sens: Button
var label_sens_valor: Label
var btn_mais_sens: Button
var label_resumo: Label
var linha_botoes: HBoxContainer
var btn_acao_principal: Button
var btn_acao_secundaria: Button

func _ready() -> void:
	name = "PainelMicrofone"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 22)

	_montar_interface()
	_ir_para_estado(Estado.INICIO)

func abrir() -> void:
	escala_barra = 0.02
	_ir_para_estado(Estado.INICIO)

func _exit_tree() -> void:
	_definir_pausa_voz(false)

func _montar_interface() -> void:
	label_titulo = _criar_label("CALIBRAR MICROFONE", 50, Vector2(980.0, 56.0))
	add_child(label_titulo)

	label_status = _criar_label("", 32, Vector2(1020.0, 120.0))
	add_child(label_status)

	label_timer = _criar_label("", 48, Vector2(980.0, 58.0))
	label_timer.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	add_child(label_timer)

	# Barra de nível ao vivo com marcador do limiar
	var wrapper_barra := CenterContainer.new()
	wrapper_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrapper_barra)

	var container_barra := Control.new()
	container_barra.custom_minimum_size = Vector2(780.0, 38.0)
	container_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper_barra.add_child(container_barra)

	barra_nivel = ProgressBar.new()
	barra_nivel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	barra_nivel.min_value = 0.0
	barra_nivel.max_value = 1.0
	barra_nivel.value = 0.0
	barra_nivel.show_percentage = false
	barra_nivel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var estilo_fundo := StyleBoxFlat.new()
	estilo_fundo.bg_color = Color(0.14, 0.17, 0.22, 0.95)
	estilo_fundo.set_corner_radius_all(8)
	var estilo_fill := StyleBoxFlat.new()
	estilo_fill.bg_color = Color(0.25, 0.80, 0.95, 1.0)
	estilo_fill.set_corner_radius_all(8)
	barra_nivel.add_theme_stylebox_override("background", estilo_fundo)
	barra_nivel.add_theme_stylebox_override("fill", estilo_fill)
	container_barra.add_child(barra_nivel)

	marcador_limiar = ColorRect.new()
	marcador_limiar.color = Color(1.0, 0.92, 0.35, 1.0)
	marcador_limiar.anchor_top = 0.0
	marcador_limiar.anchor_bottom = 1.0
	marcador_limiar.offset_left = -2.0
	marcador_limiar.offset_right = 2.0
	marcador_limiar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container_barra.add_child(marcador_limiar)

	# Ajuste fino de sensibilidade (- / +)
	linha_ajuste = HBoxContainer.new()
	linha_ajuste.alignment = BoxContainer.ALIGNMENT_CENTER
	linha_ajuste.add_theme_constant_override("separation", 28)
	linha_ajuste.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(linha_ajuste)

	btn_menos_sens = _criar_botao("-", Vector2(110.0, 74.0))
	btn_menos_sens.pressed.connect(func() -> void: _ajustar_sens(-0.15))
	linha_ajuste.add_child(btn_menos_sens)

	label_sens_valor = _criar_label("Sensibilidade: 100%", 32, Vector2(400.0, 56.0))
	linha_ajuste.add_child(label_sens_valor)

	btn_mais_sens = _criar_botao("+", Vector2(110.0, 74.0))
	btn_mais_sens.pressed.connect(func() -> void: _ajustar_sens(0.15))
	linha_ajuste.add_child(btn_mais_sens)

	label_resumo = _criar_label("", 26, Vector2(1020.0, 48.0))
	label_resumo.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86))
	add_child(label_resumo)

	# Botões principais
	linha_botoes = HBoxContainer.new()
	linha_botoes.alignment = BoxContainer.ALIGNMENT_CENTER
	linha_botoes.add_theme_constant_override("separation", 32)
	linha_botoes.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(linha_botoes)

	btn_acao_secundaria = _criar_botao("Pular", Vector2(300.0, 78.0))
	btn_acao_secundaria.pressed.connect(_on_secundaria_pressed)
	linha_botoes.add_child(btn_acao_secundaria)

	btn_acao_principal = _criar_botao("Iniciar", Vector2(360.0, 78.0))
	btn_acao_principal.pressed.connect(_on_principal_pressed)
	linha_botoes.add_child(btn_acao_principal)

func _criar_label(texto: String, tamanho_fonte: int, tamanho_min: Vector2) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = tamanho_min
	lbl.add_theme_font_size_override("font_size", tamanho_fonte)
	return lbl

func _criar_botao(texto: String, tamanho_min: Vector2) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.custom_minimum_size = tamanho_min
	btn.add_theme_font_size_override("font_size", 32)
	return btn

func _obter_sonar() -> Node:
	return get_tree().get_first_node_in_group("gerenciador_sonar")

func _definir_pausa_voz(pausar: bool) -> void:
	var sonar: Node = _obter_sonar()
	if sonar:
		sonar.set("pausar_pulsos_voz", pausar)

func _ir_para_estado(novo_estado: Estado) -> void:
	estado = novo_estado
	tempo_etapa = 0.0

	match estado:
		Estado.INICIO:
			_definir_pausa_voz(false)
			label_status.text = "Vamos ajustar o microfone em 2 passos:\n1) Fique quieto por 3 s   •   2) Fale normalmente por 3 s"
			label_timer.text = ""
			label_resumo.text = "A linha amarela indica a partir de onde sua voz dispara ondas."
			linha_ajuste.visible = false
			btn_acao_principal.text = "Iniciar Calibração"
			btn_acao_principal.visible = true
			btn_acao_secundaria.text = "Pular"
			btn_acao_secundaria.visible = true

		Estado.PREPARO_SILENCIO:
			_definir_pausa_voz(true)
			amostras_silencio.clear()
			amostras_fala.clear()
			label_status.text = "Fique em silêncio... prepare-se"
			label_timer.text = "3.0 s"
			label_resumo.text = ""
			linha_ajuste.visible = false
			btn_acao_principal.visible = false
			btn_acao_secundaria.visible = false

		Estado.MEDINDO_SILENCIO:
			_definir_pausa_voz(true)
			label_status.text = "Fique em silêncio (medindo ruído do ambiente)..."
			label_timer.text = "3.0 s"

		Estado.PREPARO_FALA:
			_definir_pausa_voz(true)
			label_status.text = "Agora fale normalmente (ex: conte de 1 até 5)..."
			label_timer.text = "Prepare-se"

		Estado.MEDINDO_FALA:
			_definir_pausa_voz(true)
			label_status.text = "Fale normalmente agora..."
			label_timer.text = "3.0 s"

		Estado.CONCLUIDO:
			_definir_pausa_voz(false)
			label_status.text = "Microfone calibrado!\nFale para testar ou ajuste a sensibilidade abaixo."
			label_timer.text = ""
			linha_ajuste.visible = true
			btn_acao_principal.text = "Continuar"
			btn_acao_principal.visible = true
			btn_acao_secundaria.text = "Recalibrar"
			btn_acao_secundaria.visible = true
			_atualizar_texto_sensibilidade()

		Estado.ERRO:
			_definir_pausa_voz(false)
			label_timer.text = ""
			label_resumo.text = "Confira se o microfone não está mudo e tente novamente."
			linha_ajuste.visible = false
			btn_acao_principal.text = "Tentar Novamente"
			btn_acao_principal.visible = true
			btn_acao_secundaria.text = "Usar Padrão"
			btn_acao_secundaria.visible = true

func _process(delta: float) -> void:
	if not visible:
		return

	var sonar: Node = _obter_sonar()
	if not sonar:
		return

	var energia: float = float(sonar.call("obter_energia_microfone"))
	var limiar: float = float(sonar.get("limiar_microfone"))

	# Atualiza a escala da barra ao vivo de forma suave
	var alvo_escala: float = maxf(energia * 1.35, limiar * 2.4)
	if alvo_escala > escala_barra:
		escala_barra = alvo_escala
	barra_nivel.max_value = maxf(escala_barra, 0.005)
	barra_nivel.value = clampf(energia, 0.0, barra_nivel.max_value)

	var frac_limiar: float = clampf(limiar / maxf(barra_nivel.max_value, 0.0001), 0.0, 1.0)
	marcador_limiar.anchor_left = frac_limiar
	marcador_limiar.anchor_right = frac_limiar

	# Muda a cor da barra quando passa do limiar
	var estilo_fill := barra_nivel.get_theme_stylebox("fill") as StyleBoxFlat
	if estilo_fill:
		estilo_fill.bg_color = Color(0.25, 0.95, 0.55, 1.0) if energia > limiar else Color(0.25, 0.72, 0.92, 1.0)

	# Máquina de estados da calibração
	match estado:
		Estado.PREPARO_SILENCIO:
			tempo_etapa += delta
			if tempo_etapa >= DURACAO_PREPARO_SILENCIO:
				_ir_para_estado(Estado.MEDINDO_SILENCIO)

		Estado.MEDINDO_SILENCIO:
			tempo_etapa += delta
			amostras_silencio.append(energia)
			var restante_sil: float = maxf(DURACAO_MEDICAO - tempo_etapa, 0.0)
			label_timer.text = "%.1f s" % restante_sil
			if tempo_etapa >= DURACAO_MEDICAO:
				media_silencio_atual = _calcular_media(amostras_silencio)
				desvio_silencio_atual = _calcular_desvio_padrao(amostras_silencio, media_silencio_atual)
				_ir_para_estado(Estado.PREPARO_FALA)

		Estado.PREPARO_FALA:
			tempo_etapa += delta
			if tempo_etapa >= DURACAO_PREPARO_FALA:
				_ir_para_estado(Estado.MEDINDO_FALA)

		Estado.MEDINDO_FALA:
			tempo_etapa += delta
			amostras_fala.append(energia)
			var restante_fala: float = maxf(DURACAO_MEDICAO - tempo_etapa, 0.0)
			label_timer.text = "%.1f s" % restante_fala
			if tempo_etapa >= DURACAO_MEDICAO:
				_finalizar_calibracao(sonar)

func _finalizar_calibracao(sonar: Node) -> void:
	if amostras_silencio.is_empty() or amostras_fala.is_empty():
		label_status.text = "Não foi possível ler amostras do microfone."
		_ir_para_estado(Estado.ERRO)
		return

	var piso_ativo: float = maxf(
		media_silencio_atual + maxf(desvio_silencio_atual * 2.0, 0.0002),
		media_silencio_atual * 1.25
	)

	var amostras_ativas: PackedFloat32Array = PackedFloat32Array()
	var pico_fala: float = 0.0
	for v: float in amostras_fala:
		if v > pico_fala:
			pico_fala = v
		if v >= piso_ativo:
			amostras_ativas.append(v)

	# Ignora pequenas pausas/respirações entre as palavras quando há fala ativa suficiente
	var media_fala_final: float = _calcular_media(amostras_ativas) if amostras_ativas.size() >= 3 else _calcular_media(amostras_fala)

	var resultado: Dictionary = sonar.call(
		"aplicar_calibracao_microfone",
		media_silencio_atual,
		desvio_silencio_atual,
		media_fala_final,
		pico_fala
	)

	if not bool(resultado.get("sucesso", false)):
		label_status.text = str(resultado.get("motivo", "Falha na calibração."))
		_ir_para_estado(Estado.ERRO)
		return

	var limiar_res: float = float(resultado.get("limiar", 0.002))
	escala_barra = maxf(maxf(media_fala_final * 1.4, limiar_res * 2.5), 0.005)
	label_resumo.text = "Silêncio: %.4f  |  Limiar: %.4f  |  Fala média: %.4f" % [
		media_silencio_atual,
		limiar_res,
		media_fala_final
	]
	_ir_para_estado(Estado.CONCLUIDO)

func _ajustar_sens(delta_mult: float) -> void:
	var sonar: Node = _obter_sonar()
	if not sonar:
		return
	sonar.call("ajustar_sensibilidade_usuario", delta_mult)
	_atualizar_texto_sensibilidade()

func _atualizar_texto_sensibilidade() -> void:
	var sonar: Node = _obter_sonar()
	if not sonar:
		return
	var mult: float = float(sonar.get("multiplicador_sensibilidade"))
	var limiar: float = float(sonar.get("limiar_microfone"))
	var ruido: float = float(sonar.get("ruido_base_calibrado"))
	var fala: float = float(sonar.get("energia_fala_calibrada"))
	label_sens_valor.text = "Sensibilidade: %d%%" % roundi(mult * 100.0)
	label_resumo.text = "Silêncio: %.4f  |  Limiar: %.4f  |  Fala média: %.4f" % [ruido, limiar, fala]

func _on_principal_pressed() -> void:
	if estado == Estado.CONCLUIDO:
		_definir_pausa_voz(false)
		calibracao_concluida.emit()
		return

	var sonar: Node = _obter_sonar()
	if not sonar or not bool(sonar.call("microfone_esta_pronto")):
		label_status.text = "Microfone ainda não está ativo ou sem permissão."
		_ir_para_estado(Estado.ERRO)
		return

	_ir_para_estado(Estado.PREPARO_SILENCIO)

func _on_secundaria_pressed() -> void:
	if estado == Estado.CONCLUIDO:
		_ir_para_estado(Estado.PREPARO_SILENCIO)
	else:
		_definir_pausa_voz(false)
		calibracao_concluida.emit()

func _calcular_media(valores: PackedFloat32Array) -> float:
	if valores.is_empty():
		return 0.0
	var soma: float = 0.0
	for v: float in valores:
		soma += v
	return soma / float(valores.size())

func _calcular_desvio_padrao(valores: PackedFloat32Array, media: float) -> float:
	if valores.size() < 2:
		return 0.0
	var soma_quad: float = 0.0
	for v: float in valores:
		var diff: float = v - media
		soma_quad += diff * diff
	return sqrt(soma_quad / float(valores.size()))
