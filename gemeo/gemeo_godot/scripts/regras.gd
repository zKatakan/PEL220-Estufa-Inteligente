extends Node
## PEL 220 | Gêmeo digital da estufa - MOTOR DE REGRAS (autoload "Regras")
##
## As regras de controle são ENTIDADES NO ORION (tipo ControlRule): ficam guardadas na
## plataforma, aparecem no Postman e no histórico (Cygnus), e o gêmeo as lê a cada segundo.
## Cada regra liga (ou desliga) UM atuador quando a condição dela vale:
##
##   condição   um sensor acima/abaixo de um GATILHO; volta ao repouso no limite de LIBERAÇÃO
##              (histerese), opcionalmente só depois de valer por N minutos seguidos
##   horário    só age dentro de uma janela do relógio DA ESTUFA (ex.: 11:00 às 15:00)
##   duração    no máximo N minutos ativa; depois espera a condição se desfazer (rearme)
##   prioridade quando duas regras ativas disputam o mesmo atuador, vale a de maior prioridade
##              (empate: a de número menor). Sem regra ativa, o atuador volta ao REPOUSO (off).
##
## Uma regra sem condição é só de horário; com as duas, a condição só vale dentro do horário.
## O tempo das regras é o da estufa (o gateway gw001), que na simulação anda 60x mais rápido.
##
## Formato no Orion (normalized):
##   name Text · description Text · enabled Boolean · priority Number · action Text (on/off)
##   refGreenhouse Relationship · refActuator Relationship
##   condition StructuredValue {sensor, attribute, operator (above/below), trigger, release, holdMinutes}
##   window StructuredValue {from "HH:MM", to "HH:MM"} · maxMinutes Number (0 = sem limite)
##   escritos pelo gêmeo: active Boolean · lastReason Text · lastChange DateTime

const Catalogo = preload("res://scripts/catalogo.gd")

signal definicoes_mudaram    ## uma regra nova, apagada ou editada (no gêmeo ou fora dele)
signal estado_mudou          ## a cada avaliação

const TIPO := "ControlRule"
const CAMPOS := ["name", "description", "enabled", "priority", "refActuator", "action",
	"condition", "window", "maxMinutes"]

var automatico := true       ## falso: as regras são avaliadas, mas nenhum comando sai (modo sombra)
var definicoes := {}         ## id -> regra (keyValues)
var ordem: Array = []        ## ids em ordem
var estado := {}             ## id -> estado da avaliação
var desejado := {}           ## id do atuador -> {"cmd", "regra", "motivo"}
var _assinaturas := {}
var _encerrando := false
var irrigacao_propria := FileAccess.file_exists("res://irrigacao_ativa.txt")
var irrigando := [false, false, false]
var inicio_irrigacao := [-1.0, -1.0, -1.0]
var pausa_irrigacao := [-1.0, -1.0, -1.0]
var _bloqueio_irrigacao := {}
var mpc_ativo := FileAccess.file_exists("res://mpc_ativo.txt")
var _mpc_fim := [-1.0, -1.0, -1.0]



func _ready() -> void:
	Gemeo.contexto_atualizado.connect(_ao_contexto)


func _ao_contexto() -> void:
	if not Orion.ok["orion"] or not Gemeo.modo_lido or _encerrando:
		return
	_receber(Gemeo.regras_orion)
	_avaliar()


func _receber(lista: Array) -> void:
	var mudou := false
	var novas := {}
	for r in lista:
		var id := str(r.get("id", ""))
		novas[id] = r
		var assinatura := _assinatura(r)
		if _assinaturas.get(id) != assinatura:
			mudou = true
			_assinaturas[id] = assinatura
			if not estado.has(id):
				# Retoma o que o Orion diz (o gêmeo pode ter sido fechado com a regra ativa)
				var agora_min: float = Gemeo.relogio()["minutos"]
				estado[id] = {"ativa": r.get("active") == true,
					"desde": minf(agora_min, Catalogo.num(r.get("activeSince"), agora_min)),
					"cond_desde": -1.0, "travada": r.get("locked") == true,
					"motivo": str(r.get("lastReason", "")), "situacao": "", "gravado": 0.0}
			else:
				estado[id]["travada"] = false
				estado[id]["cond_desde"] = -1.0
	for id in definicoes.keys():
		if not novas.has(id):
			mudou = true
			estado.erase(id)
			_assinaturas.erase(id)
	definicoes = novas
	ordem = novas.keys()
	ordem.sort()
	if mudou:
		definicoes_mudaram.emit()


