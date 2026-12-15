extends Node
## PEL 220 | Gêmeo digital da estufa - CLIENTE HTTP (autoload "Orion")
##
## Tudo o que o gêmeo troca com a plataforma passa por aqui: um nó HTTPRequest novo
## por pedido (vários podem estar no ar ao mesmo tempo) e uma resposta já decodificada:
##
##   Orion.pedir(HTTPClient.METHOD_GET, url, null, "orion", _ao_responder)
##   func _ao_responder(codigo: int, dados) -> void      # codigo 0 = sem resposta
##
## servico "orion" leva os cabeçalhos do tenant (fiware-service e fiware-servicepath);
## "historico" não precisa deles.

signal servico_mudou(servico: String, ok: bool)

var ok := {"orion": false, "historico": false}     # a última resposta foi boa?
var respostas := {"orion": 0, "historico": 0}      # quantas respostas chegaram
var erros := 0
var ultimo_erro := ""


func pedir(metodo: int, url: String, corpo: Variant, servico: String, ao_terminar: Callable = Callable()) -> void:
	var http := HTTPRequest.new()
	http.timeout = 6.0
	add_child(http)
	var cab := PackedStringArray()
	if servico == "orion":
		cab = Config.cabecalhos(corpo != null)
	elif corpo != null:
		cab.append("Content-Type: application/json")
	var texto := "" if corpo == null else JSON.stringify(corpo)
	http.request_completed.connect(_ao_completar.bind(http, servico, metodo, url, ao_terminar))
	var erro := http.request(url, cab, metodo, texto)
	if erro != OK:
		http.queue_free()
		_marcar(servico, false, "não consegui enviar o pedido (%s)" % error_string(erro))
		if ao_terminar.is_valid():
			ao_terminar.call(0, null)


func _ao_completar(resultado: int, codigo: int, _cab: PackedStringArray, bytes: PackedByteArray,
		http: HTTPRequest, servico: String, metodo: int, url: String, ao_terminar: Callable) -> void:
	http.queue_free()
	var dados: Variant = null
	var texto := bytes.get_string_from_utf8()
	if texto != "":
		var json := JSON.new()
		dados = json.data if json.parse(texto) == OK else texto
	if resultado != HTTPRequest.RESULT_SUCCESS:
		codigo = 0
		_marcar(servico, false, "%s sem resposta (%s)" % [servico, _texto_resultado(resultado)])
	else:
		respostas[servico] = int(respostas.get(servico, 0)) + 1
		_marcar(servico, codigo < 500, "")
		if codigo >= 400:
			erros += 1
			var descricao := str(dados.get("description", texto)) if dados is Dictionary else texto
			ultimo_erro = "%d em %s %s: %s" % [codigo, _nome_metodo(metodo), url.get_slice("?", 0), descricao]
			push_warning("[gemeo] " + ultimo_erro)
	if ao_terminar.is_valid():
		ao_terminar.call(codigo, dados)


func _marcar(servico: String, bom: bool, detalhe: String) -> void:
	if detalhe != "":
		ultimo_erro = detalhe
	if ok.get(servico) != bom:
		ok[servico] = bom
		servico_mudou.emit(servico, bom)


func _texto_resultado(r: int) -> String:
	match r:
		HTTPRequest.RESULT_CANT_CONNECT: return "não conectou"
		HTTPRequest.RESULT_CANT_RESOLVE: return "endereço desconhecido"
		HTTPRequest.RESULT_TIMEOUT: return "tempo esgotado"
		HTTPRequest.RESULT_CONNECTION_ERROR: return "conexão caiu"
	return "erro %d" % r


func _nome_metodo(m: int) -> String:
	match m:
		HTTPClient.METHOD_GET: return "GET"
		HTTPClient.METHOD_POST: return "POST"
		HTTPClient.METHOD_PATCH: return "PATCH"
		HTTPClient.METHOD_DELETE: return "DELETE"
		HTTPClient.METHOD_PUT: return "PUT"
	return str(m)
