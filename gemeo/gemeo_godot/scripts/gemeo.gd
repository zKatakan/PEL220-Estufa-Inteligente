extends Node
## PEL 220 | Gêmeo digital da estufa - O ESTADO DO GÊMEO (autoload "Gemeo")
##
## O gêmeo só sabe da estufa o que a plataforma sabe. Os dois sentidos da comunicação:
##
##   plataforma -> gêmeo   a cada 1 s:  GET /v2/entities?q=refGreenhouse==<estufa>&options=keyValues
##                                      (os doze dispositivos e as regras de controle, num pedido só)
##                         a cada 15 s: GET <historico>/v1/series   (o passado, para os gráficos)
##   gêmeo -> plataforma   comandos:    PATCH /v2/entities/<atuador>/attrs?type=<tipo>
##                                      {"on": {"type": "command", "value": ""}}
##                         regras:      POST/PATCH/DELETE de entidades ControlRule (regras.gd)
##                         ele mesmo:   a entidade DigitalTwin:001 (estado do gêmeo), a cada 10 s
##
## Nunca fala com a estufa simulada nem com o MQTT: troque a estufa por uma real e nada muda aqui.

const Catalogo = preload("res://scripts/catalogo.gd")

signal contexto_atualizado      ## chegou uma leitura do Orion (boa ou não)
signal historico_atualizado     ## chegou uma leitura do histórico
signal evento(texto: String, tipo: String)   ## tipo: comando, regra, erro, info

const ATRIBUTOS_SERIE := ["temperature", "humidity", "illuminance", "soilMoisture", "state",
	"solarRadiation", "hour"]

var entidades := {}        ## id -> entidade em keyValues, com "_ts" (instante da medida, s desde 1970)
var estufa := {}           ## a entidade Greenhouse (nome, área, canteiros)
var regras_orion: Array = []   ## as entidades ControlRule, como vieram do Orion
var series := {}           ## "id|atributo" -> Array de [t, valor]
var manual := {}           ## id do atuador -> true: o operador assumiu e as regras não comandam
var ultimo_comando := {}   ## id do atuador -> {"t", "cmd", "origem"}
var eventos: Array = []    ## os últimos eventos, para a aba Eventos
var janela_minutos := 30.0
var ultima_resposta := 0.0 ## quando chegou a última leitura boa do Orion

var modo_lido := false     ## já sabemos o modo (automático, manuais) guardado no Orion?
var _modo_em := 0.0        ## quando o modo mudou aqui: por 4 s, uma leitura atrasada não o desfaz
var _lendo := false
var _lendo_hist := false
var _ultimo_ts := {}
var _comunicacao_solo := {}


func _ready() -> void:
	janela_minutos = Config.janela_minutos
	_timer(Config.intervalo_contexto, ler_contexto)
	_timer(Config.intervalo_historico, ler_historico)
	_timer(30.0, _ler_estufa)
	_timer(10.0, _publicar_gemeo)
	ler_contexto.call_deferred()
	ler_historico.call_deferred()
	_ler_estufa.call_deferred()


func _timer(segundos: float, funcao: Callable) -> void:
	var t := Timer.new()
	t.wait_time = segundos
	t.autostart = true
	t.timeout.connect(funcao)
	add_child(t)


func agora() -> float:
	return Time.get_unix_time_from_system()


# ---------------------------------------------------------------------------
# plataforma -> gêmeo: o contexto
# ---------------------------------------------------------------------------
func ler_contexto() -> void:
	if _lendo:
		return
	_lendo = true
	var q := ("refGreenhouse==" + Config.estufa_id).uri_encode()
	var url := "%s/v2/entities?options=keyValues&limit=500&q=%s" % [Config.orion, q]
	Orion.pedir(HTTPClient.METHOD_GET, url, null, "orion", _ao_ler_contexto)