func _assinatura(r: Dictionary) -> String:
	var d := {}
	for c in CAMPOS:
		d[c] = r.get(c)
	return JSON.stringify(d, "", true)


# ---------------------------------------------------------------------------
# Avaliação (a cada leitura do Orion)
# ---------------------------------------------------------------------------
func _avaliar() -> void:
	var rel := Gemeo.relogio()
	var t: float = rel["minutos"]
	var hora: float = rel["hora"]
	for id in ordem:
		var r: Dictionary = definicoes[id]
		var st: Dictionary = estado[id]
		if t < float(st["desde"]):
			st["desde"] = t          # o relógio da estufa voltou (simulador reiniciado)
		if float(st["cond_desde"]) > t:
			st["cond_desde"] = t
		if not habilitada(r):
			var erro := problema(r)
			st["situacao"] = "inválida: " + erro if erro != "" and ligada(r) else "desligada"
			if st["ativa"]:
				_mudar(id, false, "regra desligada" if erro == "" else "regra inválida", t)
			continue
		var maximo := Catalogo.num(r.get("maxMinutes"))
		if not rel["fresco"]:
			_avaliar_sem_relogio(id, st, t, maximo)
			continue
		var na_janela := _na_janela(r.get("window"), hora)
		var cond = r.get("condition")
		if not tem_condicao(cond):
			_avaliar_horario(id, r, st, t, na_janela, maximo)
		else:
			_avaliar_condicao(id, cond, st, t, na_janela, maximo)
	for id in ordem:            # só depois de avaliar: senão o estado velho e o novo seriam gravados juntos
		_conciliar(id, definicoes[id], estado[id])
	_decidir_atuadores()
	estado_mudou.emit()


## Relógio da estufa mudo: ninguém sabe que horas são lá. Nada é ativado; o tempo máximo ainda vale,
## pela hora estimada, porque soltar é o lado seguro.
func _avaliar_sem_relogio(id: String, st: Dictionary, t: float, maximo: float) -> void:
	st["situacao"] = "relógio da estufa parado: mantém como está"
	if st["ativa"] and maximo > 0.0 and t - float(st["desde"]) >= maximo:
		st["travada"] = true
		_mudar(id, false, "tempo máximo de %d min" % int(maximo), t)


## O Orion precisa saber o que o gêmeo decidiu: se a gravação se perdeu (Orion fora do ar), grava de novo
func _conciliar(id: String, r: Dictionary, st: Dictionary) -> void:
	if (r.get("active") == true) != st["ativa"] and Gemeo.agora() - float(st["gravado"]) > 5.0:
		_gravar(id)


func _avaliar_horario(id: String, r: Dictionary, st: Dictionary, t: float, na_janela: bool, maximo: float) -> void:
	if not na_janela:
		st["travada"] = false
		st["situacao"] = "fora do horário"
		if st["ativa"]:
			_mudar(id, false, "fim do horário", t)
	elif st["ativa"]:
		if maximo > 0.0 and t - float(st["desde"]) >= maximo:
			st["travada"] = true
			_mudar(id, false, "tempo máximo de %d min" % int(maximo), t)
		else:
			st["situacao"] = "ativa há %d min" % int(t - float(st["desde"]))
	elif st["travada"]:
		st["situacao"] = "cumpriu o tempo máximo; espera o próximo horário"
	else:
		_mudar(id, true, "horário " + texto_janela(r.get("window")), t)


