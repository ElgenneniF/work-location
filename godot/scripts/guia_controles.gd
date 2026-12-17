class_name GuiaControles
extends Control

# Mesmos valores de MenuInicio.TipoDesafio:
# 0 = NENHUM | 1 = ANDAR_E_OLHAR | 2 = AGACHAR_E_CORRER | 3 = PEGAR_E_SOLTAR | 4 = ECOLOCALIZACAO
var modo_desafio: int = 0
var em_vr: bool = false
var tempo: float = 0.0

var item1_ok: bool = false
var item2_ok: bool = false

const COR_CIANO := Color(0.0, 0.94, 1.0, 1.0)
const COR_VERDE := Color(0.22, 1.0, 0.53, 1.0)
const COR_ALERTA := Color(1.0, 0.85, 0.25, 1.0)
const COR_CORPO := Color(0.06, 0.14, 0.20, 0.96)
const COR_TEXTO := Color(0.90, 0.97, 1.0, 1.0)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(900.0, 195.0)
	em_vr = (XRServer.primary_interface != null and XRServer.primary_interface.is_initialized())

func _process(delta: float) -> void:
	if visible:
		tempo += delta
		queue_redraw()

func definir_modo_vr(valor: bool) -> void:
	em_vr = valor
	queue_redraw()

func definir_desafio(desafio: int) -> void:
	modo_desafio = desafio
	visible = (desafio >= 1 and desafio <= 4)
	queue_redraw()

func atualizar_progresso(ok1: bool, ok2: bool) -> void:
	if item1_ok != ok1 or item2_ok != ok2:
		item1_ok = ok1
		item2_ok = ok2
		queue_redraw()

func _obter_fonte() -> Font:
	var f := EstiloSonar.obter_fonte()
	return f if f else get_theme_default_font()

func _cor_estado(ok: bool, ativo: bool, pulso: float) -> Color:
	if ok:
		return COR_VERDE
	if ativo:
		return COR_ALERTA.lerp(Color.WHITE, pulso * 0.45)
	return COR_CIANO

func _caixa(rect: Rect2, fundo: Color, borda: Color, largura: int = 2, raio: int = 10) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fundo
	sb.border_color = borda
	sb.set_border_width_all(largura)
	sb.set_corner_radius_all(raio)
	draw_style_box(sb, rect)

func _texto(pos: Vector2, msg: String, tamanho: int = 17, cor: Color = COR_TEXTO, largura: float = 340.0) -> void:
	draw_string(_obter_fonte(), pos, msg, HORIZONTAL_ALIGNMENT_CENTER, largura, tamanho, cor)

func _selo_ok(centro: Vector2, ok: bool) -> void:
	if not ok:
		return
	draw_circle(centro, 13.0, Color(0.06, 0.25, 0.14, 0.96))
	draw_arc(centro, 13.0, 0.0, TAU, 20, COR_VERDE, 2.5, true)
	draw_line(centro + Vector2(-5.5, 0.5), centro + Vector2(-1.5, 4.5), COR_VERDE, 2.8, true)
	draw_line(centro + Vector2(-1.5, 4.5), centro + Vector2(6.0, -4.5), COR_VERDE, 2.8, true)

func _tecla(centro: Vector2, rotulo: String, ok: bool, pulso: float, tam: Vector2 = Vector2(52, 46), tam_fonte: int = 20) -> void:
	var borda := _cor_estado(ok, not ok, pulso)
	var fundo := Color(0.06, 0.26, 0.14, 0.96) if ok else Color(0.24, 0.19, 0.04, 0.95)
	var r := Rect2(centro - tam * 0.5, tam)
	_caixa(r, fundo, borda, 3, 9)
	_texto(Vector2(r.position.x, centro.y + tam_fonte * 0.35), rotulo, tam_fonte, Color.WHITE, tam.x)

func _botao_redondo(centro: Vector2, letra: String, ok: bool, pulso: float, raio: float = 25.0) -> void:
	var cor := _cor_estado(ok, not ok, pulso)
	var fundo := Color(0.06, 0.26, 0.14, 0.96) if ok else Color(0.24, 0.19, 0.04, 0.95)
	draw_circle(centro, raio, fundo)
	draw_arc(centro, raio, 0.0, TAU, 28, cor, 3.5, true)
	_texto(Vector2(centro.x - raio, centro.y + 8.0), letra, 22, Color.WHITE, raio * 2.0)