func _ao_ler_contexto(codigo: int, dados) -> void:
	_lendo = false
	if codigo != 200 or not dados is Array:
		contexto_atualizado.emit()
		return
	ultima_resposta = agora()
	var regras: Array = []
	var vistos := {}
	for e in dados:
		if not e is Dictionary:
			continue
		var id := str(e.get("id", ""))
		var tipo := str(e.get("type", ""))
		if tipo == "ControlRule":
			regras.append(e)
			continue
		if tipo == "DigitalTwin":
			_ler_modo(e)
			continue
		e["_ts"] = Catalogo.iso_para_unix(str(e.get("TimeInstant", "")))
		entidades[id] = e
		vistos[id] = true
		_anotar_medidas(id, e)
	for id in entidades.keys():
		if not vistos.has(id):
			entidades.erase(id)        # removida do Orion (limpeza da estufa)
	regras_orion = regras
	modo_lido = true
	_verificar_comunicacao_solo()
	contexto_atualizado.emit()


func _verificar_comunicacao_solo() -> void:
	for id in Catalogo.SOLOS:
		var atual: bool = fresco(id)
		if not _comunicacao_solo.has(id):
			if atual:
				_comunicacao_solo[id] = true
			continue
		if atual == bool(_comunicacao_solo[id]):
			continue
		_comunicacao_solo[id] = atual
		registrar("Comunicação: %s · %s" % [Catalogo.nome(id), "restabelecida" if atual else "perdida: dados desatualizados"], "modelo")


## O modo mora no Orion, como as regras: reabrir o gêmeo, ou abrir outro, não devolve ao automático
## um atuador que o operador assumiu.
func _ler_modo(e: Dictionary) -> void:
	if agora() - _modo_em < 4.0:
		return
	if e.get("automaticControl") is bool:
		Regras.automatico = e["automaticControl"]
	if e.get("manualActuators") is Array:
		manual.clear()
		for id in e["manualActuators"]:
			manual[str(id)] = true


func publicar_modo() -> void:
	_modo_em = agora()
	Orion.pedir(HTTPClient.METHOD_POST, Config.orion + "/v2/op/update", {"actionType": "append", "entities": [{
		"id": Catalogo.GEMEO, "type": "DigitalTwin",
		"refGreenhouse": {"type": "Relationship", "value": Config.estufa_id},
		"automaticControl": {"type": "Boolean", "value": Regras.automatico},
		"manualActuators": {"type": "StructuredValue", "value": manual.keys()}}]}, "orion")


func _ler_estufa() -> void:
	var url := "%s/v2/entities/%s?options=keyValues" % [Config.orion, Config.estufa_id]
	Orion.pedir(HTTPClient.METHOD_GET, url, null, "orion", _ao_ler_estufa)


func _ao_ler_estufa(codigo: int, dados) -> void:
	if codigo == 200 and dados is Dictionary:
		estufa = dados


func _anotar_medidas(id: String, e: Dictionary) -> void:
	var t: float = e["_ts"]
	if t <= 0.0 or t <= float(_ultimo_ts.get(id, 0.0)):
		return                          # mesma medida da leitura anterior
	_ultimo_ts[id] = t
	for a in ATRIBUTOS_SERIE:
		if e.has(a):
			anotar(id + "|" + a, t, e[a])


## Guarda um ponto na série local (o histórico da API substitui o que for mais antigo)
func anotar(chave: String, t: float, v) -> void:
	if not series.has(chave):
		series[chave] = []
	var lista: Array = series[chave]
	if lista.size() > 0 and float(lista[-1][0]) >= t:
		return
	lista.append([t, v])
	var limite := agora() - janela_minutos * 60.0 - 120.0
	while lista.size() > 2 and float(lista[0][0]) < limite:
		lista.pop_front()


# ---------------------------------------------------------------------------
# plataforma -> gêmeo: o passado
# ---------------------------------------------------------------------------
func ler_historico() -> void:
	if _lendo_hist:
		return
	_lendo_hist = true
	var url := "%s/v1/series?minutos=%d&pontos=300" % [Config.historico, int(janela_minutos)]
	Orion.pedir(HTTPClient.METHOD_GET, url, null, "historico", _ao_ler_historico)


