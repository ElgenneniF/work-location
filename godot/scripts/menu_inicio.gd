extends Control

enum TipoDesafio {
	NENHUM,
	ANDAR_E_OLHAR,
	AGACHAR_E_CORRER,
	PEGAR_E_SOLTAR,
	ECOLOCALIZACAO
}

@export_file("*.tscn") var cena_escritorio: String = "res://escritorio.tscn"

@export_group("Tutorial de Controles")
@export var incluir_tutorial_controles: bool = true
@export var exigir_movimentos_tutorial: bool = true
@export var avancar_automatico_ao_concluir: bool = false
@export var atraso_avanco_automatico: float = 0.85
@export var distancia_andar_min: float = 0.8
@export var angulo_giro_min_graus: float = 35.0
@export var distancia_correr_min: float = 0.35
@export_multiline var tutorial_vr: Array[String] = [
	"CONTROLES — ANDAR E OLHAR\n\nAnalógico Esquerdo: Andar na direção do olhar\nGirar o corpo/cabeça: Mudar de direção",
	"CONTROLES — AGACHAR E CORRER\n\nBotão A ou X: Agachar / levantar\nBotão B ou Y (segurar e andar): Correr",
	"CONTROLES — PEGAR OBJETOS\n\nBotão Lateral (Grip) ou Gatilho: Segurar objeto\nSolte o botão: Largar ou arremessar",
	"CONTROLES — ECOLOCALIZAÇÃO\n\nFale no microfone, bata palmas juntando as mãos ou bata objetos para enxergar pelo som"
]

@export_group("Mensagens do Slider de Introdução")
@export_multiline var mensagens: Array[String] = [
	"A luz do escritório caiu",
	"Ache um martelo pelo escritório",
	"Vá para a sala de manutenção",
	"Repare o gerador usando o martelo"
]

@export_group("Referências da Interface")
@export var painel_inicio: Control
@export var painel_altura: Control
@export var painel_slider: Control

@export var btn_jogar: Button
@export var btn_sair: Button

@export var label_altura_valor: Label
@export var btn_diminuir_altura: Button
@export var btn_aumentar_altura: Button
@export var btn_confirmar_altura: Button

@export var label_mensagem: Label
@export var label_contador: Label
@export var btn_anterior: Button
@export var btn_proximo: Button

const PainelCalibracaoMicScript = preload("res://scripts/painel_calibracao_mic.gd")
var painel_microfone: VBoxContainer
var guia_controles: GuiaControles

var camera_vr: XRCamera3D
var xr_origin: XROrigin3D
var player_ref: Node3D
var maos_vr: Array[XRController3D] = []
var gerenciador_sonar: Node
var som_palma_ref: AudioStreamPlayer3D

var em_vr: bool = false
var altura_escolhida: float = 1.65
var ajuste_manual: float = 0.0
var slides_ativos: Array[String] = []
var desafios_ativos: Array[int] = []
var slides_concluidos: Array[bool] = []
var indice_mensagem: int = 0
var tween_texto: Tween

# Estado de rastreamento do desafio atual
var tempo_no_slide: float = 0.0
var ultimo_texto_exibido: String = ""
var avanco_agendado: bool = false

# 1. Andar e olhar
var fez_andar: bool = false
var fez_girar: bool = false
var ancora_andar: Vector2 = Vector2.ZERO
var distancia_andada: float = 0.0
var yaw_ancora: float = 0.0
var giro_acumulado_rad: float = 0.0

# 2. Agachar e correr
var fez_agachar: bool = false
var fez_correr: bool = false
var estava_correndo_ant: bool = false
var ancora_correr: Vector2 = Vector2.ZERO
var distancia_correndo: float = 0.0

# 3. Pegar e soltar
var fez_pegar: bool = false
var fez_soltar: bool = false

# 4. Ecolocalização
var fez_sonar: bool = false
var detalhe_sonar: String = ""
var raios_sonar_ant: PackedFloat32Array = PackedFloat32Array()
var intensidades_sonar_ant: PackedFloat32Array = PackedFloat32Array()
var tempo_pulso_sonar_ant: float = -1.0
var som_palma_tocando_ant: bool = false

