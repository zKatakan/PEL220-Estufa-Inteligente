extends Node
## PEL 220 | Gêmeo digital da estufa - CONFIGURAÇÃO (autoload "Config")
##
## Onde está a plataforma e qual é o tenant. Cada fonte sobrescreve a anterior:
##   1. os valores abaixo
##   2. res://config.json            (ao lado do project.godot)
##   3. user://config.json           (pasta do usuário: %APPDATA%\Godot\app_userdata\...)
##   4. a linha de comando:          godot --path . -- --orion=http://localhost:11026
##
## Endereços vistos DO SEU COMPUTADOR (localhost:<porta>), não os nomes dos contêineres:
## o Godot roda fora do Docker.

const CHAVES := ["orion", "historico", "service", "servicepath", "estufa_id",
	"intervalo_contexto", "intervalo_historico", "janela_minutos", "espera_comando",
	"idade_maxima", "captura", "captura_apos", "roteiro"]

var orion := "http://localhost:1026"        # API NGSI v2 do Orion
var historico := "http://localhost:8090"    # API de histórico (MySQL do Cygnus em JSON)
var service := "fei"                        # fiware-service
var servicepath := "/pel220"                # fiware-servicepath
var estufa_id := "urn:ngsi-ld:Greenhouse:001"
var intervalo_contexto := 1.0               # s entre duas leituras do Orion
var intervalo_historico := 15.0             # s entre duas leituras do histórico
var janela_minutos := 30.0                  # janela inicial dos gráficos (min reais)
var espera_comando := 10.0                  # s mínimos entre dois comandos ao mesmo atuador
var idade_maxima := 20.0                    # s: dado mais velho que isto está "parado"
var captura := ""                           # testes: prefixo de PNG; salva telas e sai
var captura_apos := 15.0                    # testes: s até a primeira tela
var roteiro := ""                           # "teste": roteiro de ponta a ponta (scripts/teste.gd)


func _ready() -> void:
	_ler_json("res://config.json")
	_ler_json("user://config.json")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var i := arg.find("=")
			_aplicar(arg.substr(2, i - 2), arg.substr(i + 1))
	orion = orion.rstrip("/")
	historico = historico.rstrip("/")
	print("[gemeo] Orion %s · histórico %s · tenant %s %s" % [orion, historico, service, servicepath])


func _ler_json(caminho: String) -> void:
	if not FileAccess.file_exists(caminho):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(caminho)) != OK:
		push_warning("config: %s não é um JSON válido (linha %d)" % [caminho, json.get_error_line()])
		return
	if typeof(json.data) == TYPE_DICTIONARY:
		for k in json.data:
			_aplicar(str(k), json.data[k])


func _aplicar(chave: String, valor) -> void:
	if not chave in CHAVES:
		push_warning("config: chave desconhecida '%s'" % chave)
		return
	if typeof(get(chave)) == TYPE_FLOAT:
		set(chave, float(valor))
	else:
		set(chave, str(valor))


## Cabeçalhos do tenant. Content-Type só quando há corpo: o Orion recusa GET com ele (400).
func cabecalhos(com_corpo: bool) -> PackedStringArray:
	var h := PackedStringArray(["fiware-service: " + service, "fiware-servicepath: " + servicepath])
	if com_corpo:
		h.append("Content-Type: application/json")
	return h
