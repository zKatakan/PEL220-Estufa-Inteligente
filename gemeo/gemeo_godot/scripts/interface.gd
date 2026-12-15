extends Control
## PEL 220 | Gêmeo digital da estufa - A INTERFACE (por cima da cena 3D)
##
##   topo       relógio da estufa, conexões, controle automático
##   esquerda   AGORA: o que a plataforma sabe de cada dispositivo, e os botões dos atuadores
##   direita    Histórico (os painéis do Grafana) · Regras · Eventos · Plataforma

const Catalogo = preload("res://scripts/catalogo.gd")
const Grafico = preload("res://scripts/grafico.gd")
const EditorRegra = preload("res://scripts/editor_regra.gd")

signal dispositivo_escolhido(id: String)

const COR_SUAVE := Color(0.6, 0.67, 0.75)
const COR_OK := Color("#69db7c")
const COR_ALERTA := Color("#ffa94d")
const COR_ERRO := Color("#ff8787")
const COR_ON := Color("#4dabf7")
const COR_ESTUFA := Color(0.45, 0.85, 0.78)
const CORES_CANTEIRO := [Color("#69db7c"), Color("#ff8787"), Color("#b197fc")]
const JANELAS := [[15.0, "15 min"], [30.0, "30 min"], [60.0, "1 h"], [240.0, "4 h"], [720.0, "12 h"]]

var selecionado := ""
var _negrito: FontVariation
var _relogio: Label
var _conexao: Label
var _auto: CheckButton
var _cartoes := {}
var _esquerda_scroll: ScrollContainer
var _detalhe: Label
var _detalhe_caixa: PanelContainer
var _abas: TabContainer
var _graficos := {}
var _lista_regras: VBoxContainer
var _itens_regra := {}
var _editor: EditorRegra
var _btn_nova: Button
var _eventos: RichTextLabel
var _modelo_txt: RichTextLabel
var _cenario: Array = []
var _horizonte: OptionButton
var _aviso: Label
var _plataforma: RichTextLabel
var _confirmar: ConfirmationDialog
var _apagar_id := ""
var _estilo_cartao: StyleBoxFlat
var _estilo_sel: StyleBoxFlat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _tema()
	_montar_topo()
	_montar_esquerda()
	_montar_direita()
	_montar_dica()
	_confirmar = ConfirmationDialog.new()
	_confirmar.ok_button_text = "Apagar"
	_confirmar.cancel_button_text = "Manter"
	_confirmar.confirmed.connect(func(): Regras.excluir(_apagar_id))
	add_child(_confirmar)
	Gemeo.contexto_atualizado.connect(atualizar)
	Gemeo.historico_atualizado.connect(_atualizar_graficos)
	Gemeo.evento.connect(_ao_evento)
	Regras.definicoes_mudaram.connect(_montar_lista_regras)
	Regras.estado_mudou.connect(_atualizar_lista_regras)
	_montar_lista_regras()


# ---------------------------------------------------------------------------
# Tema
# ---------------------------------------------------------------------------
func _tema() -> Theme:
	var t := Theme.new()
	t.default_font_size = 14
	_negrito = FontVariation.new()
	_negrito.base_font = ThemeDB.fallback_font
	_negrito.variation_embolden = 0.8
	var painel := StyleBoxFlat.new()
	painel.bg_color = Color(0.06, 0.08, 0.11, 0.9)
	painel.set_corner_radius_all(10)
	painel.set_content_margin_all(10)
	painel.border_color = Color(1, 1, 1, 0.08)
	painel.set_border_width_all(1)
	t.set_stylebox("panel", "PanelContainer", painel)
	_estilo_cartao = StyleBoxFlat.new()
	_estilo_cartao.bg_color = Color(1, 1, 1, 0.045)
	_estilo_cartao.set_corner_radius_all(8)
	_estilo_cartao.set_content_margin_all(8)
	_estilo_sel = _estilo_cartao.duplicate()
	_estilo_sel.border_color = Color("#ffd43b")
	_estilo_sel.set_border_width_all(2)
	t.set_type_variation("Cartao", "PanelContainer")
	t.set_stylebox("panel", "Cartao", _estilo_cartao)
	var aba := StyleBoxFlat.new()
	aba.bg_color = Color(0, 0, 0, 0)
	t.set_stylebox("panel", "TabContainer", aba)
	return t


func _rotulo(texto: String, tamanho := 14, cor := Color(0.88, 0.92, 0.96)) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	return l