func _draw() -> void:
	if size.x < 120.0 or size.y < 80.0:
		return

	var c := size * 0.5
	var pulso := 0.5 + 0.5 * sin(tempo * 5.0)
	var cor_borda_card := COR_VERDE if (item1_ok and (item2_ok or modo_desafio == 4)) else Color(0.0, 0.94, 1.0, 0.35)
	_caixa(Rect2(Vector2.ZERO, size), Color(0.01, 0.04, 0.07, 0.78), cor_borda_card, 2, 16)

	match modo_desafio:
		1:
			_desenhar_andar_olhar(c, pulso)
		2:
			_desenhar_agachar_correr(c, pulso)
		3:
			_desenhar_pegar_soltar(c, pulso)
		4:
			_desenhar_ecolocalizacao(c, pulso)

func _desenhar_divisor_central(c: Vector2) -> void:
	draw_line(Vector2(c.x, 22.0), Vector2(c.x, size.y - 22.0), Color(0.0, 0.94, 1.0, 0.25), 2.0)

# --- 1. ANDAR E OLHAR ---
func _desenhar_andar_olhar(c: Vector2, pulso: float) -> void:
	_desenhar_divisor_central(c)
	var cx1 := c.x * 0.5
	var cx2 := c.x * 1.5
	var cor1 := _cor_estado(item1_ok, not item1_ok, pulso)
	var cor2 := _cor_estado(item2_ok, not item2_ok, pulso)

	if em_vr:
		var centro_stick := Vector2(cx1, c.y - 14.0)
		draw_circle(centro_stick, 42.0, COR_CORPO)
		draw_arc(centro_stick, 42.0, 0.0, TAU, 32, cor1, 3.0, true)
		var osc := Vector2(sin(tempo * 2.8) * 14.0, cos(tempo * 2.8) * 10.0 - 4.0) if not item1_ok else Vector2.ZERO
		draw_circle(centro_stick + osc, 18.0, cor1)
		draw_line(centro_stick + Vector2(0, -56), centro_stick + Vector2(0, -44), cor1, 3.0, true)
		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "ANALÓGICO ESQ.: ANDAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		var cabeca := Vector2(cx2, c.y - 10.0)
		draw_arc(cabeca, 48.0, deg_to_rad(-155), deg_to_rad(-25), 28, cor2, 4.0, true)
		draw_circle(cabeca, 24.0, COR_CORPO)
		draw_arc(cabeca, 24.0, 0.0, TAU, 28, cor2, 3.0, true)
		var ang := sin(tempo * 2.4) * 0.7 - PI * 0.5 if not item2_ok else -PI * 0.5
		draw_line(cabeca, cabeca + Vector2(cos(ang), sin(ang)) * 36.0, cor2, 4.0, true)
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), "GIRAR CABEÇA / CORPO: OLHAR", 17, COR_VERDE if item2_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)
	else:
		_tecla(Vector2(cx1, c.y - 36.0), "W", item1_ok, pulso)
		_tecla(Vector2(cx1 - 60.0, c.y + 18.0), "A", item1_ok, pulso)
		_tecla(Vector2(cx1, c.y + 18.0), "S", item1_ok, pulso)
		_tecla(Vector2(cx1 + 60.0, c.y + 18.0), "D", item1_ok, pulso)
		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "WASD / SETAS: ANDAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		var m := Rect2(cx2 - 26.0, c.y - 52.0, 52.0, 80.0)
		_caixa(m, COR_CORPO, cor2, 3, 22)
		_caixa(Rect2(cx2 + 2.0, m.position.y + 3.0, 21.0, 29.0), Color(0.06, 0.26, 0.14) if item2_ok else Color(0.24, 0.19, 0.04), cor2, 2, 10)
		draw_line(Vector2(cx2, m.position.y + 2.0), Vector2(cx2, m.position.y + 32.0), cor2, 2.0)
		var des := sin(tempo * 3.5) * 6.0 if not item2_ok else 0.0
		draw_line(Vector2(cx2 - 42.0 - des, c.y - 12.0), Vector2(cx2 - 58.0 - des, c.y - 12.0), cor2, 3.0, true)
		draw_line(Vector2(cx2 + 42.0 + des, c.y - 12.0), Vector2(cx2 + 58.0 + des, c.y - 12.0), cor2, 3.0, true)
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), "BOTÃO DIR. / MOUSE: OLHAR", 17, COR_VERDE if item2_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)