# Carregamento assíncrono do escritório
var pre_carregando: bool = false
var aguardando_entrar: bool = false
var transicionando: bool = false
var cena_pronta: PackedScene = null
var progresso_carga: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	em_vr = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	_atualizar_referencias_cena()

	if not painel_inicio: painel_inicio = find_child("PainelInicio", true, false) as Control
	if not painel_altura: painel_altura = find_child("PainelAltura", true, false) as Control
	if not painel_slider: painel_slider = find_child("PainelSlider", true, false) as Control

	_mapear_controles_automaticamente()
	_aplicar_layout_e_tamanhos()

	painel_microfone = PainelCalibracaoMicScript.new()
	add_child(painel_microfone)
	painel_microfone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	painel_microfone.offset_left = 80.0
	painel_microfone.offset_top = 64.0
	painel_microfone.offset_right = -80.0
	painel_microfone.offset_bottom = -64.0
	if not painel_microfone.is_connected("calibracao_concluida", _ir_para_slider):
		painel_microfone.connect("calibracao_concluida", _ir_para_slider)

	if btn_jogar and not btn_jogar.pressed.is_connected(_on_jogar_pressed):
		btn_jogar.pressed.connect(_on_jogar_pressed)
	if btn_sair and not btn_sair.pressed.is_connected(_on_sair_pressed):
		btn_sair.pressed.connect(_on_sair_pressed)

	if btn_diminuir_altura:
		btn_diminuir_altura.pressed.connect(func() -> void: _ajustar_altura(-0.05))
	if btn_aumentar_altura:
		btn_aumentar_altura.pressed.connect(func() -> void: _ajustar_altura(0.05))
	if btn_confirmar_altura and not btn_confirmar_altura.pressed.is_connected(_on_confirmar_altura_pressed):
		btn_confirmar_altura.pressed.connect(_on_confirmar_altura_pressed)

	if btn_anterior and not btn_anterior.pressed.is_connected(_on_anterior_pressed):
		btn_anterior.pressed.connect(_on_anterior_pressed)
	if btn_proximo and not btn_proximo.pressed.is_connected(_on_proximo_pressed):
		btn_proximo.pressed.connect(_on_proximo_pressed)

	_mostrar_etapa(painel_inicio)
	_iniciar_carregamento_assincrono()

func _atualizar_referencias_cena() -> void:
	var raiz: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	if not is_instance_valid(camera_vr):
		camera_vr = raiz.find_child("XRCamera3D", true, false) as XRCamera3D
	if not is_instance_valid(xr_origin):
		xr_origin = raiz.find_child("XROrigin3D", true, false) as XROrigin3D
	if not is_instance_valid(player_ref):
		player_ref = raiz.find_child("Player", true, false) as Node3D

	maos_vr.clear()
	for no: Node in raiz.find_children("*", "XRController3D", true, false):
		var ctrl := no as XRController3D
		if ctrl:
			maos_vr.append(ctrl)
			if not is_instance_valid(som_palma_ref):
				var sp := ctrl.get_node_or_null("SomPalma") as AudioStreamPlayer3D
				if sp:
					som_palma_ref = sp

	if not is_instance_valid(gerenciador_sonar):
		gerenciador_sonar = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not is_instance_valid(gerenciador_sonar):
		gerenciador_sonar = raiz.find_child("GerenciadorSonar", true, false)

func _iniciar_carregamento_assincrono() -> void:
	if cena_escritorio == "" or not ResourceLoader.exists(cena_escritorio):
		return
	var erro: Error = ResourceLoader.load_threaded_request(cena_escritorio)
	if erro == OK:
		pre_carregando = true

func _mapear_controles_automaticamente() -> void:
	if not btn_jogar: btn_jogar = find_child("BtnJogar", true, false) as Button
	if not btn_sair: btn_sair = find_child("BtnSair", true, false) as Button

	if painel_inicio and (not btn_jogar or not btn_sair):
		var botoes_ini: Array[Node] = painel_inicio.find_children("*", "Button", true, false)
		for b_node: Node in botoes_ini:
			var b := b_node as Button
			var txt: String = b.text.to_lower()
			if not btn_jogar and (txt.contains("jogar") or txt.contains("play") or txt.contains("iniciar")):
				btn_jogar = b
			elif not btn_sair and (txt.contains("sair") or txt.contains("exit") or txt.contains("fechar")):
				btn_sair = b
		if not btn_jogar and botoes_ini.size() >= 1:
			btn_jogar = botoes_ini[0] as Button
		if not btn_sair and botoes_ini.size() >= 2:
			btn_sair = botoes_ini[1] as Button

	if not label_altura_valor: label_altura_valor = find_child("LabelAlturaValor", true, false) as Label
	if not btn_diminuir_altura: btn_diminuir_altura = find_child("BtnDiminuirAltura", true, false) as Button
	if not btn_aumentar_altura: btn_aumentar_altura = find_child("BtnAumentarAltura", true, false) as Button
	if not btn_confirmar_altura: btn_confirmar_altura = find_child("BtnConfirmarAltura", true, false) as Button

	if painel_altura:
		var botoes_alt: Array[Node] = painel_altura.find_children("*", "Button", true, false)
		for b_node: Node in botoes_alt:
			var b := b_node as Button
			var txt: String = b.text.strip_edges().to_lower()
			if not btn_diminuir_altura and txt == "-":
				btn_diminuir_altura = b
			elif not btn_aumentar_altura and txt == "+":
				btn_aumentar_altura = b
			elif not btn_confirmar_altura and (txt.contains("confirmar") or txt.contains("ok") or txt.contains("próximo")):
				btn_confirmar_altura = b

		if not label_altura_valor:
			for l_node: Node in painel_altura.find_children("*", "Label", true, false):
				var l := l_node as Label
				if l.text.contains("m") or l.text.contains("1."):
					label_altura_valor = l
					break

	if not label_mensagem: label_mensagem = find_child("LabelMensagem", true, false) as Label
	if not label_contador: label_contador = find_child("LabelContador", true, false) as Label
	if not btn_anterior: btn_anterior = find_child("BtnAnterior", true, false) as Button
	if not btn_proximo: btn_proximo = find_child("BtnProximo", true, false) as Button

	if painel_slider:
		var botoes_sld: Array[Node] = painel_slider.find_children("*", "Button", true, false)
		for b_node: Node in botoes_sld:
			var b := b_node as Button
			var txt: String = b.text.to_lower()
			if not btn_anterior and (txt.contains("anterior") or txt.contains("voltar")):
				btn_anterior = b
			elif not btn_proximo and (txt.contains("próximo") or txt.contains("proximo") or txt.contains("começar") or txt.contains("avancar")):
				btn_proximo = b
		if not btn_anterior and botoes_sld.size() >= 2:
			btn_anterior = botoes_sld[0] as Button
		if not btn_proximo and botoes_sld.size() >= 1:
			btn_proximo = botoes_sld[botoes_sld.size() - 1] as Button

		if not label_mensagem:
			var labels_sld: Array[Node] = painel_slider.find_children("*", "Label", true, false)
			if labels_sld.size() >= 1:
				label_mensagem = labels_sld[0] as Label
			if not label_contador and labels_sld.size() >= 2:
				label_contador = labels_sld[1] as Label