func _painel(esq: float, topo: float, dir: float, base: float, ancora_dir: bool, ancora_esq: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = 1.0 if ancora_dir and not ancora_esq else 0.0
	p.anchor_right = 1.0 if ancora_dir else 0.0
	p.anchor_top = 0.0
	p.anchor_bottom = 1.0 if base <= 0.0 else 0.0
	p.offset_left = esq
	p.offset_right = dir
	p.offset_top = topo
	p.offset_bottom = base
	add_child(p)
	return p


# ---------------------------------------------------------------------------
# Topo
# ---------------------------------------------------------------------------
func _montar_topo() -> void:
	var topo := _painel(8, 8, -8, 58, true, true)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	topo.add_child(h)
	var titulo := _rotulo("Gêmeo digital · Estufa FEI", 18)
	titulo.add_theme_font_override("font", _negrito)
	h.add_child(titulo)
	h.add_child(_rotulo("PEL 220 · FIWARE", 13, COR_SUAVE))
	var espaco := Control.new()
	espaco.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(espaco)
	_relogio = _rotulo("", 16, COR_ESTUFA)
	_relogio.add_theme_font_override("font", _negrito)
	h.add_child(_relogio)
	_conexao = _rotulo("", 13, COR_SUAVE)
	h.add_child(_conexao)
	_aviso = _rotulo("", 13, COR_ALERTA)
	_aviso.add_theme_font_override("font", _negrito)
	h.add_child(_aviso)
	_auto = CheckButton.new()
	_auto.text = "Controle automático"
	_auto.button_pressed = Regras.automatico
	_auto.tooltip_text = "Desligado: as regras são avaliadas, mas nenhum comando sai (o gêmeo vira uma sombra)."
	_auto.toggled.connect(Regras.mudar_automatico)
	h.add_child(_auto)


func _atualizar_topo() -> void:
	var r := Gemeo.relogio()
	var texto := "Estufa: dia %d · %s" % [r["dia"], Catalogo.hora_texto(r["hora"])]
	if r["fonte"] == "gateway":
		texto += "  (%s×)" % Catalogo.fmt(r["escala"], 0)
		if not r["fresco"]:
			texto += "  relógio parado?"
	else:
		texto += "  (relógio do computador)"
	_relogio.text = texto
	var o := "Orion ●" if Orion.ok["orion"] else "Orion ○ sem resposta"
	var hst := "Histórico ●" if Orion.ok["historico"] else "Histórico ○"
	_conexao.text = "%s   %s   %d dispositivos" % [o, hst, Gemeo.entidades.size()]
	_conexao.add_theme_color_override("font_color", COR_OK if Orion.ok["orion"] else COR_ERRO)
	_auto.set_pressed_no_signal(Regras.automatico)
	var n := Modelo.alertas.size()
	_aviso.text = "" if n == 0 else ("modelo: 1 alerta" if n == 1 else "modelo: %d alertas" % n)


# ---------------------------------------------------------------------------
# Esquerda: AGORA
# ---------------------------------------------------------------------------
func _montar_esquerda() -> void:
	var p := _painel(8, 66, 338, -8, false, false)
	_esquerda_scroll = ScrollContainer.new()
	_esquerda_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(_esquerda_scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	_esquerda_scroll.add_child(vb)

	vb.add_child(_secao("Agora"))
	_cartao(vb, Catalogo.AR, "Ar interno · DHT22")
	_cartao(vb, Catalogo.LUZ, "Luz sobre as plantas · LDR")
	_cartao(vb, Catalogo.EXTERNO, "Lá fora · estação meteorológica")
	_montar_canteiros_e_atuadores(vb)
	_montar_detalhe()


## "O que o Orion sabe": flutua sobre a cena quando um dispositivo é escolhido
func _montar_detalhe() -> void:
	_detalhe_caixa = _painel(346, -300, 346 + 440, -36, false, false)
	_detalhe_caixa.anchor_top = 1.0
	_detalhe_caixa.offset_top = -300
	_detalhe_caixa.offset_bottom = -36
	_detalhe_caixa.visible = false
	var dv := VBoxContainer.new()
	_detalhe_caixa.add_child(dv)
	var dh := HBoxContainer.new()
	dv.add_child(dh)
	var dt := _rotulo("O que o Orion sabe", 13, COR_SUAVE)
	dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(dt)
	var fechar := Button.new()
	fechar.text = "×"
	fechar.flat = true
	fechar.pressed.connect(func(): selecionar(""))
	dh.add_child(fechar)
	var rolagem := ScrollContainer.new()
	rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(rolagem)
	_detalhe = _rotulo("", 11, Color(0.8, 0.85, 0.9))
	_detalhe.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_detalhe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rolagem.add_child(_detalhe)


func _montar_canteiros_e_atuadores(vb: VBoxContainer) -> void:
	for i in 3:
		var c := _cartao(vb, Catalogo.SOLOS[i], "Canteiro %s · %s" % [Catalogo.CANTEIROS[i]["nome"],
			Catalogo.CANTEIROS[i]["cultura"]])
		var barra := ProgressBar.new()
		barra.min_value = 0
		barra.max_value = 1
		barra.step = 0.01
		barra.show_percentage = false
		barra.custom_minimum_size.y = 8
		var fundo := StyleBoxFlat.new()
		fundo.bg_color = Color(1, 1, 1, 0.08)
		fundo.set_corner_radius_all(3)
		barra.add_theme_stylebox_override("background", fundo)
		var cheio := StyleBoxFlat.new()
		cheio.bg_color = CORES_CANTEIRO[i]
		cheio.set_corner_radius_all(3)
		barra.add_theme_stylebox_override("fill", cheio)
		c["caixa"].add_child(barra)
		c["barra"] = barra
		c["caixa"].move_child(barra, 2)
	vb.add_child(_secao("Atuadores"))
	for a in Catalogo.ATUADORES:
		var c := _cartao(vb, a["entidade"], a["rotulo"])
		var botoes := HBoxContainer.new()
		c["caixa"].add_child(botoes)
		var b_on := Button.new()
		b_on.text = a["verbo_on"]
		b_on.pressed.connect(Gemeo.comando_manual.bind(a["entidade"], "on"))
		botoes.add_child(b_on)
		var b_off := Button.new()
		b_off.text = a["verbo_off"]
		b_off.pressed.connect(Gemeo.comando_manual.bind(a["entidade"], "off"))
		botoes.add_child(b_off)
		var b_auto := Button.new()
		b_auto.text = "Voltar ao automático"
		b_auto.pressed.connect(Gemeo.voltar_automatico.bind(a["entidade"]))
		botoes.add_child(b_auto)
		c["auto"] = b_auto
	vb.add_child(_secao("Outros"))
	_cartao(vb, Catalogo.RELOGIO, "Gateway · relógio da estufa")


func _secao(texto: String) -> Label:
	var l := _rotulo(texto.to_upper(), 12, COR_SUAVE)
	l.add_theme_font_override("font", _negrito)
	return l


func _cartao(pai: Control, id: String, titulo: String) -> Dictionary:
	var p := PanelContainer.new()
	p.theme_type_variation = "Cartao"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	p.add_child(vb)
	var cab := HBoxContainer.new()
	vb.add_child(cab)
	var t := _rotulo(titulo, 12, COR_SUAVE)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(t)
	var idade := _rotulo("", 11, COR_SUAVE)
	cab.add_child(idade)
	var valor := _rotulo("—", 20)
	valor.add_theme_font_override("font", _negrito)
	vb.add_child(valor)
	var sub := _rotulo("", 12, COR_SUAVE)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	p.gui_input.connect(_ao_clicar_cartao.bind(id))
	pai.add_child(p)
	var c := {"painel": p, "idade": idade, "valor": valor, "sub": sub, "caixa": vb}
	_cartoes[id] = c
	return c


func _ao_clicar_cartao(ev: InputEvent, id: String) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		selecionar("" if selecionado == id else id)


func selecionar(id: String) -> void:
	selecionado = id
	for k in _cartoes:
		_cartoes[k]["painel"].add_theme_stylebox_override("panel", _estilo_sel if k == id else _estilo_cartao)
	_detalhe_caixa.visible = id != ""
	if id != "" and _cartoes.has(id):
		_esquerda_scroll.ensure_control_visible.call_deferred(_cartoes[id]["painel"])
	_atualizar_detalhe()
	dispositivo_escolhido.emit(id)


func _atualizar_detalhe() -> void:
	if selecionado == "":
		return
	var e: Dictionary = Gemeo.entidades.get(selecionado, {})
	if e.is_empty():
		_detalhe.text = "%s\n(a entidade não está no Orion)" % selecionado
		return
	var limpo := {}
	for k in e:
		if not str(k).begins_with("_"):
			limpo[k] = e[k]
	_detalhe.text = "GET /v2/entities/%s?options=keyValues\n%s" % [selecionado, JSON.stringify(limpo, "  ")]


func _texto_idade(id: String) -> Array:
	var s := Gemeo.idade(id)
	if s == INF:
		return ["sem medida", COR_ERRO]
	var cor := COR_SUAVE if s <= Config.idade_maxima else (COR_ALERTA if s <= 60.0 else COR_ERRO)
	return ["há %d s" % int(s), cor]


func _atualizar_cartoes() -> void:
	for id in _cartoes:
		var cc: Dictionary = _cartoes[id]
		var ida := _texto_idade(id)
		cc["idade"].text = ida[0]
		cc["idade"].add_theme_color_override("font_color", ida[1])
	var c: Dictionary
	# ar
	c = _cartoes[Catalogo.AR]
	var t = Gemeo.valor(Catalogo.AR, "temperature")
	var ur = Gemeo.valor(Catalogo.AR, "humidity")
	if not (Catalogo.numero(t) and Catalogo.numero(ur)):
		c["valor"].text = "%s °C · %s %%" % [Catalogo.fmt_ou(t, 1), Catalogo.fmt_ou(ur, 0)]
		c["sub"].text = "sem medida completa"
	else:
		c["valor"].text = "%s °C · %s %%" % [Catalogo.fmt(t, 1), Catalogo.fmt(ur, 0)]
		c["sub"].text = "Déficit de pressão de vapor %s kPa%s" % [Catalogo.fmt(Catalogo.dpv(t, ur), 2),
			"  ·  ar saturado: risco de fungos" if ur >= 95.0 else ""]
	# luz
	c = _cartoes[Catalogo.LUZ]
	var lux = Gemeo.valor(Catalogo.LUZ, "illuminance")
	if Catalogo.numero(lux):
		c["valor"].text = "%s lx" % Catalogo.milhar(lux)
		c["sub"].text = "noite" if lux < 50 else ("sol forte" if lux > 50000 else "")
	# externo
	c = _cartoes[Catalogo.EXTERNO]
	var te = Gemeo.valor(Catalogo.EXTERNO, "temperature")
	var ue = Gemeo.valor(Catalogo.EXTERNO, "humidity")
	var rs = Gemeo.valor(Catalogo.EXTERNO, "solarRadiation")
	c["valor"].text = "%s °C · %s %%" % [Catalogo.fmt_ou(te, 1), Catalogo.fmt_ou(ue, 0)]
	c["sub"].text = "Radiação solar %s W/m²" % Catalogo.milhar_ou(rs)
	# canteiros
	for i in 3:
		c = _cartoes[Catalogo.SOLOS[i]]
		var th = Gemeo.valor(Catalogo.SOLOS[i], "soilMoisture")
		if Catalogo.numero(th):
			var ks := Catalogo.estresse(th)
			c["valor"].text = "%s m³/m³" % Catalogo.fmt(th, 3)
			c["barra"].value = ks
			c["sub"].text = ("sem estresse hídrico (Ks %s)" if ks >= 0.999 else "ESTRESSE HÍDRICO: Ks %s, a planta fecha os estômatos") % Catalogo.fmt(ks, 2)
			c["sub"].add_theme_color_override("font_color", COR_SUAVE if ks >= 0.999 else COR_ALERTA)
	# atuadores
	for a in Catalogo.ATUADORES:
		var id: String = a["entidade"]
		c = _cartoes[id]
		var est := Gemeo.estado_atuador(id)
		var pend := Gemeo.pendente(id)
		if est == "":
			c["valor"].text = "—"
		else:
			c["valor"].text = (a["on"] if est == "ON" else a["off"]).to_upper() + ("" if Gemeo.fresco(id) else "?")
			c["valor"].add_theme_color_override("font_color", COR_ALERTA if not Gemeo.fresco(id)
				else (COR_ON if est == "ON" else Color(0.88, 0.92, 0.96)))
		var linhas := []
		if est != "" and not Gemeo.fresco(id):
			linhas.append("sem notícia do dispositivo: este é o último estado que ele relatou")
		if Modelo.alertas.has(id):
			linhas.append("MODELO: não parece agir")
		if pend != "":
			linhas.append("comando %s esperando o dispositivo (PENDING)" % pend)
		if Gemeo.manual.get(id, false):
			linhas.append("MANUAL: o operador assumiu; as regras não comandam")
		elif Regras.desejado.has(id):
			var d: Dictionary = Regras.desejado[id]
			var prefixo := "automático" if Regras.automatico else "automático DESLIGADO (só avalia)"
			linhas.append("%s · quer %s · %s" % [prefixo, str(a["verbo_" + d["cmd"]]).to_lower(), d["motivo"]])
		else:
			linhas.append("nenhuma regra ligada para este atuador")
		c["sub"].text = "\n".join(linhas)
		c["auto"].visible = Gemeo.manual.get(id, false)
	# relógio
	c = _cartoes[Catalogo.RELOGIO]
	var g = Gemeo.entidades.get(Catalogo.RELOGIO)
	if g != null:
		c["valor"].text = "dia %s · %s" % [str(g.get("day", "—")), str(g.get("localTime", "—"))]
		c["sub"].text = "escala %s×: um dia da estufa em %s min reais" % [str(g.get("timeScale", 1)),
			Catalogo.fmt(1440.0 / maxf(1.0, Catalogo.num(g.get("timeScale"), 1.0)), 0)]


# ---------------------------------------------------------------------------
# Direita: abas
# ---------------------------------------------------------------------------
func _montar_direita() -> void:
	var p := _painel(-528, 66, -8, -8, true, false)
	_abas = TabContainer.new()
	p.add_child(_abas)
	_abas.add_child(_aba_historico())
	_abas.add_child(_aba_regras())
	_abas.add_child(_aba_eventos())
	_abas.add_child(_aba_plataforma())
	_abas.add_child(_aba_modelo())
	_abas.add_child(preload("res://scripts/desempenho.gd").new())
	for i in 6:
		_abas.set_tab_title(i, ["Histórico", "Regras", "Eventos", "Plataforma", "Modelo", "Desempenho"][i])
	_abas.tab_changed.connect(func(_i): atualizar())


func mostrar_aba(i: int) -> void:
	_abas.current_tab = i


func _aba_historico() -> Control:
	var vb := VBoxContainer.new()
	var cab := HBoxContainer.new()
	vb.add_child(cab)
	cab.add_child(_rotulo("Janela", 13, COR_SUAVE))
	var janela := OptionButton.new()
	for j in JANELAS:
		janela.add_item(j[1])
	for i in JANELAS.size():
		if is_equal_approx(JANELAS[i][0], Config.janela_minutos):
			janela.select(i)
	janela.item_selected.connect(_ao_mudar_janela)
	cab.add_child(janela)
	var nota := _rotulo("Cygnus → MySQL → API de histórico; o fim de cada linha vem do Orion", 11, COR_SUAVE)
	nota.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nota.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(nota)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 8)
	scroll.add_child(lista)
	for chave in ["temperatura", "umidade", "luz", "solo", "atuadores", "regras"]:
		var g := Grafico.new()
		lista.add_child(g)
		_graficos[chave] = g
	_graficos["temperatura"].titulo = "Temperatura (°C)"
	_graficos["umidade"].titulo = "Umidade do ar (%)"
	_graficos["umidade"].casas = 0
	_graficos["umidade"].y_min = 0.0
	_graficos["umidade"].y_max = 100.0
	_graficos["luz"].titulo = "Luz sobre as plantas (lx)"
	_graficos["luz"].casas = 0
	_graficos["luz"].y_min = 0.0
	_graficos["solo"].titulo = "Umidade do solo (m³/m³)"
	_graficos["solo"].casas = 2
	_graficos["solo"].y_min = 0.05
	_graficos["solo"].y_max = 0.45
	_graficos["solo"].faixas = [{"de": 0.05, "ate": Catalogo.THETA_CRITICO, "cor": Color(1, 0.55, 0.3, 0.10),
		"texto": "estresse hídrico (abaixo de %s)" % Catalogo.fmt(Catalogo.THETA_CRITICO, 3)}]
	_graficos["atuadores"].titulo = "Atuadores (colorido = ON)"
	_graficos["atuadores"].modo_estados = true
	_graficos["atuadores"].custom_minimum_size.y = 5 * 24 + 60
	_graficos["regras"].titulo = "Regras ativas"
	_graficos["regras"].modo_estados = true
	return vb


func _serie(id: String, atributo: String) -> Array:
	return Gemeo.series.get(id + "|" + atributo, [])


func _atualizar_graficos() -> void:
	if _abas == null or _abas.current_tab != 0:
		return
	var t1 := Gemeo.agora()
	var t0 := t1 - Gemeo.janela_minutos * 60.0
	var relogio := _serie(Catalogo.RELOGIO, "hour")
	for chave in ["temperatura", "umidade", "luz", "solo", "atuadores", "regras"]:
		var g = _graficos[chave]
		g.t0 = t0
		g.t1 = t1
		g.relogio_estufa = relogio
	_graficos["temperatura"].series = [
		{"nome": "ar interno", "cor": Color("#ff9f43"), "pontos": _serie(Catalogo.AR, "temperature")},
		{"nome": "lá fora", "cor": Color("#8fa3b8"), "pontos": _serie(Catalogo.EXTERNO, "temperature")}]
	_graficos["umidade"].series = [
		{"nome": "ar interno", "cor": Color("#4dabf7"), "pontos": _serie(Catalogo.AR, "humidity")},
		{"nome": "lá fora", "cor": Color("#8fa3b8"), "pontos": _serie(Catalogo.EXTERNO, "humidity")}]
	_graficos["luz"].series = [
		{"nome": "LDR", "cor": Color("#ffd43b"), "pontos": _serie(Catalogo.LUZ, "illuminance")}]
	var solos := []
	for i in 3:
		solos.append({"nome": Catalogo.CANTEIROS[i]["nome"], "cor": CORES_CANTEIRO[i],
			"pontos": _serie(Catalogo.SOLOS[i], "soilMoisture")})
	_graficos["solo"].series = solos
	var atu := []
	for a in Catalogo.ATUADORES:
		atu.append({"nome": a["rotulo"], "cor": COR_ON, "pontos": _serie(a["entidade"], "state")})
	_graficos["atuadores"].series = atu
	var regras := []
	for id in Regras.ordem:
		regras.append({"nome": "%s %s" % [str(id).get_slice(":", 3), Regras.nome(id).left(9)],
			"cor": COR_OK if Regras.habilitada(Regras.definicoes[id]) else Color(0.5, 0.5, 0.5),
			"pontos": _serie(id, "active")})
	_graficos["regras"].series = regras
	_graficos["regras"].custom_minimum_size.y = maxi(1, regras.size()) * 24 + 60
	# os limites das regras ligadas viram linhas de referência nos gráficos
	for chave in ["temperatura", "umidade", "luz", "solo"]:
		_graficos[chave].referencias = []
	for id in Regras.ordem:
		var r: Dictionary = Regras.definicoes[id]
		var cond = r.get("condition")
		if not Regras.habilitada(r) or not Regras.tem_condicao(cond):
			continue
		var alvo := ""
		match str(cond.get("attribute", "")):
			"temperature": alvo = "temperatura"
			"humidity": alvo = "umidade"
			"illuminance": alvo = "luz"
			"soilMoisture": alvo = "solo"
		if alvo == "":
			continue
		var n := str(id).get_slice(":", 3)
		_graficos[alvo].referencias.append({"y": float(cond.get("trigger", 0)), "cor": Color("#ffd43b"),
			"texto": "regra %s: gatilho" % n})
		if not is_equal_approx(float(cond.get("release", cond.get("trigger", 0))), float(cond.get("trigger", 0))):
			_graficos[alvo].referencias.append({"y": float(cond.get("release", 0)), "cor": Color(1, 0.83, 0.23, 0.55),
				"texto": "regra %s: libera" % n})
	for g in _graficos.values():
		g.queue_redraw()


func _aba_regras() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var cab := HBoxContainer.new()
	vb.add_child(cab)
	_btn_nova = Button.new()
	_btn_nova.text = "+ Nova regra"
	_btn_nova.pressed.connect(abrir_editor.bind(""))
	cab.add_child(_btn_nova)
	var dica := _rotulo("As regras moram no Orion (entidades ControlRule). O tempo é o da estufa.", 11, COR_SUAVE)
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(dica)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var corpo := VBoxContainer.new()
	corpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corpo.add_theme_constant_override("separation", 8)
	scroll.add_child(corpo)
	_editor = EditorRegra.new()
	_editor.visible = false
	_editor.salvar.connect(_ao_salvar_regra)
	_editor.cancelar.connect(_ao_cancelar_editor)
	corpo.add_child(_editor)
	_lista_regras = VBoxContainer.new()
	_lista_regras.add_theme_constant_override("separation", 6)
	corpo.add_child(_lista_regras)
	return vb


func _ao_mudar_janela(i: int) -> void:
	Gemeo.mudar_janela(JANELAS[i][0])
	_atualizar_graficos()


func _ao_cancelar_editor() -> void:
	_editor.visible = false
	_btn_nova.disabled = false


func _ao_ligar_regra(ligada: bool, id: String) -> void:
	Regras.alternar(id, ligada)


func _ao_salvar_regra(def: Dictionary) -> void:
	Regras.salvar(def)
	_editor.visible = false
	_btn_nova.disabled = false


func abrir_editor(id: String) -> void:
	mostrar_aba(1)
	if id == "":
		_editor.limpar()
	else:
		_editor.editar(id, Regras.definicoes[id])
	_editor.visible = true
	_btn_nova.disabled = true


## Para os testes e as capturas de tela: abre o editor num modelo
func abrir_editor_modelo(indice: int) -> void:
	abrir_editor("")
	_editor._modelo.select(indice)
	_editor._ao_modelo(indice)


func _montar_lista_regras() -> void:
	if _lista_regras == null:
		return
	for filho in _lista_regras.get_children():
		filho.queue_free()
	_itens_regra.clear()
	if Regras.ordem.is_empty():
		var vazio := _rotulo("Nenhuma regra no Orion. Crie uma em \"+ Nova regra\" (há modelos prontos) " +
			"ou rode o preparador de novo para gravar os exemplos.", 12, COR_SUAVE)
		vazio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lista_regras.add_child(vazio)
	for id in Regras.ordem:
		var r: Dictionary = Regras.definicoes[id]
		var p := PanelContainer.new()
		p.theme_type_variation = "Cartao"
		var vb := VBoxContainer.new()
		p.add_child(vb)
		var cab := HBoxContainer.new()
		vb.add_child(cab)
		var liga := CheckBox.new()
		liga.button_pressed = Regras.ligada(r)
		liga.tooltip_text = "Ligar ou desligar a regra (grava enabled no Orion)"
		liga.toggled.connect(_ao_ligar_regra.bind(id))
		cab.add_child(liga)
		var nome := _rotulo("%s · %s" % [str(id).get_slice(":", 3), str(r.get("name", ""))], 14)
		nome.add_theme_font_override("font", _negrito)
		nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nome.clip_text = true
		cab.add_child(nome)
		var lampada := _rotulo("", 12)
		cab.add_child(lampada)
		var descricao := _rotulo(Regras.descrever(r) if Regras.problema(r) == "" else "não será executada até ser corrigida", 12, Color(0.8, 0.85, 0.9))
		descricao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(descricao)
		if str(r.get("description", "")) != "":
			var extra := _rotulo(str(r["description"]), 11, COR_SUAVE)
			extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(extra)
		var situacao := _rotulo("", 11, COR_ESTUFA)
		situacao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(situacao)
		var botoes := HBoxContainer.new()
		botoes.alignment = BoxContainer.ALIGNMENT_END
		vb.add_child(botoes)
		var editar := Button.new()
		editar.text = "Editar"
		editar.pressed.connect(abrir_editor.bind(id))
		botoes.add_child(editar)
		var apagar := Button.new()
		apagar.text = "Apagar"
		apagar.pressed.connect(_pedir_apagar.bind(id))
		botoes.add_child(apagar)
		_lista_regras.add_child(p)
		_itens_regra[id] = {"liga": liga, "lampada": lampada, "situacao": situacao}
	_atualizar_lista_regras()


func _pedir_apagar(id: String) -> void:
	_apagar_id = id
	_confirmar.dialog_text = "Apagar a regra '%s' do Orion?\nIsso remove a entidade %s; o histórico dela continua no MySQL." % [
		Regras.nome(id), id]
	_confirmar.popup_centered()


func _atualizar_lista_regras() -> void:
	for id in _itens_regra:
		if not Regras.definicoes.has(id):
			continue
		var item: Dictionary = _itens_regra[id]
		var ligada := Regras.ligada(Regras.definicoes[id])
		var invalida: bool = Regras.problema(Regras.definicoes[id]) != ""
		item["liga"].set_pressed_no_signal(ligada)
		var st: Dictionary = Regras.estado.get(id, {})
		var ativa: bool = ligada and st.get("ativa", false) == true
		item["lampada"].text = "● ATIVA" if ativa else ("○ em espera" if ligada else "desligada")
		if invalida:
			item["lampada"].text = "inválida"
		item["lampada"].add_theme_color_override("font_color", COR_ERRO if invalida else (COR_OK if ativa else COR_SUAVE))
		item["situacao"].text = "inválida: " + Regras.problema(Regras.definicoes[id]) if invalida else (
			str(st.get("situacao", "")) if ligada else "")


func _aba_eventos() -> Control:
	_eventos = RichTextLabel.new()
	_eventos.bbcode_enabled = true
	_eventos.scroll_following = true
	_eventos.selection_enabled = true
	_eventos.add_theme_font_size_override("normal_font_size", 12)
	_eventos.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return _eventos


func _ao_evento(_texto: String, _tipo: String) -> void:
	var e: Dictionary = Gemeo.eventos[-1]
	var cores := {"comando": "#4dabf7", "regra": "#69db7c", "erro": "#ff8787", "info": "#c9d2dc", "modelo": "#ffd43b"}
	_eventos.append_text("[color=#7f8b99]%s[/color] [color=#73d9c7]estufa %s[/color]  [color=%s]%s[/color]\n" % [
		Catalogo.hora_local_seg(e["t"]), e["estufa"], cores.get(e["tipo"], "#c9d2dc"),
		str(e["texto"]).replace("[", "(").replace("]", ")")])
	if _eventos.get_paragraph_count() > 400:
		_eventos.remove_paragraph(0)


func _aba_plataforma() -> Control:
	_plataforma = RichTextLabel.new()
	_plataforma.bbcode_enabled = true
	_plataforma.selection_enabled = true
	_plataforma.add_theme_font_size_override("normal_font_size", 12)
	_plataforma.add_theme_font_size_override("bold_font_size", 12)
	_plataforma.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return _plataforma


func _atualizar_plataforma() -> void:
	if _abas.current_tab != 3:
		return
	var linhas := []
	linhas.append("[b]Orion[/b]  %s  %s" % [Config.orion, "[color=#69db7c]respondendo[/color]" if Orion.ok["orion"]
		else "[color=#ff8787]sem resposta[/color]"])
	linhas.append("[b]Histórico[/b]  %s  %s" % [Config.historico, "[color=#69db7c]respondendo[/color]" if Orion.ok["historico"]
		else "[color=#ff8787]sem resposta[/color]"])
	linhas.append("[b]Tenant[/b]  fiware-service: %s · fiware-servicepath: %s" % [Config.service, Config.servicepath])
	linhas.append("[b]Respostas[/b]  Orion %d · histórico %d · erros %d" % [Orion.respostas["orion"],
		Orion.respostas["historico"], Orion.erros])
	if Orion.ultimo_erro != "":
		linhas.append("[b]Último erro[/b]  [color=#ffa94d]%s[/color]" % Orion.ultimo_erro.replace("[", "("))
	linhas.append("")
	linhas.append("[b]O gêmeo lê, a cada %s s:[/b]" % Catalogo.fmt(Config.intervalo_contexto, 0))
	linhas.append("GET /v2/entities?q=refGreenhouse==%s&options=keyValues" % Config.estufa_id)
	linhas.append("[b]e escreve:[/b] PATCH de comandos nos atuadores · POST/PATCH/DELETE de ControlRule · %s" % Catalogo.GEMEO)
	linhas.append("")
	linhas.append("[table=3][cell][b]Entidade[/b]   [/cell][cell][b]Idade[/b]   [/cell][cell][b]Atributos[/b][/cell]")
	var ids := Gemeo.entidades.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = Gemeo.entidades[id]
		var atrs := []
		for k in e:
			var nome := str(k)
			if nome in ["id", "type", "TimeInstant", "refGreenhouse", "deviceModel", "_ts"] or nome.ends_with("_info") 					or str(e[k]) == "":
				continue
			atrs.append("%s=%s" % [nome, str(e[k])])
		var ida := _texto_idade(id)
		linhas.append("[cell]%s   [/cell][cell][color=#%s]%s[/color]   [/cell][cell]%s[/cell]" % [
			str(id).trim_prefix("urn:ngsi-ld:"), ida[1].to_html(false), ida[0], ", ".join(atrs)])
	linhas.append("[/table]")
	_plataforma.text = "\n".join(linhas)


# ---------------------------------------------------------------------------
# Modelo: o que a estufa deveria fazer
# ---------------------------------------------------------------------------
func _aba_modelo() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)
	_modelo_txt = RichTextLabel.new()
	_modelo_txt.bbcode_enabled = true
	_modelo_txt.fit_content = true
	_modelo_txt.add_theme_font_size_override("normal_font_size", 12)
	_modelo_txt.add_theme_font_size_override("bold_font_size", 12)
	vb.add_child(_modelo_txt)
	for chave in ["comparacao", "prev_t", "prev_ur"]:
		if chave == "prev_t":
			vb.add_child(_linha_cenario())
		var g := Grafico.new()
		g.custom_minimum_size.y = 140
		vb.add_child(g)
		_graficos[chave] = g
	_graficos["comparacao"].titulo = "Temperatura: medida e modelo, um passo à frente (°C)"
	_graficos["prev_t"].titulo = "E se: temperatura prevista (°C)"
	_graficos["prev_t"].eixo_estufa = true
	_graficos["prev_ur"].titulo = "E se: umidade do ar prevista (%)"
	_graficos["prev_ur"].eixo_estufa = true
	_graficos["prev_ur"].casas = 0
	return scroll


