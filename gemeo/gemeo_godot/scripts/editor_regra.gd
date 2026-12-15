extends PanelContainer
## PEL 220 | Gêmeo digital da estufa - O EDITOR DE REGRAS
##
## Monta a regra em campos e a entrega à interface (sinal "salvar"), que a grava no Orion.
## Os "modelos" preenchem o formulário com regras típicas da estufa, para começar mais rápido.

const Catalogo = preload("res://scripts/catalogo.gd")

signal salvar(definicao: Dictionary)
signal cancelar

const MODELOS := [
	{"titulo": "Ventilar no calor", "atuador": 0, "acao": "on", "cond": [0, "above", 30.0, 27.0, 0.0],
		"janela": [], "max": 0.0, "prio": 1, "desc": "Histerese na temperatura do ar"},
	{"titulo": "Ventilar com o ar saturado", "atuador": 0, "acao": "on", "cond": [1, "above", 95.0, 85.0, 5.0],
		"janela": [], "max": 30.0, "prio": 1, "desc": "Umidade alta por 5 min: risco de fungos"},
	{"titulo": "Sombra no pico do sol", "atuador": 1, "acao": "on", "cond": [],
		"janela": [11.0, 15.0], "max": 0.0, "prio": 1, "desc": "Horário fixo do relógio da estufa"},
	{"titulo": "Sombra com muita luz", "atuador": 1, "acao": "on", "cond": [2, "above", 60000.0, 40000.0, 10.0],
		"janela": [8.0, 17.0], "max": 0.0, "prio": 1, "desc": "Luz alta por 10 min, só de dia"},
	{"titulo": "Irrigar o canteiro A quando secar", "atuador": 2, "acao": "on", "cond": [3, "below", 0.24, 0.30, 0.0],
		"janela": [], "max": 60.0, "prio": 1, "desc": "Histerese na umidade do solo A"},
	{"titulo": "Irrigar o canteiro C de manhã", "atuador": 4, "acao": "on", "cond": [],
		"janela": [6.0, 6.5], "max": 0.0, "prio": 1, "desc": "Rega programada de 30 min"},
	{"titulo": "Não irrigar o canteiro B à noite", "atuador": 3, "acao": "off", "cond": [],
		"janela": [20.0, 5.0], "max": 0.0, "prio": 5, "desc": "Prioridade alta: segura a válvula fechada"},
]

var id_atual := ""
var _nome: LineEdit
var _desc: LineEdit
var _modelo: OptionButton
var _atuador: OptionButton
var _acao: OptionButton
var _usa_cond: CheckBox
var _cond_caixa: VBoxContainer
var _sensor: OptionButton
var _operador: OptionButton
var _gatilho: SpinBox
var _liberacao: SpinBox
var _manter: SpinBox
var _usa_janela: CheckBox
var _janela_caixa: HBoxContainer
var _de_h: SpinBox
var _de_m: SpinBox
var _ate_h: SpinBox
var _ate_m: SpinBox
var _maximo: SpinBox
var _prioridade: SpinBox
var _ligada: CheckBox
var _erro: Label
var _titulo: Label