func _aplicar_layout_e_tamanhos() -> void:
	# Remove o fundo cinza/chapado antigo se existir
	var fundo_antigo := get_node_or_null("FundoPainel")
	if fundo_antigo:
		fundo_antigo.queue_free()

	theme = EstiloSonar.criar_tema(EstiloSonar.COR_CIANO)
	EstiloSonar.adicionar_fundo_cartao(self, EstiloSonar.COR_CIANO)

	for painel: Control in [painel_inicio, painel_altura, painel_slider]:
		if not painel:
			continue
		painel.mouse_filter = Control.MOUSE_FILTER_PASS
		painel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		painel.offset_left = 72.0
		painel.offset_top = 54.0
		painel.offset_right = -72.0
		painel.offset_bottom = -54.0
		if painel is BoxContainer:
			(painel as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
			painel.add_theme_constant_override("separation", 18)

	for hbox_node: Node in find_children("*", "HBoxContainer", true, false):
		var hbox := hbox_node as HBoxContainer
		hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 28)

	for lbl_node: Node in find_children("*", "Label", true, false):
		var lbl := lbl_node as Label
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if lbl == label_mensagem:
			# Sem LabelSettings aqui para preservar a troca dinâmica de cor verde/padrão
			lbl.custom_minimum_size = Vector2(1020.0, 210.0)
			lbl.add_theme_font_size_override("font_size", 26)
		elif lbl == label_contador:
			lbl.custom_minimum_size = Vector2(400.0, 36.0)
			EstiloSonar.estilizar_subtitulo(lbl, 22)
		elif lbl.name.to_lower().contains("titulo"):
			lbl.custom_minimum_size = Vector2(960.0, 74.0)
			EstiloSonar.estilizar_titulo(lbl, EstiloSonar.COR_CIANO, 58)
		elif lbl == label_altura_valor:
			lbl.custom_minimum_size = Vector2(360.0, 74.0)
			EstiloSonar.estilizar_titulo(lbl, EstiloSonar.COR_CIANO, 54)
		else:
			lbl.custom_minimum_size = Vector2(960.0, 44.0)
			lbl.add_theme_font_size_override("font_size", 28)

	for btn_node: Node in find_children("*", "Button", true, false):
		var btn := btn_node as Button
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.add_theme_font_size_override("font_size", 28)
		var eh_ajuste: bool = (btn == btn_diminuir_altura or btn == btn_aumentar_altura)
		btn.custom_minimum_size = Vector2(110.0, 76.0) if eh_ajuste else Vector2(400.0, 74.0)

	if btn_jogar:
		EstiloSonar.estilizar_botao_principal(btn_jogar, EstiloSonar.COR_CIANO)
		btn_jogar.add_theme_font_size_override("font_size", 30)
	if btn_confirmar_altura:
		EstiloSonar.estilizar_botao_principal(btn_confirmar_altura, EstiloSonar.COR_CIANO)
		btn_confirmar_altura.add_theme_font_size_override("font_size", 30)

	# Cria o diagrama visual animado dentro do PainelSlider, logo acima de LabelMensagem
	if painel_slider and not is_instance_valid(guia_controles):
		var existente := painel_slider.find_child("GuiaControles", true, false) as GuiaControles
		if existente:
			guia_controles = existente
		else:
			guia_controles = GuiaControles.new()
			guia_controles.name = "GuiaControles"
			guia_controles.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			if label_mensagem and label_mensagem.get_parent() is BoxContainer:
				var pai := label_mensagem.get_parent()
				pai.add_child(guia_controles)
				pai.move_child(guia_controles, label_mensagem.get_index())
			else:
				painel_slider.add_child(guia_controles)
				painel_slider.move_child(guia_controles, 0)
		guia_controles.definir_modo_vr(em_vr)
		guia_controles.visible = false