func _avaliar_condicao(id: String, cond: Dictionary, st: Dictionary, t: float, na_janela: bool, maximo: float) -> void:
	var v = Gemeo.valor_fresco(str(cond.get("sensor", "")), str(cond.get("attribute", "")))
	if v == null:
		st["situacao"] = "sem dado recente do sensor: mantém como está"
		return
	var acima := str(cond.get("operator", "above")) != "below"
	var gatilho := Catalogo.num(cond.get("trigger"))
	var liberacao := Catalogo.num(cond.get("release"), gatilho)
	var dispara: bool = v >= gatilho if acima else v <= gatilho
	var libera: bool
	if is_equal_approx(liberacao, gatilho):
		libera = not dispara
	else:
		libera = v <= liberacao if acima else v >= liberacao
	var s := Catalogo.sensor(str(cond.get("sensor", "")), str(cond.get("attribute", "")))
	var casas := int(s.get("casas", 2))
	var leitura := "%s %s" % [Catalogo.minuscula(str(s.get("rotulo", cond.get("attribute", "")))),
		Catalogo.fmt(v, casas) + " " + str(s.get("unidade", ""))]
	if st["ativa"]:
		if libera:
			_mudar(id, false, "%s, liberou em %s" % [leitura, Catalogo.fmt(liberacao, casas)], t)
		elif not na_janela:
			_mudar(id, false, "fim do horário", t)
		elif maximo > 0.0 and t - float(st["desde"]) >= maximo:
			st["travada"] = true
			_mudar(id, false, "tempo máximo de %d min" % int(maximo), t)
		else:
			st["situacao"] = "ativa: " + leitura
		return
	if st["travada"] and libera:
		st["travada"] = false                   # a condição se desfez: rearma
	if dispara and na_janela and not st["travada"]:
		var manter := Catalogo.num(cond.get("holdMinutes"))
		if float(st["cond_desde"]) < 0.0:
			st["cond_desde"] = t
		var passou := t - float(st["cond_desde"])
		if passou >= manter:
			st["cond_desde"] = -1.0
			_mudar(id, true, "%s, %s %s" % [leitura, "acima de" if acima else "abaixo de",
				Catalogo.fmt(gatilho, casas)], t)
		else:
			st["situacao"] = "condição vale há %d de %d min" % [int(passou), int(manter)]
	else:
		st["cond_desde"] = -1.0
		if st["travada"]:
			st["situacao"] = "cumpriu o tempo máximo; espera liberar"
		elif not na_janela:
			st["situacao"] = "fora do horário"
		else:
			st["situacao"] = "em espera: " + leitura


## Para cada atuador com regras ligadas: a regra ativa de maior prioridade manda; sem nenhuma, repouso
func _decidir_atuadores() -> void:
	desejado.clear()
	for a in Catalogo.ATUADORES:
		var alvo: String = a["entidade"]
		if irrigacao_propria and alvo in Catalogo.VALVULAS:
			_decidir_irrigacao(alvo)
			continue
		var alguma := false
		var vencedora := ""
		var melhor := -INF
		for id in ordem:
			var r: Dictionary = definicoes[id]
			if not habilitada(r) or str(r.get("refActuator", "")) != alvo:
				continue
			alguma = true
			var p := Catalogo.num(r.get("priority"), 1.0)
			if estado[id]["ativa"] and p > melhor:
				melhor = p
				vencedora = id
		if not alguma:
			continue
		var cmd := "off"
		var motivo := "repouso: nenhuma regra ativa"
		if vencedora != "":
			cmd = "on" if str(definicoes[vencedora].get("action", "on")) == "on" else "off"
			motivo = "regra '%s'" % nome(vencedora)
		desejado[alvo] = {"cmd": cmd, "regra": vencedora, "motivo": motivo}
		_aplicar(alvo, cmd, motivo)