func _ao_ler_historico(codigo: int, dados) -> void:
	_lendo_hist = false
	if codigo != 200 or not dados is Dictionary:
		historico_atualizado.emit()
		return
	var todas = dados.get("series", {})
	if not todas is Dictionary:
		return
	for ent in todas:
		var s = todas[ent]
		if not s is Dictionary:
			continue
		for atributo in s:
			if atributo == "tipo" or not s[atributo] is Array:
				continue
			var chave := str(ent) + "|" + str(atributo)
			var pontos: Array = s[atributo]
			var fim := float(pontos[-1][0]) if pontos.size() > 0 else 0.0
			for p in series.get(chave, []):       # o que chegou pelo Orion depois do último ponto gravado
				if float(p[0]) > fim:
					pontos.append(p)
			series[chave] = pontos
	historico_atualizado.emit()


func mudar_janela(minutos: float) -> void:
	janela_minutos = minutos
	_lendo_hist = false
	ler_historico()


# ---------------------------------------------------------------------------
# Leitura do estado
# ---------------------------------------------------------------------------
func valor(id: String, atributo: String):
	var e = entidades.get(id)
	if e == null or not e.has(atributo):
		return null
	return e[atributo]


## Segundos desde a última medida da entidade (INF se nunca mediu)
func idade(id: String) -> float:
	var e = entidades.get(id)
	if e == null or float(e.get("_ts", 0.0)) <= 0.0:
		return INF
	return maxf(0.0, agora() - float(e["_ts"]))


func fresco(id: String) -> bool:
	return idade(id) <= Config.idade_maxima


## Número da medida, ou null se não há medida recente: uma regra não decide com dado parado
func valor_fresco(id: String, atributo: String):
	if not fresco(id):
		return null
	var v = valor(id, atributo)
	if v is float or v is int:
		return float(v)
	return null


## "ON", "OFF" ou "" (o gêmeo não sabe)
func estado_atuador(id: String) -> String:
	var v = valor(id, "state")
	return "" if v == null else str(v).to_upper()


## O estado, só se o dispositivo falou há pouco: sem notícia, o gêmeo não afirma que o ventilador gira
func estado_conhecido(id: String) -> String:
	return estado_atuador(id) if fresco(id) else ""


## Minuto da estufa (desde o dia 0) num instante unix, pelo relógio do gateway
func minutos_em(t: float) -> float:
	var g = entidades.get(Catalogo.RELOGIO)
	if g == null:
		return relogio()["minutos"]
	return Catalogo.num(g.get("day")) * 1440.0 + Catalogo.num(g.get("hour")) * 60.0 \
		+ (t - float(g.get("_ts", t))) * Catalogo.num(g.get("timeScale"), 1.0) / 60.0


## "on" ou "off" se há um comando esperando a resposta do dispositivo; "" se não
func pendente(id: String) -> String:
	for c in ["on", "off"]:
		if str(valor(id, c + "_status")) == "PENDING":
			return c
	return ""


func comando_recente(id: String, segundos: float) -> bool:
	var u = ultimo_comando.get(id)
	return u != null and agora() - float(u["t"]) < segundos


## O relógio DA ESTUFA (o gateway gw001), andando entre uma medida e outra na escala dele.
## Sem o gateway, o relógio do computador.
func relogio() -> Dictionary:
	var g = entidades.get(Catalogo.RELOGIO)
	if g != null and Catalogo.numero(g.get("hour")) and float(g.get("_ts", 0.0)) > 0.0:
		var escala := Catalogo.num(g.get("timeScale"), 1.0)
		var dt := maxf(0.0, agora() - float(g["_ts"]))
		var minutos := Catalogo.num(g.get("day")) * 1440.0 + float(g["hour"]) * 60.0 + dt * escala / 60.0
		return {"fonte": "gateway", "minutos": minutos, "dia": int(minutos / 1440.0),
			"hora": fposmod(minutos, 1440.0) / 60.0, "escala": escala, "fresco": dt <= Config.idade_maxima}
	var bias := float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	var local := agora() + bias
	return {"fonte": "computador", "minutos": local / 60.0, "dia": int(local / 86400.0),
		"hora": fposmod(local / 3600.0, 24.0), "escala": 1.0, "fresco": true}