# --- 2. AGACHAR E CORRER ---
func _desenhar_agachar_correr(c: Vector2, pulso: float) -> void:
	_desenhar_divisor_central(c)
	var cx1 := c.x * 0.5
	var cx2 := c.x * 1.5
	var cor1 := _cor_estado(item1_ok, not item1_ok, pulso)
	var cor2 := _cor_estado(item2_ok, not item2_ok, pulso)

	if em_vr:
		_botao_redondo(Vector2(cx1 - 44.0, c.y - 16.0), "A", item1_ok, pulso)
		_texto(Vector2(cx1 - 14.0, c.y - 9.0), "OU", 14, COR_TEXTO, 28.0)
		_botao_redondo(Vector2(cx1 + 44.0, c.y - 16.0), "X", item1_ok, pulso)
		var oy := sin(tempo * 4.0) * 5.0 if not item1_ok else 0.0
		draw_line(Vector2(cx1, c.y + 20.0 + oy), Vector2(cx1, c.y + 40.0 + oy), cor1, 3.0, true)
		draw_line(Vector2(cx1 - 8.0, c.y + 32.0 + oy), Vector2(cx1, c.y + 40.0 + oy), cor1, 3.0, true)
		draw_line(Vector2(cx1 + 8.0, c.y + 32.0 + oy), Vector2(cx1, c.y + 40.0 + oy), cor1, 3.0, true)
		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "BOTÃO A / X: AGACHAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		_botao_redondo(Vector2(cx2 - 44.0, c.y - 16.0), "B", item2_ok, pulso)
		_texto(Vector2(cx2 - 14.0, c.y - 9.0), "OU", 14, COR_TEXTO, 28.0)
		_botao_redondo(Vector2(cx2 + 44.0, c.y - 16.0), "Y", item2_ok, pulso)
		var ox := sin(tempo * 6.0) * 6.0 if not item2_ok else 0.0
		for i in range(2):
			var px := cx2 - 12.0 + float(i) * 16.0 + ox
			draw_line(Vector2(px - 7.0, c.y + 24.0), Vector2(px + 2.0, c.y + 32.0), cor2, 3.0, true)
			draw_line(Vector2(px - 7.0, c.y + 40.0), Vector2(px + 2.0, c.y + 32.0), cor2, 3.0, true)
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), "SEGURAR B / Y + ANDAR: CORRER", 17, COR_VERDE if item2_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)
	else:
		_tecla(Vector2(cx1, c.y - 12.0), "C", item1_ok, pulso, Vector2(68.0, 56.0), 24)
		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "TECLA C: AGACHAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		_tecla(Vector2(cx2, c.y - 12.0), "SHIFT", item2_ok, pulso, Vector2(154.0, 56.0), 22)
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), "SEGURAR SHIFT: CORRER", 17, COR_VERDE if item2_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)