## Extensão PEL220: previsão de 30 min sem irrigação e histerese por cultivo.
func _decidir_irrigacao(alvo: String) -> void:
	var i: int = Catalogo.VALVULAS.find(alvo)
	if not automatico or Gemeo.manual.get(alvo, false):
		irrigando[i] = false
		_mpc_fim[i] = -1.0
		return
	var rel := Gemeo.relogio()
	var t: float = rel["minutos"]
	var hora: float = rel["hora"]
	var limites := [[0.245, 0.30], [0.255, 0.32], [0.235, 0.29]]
	var th = Gemeo.valor_fresco(Catalogo.SOLOS[i], "soilMoisture")
	var seguro: bool = rel["fresco"] and Catalogo.numero(th) and Modelo.pronto
	if seguro:
		seguro = Modelo.solo_seguro(i, float(th))
	if t < float(inicio_irrigacao[i]):
		inicio_irrigacao[i] = -1.0
		pausa_irrigacao[i] = -1.0
		irrigando[i] = false
	if irrigando[i] and t - float(inicio_irrigacao[i]) >= 60.0:
		pausa_irrigacao[i] = t + 15.0
		irrigando[i] = false
	var ligar := false
	if seguro and hora >= 5.0 and hora < 20.0 and t >= float(pausa_irrigacao[i]):
		if mpc_ativo:
			if irrigando[i]:
				ligar = t < float(_mpc_fim[i]) and float(th) < 0.300
			else:
				var plano: Dictionary = Modelo.plano_mpc(i, float(th), minf(30.0, (20.0 - hora) * 60.0))
				ligar = float(plano["pulso"]) > 0.0
				if ligar and automatico and not Gemeo.manual.get(alvo, false):
					_mpc_fim[i] = t + float(plano["pulso"])
					Gemeo.registrar("MPC: %s · pulso %.0f min · custo %.2f · solo final %.3f" % [Catalogo.nome(alvo), plano["pulso"], plano["custo"], plano["final"]], "modelo")
		else:
			var futuro: float = float(Modelo.prever(30.0, {"valvulas": false})[-1][3+i])
			ligar = float(th) < float(limites[i][1]) if irrigando[i] else (float(th) <= float(limites[i][0]) or (futuro <= float(limites[i][0]) and float(th) < float(limites[i][1])))
	if not ligar and irrigando[i]:
		pausa_irrigacao[i] = t + 15.0
	if ligar and not irrigando[i]:
		inicio_irrigacao[i] = t
	irrigando[i] = ligar
	var cmd := "on" if ligar else "off"
	var bloqueio := ""
	if not rel["fresco"]:
		bloqueio = "relógio desatualizado"
	elif not Gemeo.fresco(Catalogo.SOLOS[i]):
		bloqueio = "sensor sem comunicação"
	elif not seguro:
		bloqueio = "sensor inválido, sob alerta ou modelo indisponível"
	elif hora < 5.0 or hora >= 20.0:
		bloqueio = "horário noturno"
	elif t < float(pausa_irrigacao[i]):
		bloqueio = "intervalo mínimo de 15 min"
	if automatico and not Gemeo.manual.get(alvo, false):
		if str(_bloqueio_irrigacao.get(alvo, "")) != bloqueio:
			Gemeo.registrar("Irrigação: %s · %s" % [Catalogo.nome(alvo), "bloqueio liberado" if bloqueio == "" else "bloqueada: " + bloqueio], "modelo")
		_bloqueio_irrigacao[alvo] = bloqueio
	else:
		_bloqueio_irrigacao.erase(alvo)
	var motivo := ("irrigação MPC" if mpc_ativo else "irrigação preditiva") if bloqueio == "" else "proteção: " + bloqueio
	desejado[alvo] = {"cmd": cmd, "regra": "", "motivo": motivo}
	_aplicar(alvo, cmd, motivo)