func _process(delta: float) -> void:
	if painel_altura and painel_altura.visible:
		if em_vr and is_instance_valid(camera_vr) and camera_vr.position.y > 0.4:
			altura_escolhida = clampf(camera_vr.position.y + ajuste_manual, 1.0, 2.3)
		else:
			altura_escolhida = clampf(1.65 + ajuste_manual, 1.0, 2.3)

		if label_altura_valor:
			label_altura_valor.text = "%.2f m" % altura_escolhida

	if painel_slider and painel_slider.visible and not aguardando_entrar and not transicionando:
		_processar_desafio_atual(delta)

	if pre_carregando:
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(cena_escritorio, progresso_carga)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if aguardando_entrar and label_mensagem and not progresso_carga.is_empty():
				var pct: int = int(progresso_carga[0] * 100.0)
				label_mensagem.text = "Carregando escritório... %d%%" % pct
		elif status == ResourceLoader.THREAD_LOAD_LOADED:
			cena_pronta = ResourceLoader.load_threaded_get(cena_escritorio) as PackedScene
			pre_carregando = false
			if aguardando_entrar and cena_pronta:
				_entrar_no_escritorio()
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			pre_carregando = false
			if aguardando_entrar:
				_entrar_no_escritorio()

func _mostrar_etapa(painel_ativo: Control) -> void:
	if painel_inicio: painel_inicio.visible = (painel_ativo == painel_inicio)
	if painel_altura: painel_altura.visible = (painel_ativo == painel_altura)
	if painel_slider: painel_slider.visible = (painel_ativo == painel_slider)
	if painel_microfone: painel_microfone.visible = (painel_ativo == painel_microfone)

func _on_jogar_pressed() -> void:
	ajuste_manual = 0.0
	_mostrar_etapa(painel_altura)

func _on_sair_pressed() -> void:
	get_tree().quit.call_deferred()

func _ajustar_altura(delta_metros: float) -> void:
	ajuste_manual = clampf(ajuste_manual + delta_metros, -0.6, 0.6)

func _on_confirmar_altura_pressed() -> void:
	_atualizar_referencias_cena()

	DadosJogo.altura_real_vr = altura_escolhida
	DadosJogo.offset_y_vr = DadosJogo.altura_alvo - altura_escolhida

	if em_vr and is_instance_valid(xr_origin):
		xr_origin.position.y = DadosJogo.offset_y_vr

	if painel_microfone:
		_mostrar_etapa(painel_microfone)
		painel_microfone.call("abrir")
	else:
		_ir_para_slider()

func _ir_para_slider() -> void:
	_atualizar_referencias_cena()

	slides_ativos.clear()
	desafios_ativos.clear()
	slides_concluidos.clear()

	if incluir_tutorial_controles:
		for texto: String in tutorial_vr:
			slides_ativos.append(texto)
			var desafio: int = _identificar_desafio_por_texto(texto) if exigir_movimentos_tutorial else TipoDesafio.NENHUM
			desafios_ativos.append(desafio)
			slides_concluidos.append(desafio == TipoDesafio.NENHUM)

	for msg: String in mensagens:
		slides_ativos.append(msg)
		desafios_ativos.append(TipoDesafio.NENHUM)
		slides_concluidos.append(true)

	if slides_ativos.is_empty():
		_iniciar_jogo()
		return

	indice_mensagem = 0
	_mostrar_etapa(painel_slider)
	_atualizar_slider()

func _identificar_desafio_por_texto(texto: String) -> int:
	var t: String = texto.to_lower()
	# Ecolocalização vem primeiro porque o texto costuma citar "objetos"
	if t.contains("ecolocal") or t.contains("microfone") or t.contains("palma") or t.contains("sonar") or t.contains("fale"):
		return TipoDesafio.ECOLOCALIZACAO
	if t.contains("agach") or t.contains("correr"):
		return TipoDesafio.AGACHAR_E_CORRER
	if t.contains("pegar") or t.contains("segurar") or t.contains("largar") or t.contains("grip") or t.contains("gatilho"):
		return TipoDesafio.PEGAR_E_SOLTAR
	if t.contains("andar") or t.contains("câmera") or t.contains("camera") or t.contains("olhar") or t.contains("analógico") or t.contains("analogico"):
		return TipoDesafio.ANDAR_E_OLHAR
	return TipoDesafio.NENHUM

func _slide_atual_liberado() -> bool:
	if indice_mensagem < 0 or indice_mensagem >= slides_concluidos.size():
		return true
	return not exigir_movimentos_tutorial or slides_concluidos[indice_mensagem]

func _resetar_rastreamento_desafio() -> void:
	tempo_no_slide = 0.0
	avanco_agendado = false
	fez_andar = false
	fez_girar = false
	fez_agachar = false
	fez_correr = false
	fez_pegar = false
	fez_soltar = false
	fez_sonar = false
	detalhe_sonar = ""

	distancia_andada = 0.0
	giro_acumulado_rad = 0.0
	distancia_correndo = 0.0
	estava_correndo_ant = false

	ancora_andar = _obter_pos_horizontal_ref()
	ancora_correr = ancora_andar
	yaw_ancora = _obter_yaw_ref()
	_snapshot_sonar()