# --- 3. PEGAR E SOLTAR ---
func _desenhar_pegar_soltar(c: Vector2, pulso: float) -> void:
	_desenhar_divisor_central(c)
	var cx1 := c.x * 0.5
	var cx2 := c.x * 1.5
	var cor1 := _cor_estado(item1_ok, not item1_ok, pulso)
	var cor2 := _cor_estado(item2_ok, item1_ok and not item2_ok, pulso)

	if em_vr:
		var ctrl := Vector2(cx1 - 110.0, c.y - 2.0)
		draw_arc(ctrl + Vector2(0, -40), 24.0, 0.0, TAU, 28, cor1, 3.5, true)
		_caixa(Rect2(ctrl.x - 19.0, ctrl.y - 22.0, 38.0, 76.0), COR_CORPO, cor1, 3, 15)
		_caixa(Rect2(ctrl.x - 12.0, ctrl.y - 31.0, 24.0, 14.0), cor1, Color.WHITE, 2, 5)
		_caixa(Rect2(ctrl.x + 15.0, ctrl.y + 4.0, 11.0, 28.0), cor1, Color.WHITE, 2, 5)

		var lx := cx1 - 44.0
		var fundo_pill := Color(0.06, 0.26, 0.14, 0.92) if item1_ok else Color(0.22, 0.18, 0.04, 0.92)
		draw_line(Vector2(ctrl.x + 12.0, ctrl.y - 24.0), Vector2(lx - 8.0, c.y - 38.0), cor1, 2.0, true)
		draw_line(Vector2(ctrl.x + 26.0, ctrl.y + 18.0), Vector2(lx - 8.0, c.y + 22.0), cor1, 2.0, true)

		_caixa(Rect2(lx, c.y - 60.0, 224.0, 42.0), fundo_pill, cor1, 2, 10)
		_texto(Vector2(lx, c.y - 33.0), "TRIGGER (FRONTAL)", 16, Color.WHITE, 224.0)

		_caixa(Rect2(lx, c.y + 2.0, 224.0, 42.0), fundo_pill, cor1, 2, 10)
		_texto(Vector2(lx, c.y + 29.0), "GRIP (LATERAL)", 16, Color.WHITE, 224.0)

		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "QUALQUER MÃO: SEGURAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		# Lado direito: Soltar
		var queda := fmod(tempo * 45.0, 32.0) if (item1_ok and not item2_ok) else 0.0
		draw_arc(Vector2(cx2, c.y - 32.0), 22.0, deg_to_rad(20), deg_to_rad(160), 20, cor2, 3.5, true)
		draw_circle(Vector2(cx2, c.y + 6.0 + queda * 0.6), 17.0, Color(0.06, 0.26, 0.14) if item2_ok else COR_CORPO)
		draw_arc(Vector2(cx2, c.y + 6.0 + queda * 0.6), 17.0, 0.0, TAU, 24, cor2, 3.0, true)
		var msg_soltar := "SOLTE O BOTÃO AGORA!" if (item1_ok and not item2_ok) else "SOLTAR BOTÃO: LARGAR"
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), msg_soltar, 17, COR_VERDE if item2_ok else (COR_ALERTA if item1_ok else COR_TEXTO), 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)
	else:
		_tecla(Vector2(cx1 - 44.0, c.y - 12.0), "E", item1_ok, pulso, Vector2(62.0, 56.0), 24)
		_texto(Vector2(cx1 - 14.0, c.y - 5.0), "OU", 14, COR_TEXTO, 28.0)
		_tecla(Vector2(cx1 + 44.0, c.y - 12.0), "Q", item1_ok, pulso, Vector2(62.0, 56.0), 24)
		_texto(Vector2(cx1 - 190.0, size.y - 22.0), "SEGURAR E / Q: PEGAR", 17, COR_VERDE if item1_ok else COR_TEXTO, 380.0)
		_selo_ok(Vector2(c.x - 28.0, 26.0), item1_ok)

		draw_arc(Vector2(cx2, c.y - 12.0), 30.0, 0.0, TAU, 28, cor2, 3.0, true)
		var ay := -sin(tempo * 4.5) * 6.0 if (item1_ok and not item2_ok) else 0.0
		draw_line(Vector2(cx2, c.y + 4.0 + ay), Vector2(cx2, c.y - 26.0 + ay), cor2, 3.5, true)
		draw_line(Vector2(cx2 - 9.0, c.y - 16.0 + ay), Vector2(cx2, c.y - 26.0 + ay), cor2, 3.5, true)
		draw_line(Vector2(cx2 + 9.0, c.y - 16.0 + ay), Vector2(cx2, c.y - 26.0 + ay), cor2, 3.5, true)
		var msg_soltar_pc := "SOLTE A TECLA AGORA!" if (item1_ok and not item2_ok) else "SOLTAR E / Q: LARGAR"
		_texto(Vector2(cx2 - 190.0, size.y - 22.0), msg_soltar_pc, 17, COR_VERDE if item2_ok else (COR_ALERTA if item1_ok else COR_TEXTO), 380.0)
		_selo_ok(Vector2(size.x - 28.0, 26.0), item2_ok)