# ---------------------------------------------------------------------------
# gêmeo -> plataforma: comandos
# ---------------------------------------------------------------------------
func comandar(id: String, cmd: String, origem: String) -> void:
	var url := "%s/v2/entities/%s/attrs?type=%s" % [Config.orion, id, Catalogo.tipo_de(id)]
	ultimo_comando[id] = {"t": agora(), "cmd": cmd, "origem": origem}
	Orion.pedir(HTTPClient.METHOD_PATCH, url, {cmd: {"type": "command", "value": ""}}, "orion",
		_ao_comandar.bind(id, cmd, origem))


func _ao_comandar(codigo: int, _dados, id: String, cmd: String, origem: String) -> void:
	var a := Catalogo.atuador(id)
	var verbo := str(a.get("verbo_" + cmd, cmd))
	if codigo == 204:
		registrar("%s: %s · %s" % [Catalogo.nome(id), verbo.to_lower(), origem], "comando")
	else:
		registrar("%s: o Orion não aceitou '%s' (%s)" % [Catalogo.nome(id), cmd,
			"sem resposta" if codigo == 0 else str(codigo)], "erro")


## O operador manda pelo gêmeo: o atuador sai do automático até ele devolver
func comando_manual(id: String, cmd: String) -> void:
	manual[id] = true
	publicar_modo()
	comandar(id, cmd, "operador (manual)")


func voltar_automatico(id: String) -> void:
	if manual.erase(id):
		publicar_modo()
		registrar("%s voltou ao controle automático" % Catalogo.nome(id), "info")


func registrar(texto: String, tipo: String) -> void:
	var r := relogio()
	var item := {"t": agora(), "estufa": Catalogo.hora_texto(r["hora"]), "texto": texto, "tipo": tipo}
	eventos.append(item)
	if eventos.size() > 300:
		eventos.pop_front()
	print("[gemeo] %s · estufa %s · %s" % [Catalogo.hora_local_seg(item["t"]), item["estufa"], texto])
	evento.emit(texto, tipo)


# ---------------------------------------------------------------------------
# gêmeo -> plataforma: o próprio gêmeo como entidade
# ---------------------------------------------------------------------------
func _publicar_gemeo() -> void:
	if not Orion.ok["orion"]:
		return
	var estresse := {}
	for i in Catalogo.SOLOS.size():
		var th = valor(Catalogo.SOLOS[i], "soilMoisture")
		if Catalogo.numero(th):
			estresse[Catalogo.CANTEIROS[i]["nome"]] = snappedf(Catalogo.estresse(float(th)), 0.01)
	var v := Engine.get_version_info()
	var r := relogio()
	var ent := {
		"id": Catalogo.GEMEO, "type": "DigitalTwin",
		"refGreenhouse": {"type": "Relationship", "value": Config.estufa_id},
		"software": {"type": "Text", "value": "Godot %d.%d.%d" % [v["major"], v["minor"], v["patch"]]},
		"activeRules": {"type": "Number", "value": Regras.quantas_ativas()},
		"modelResidual": {"type": "Number", "value": snappedf(Modelo.residuo_t, 0.01)},
		"modelAlerts": {"type": "StructuredValue", "value": _alertas_limpos()},
		"waterStress": {"type": "StructuredValue", "value": estresse},
		"greenhouseTime": {"type": "Text", "value": "dia %d %s" % [r["dia"], Catalogo.hora_texto(r["hora"])]},
		"lastSeen": {"type": "DateTime", "value": Catalogo.iso_agora()},
	}
	if Modelo.pronto:
		ent["predictedTemperature60"] = {"type": "Number", "value": snappedf(Modelo.prever(60.0)[-1][1], 0.1)}
	Orion.pedir(HTTPClient.METHOD_POST, Config.orion + "/v2/op/update",
		{"actionType": "append", "entities": [ent]}, "orion")


func _alertas_limpos() -> Array:
	var saida: Array = []
	for a in Modelo.alertas.values():
		saida.append(Catalogo.limpar(str(a)))
	return saida