func _atualizar_slider() -> void:
	if slides_ativos.is_empty() or aguardando_entrar or transicionando:
		return

	indice_mensagem = clampi(indice_mensagem, 0, slides_ativos.size() - 1)
	_atualizar_referencias_cena()
	_resetar_rastreamento_desafio()

	var texto_completo: String = _montar_texto_slide()
	ultimo_texto_exibido = texto_completo

	if label_mensagem:
		if tween_texto and tween_texto.is_running():
			tween_texto.kill()
		label_mensagem.modulate.a = 0.0
		label_mensagem.text = texto_completo
		_aplicar_cor_texto_slide()
		tween_texto = create_tween()
		tween_texto.tween_property(label_mensagem, "modulate:a", 1.0, 0.25)

	if label_contador:
		label_contador.text = "%d / %d" % [indice_mensagem + 1, slides_ativos.size()]

	if btn_anterior:
		btn_anterior.visible = indice_mensagem > 0

	_atualizar_guia_visual()
	_atualizar_estado_btn_proximo()

func _atualizar_guia_visual() -> void:
	if not is_instance_valid(guia_controles):
		return

	var desafio: int = desafios_ativos[indice_mensagem] if indice_mensagem < desafios_ativos.size() else TipoDesafio.NENHUM
	var mostrar_guia: bool = (desafio != TipoDesafio.NENHUM and not aguardando_entrar and not transicionando)

	guia_controles.definir_modo_vr(em_vr)
	guia_controles.definir_desafio(desafio if mostrar_guia else TipoDesafio.NENHUM)

	if label_mensagem:
		label_mensagem.custom_minimum_size = Vector2(1020.0, 200.0 if mostrar_guia else 320.0)
		label_mensagem.add_theme_font_size_override("font_size", 25 if mostrar_guia else 32)

	if not mostrar_guia:
		return

	var concluido: bool = slides_concluidos[indice_mensagem]
	match desafio:
		TipoDesafio.ANDAR_E_OLHAR:
			guia_controles.atualizar_progresso(concluido or fez_andar, concluido or fez_girar)
		TipoDesafio.AGACHAR_E_CORRER:
			guia_controles.atualizar_progresso(concluido or fez_agachar, concluido or fez_correr)
		TipoDesafio.PEGAR_E_SOLTAR:
			guia_controles.atualizar_progresso(concluido or fez_pegar, concluido or fez_soltar)
		TipoDesafio.ECOLOCALIZACAO:
			guia_controles.atualizar_progresso(concluido or fez_sonar, concluido or fez_sonar)

func _atualizar_texto_slide_imediato() -> void:
	var texto_completo: String = _montar_texto_slide()
	if texto_completo == ultimo_texto_exibido:
		return
	ultimo_texto_exibido = texto_completo
	if label_mensagem:
		label_mensagem.text = texto_completo
		_aplicar_cor_texto_slide()
	_atualizar_guia_visual()

func _aplicar_cor_texto_slide() -> void:
	if not label_mensagem:
		return
	var desafio: int = desafios_ativos[indice_mensagem] if indice_mensagem < desafios_ativos.size() else TipoDesafio.NENHUM
	if desafio != TipoDesafio.NENHUM and slides_concluidos[indice_mensagem]:
		label_mensagem.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	else:
		label_mensagem.remove_theme_color_override("font_color")

func _atualizar_estado_btn_proximo() -> void:
	if not btn_proximo:
		return
	var liberado: bool = _slide_atual_liberado()
	btn_proximo.disabled = not liberado
	if not liberado:
		btn_proximo.text = "Faça as ações acima"
		btn_proximo.remove_theme_stylebox_override("normal")
		btn_proximo.remove_theme_stylebox_override("hover")
		btn_proximo.remove_theme_stylebox_override("pressed")
		btn_proximo.remove_theme_stylebox_override("focus")
		btn_proximo.remove_theme_color_override("font_color")
		btn_proximo.add_theme_font_size_override("font_size", 26)
	else:
		var ultima_mensagem: bool = (indice_mensagem == slides_ativos.size() - 1)
		btn_proximo.text = "Começar" if ultima_mensagem else "Próximo"
		var cor := EstiloSonar.COR_VERDE if ultima_mensagem else EstiloSonar.COR_CIANO
		EstiloSonar.estilizar_botao_principal(btn_proximo, cor)
		btn_proximo.add_theme_font_size_override("font_size", 28)