# --- 4. ECOLOCALIZAÇÃO ---
func _desenhar_ecolocalizacao(c: Vector2, pulso: float) -> void:
	var cor := _cor_estado(item1_ok, not item1_ok, pulso)
	var x1 := size.x * 0.175
	var x2 := c.x
	var x3 := size.x * 0.825
	var cy := c.y - 12.0

	# Separadores "OU"
	_texto(Vector2(size.x * 0.335 - 24.0, cy + 6.0), "OU", 16, Color(0.58, 0.78, 0.86, 0.85), 48.0)
	_texto(Vector2(size.x * 0.665 - 24.0, cy + 6.0), "OU", 16, Color(0.58, 0.78, 0.86, 0.85), 48.0)

	# 1. Microfone / Voz
	for i in range(2):
		var frac := fmod(tempo * 0.8 + float(i) * 0.5, 1.0)
		var r := 24.0 + frac * 26.0
		var alpha := 0.85 * (1.0 - frac)
		draw_arc(Vector2(x1, cy - 6.0), r, deg_to_rad(-35), deg_to_rad(35), 14, Color(cor.r, cor.g, cor.b, alpha), 2.5, true)
		draw_arc(Vector2(x1, cy - 6.0), r, deg_to_rad(145), deg_to_rad(215), 14, Color(cor.r, cor.g, cor.b, alpha), 2.5, true)
	_caixa(Rect2(x1 - 12.0, cy - 30.0, 24.0, 38.0), COR_CORPO, cor, 3, 12)
	draw_line(Vector2(x1, cy + 8.0), Vector2(x1, cy + 24.0), cor, 3.0)
	draw_line(Vector2(x1 - 14.0, cy + 24.0), Vector2(x1 + 14.0, cy + 24.0), cor, 3.0)
	var txt_mic := "VOZ / MICROFONE" if em_vr else "MICROFONE / ESPAÇO"
	_texto(Vector2(x1 - 120.0, size.y - 22.0), txt_mic, 16, COR_VERDE if item1_ok else COR_TEXTO, 240.0)

	# 2. Bater palmas
	var dist := absf(sin(tempo * 3.8)) * 16.0 if not item1_ok else 3.0
	_caixa(Rect2(x2 - 22.0 - dist, cy - 26.0, 16.0, 48.0), COR_CORPO, cor, 3, 8)
	_caixa(Rect2(x2 + 6.0 + dist, cy - 26.0, 16.0, 48.0), COR_CORPO, cor, 3, 8)
	var onda_p := fmod(tempo * 1.1, 1.0)
	draw_arc(Vector2(x2, cy), 14.0 + onda_p * 36.0, 0.0, TAU, 32, Color(cor.r, cor.g, cor.b, 0.9 * (1.0 - onda_p)), 2.5, true)
	_texto(Vector2(x2 - 120.0, size.y - 22.0), "BATER PALMAS", 16, COR_VERDE if item1_ok else COR_TEXTO, 240.0)

	# 3. Bater objetos
	var onda_o := fmod(tempo * 0.9 + 0.35, 1.0)
	draw_arc(Vector2(x3, cy + 20.0), 12.0 + onda_o * 40.0, deg_to_rad(-170), deg_to_rad(-10), 24, Color(cor.r, cor.g, cor.b, 0.9 * (1.0 - onda_o)), 2.5, true)
	draw_line(Vector2(x3 - 42.0, cy + 22.0), Vector2(x3 + 42.0, cy + 22.0), Color(cor.r, cor.g, cor.b, 0.65), 3.0)
	var pulo := absf(sin(tempo * 3.5)) * 14.0 if not item1_ok else 0.0
	_caixa(Rect2(x3 - 15.0, cy - 14.0 - pulo, 30.0, 30.0), COR_CORPO, cor, 3, 6)
	_texto(Vector2(x3 - 120.0, size.y - 22.0), "BATER OBJETOS", 16, COR_VERDE if item1_ok else COR_TEXTO, 240.0)

	_selo_ok(Vector2(size.x - 28.0, 26.0), item1_ok)