func _init() -> void:
	theme_type_variation = "Cartao"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)

	var cab := HBoxContainer.new()
	vb.add_child(cab)
	_titulo = Label.new()
	_titulo.text = "Nova regra"
	_titulo.add_theme_font_size_override("font_size", 16)
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(_titulo)
	_modelo = OptionButton.new()
	_modelo.add_item("Começar de um modelo…")
	for m in MODELOS:
		_modelo.add_item(m["titulo"])
	_modelo.item_selected.connect(_ao_modelo)
	cab.add_child(_modelo)

	_nome = _campo_texto(vb, "Nome", "ex.: Ventilar no calor")
	_desc = _campo_texto(vb, "Descrição", "opcional")

	var linha := _linha(vb, "Atuador")
	_atuador = OptionButton.new()
	for a in Catalogo.ATUADORES:
		_atuador.add_item(a["rotulo"])
	_atuador.item_selected.connect(func(_i): _atualizar_acoes())
	_atuador.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha.add_child(_atuador)
	_acao = OptionButton.new()
	_acao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha.add_child(_acao)
	_atualizar_acoes()

	_usa_cond = CheckBox.new()
	_usa_cond.text = "Quando um sensor passar de um limite"
	_usa_cond.toggled.connect(func(v): _cond_caixa.visible = v)
	vb.add_child(_usa_cond)
	_cond_caixa = VBoxContainer.new()
	vb.add_child(_cond_caixa)
	linha = _linha(_cond_caixa, "Sensor")
	_sensor = OptionButton.new()
	for s in Catalogo.SENSORES:
		_sensor.add_item(s["rotulo"])
	_sensor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sensor.item_selected.connect(func(_i): _ajustar_faixa(true))
	linha.add_child(_sensor)
	_operador = OptionButton.new()
	_operador.add_item("acima de")
	_operador.add_item("abaixo de")
	linha.add_child(_operador)
	linha = _linha(_cond_caixa, "Gatilho")
	_gatilho = _spin(linha, 0, 100, 0.5, "")
	_gatilho.custom_minimum_size.x = 140
	_rotulo(linha, "libera em")
	_liberacao = _spin(linha, 0, 100, 0.5, "")
	_liberacao.custom_minimum_size.x = 140
	linha = _linha(_cond_caixa, "Mantida por")
	_manter = _spin(linha, 0, 600, 1, " min")
	_rotulo(linha, "da estufa antes de agir")
	_ajustar_faixa(true)

	_usa_janela = CheckBox.new()
	_usa_janela.text = "Só dentro de um horário (relógio da estufa)"
	_usa_janela.toggled.connect(func(v): _janela_caixa.visible = v)
	vb.add_child(_usa_janela)
	_janela_caixa = HBoxContainer.new()
	vb.add_child(_janela_caixa)
	_rotulo(_janela_caixa, "das")
	_de_h = _spin(_janela_caixa, 0, 23, 1, " h")
	_de_m = _spin(_janela_caixa, 0, 55, 5, " min")
	_rotulo(_janela_caixa, "às")
	_ate_h = _spin(_janela_caixa, 0, 23, 1, " h")
	_ate_m = _spin(_janela_caixa, 0, 55, 5, " min")

	linha = _linha(vb, "Tempo máximo")
	_maximo = _spin(linha, 0, 1440, 5, " min")
	_rotulo(linha, "(0 = sem limite)")
	linha = _linha(vb, "Prioridade")
	_prioridade = _spin(linha, 1, 10, 1, "")
	_ligada = CheckBox.new()
	_ligada.text = "Regra ligada"
	_ligada.button_pressed = true
	linha.add_child(_ligada)

	_erro = Label.new()
	_erro.add_theme_color_override("font_color", Color("#ff8787"))
	_erro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_erro)
	var botoes := HBoxContainer.new()
	botoes.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(botoes)
	var b_cancelar := Button.new()
	b_cancelar.text = "Cancelar"
	b_cancelar.pressed.connect(func(): cancelar.emit())
	botoes.add_child(b_cancelar)
	var b_salvar := Button.new()
	b_salvar.text = "Salvar no Orion"
	b_salvar.pressed.connect(_ao_salvar)
	botoes.add_child(b_salvar)
	limpar()