func _montar_texto_slide() -> String:
	var base: String = slides_ativos[indice_mensagem]
	var desafio: int = desafios_ativos[indice_mensagem] if indice_mensagem < desafios_ativos.size() else TipoDesafio.NENHUM
	if desafio == TipoDesafio.NENHUM or not exigir_movimentos_tutorial:
		return base

	if slides_concluidos[indice_mensagem]:
		match desafio:
			TipoDesafio.ANDAR_E_OLHAR:
				return base + "\n\n[OK] Andar   |   [OK] Girar a cabeça/corpo"
			TipoDesafio.AGACHAR_E_CORRER:
				return base + "\n\n[OK] Agachar   |   [OK] Correr andando"
			TipoDesafio.PEGAR_E_SOLTAR:
				return base + "\n\n[OK] Pegar objeto   |   [OK] Soltar objeto"
			TipoDesafio.ECOLOCALIZACAO:
				var extra: String = " (%s)" % detalhe_sonar if detalhe_sonar != "" else ""
				return base + "\n\n[OK] Onda sonora emitida" + extra

	match desafio:
		TipoDesafio.ANDAR_E_OLHAR:
			var l_andar: String = "[OK] Andar um pouco" if fez_andar else "[ ] Andar (%.1f / %.1f m)" % [minf(distancia_andada, distancia_andar_min), distancia_andar_min]
			var graus: int = int(minf(rad_to_deg(giro_acumulado_rad), angulo_giro_min_graus))
			var l_girar: String = "[OK] Girar a cabeça/corpo" if fez_girar else "[ ] Girar a cabeça (%d° / %d°)" % [graus, int(angulo_giro_min_graus)]
			return base + "\n\n" + l_andar + "\n" + l_girar

		TipoDesafio.AGACHAR_E_CORRER:
			var l_agachar: String = "[OK] Agachar" if fez_agachar else "[ ] Agachar (A/X no VR ou C no PC)"
			var l_correr: String
			if fez_correr:
				l_correr = "[OK] Correr andando"
			elif _esta_correndo_agora():
				l_correr = "[ ] Agora ande segurando correr! (%.1f / %.1f m)" % [minf(distancia_correndo, distancia_correr_min), distancia_correr_min]
			else:
				l_correr = "[ ] Correr (segure B/Y ou Shift e ande)"
			return base + "\n\n" + l_agachar + "\n" + l_correr

		TipoDesafio.PEGAR_E_SOLTAR:
			var l_pegar: String = "[OK] Pegar um objeto" if fez_pegar else "[ ] Pegar o objeto de teste (Grip ou Gatilho)"
			var l_soltar: String
			if fez_soltar:
				l_soltar = "[OK] Soltar o objeto"
			elif fez_pegar:
				l_soltar = "[ ] Agora solte o botão para largar!"
			else:
				l_soltar = "[ ] Soltar o objeto"
			return base + "\n\n" + l_pegar + "\n" + l_soltar

		TipoDesafio.ECOLOCALIZACAO:
			return base + "\n\n[ ] Fale, bata palmas ou bata um objeto para emitir som"

	return base

func _processar_desafio_atual(delta: float) -> void:
	if indice_mensagem < 0 or indice_mensagem >= desafios_ativos.size():
		return
	if not exigir_movimentos_tutorial or slides_concluidos[indice_mensagem]:
		return

	var desafio: int = desafios_ativos[indice_mensagem]
	if desafio == TipoDesafio.NENHUM:
		return

	tempo_no_slide += delta
	var concluiu_agora: bool = false

	match desafio:
		TipoDesafio.ANDAR_E_OLHAR:
			var pos_atual: Vector2 = _obter_pos_horizontal_ref()
			var desloc_ancora: float = pos_atual.distance_to(ancora_andar)
			if desloc_ancora >= 0.12 and desloc_ancora < 2.0:
				distancia_andada += desloc_ancora
				ancora_andar = pos_atual
			elif desloc_ancora >= 2.0:
				ancora_andar = pos_atual

			if not em_vr and (
				Input.is_action_pressed("ui_up") or Input.is_action_pressed("ui_down")
				or Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_right")
				or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_A)
				or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_D)
			):
				fez_andar = true

			if distancia_andada >= distancia_andar_min and not fez_andar:
				fez_andar = true
				_vibrar_maos(0.35, 0.06)

			var yaw_atual: float = _obter_yaw_ref()
			var delta_yaw: float = absf(angle_difference(yaw_ancora, yaw_atual))
			if delta_yaw >= deg_to_rad(8.0):
				giro_acumulado_rad += delta_yaw
				yaw_ancora = yaw_atual

			if not em_vr and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
				fez_girar = true

			if rad_to_deg(giro_acumulado_rad) >= angulo_giro_min_graus and not fez_girar:
				fez_girar = true
				_vibrar_maos(0.35, 0.06)

			concluiu_agora = fez_andar and fez_girar

		TipoDesafio.AGACHAR_E_CORRER:
			if not fez_agachar and _esta_agachado_agora():
				fez_agachar = true
				_vibrar_maos(0.35, 0.06)

			var correndo: bool = _esta_correndo_agora()
			var pos_atual_c: Vector2 = _obter_pos_horizontal_ref()
			if correndo:
				if not estava_correndo_ant:
					ancora_correr = pos_atual_c
				else:
					var desloc_c: float = pos_atual_c.distance_to(ancora_correr)
					if desloc_c >= 0.08 and desloc_c < 2.0:
						distancia_correndo += desloc_c
						ancora_correr = pos_atual_c
					elif desloc_c >= 2.0:
						ancora_correr = pos_atual_c

				if not em_vr and Input.is_physical_key_pressed(KEY_SHIFT):
					distancia_correndo = maxf(distancia_correndo, distancia_correr_min)
			estava_correndo_ant = correndo

			if distancia_correndo >= distancia_correr_min and not fez_correr:
				fez_correr = true
				_vibrar_maos(0.35, 0.06)

			concluiu_agora = fez_agachar and fez_correr

		TipoDesafio.PEGAR_E_SOLTAR:
			var segurando: bool = _alguma_mao_segurando()
			if not em_vr and (Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_Q)):
				segurando = true

			if segurando and not fez_pegar:
				fez_pegar = true
				_vibrar_maos(0.4, 0.06)
			elif fez_pegar and not segurando and not fez_soltar:
				fez_soltar = true
				_vibrar_maos(0.4, 0.06)

			concluiu_agora = fez_pegar and fez_soltar

		TipoDesafio.ECOLOCALIZACAO:
			if tempo_no_slide < 0.35:
				_snapshot_sonar()
			else:
				var origem_pulso: String = _detectar_novo_pulso_sonar()
				if origem_pulso != "":
					fez_sonar = true
					detalhe_sonar = origem_pulso
				elif not em_vr and Input.is_physical_key_pressed(KEY_SPACE):
					fez_sonar = true
					detalhe_sonar = "Espaço - PC"
			concluiu_agora = fez_sonar

	if concluiu_agora:
		slides_concluidos[indice_mensagem] = true
		_vibrar_maos(0.6, 0.1)
		_atualizar_estado_btn_proximo()
		if avancar_automatico_ao_concluir and not avanco_agendado:
			avanco_agendado = true
			var idx_alvo: int = indice_mensagem
			get_tree().create_timer(atraso_avanco_automatico).timeout.connect(func() -> void:
				if not is_inside_tree() or aguardando_entrar or transicionando:
					return
				if indice_mensagem == idx_alvo and _slide_atual_liberado():
					_on_proximo_pressed()
			)

	_atualizar_texto_slide_imediato()