func _linha_cenario() -> Control:
	var h := HFlowContainer.new()
	for item in [["Ventilador", "ligado", "desligado"], ["Tela", "estendida", "recolhida"], ["Válvulas", "abertas", "fechadas"]]:
		h.add_child(_rotulo(item[0], 12, COR_SUAVE))
		var o := OptionButton.new()
		for texto in ["como está", item[1], item[2]]:
			o.add_item(texto)
		o.item_selected.connect(func(_i): _atualizar_modelo())
		h.add_child(o)
		_cenario.append(o)
	_horizonte = OptionButton.new()
	for texto in ["1 h", "2 h", "4 h"]:
		_horizonte.add_item(texto)
	_horizonte.select(1)
	_horizonte.item_selected.connect(func(_i): _atualizar_modelo())
	h.add_child(_horizonte)
	return h


func escolher_cenario(ventilador: int, tela: int, valvulas: int) -> void:
	_cenario[0].select(ventilador)
	_cenario[1].select(tela)
	_cenario[2].select(valvulas)
	_atualizar_modelo()


func _atualizar_modelo() -> void:
	if _abas == null or _abas.current_tab != 4:
		return
	if not Modelo.pronto:
		_modelo_txt.text = "Esperando a primeira medida do ar, da estação externa e do relógio."
		return
	var ep: Dictionary = Modelo.erro_previsao()
	var l := []
	l.append("O que a estufa [b]deveria[/b] fazer: balanços de calor, vapor e água, com parâmetros de projeto. Não comanda nada.")
	l.append("[table=2][cell]Temperatura medida e esperada   [/cell][cell]%s °C e %s °C (resíduo %s)[/cell]" % [
		Catalogo.fmt(Modelo.medido_t, 1), Catalogo.fmt(Modelo.previsto_t, 1), Catalogo.fmt(Modelo.residuo_t, 2)])
	l.append("[cell]Resíduo quadrático médio   [/cell][cell]%s °C nas últimas %d medidas · %d descartada(s)[/cell]" % [
		Catalogo.fmt(Modelo.reqm(), 2), Modelo.residuos.size(), Modelo.descartadas])
	l.append("[cell]Previsão de 60 min conferida   [/cell][cell]%s[/cell]" % ("ainda nenhuma" if ep["n"] == 0 else
		"erro médio %s °C em %d previsões (persistência: %s °C)" % [Catalogo.fmt(ep["modelo"], 2), ep["n"], Catalogo.fmt(ep["persistencia"], 2)]))
	for a in Catalogo.ATUADORES:
		var ef = Modelo.efeito.get(a["entidade"])
		var texto := "repouso: nada a testar"
		if ef != null:
			texto = str(ef["texto"]) if ef["valor"] == null else "%s (1 = age, 0 = não age)" % Catalogo.fmt(ef["valor"], 2)
		l.append("[cell]Efeito: %s   [/cell][cell]%s[/cell]" % [Catalogo.minuscula(a["rotulo"]), texto])
	l.append("[/table]")
	for t in Modelo.alertas.values():
		l.append("[color=#ff8787][b]Alerta:[/b] %s[/color]" % t)
	_modelo_txt.text = "\n".join(l)
	var g = _graficos["comparacao"]
	g.t1 = Gemeo.agora()
	g.t0 = g.t1 - minf(Gemeo.janela_minutos, 30.0) * 60.0
	g.relogio_estufa = _serie(Catalogo.RELOGIO, "hour")
	g.series = [{"nome": "medida", "cor": Color("#ff9f43"), "pontos": _serie(Catalogo.AR, "temperature")},
		{"nome": "modelo", "cor": Color("#63e6be"), "pontos": _serie("modelo", "temperature")}]
	g.queue_redraw()
	var cenario := {}
	for i in 3:
		if _cenario[i].selected > 0:
			cenario[["ventilador", "tela", "valvulas"][i]] = _cenario[i].selected == 1
	var minutos: float = [60.0, 120.0, 240.0][_horizonte.selected]
	var atual: Array = Modelo.prever(minutos)
	var outro: Array = Modelo.prever(minutos, cenario)
	for par in [["prev_t", 1], ["prev_ur", 2]]:
		var gr = _graficos[par[0]]
		var sa: Array = []
		var sb: Array = []
		for k in atual.size():
			sa.append([atual[k][0], atual[k][par[1]]])
			sb.append([outro[k][0], outro[k][par[1]]])
		gr.t0 = atual[0][0]
		gr.t1 = atual[-1][0]
		gr.series = [{"nome": "como está", "cor": Color("#8fa3b8"), "pontos": sa}]
		if not cenario.is_empty():
			gr.series.append({"nome": "cenário", "cor": Color("#ffd43b"), "pontos": sb})
		gr.queue_redraw()


func _montar_dica() -> void:
	var l := _rotulo("arraste: girar · Shift ou botão do meio: deslocar · roda: aproximar · clique num dispositivo: o que o Orion sabe",
		12, Color(1, 1, 1, 0.55))
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = 1.0
	l.anchor_bottom = 1.0
	l.offset_left = 346
	l.offset_right = -536
	l.offset_top = -28
	l.offset_bottom = -8
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)


# ---------------------------------------------------------------------------
func atualizar() -> void:
	_atualizar_topo()
	_atualizar_cartoes()
	_atualizar_detalhe()
	_atualizar_graficos()
	_atualizar_plataforma()
	_atualizar_modelo()