# -- montagem -----------------------------------------------------------------------
func _linha(pai: Control, texto: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	pai.add_child(h)
	var l := Label.new()
	l.text = texto
	l.custom_minimum_size.x = 100
	l.add_theme_color_override("font_color", Color(0.6, 0.67, 0.75))
	h.add_child(l)
	return h


func _rotulo(pai: Control, texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.add_theme_color_override("font_color", Color(0.6, 0.67, 0.75))
	pai.add_child(l)


func _campo_texto(pai: Control, texto: String, dica: String) -> LineEdit:
	var h := _linha(pai, texto)
	var e := LineEdit.new()
	e.placeholder_text = dica
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(e)
	return e


func _spin(pai: Control, lo: float, hi: float, passo: float, sufixo: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = passo
	s.suffix = sufixo
	s.custom_minimum_size.x = 104
	pai.add_child(s)
	return s


func _atualizar_acoes() -> void:
	var a: Dictionary = Catalogo.ATUADORES[_atuador.selected]
	var antes := _acao.selected
	_acao.clear()
	_acao.add_item("%s (on)" % a["verbo_on"])
	_acao.add_item("%s (off)" % a["verbo_off"])
	_acao.select(maxi(0, antes))


func _ajustar_faixa(sugerir: bool) -> void:
	var s: Dictionary = Catalogo.SENSORES[_sensor.selected]
	for sb in [_gatilho, _liberacao]:
		sb.min_value = s["min"]
		sb.max_value = s["max"]
		sb.step = s["passo"] if s["passo"] < 1.0 else s["passo"] / 10.0
		sb.suffix = " " + s["unidade"]
	if sugerir:
		_gatilho.value = (s["min"] + s["max"]) / 2.0
		_liberacao.value = _gatilho.value


# -- preencher e ler ----------------------------------------------------------------
func limpar() -> void:
	id_atual = ""
	_titulo.text = "Nova regra"
	_nome.text = ""
	_desc.text = ""
	_modelo.select(0)
	_atuador.select(0)
	_atualizar_acoes()
	_acao.select(0)
	_usa_cond.button_pressed = true
	_cond_caixa.visible = true
	_sensor.select(0)
	_operador.select(0)
	_ajustar_faixa(true)
	_manter.value = 0
	_usa_janela.button_pressed = false
	_janela_caixa.visible = false
	_de_h.value = 8
	_de_m.value = 0
	_ate_h.value = 18
	_ate_m.value = 0
	_maximo.value = 0
	_prioridade.value = 1
	_ligada.button_pressed = true
	_erro.text = ""


func _ao_modelo(indice: int) -> void:
	if indice <= 0:
		return
	var m: Dictionary = MODELOS[indice - 1]
	_nome.text = m["titulo"]
	_desc.text = m["desc"]
	_atuador.select(m["atuador"])
	_atualizar_acoes()
	_acao.select(0 if m["acao"] == "on" else 1)
	var c: Array = m["cond"]
	_usa_cond.button_pressed = not c.is_empty()
	_cond_caixa.visible = not c.is_empty()
	if not c.is_empty():
		_sensor.select(c[0])
		_ajustar_faixa(false)
		_operador.select(0 if c[1] == "above" else 1)
		_gatilho.value = c[2]
		_liberacao.value = c[3]
		_manter.value = c[4]
	var j: Array = m["janela"]
	_usa_janela.button_pressed = not j.is_empty()
	_janela_caixa.visible = not j.is_empty()
	if not j.is_empty():
		_de_h.value = floor(j[0])
		_de_m.value = round(fmod(j[0], 1.0) * 60.0)
		_ate_h.value = floor(j[1])
		_ate_m.value = round(fmod(j[1], 1.0) * 60.0)
	_maximo.value = m["max"]
	_prioridade.value = m["prio"]


## Abre o editor com uma regra que veio do Orion
func editar(id: String, r: Dictionary) -> void:
	limpar()
	id_atual = id
	_titulo.text = "Editar regra %s" % id.get_slice(":", 3)
	_nome.text = str(r.get("name", ""))
	_desc.text = str(r.get("description", ""))
	for i in Catalogo.ATUADORES.size():
		if Catalogo.ATUADORES[i]["entidade"] == str(r.get("refActuator", "")):
			_atuador.select(i)
	_atualizar_acoes()
	_acao.select(0 if str(r.get("action", "on")) == "on" else 1)
	var cond = r.get("condition")
	var tem := Regras.tem_condicao(cond)
	_usa_cond.button_pressed = tem
	_cond_caixa.visible = tem
	if tem:
		for i in Catalogo.SENSORES.size():
			var s: Dictionary = Catalogo.SENSORES[i]
			if s["entidade"] == str(cond["sensor"]) and s["atributo"] == str(cond.get("attribute", "")):
				_sensor.select(i)
		_ajustar_faixa(false)
		_operador.select(1 if str(cond.get("operator", "above")) == "below" else 0)
		_gatilho.value = Catalogo.num(cond.get("trigger"))
		_liberacao.value = Catalogo.num(cond.get("release"), _gatilho.value)
		_manter.value = Catalogo.num(cond.get("holdMinutes"))
	var janela = r.get("window")
	var tem_janela: bool = janela is Dictionary and Catalogo.hora_valida(janela.get("from")) and Catalogo.hora_valida(janela.get("to"))
	_usa_janela.button_pressed = tem_janela
	_janela_caixa.visible = tem_janela
	if tem_janela:
		var de := Catalogo.hora_de(janela["from"])
		var ate := Catalogo.hora_de(janela["to"])
		_de_h.value = floor(de)
		_de_m.value = round(fmod(de, 1.0) * 60.0)
		_ate_h.value = floor(ate)
		_ate_m.value = round(fmod(ate, 1.0) * 60.0)
	_maximo.value = Catalogo.num(r.get("maxMinutes"))
	_prioridade.value = Catalogo.num(r.get("priority"), 1.0)
	_ligada.button_pressed = r.get("enabled", false) == true


func _ao_salvar() -> void:
	_erro.text = ""
	if _nome.text.strip_edges() == "":
		_erro.text = "Dê um nome à regra."
		return
	if not _usa_cond.button_pressed and not _usa_janela.button_pressed:
		_erro.text = "Escolha uma condição, um horário ou os dois: sem nenhum, a regra ficaria sempre ativa."
		return
	var acima := _operador.selected == 0
	if _usa_cond.button_pressed:
		if acima and _liberacao.value > _gatilho.value:
			_erro.text = "Com \"acima de\", a liberação tem de ficar abaixo do gatilho (ou igual, sem histerese)."
			return
		if not acima and _liberacao.value < _gatilho.value:
			_erro.text = "Com \"abaixo de\", a liberação tem de ficar acima do gatilho (ou igual, sem histerese)."
			return
	var condicao := {}
	if _usa_cond.button_pressed:
		var s: Dictionary = Catalogo.SENSORES[_sensor.selected]
		condicao = {"sensor": s["entidade"], "attribute": s["atributo"], "operator": "above" if acima else "below",
			"trigger": _gatilho.value, "release": _liberacao.value, "holdMinutes": _manter.value}
	var janela := {}
	if _usa_janela.button_pressed:
		janela = {"from": "%02d:%02d" % [int(_de_h.value), int(_de_m.value)],
			"to": "%02d:%02d" % [int(_ate_h.value), int(_ate_m.value)]}
		if janela["from"] == janela["to"]:
			_erro.text = "O horário começa e termina no mesmo instante."
			return
	salvar.emit({
		"id": id_atual, "name": _nome.text.strip_edges(), "description": _desc.text.strip_edges(),
		"enabled": _ligada.button_pressed, "priority": _prioridade.value,
		"refActuator": Catalogo.ATUADORES[_atuador.selected]["entidade"],
		"action": "on" if _acao.selected == 0 else "off",
		"condition": condicao, "window": janela, "maxMinutes": _maximo.value,
	})