func _obter_pos_horizontal_ref() -> Vector2:
	var ref: Node3D = camera_vr if is_instance_valid(camera_vr) else player_ref
	if is_instance_valid(ref):
		return Vector2(ref.global_position.x, ref.global_position.z)
	return Vector2.ZERO

func _obter_yaw_ref() -> float:
	var ref: Node3D = camera_vr if is_instance_valid(camera_vr) else player_ref
	if not is_instance_valid(ref):
		return 0.0
	var frente: Vector3 = -ref.global_basis.z
	frente.y = 0.0
	if frente.length_squared() < 0.001:
		return 0.0
	return atan2(frente.x, frente.z)

func _esta_agachado_agora() -> bool:
	if is_instance_valid(player_ref) and "esta_agachado" in player_ref:
		if bool(player_ref.get("esta_agachado")):
			return true
	if em_vr and is_instance_valid(camera_vr) and camera_vr.position.y < altura_escolhida - 0.30:
		return true
	if not em_vr and Input.is_physical_key_pressed(KEY_C):
		return true
	return false

func _esta_correndo_agora() -> bool:
	if is_instance_valid(player_ref) and "esta_correndo" in player_ref:
		return bool(player_ref.get("esta_correndo"))
	if not em_vr:
		return Input.is_physical_key_pressed(KEY_SHIFT)
	for mao: XRController3D in maos_vr:
		if is_instance_valid(mao) and mao.is_button_pressed("by_button"):
			return true
	return false

func _alguma_mao_segurando() -> bool:
	for mao: XRController3D in maos_vr:
		if not is_instance_valid(mao):
			continue
		if mao.has_method("obter_objeto_segurado") and mao.obter_objeto_segurado() != null:
			return true
		var fp: Node = mao.get_node_or_null("FunctionPickup")
		if fp and "picked_up_object" in fp and fp.get("picked_up_object") != null:
			return true
	return false

func _snapshot_sonar() -> void:
	som_palma_tocando_ant = is_instance_valid(som_palma_ref) and som_palma_ref.playing
	if not is_instance_valid(gerenciador_sonar):
		return

	var raw_dados: Variant = gerenciador_sonar.get("shader_dados")
	var raw_pos: Variant = gerenciador_sonar.get("shader_pos_raio")
	if raw_dados is Array and raw_pos is Array:
		var dados: Array = raw_dados as Array
		var pos_r: Array = raw_pos as Array
		var n: int = mini(dados.size(), pos_r.size())
		raios_sonar_ant.resize(n)
		intensidades_sonar_ant.resize(n)
		for i: int in range(n):
			if dados[i] is Vector4 and pos_r[i] is Vector4:
				intensidades_sonar_ant[i] = (dados[i] as Vector4).x
				raios_sonar_ant[i] = (pos_r[i] as Vector4).w
			else:
				intensidades_sonar_ant[i] = 0.0
				raios_sonar_ant[i] = 0.0

	var raw_t: Variant = gerenciador_sonar.get("tempo_desde_ultimo_pulso")
	if raw_t is float or raw_t is int:
		tempo_pulso_sonar_ant = float(raw_t)