func _aplicar(alvo: String, cmd: String, motivo: String) -> void:
	if not automatico or Gemeo.manual.get(alvo, false):
		return
	var est := Gemeo.estado_atuador(alvo)
	if est == "":
		return                                   # o gêmeo ainda não sabe o estado: não arrisca
	# Fechamento MPC não deve esperar o cooldown do comando de abertura.
	# Repetições de OFF continuam limitadas; demais atuadores ficam inalterados.
	if irrigacao_propria and mpc_ativo and alvo in Catalogo.VALVULAS and cmd == "off":
		var ultimo: Dictionary = Gemeo.ultimo_comando.get(alvo, {})
		if est == "OFF" and Gemeo.pendente(alvo) != "on" and not (str(ultimo.get("cmd", "")) == "on" and Gemeo.comando_recente(alvo, 60.0)):
			return
		if str(ultimo.get("cmd", "")) == "off" and Gemeo.comando_recente(alvo, 2.0):
			return
		Gemeo.comandar(alvo, cmd, motivo)
		return
	if (est == "ON") == (cmd == "on"):
		return
	if Gemeo.comando_recente(alvo, Config.espera_comando):
		return                                   # dá tempo ao dispositivo de responder
	if Gemeo.pendente(alvo) != "" and Gemeo.comando_recente(alvo, 60.0):
		return                                   # comando no ar sem resposta (dispositivo sem energia?)
	Gemeo.comandar(alvo, cmd, motivo)


func _mudar(id: String, ativa: bool, motivo: String, t: float) -> void:
	var st: Dictionary = estado[id]
	st["ativa"] = ativa
	st["desde"] = t
	st["motivo"] = motivo
	st["situacao"] = ("ativa: " if ativa else "liberada: ") + motivo
	Gemeo.anotar(id + "|active", Gemeo.agora(), ativa)
	Gemeo.registrar("Regra '%s' %s: %s" % [nome(id), "ATIVOU" if ativa else "liberou", motivo], "regra")
	_gravar(id)


## Escreve na regra, no Orion, o que o gêmeo decidiu: se está ativa, desde quando e por quê
func _gravar(id: String) -> void:
	var st: Dictionary = estado[id]
	st["gravado"] = Gemeo.agora()
	var corpo := {
		"active": {"type": "Boolean", "value": st["ativa"]},
		"activeSince": {"type": "Number", "value": snappedf(float(st["desde"]), 0.1)},
		"locked": {"type": "Boolean", "value": st["travada"]},
		"lastReason": {"type": "Text", "value": Catalogo.limpar(str(st["motivo"]))},
		"lastChange": {"type": "DateTime", "value": Catalogo.iso_agora()},
	}
	Orion.pedir(HTTPClient.METHOD_POST, "%s/v2/entities/%s/attrs?type=%s" % [Config.orion, id, TIPO],
		corpo, "orion")


# ---------------------------------------------------------------------------
# Leitura (para a interface)
# ---------------------------------------------------------------------------
## A chave da regra (enabled), válida ou não
func ligada(r: Dictionary) -> bool:
	return r.get("enabled", false) == true


## Ligada E bem formada: só estas decidem
func habilitada(r: Dictionary) -> bool:
	return ligada(r) and problema(r) == ""


## O que há de errado com a regra ("" = nada). Pelo Postman chega qualquer coisa, e uma regra quebrada
## não pode derrubar as outras.
func problema(r: Dictionary) -> String:
	if Catalogo.atuador(str(r.get("refActuator", ""))).is_empty():
		return "refActuator não é um atuador da estufa"
	if not str(r.get("action", "")) in ["on", "off"]:
		return "action deve ser on ou off"
	for c in ["priority", "maxMinutes"]:
		if r.get(c) != null and not Catalogo.numero(r[c]):
			return c + " deve ser um número"
	var cond = r.get("condition")
	if cond != null and not cond is Dictionary:
		return "condition deve ser um objeto"
	if cond is Dictionary and not cond.is_empty():
		if Catalogo.sensor(str(cond.get("sensor", "")), str(cond.get("attribute", ""))).is_empty():
			return "condition: sensor ou atributo desconhecido"
		if not str(cond.get("operator", "above")) in ["above", "below"]:
			return "condition: operator deve ser above ou below"
		if not Catalogo.numero(cond.get("trigger")):
			return "condition: trigger deve ser um número"
		for c in ["release", "holdMinutes"]:
			if cond.get(c) != null and not Catalogo.numero(cond[c]):
				return "condition: %s deve ser um número" % c
		var folga := Catalogo.num(cond.get("release"), float(cond["trigger"])) - float(cond["trigger"])
		if folga > 0.0 and str(cond.get("operator", "above")) == "above" or folga < 0.0 and str(cond.get("operator", "above")) == "below":
			return "condition: release do lado errado do trigger"
	var janela = r.get("window")
	if janela != null and not janela is Dictionary:
		return "window deve ser um objeto"
	var tem_janela: bool = janela is Dictionary and not janela.is_empty()
	if tem_janela and not (Catalogo.hora_valida(janela.get("from")) and Catalogo.hora_valida(janela.get("to"))):
		return "window: from e to devem ser HH:MM"
	if not tem_condicao(cond) and not tem_janela:
		return "sem condição nem horário, ficaria sempre ativa"
	return ""


