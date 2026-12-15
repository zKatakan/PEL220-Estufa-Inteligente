extends VBoxContainer
## Monitoramento independente: dados físicos do simulador e eventos do gêmeo.
var http: HTTPRequest
var status: Label
var painel: Label
var eventos_label: Label
var barras: Array[ProgressBar] = []
var solos: Array[Label] = []
var anterior: Dictionary = {}
var inicio: Array = []
var tempo := 0.0
var stress := [0.0, 0.0, 0.0]
var ciclos := [0, 0, 0]
var planos := 0
var ia := 0
var convencional := 0
var recuperacoes := 0
var ultimo_mpc := "—"
var ultimo_ia := "—"

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var titulo := Label.new()
	titulo.text = "Indicadores de desempenho"
	titulo.add_theme_font_size_override("font_size", 20)
	add_child(titulo)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var corpo := VBoxContainer.new()
	corpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corpo.add_theme_constant_override("separation", 10)
	scroll.add_child(corpo)
	painel = Label.new()
	painel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	corpo.add_child(painel)
	for i in range(3):
		var l := Label.new()
		corpo.add_child(l)
		solos.append(l)
		var b := ProgressBar.new()
		b.max_value = 0.45
		b.show_percentage = false
		b.custom_minimum_size.y = 12
		corpo.add_child(b)
		barras.append(b)
	corpo.add_child(HSeparator.new())
	eventos_label = Label.new()
	eventos_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	corpo.add_child(eventos_label)
	var reset := Button.new()
	reset.text = "Reiniciar indicadores da sessão"
	corpo.add_child(reset)
	reset.pressed.connect(_reset)
	Gemeo.evento.connect(_evento)
	http = HTTPRequest.new()
	http.timeout = 3.0
	add_child(http)
	http.request_completed.connect(_receber)
	var timer := Timer.new()
	timer.wait_time = 1.0
	add_child(timer)
	timer.timeout.connect(_consultar)
	timer.start()
	_eventos_texto()
	_consultar()

func _reset() -> void:
	anterior.clear()
	inicio.clear()
	tempo = 0.0
	stress = [0.0, 0.0, 0.0]
	ciclos = [0, 0, 0]
	planos = 0
	ia = 0
	convencional = 0
	recuperacoes = 0
	ultimo_mpc = "—"
	ultimo_ia = "—"
	_eventos_texto()

func _consultar() -> void:
	if http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		if http.request("http://localhost:8080/api/estado") != OK:
			status.text = "API do simulador indisponível"

func _receber(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		status.text = "Sem atualização da API; últimos dados mantidos."
		anterior.clear()
		return
	var obj = JSON.parse_string(body.get_string_from_utf8())
	if not obj is Dictionary or not obj.has("fisica") or not obj.has("relogio"):
		status.text = "Resposta inválida do simulador"
		return
	var f: Dictionary = obj["fisica"]
	var c: Array = f["canteiros"]
	var v: Array = f["efeito"]["valvulas"]
	var hora: float = float(obj["relogio"]["dia"]) * 24.0 + float(obj["relogio"]["hora"])
	var litros: Array = []
	for i in range(3):
		litros.append(float(c[i]["litros"]))
	if not anterior.is_empty():
		for i in range(3):
			if litros[i] < float(anterior["litros"][i]) - 0.001 or hora < float(anterior["hora"]):
				_reset()
				break
	if inicio.is_empty():
		inicio = litros.duplicate()
	if not anterior.is_empty():
		var dt: float = (hora - float(anterior["hora"])) * 60.0
		# Exclui saltos manuais de relógio e lacunas grandes.
		if dt >= 0.0 and dt <= 10.0:
			tempo += dt
			for i in range(3):
				if float(anterior["ks"][i]) < 0.999:
					stress[i] += dt
				if bool(v[i]) and not bool(anterior["v"][i]):
					ciclos[i] += 1
	var ks: Array = []
	var total := 0.0
	for i in range(3):
		var agua: float = maxf(0.0, float(litros[i]) - float(inicio[i]))
		total += agua
		ks.append(float(c[i]["estresse"]))
		var theta: float = float(c[i]["umidade_solo"])
		barras[i].value = theta
		solos[i].text = "%s · %.3f m³/m³ · Ks %.3f\nÁgua: %.2f L | Aberturas: %d | Estresse: %.1f min" % [str(c[i]["cultura"]), theta, ks[i], agua, ciclos[i], stress[i]]
	anterior = {"hora": hora, "litros": litros, "ks": ks, "v": v.duplicate()}
	status.text = "API conectada · valores físicos de referência (simulação)"
	painel.text = "Água na sessão: %.2f L\nTempo observado: %.1f min simulados\nAberturas observadas: %d\nEstresse: estimativa por amostragem (Ks < 0,999)" % [total, tempo, ciclos[0]+ciclos[1]+ciclos[2]]

func _evento(texto: String, _tipo: String) -> void:
	if texto.begins_with("MPC:"):
		planos += 1
		ultimo_mpc = texto
	elif texto.begins_with("IA Isolation Forest:"):
		ultimo_ia = texto
		if "· anomalia ·" in texto:
			ia += 1
		elif "· normalizado ·" in texto:
			recuperacoes += 1
	elif texto.begins_with("Modelo:") and ("possível deriva" in texto or "pico ou leitura" in texto or "sensor travado" in texto):
		convencional += 1
	_eventos_texto()

func _eventos_texto() -> void:
	eventos_label.text = "MPC e detecção de falhas (sessão)\nPlanos MPC registrados: %d\nAlertas IA: %d | Normalizações IA: %d\nAlertas convencionais de solo/ar: %d\n\nÚltimo plano:\n%s\n\nÚltimo evento IA:\n%s\n\nContagens de eventos, não taxas de acerto. Aberturas e estresse são estimativas por amostragem." % [planos, ia, recuperacoes, convencional, ultimo_mpc, ultimo_ia]