func _detectar_novo_pulso_sonar() -> String:
	# 1. Detecta palma diretamente pelo AudioStreamPlayer3D da mão direita
	if is_instance_valid(som_palma_ref):
		var tocando: bool = som_palma_ref.playing
		if tocando and not som_palma_tocando_ant:
			som_palma_tocando_ant = tocando
			return "Palma"
		som_palma_tocando_ant = tocando

	if not is_instance_valid(gerenciador_sonar):
		return ""

	# 2. Lê os pools do GerenciadorSonar (ignora passos: id == -2)
	var raw_dados: Variant = gerenciador_sonar.get("shader_dados")
	var raw_pos: Variant = gerenciador_sonar.get("shader_pos_raio")
	var raw_ids: Variant = gerenciador_sonar.get("emissores_ids")

	if raw_dados is Array and raw_pos is Array:
		var dados: Array = raw_dados as Array
		var pos_r: Array = raw_pos as Array
		var n: int = mini(dados.size(), pos_r.size())

		if raios_sonar_ant.size() != n:
			_snapshot_sonar()
			return ""

		var tem_ids: bool = raw_ids is PackedInt64Array and (raw_ids as PackedInt64Array).size() > 0
		var ids: PackedInt64Array = raw_ids as PackedInt64Array if tem_ids else PackedInt64Array()
		var ondas_por_emissor: int = maxi(1, int(n / ids.size())) if tem_ids else 1

		var detectado: String = ""
		for i: int in range(n):
			if not (dados[i] is Vector4 and pos_r[i] is Vector4):
				continue
			var intens: float = (dados[i] as Vector4).x
			var raio: float = (pos_r[i] as Vector4).w
			var novo_pulso: bool = (intens > 0.08 and intensidades_sonar_ant[i] <= 0.001) or (intens > 0.08 and raio < raios_sonar_ant[i] - 0.05)

			intensidades_sonar_ant[i] = intens
			raios_sonar_ant[i] = raio

			if novo_pulso and detectado == "":
				if tem_ids:
					var bloco: int = int(i / ondas_por_emissor)
					if bloco >= 0 and bloco < ids.size():
						var id_emissor: int = int(ids[bloco])
						if id_emissor == -2:
							continue # Passos não contam para o tutorial de ecolocalização
						elif id_emissor == -1:
							detectado = "Voz / Microfone"
						elif id_emissor == -3:
							detectado = "Palma"
						else:
							detectado = "Objeto"
				else:
					detectado = "Som"

		if detectado != "":
			return detectado

	# 3. Fallback para versões antigas do GerenciadorSonar sem emissores_ids
	var raw_t: Variant = gerenciador_sonar.get("tempo_desde_ultimo_pulso")
	if raw_t is float or raw_t is int:
		var t_atual: float = float(raw_t)
		if tempo_pulso_sonar_ant >= 0.0 and t_atual < tempo_pulso_sonar_ant - 0.05:
			tempo_pulso_sonar_ant = t_atual
			return "Voz / Microfone"
		tempo_pulso_sonar_ant = t_atual

	return ""

func _vibrar_maos(forca: float, duracao: float) -> void:
	if not em_vr:
		return
	for mao: XRController3D in maos_vr:
		if is_instance_valid(mao):
			mao.trigger_haptic_pulse("haptic", 120.0, forca, duracao, 0.0)

func _on_anterior_pressed() -> void:
	if not aguardando_entrar and not transicionando and indice_mensagem > 0:
		indice_mensagem -= 1
		_atualizar_slider()

func _on_proximo_pressed() -> void:
	if aguardando_entrar or transicionando:
		return
	if not _slide_atual_liberado():
		return
	if indice_mensagem < slides_ativos.size() - 1:
		indice_mensagem += 1
		_atualizar_slider()
	else:
		_iniciar_jogo()

func _iniciar_jogo() -> void:
	if cena_escritorio == "" or transicionando:
		return

	aguardando_entrar = true
	if is_instance_valid(guia_controles):
		guia_controles.visible = false
	if btn_proximo:
		btn_proximo.disabled = true
	if btn_anterior:
		btn_anterior.disabled = true

	if cena_pronta:
		_entrar_no_escritorio()
	else:
		if label_mensagem:
			label_mensagem.text = "Carregando escritório... 0%"
		if not pre_carregando:
			_iniciar_carregamento_assincrono()

func _entrar_no_escritorio() -> void:
	if transicionando:
		return
	transicionando = true
	aguardando_entrar = false

	if "tempo_partida" in DadosJogo:
		DadosJogo.tempo_partida = 0.0

	if cena_pronta:
		get_tree().change_scene_to_packed.call_deferred(cena_pronta)
	else:
		get_tree().change_scene_to_file.call_deferred(cena_escritorio)