func tem_condicao(cond) -> bool:
	return cond is Dictionary and str(cond.get("sensor", "")) != ""


func _na_janela(janela, hora: float) -> bool:
	if not janela is Dictionary or not janela.has("from") or not janela.has("to"):
		return true
	var de := Catalogo.hora_de(janela["from"])
	var ate := Catalogo.hora_de(janela["to"])
	if is_equal_approx(de, ate):
		return true
	if de < ate:
		return hora >= de and hora < ate
	return hora >= de or hora < ate           # atravessa a meia-noite (20:00 às 05:00)


func texto_janela(janela) -> String:
	if not janela is Dictionary or not Catalogo.hora_valida(janela.get("from")) or not Catalogo.hora_valida(janela.get("to")):
		return "o dia todo"
	return "%s às %s" % [Catalogo.hora_texto(Catalogo.hora_de(janela["from"])),
		Catalogo.hora_texto(Catalogo.hora_de(janela["to"]))]


func nome(id: String) -> String:
	return str(definicoes.get(id, {}).get("name", id))


func ativa(id: String) -> bool:
	return estado.has(id) and estado[id]["ativa"]


func quantas_ativas() -> int:
	var n := 0
	for id in ordem:
		if ativa(id) and habilitada(definicoes[id]):
			n += 1
	return n


## Uma frase com a regra inteira (cartão da regra e aba Plataforma)
func descrever(r: Dictionary) -> String:
	var a := Catalogo.atuador(str(r.get("refActuator", "")))
	var verbo := str(a.get("verbo_" + str(r.get("action", "on")), r.get("action", "")))
	var partes := ["%s %s" % [verbo, Catalogo.minuscula(str(a.get("rotulo", r.get("refActuator", ""))))]]
	var cond = r.get("condition")
	if tem_condicao(cond):
		var s := Catalogo.sensor(str(cond["sensor"]), str(cond.get("attribute", "")))
		var casas := int(s.get("casas", 2))
		var acima := str(cond.get("operator", "above")) != "below"
		var gat := Catalogo.num(cond.get("trigger"))
		var lib := Catalogo.num(cond.get("release"), gat)
		var texto := "quando %s %s %s %s" % [Catalogo.minuscula(str(s.get("rotulo", cond.get("attribute", "")))),
			"passar de" if acima else "cair abaixo de", Catalogo.fmt(gat, casas), s.get("unidade", "")]
		if not is_equal_approx(gat, lib):
			texto += " (libera em %s)" % Catalogo.fmt(lib, casas)
		if Catalogo.num(cond.get("holdMinutes")) > 0.0:
			texto += ", mantido por %d min" % int(Catalogo.num(cond["holdMinutes"]))
		partes.append(texto)
	var janela = r.get("window")
	if janela is Dictionary and janela.has("from"):
		partes.append("das " + texto_janela(janela))
	if Catalogo.num(r.get("maxMinutes")) > 0.0:
		partes.append("no máximo %d min" % int(Catalogo.num(r["maxMinutes"])))
	partes.append("prioridade %d" % int(Catalogo.num(r.get("priority"), 1.0)))
	return " · ".join(partes)


# ---------------------------------------------------------------------------
# Gêmeo -> Orion: criar, editar, ligar/desligar e apagar regras
# ---------------------------------------------------------------------------
func proximo_id() -> String:
	var n := 0
	for id in ordem:
		n = maxi(n, int(str(id).get_slice(":", 3)))
	return "urn:ngsi-ld:ControlRule:%03d" % (n + 1)


## def: campos em keyValues (name, enabled, priority, refActuator, action, condition, window,
## maxMinutes, description) e "id" vazio para uma regra nova
func salvar(def: Dictionary) -> void:
	var id := str(def.get("id", ""))
	var nova := id == "" or not definicoes.has(id)
	if id == "":
		id = proximo_id()
	var atrs := {
		"name": {"type": "Text", "value": Catalogo.limpar(str(def.get("name", "regra")))},
		"description": {"type": "Text", "value": Catalogo.limpar(str(def.get("description", "")))},
		"enabled": {"type": "Boolean", "value": def.get("enabled", false) == true},
		"priority": {"type": "Number", "value": float(def.get("priority", 1))},
		"refGreenhouse": {"type": "Relationship", "value": Config.estufa_id},
		"refActuator": {"type": "Relationship", "value": str(def.get("refActuator", ""))},
		"action": {"type": "Text", "value": str(def.get("action", "on"))},
		"condition": {"type": "StructuredValue", "value": def.get("condition", {})},
		"window": {"type": "StructuredValue", "value": def.get("window", {})},
		"maxMinutes": {"type": "Number", "value": float(def.get("maxMinutes", 0))},
	}
	if nova:
		atrs["id"] = id
		atrs["type"] = TIPO
		atrs["active"] = {"type": "Boolean", "value": false}
		Orion.pedir(HTTPClient.METHOD_POST, Config.orion + "/v2/entities", atrs, "orion",
			_ao_gravar.bind(id, "criada"))
	else:
		Orion.pedir(HTTPClient.METHOD_POST, "%s/v2/entities/%s/attrs?type=%s" % [Config.orion, id, TIPO],
			atrs, "orion", _ao_gravar.bind(id, "atualizada"))


func alternar(id: String, ligada: bool) -> void:
	if definicoes.has(id):
		definicoes[id]["enabled"] = ligada       # já na tela; o Orion confirma na próxima leitura
	Orion.pedir(HTTPClient.METHOD_PATCH, "%s/v2/entities/%s/attrs?type=%s" % [Config.orion, id, TIPO],
		{"enabled": {"type": "Boolean", "value": ligada}}, "orion",
		_ao_gravar.bind(id, "ligada" if ligada else "desligada"))


func excluir(id: String) -> void:
	Orion.pedir(HTTPClient.METHOD_DELETE, "%s/v2/entities/%s?type=%s" % [Config.orion, id, TIPO], null,
		"orion", _ao_gravar.bind(id, "apagada"))


func _ao_gravar(codigo: int, dados, id: String, acao: String) -> void:
	if codigo in [201, 204]:
		Gemeo.registrar("Regra %s %s no Orion" % [id.get_slice(":", 3), acao], "info")
	else:
		var detalhe := str(dados.get("description", "")) if dados is Dictionary else str(dados)
		Gemeo.registrar("O Orion recusou a regra %s (%d): %s" % [id.get_slice(":", 3), codigo, detalhe], "erro")
	Gemeo.ler_contexto()


## Antes de fechar, o gêmeo devolve ao repouso o que ele mesmo ligou: sem ele, ninguém desligaria.
## (Se o programa for derrubado, isto não roda: a proteção definitiva tem de estar no dispositivo.)
func encerrar() -> void:
	if _encerrando:
		return
	for alvo in desejado:
		if automatico and not Gemeo.manual.get(alvo, false) and desejado[alvo]["cmd"] == "on" \
				and Gemeo.estado_atuador(alvo) == "ON":
			Gemeo.comandar(alvo, "off", "gêmeo fechando: repouso")
	for id in ordem:
		if ativa(id):
			_mudar(id, false, "gêmeo fechado", Gemeo.relogio()["minutos"])
	_encerrando = true


func mudar_automatico(ligado: bool) -> void:
	automatico = ligado
	Gemeo.publicar_modo()
	Gemeo.registrar("Controle automático %s" % ("LIGADO: as regras comandam" if ligado
		else "DESLIGADO: as regras só são avaliadas (modo sombra)"), "info")
