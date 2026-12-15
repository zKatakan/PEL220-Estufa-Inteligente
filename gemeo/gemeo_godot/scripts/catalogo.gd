extends RefCounted
## PEL 220 | Gêmeo digital da estufa - O CATÁLOGO
##
## O que o gêmeo espera encontrar no Orion (as entidades que o preparador provisionou) e as
## contas que ele sabe fazer com elas. Os nomes e os parâmetros vêm da estufa simulada da
## Aula 8 (dispositivos.py e fisica.py): o gêmeo conhece o projeto da estufa, mas só fica
## sabendo do estado dela pelo que a plataforma diz.

const ESTUFA := "urn:ngsi-ld:Greenhouse:001"
const AR := "urn:ngsi-ld:AirSensor:001"
const LUZ := "urn:ngsi-ld:LightSensor:001"
const SOLO_A := "urn:ngsi-ld:SoilSensor:001"
const SOLO_B := "urn:ngsi-ld:SoilSensor:002"
const SOLO_C := "urn:ngsi-ld:SoilSensor:003"
const VENTILADOR := "urn:ngsi-ld:Fan:001"
const TELA := "urn:ngsi-ld:ShadeScreen:001"
const VALVULA_A := "urn:ngsi-ld:IrrigationValve:001"
const VALVULA_B := "urn:ngsi-ld:IrrigationValve:002"
const VALVULA_C := "urn:ngsi-ld:IrrigationValve:003"
const EXTERNO := "urn:ngsi-ld:WeatherStation:001"
const RELOGIO := "urn:ngsi-ld:Gateway:001"
const GEMEO := "urn:ngsi-ld:DigitalTwin:001"       # o próprio gêmeo, também uma entidade

const SOLOS := [SOLO_A, SOLO_B, SOLO_C]
const VALVULAS := [VALVULA_A, VALVULA_B, VALVULA_C]
const CANTEIROS := [
	{"nome": "A", "cultura": "alface"},
	{"nome": "B", "cultura": "tomate"},
	{"nome": "C", "cultura": "manjericão"},
]

## O que uma regra pode observar: (entidade, atributo), com a faixa do editor
const SENSORES := [
	{"rotulo": "Temperatura do ar", "entidade": AR, "atributo": "temperature", "unidade": "°C",
		"casas": 1, "min": 0.0, "max": 50.0, "passo": 0.5},
	{"rotulo": "Umidade do ar", "entidade": AR, "atributo": "humidity", "unidade": "%",
		"casas": 0, "min": 0.0, "max": 100.0, "passo": 1.0},
	{"rotulo": "Luz sobre as plantas", "entidade": LUZ, "atributo": "illuminance", "unidade": "lx",
		"casas": 0, "min": 0.0, "max": 120000.0, "passo": 1000.0},
	{"rotulo": "Solo do canteiro A", "entidade": SOLO_A, "atributo": "soilMoisture", "unidade": "m³/m³",
		"casas": 3, "min": 0.05, "max": 0.45, "passo": 0.005},
	{"rotulo": "Solo do canteiro B", "entidade": SOLO_B, "atributo": "soilMoisture", "unidade": "m³/m³",
		"casas": 3, "min": 0.05, "max": 0.45, "passo": 0.005},
	{"rotulo": "Solo do canteiro C", "entidade": SOLO_C, "atributo": "soilMoisture", "unidade": "m³/m³",
		"casas": 3, "min": 0.05, "max": 0.45, "passo": 0.005},
	{"rotulo": "Temperatura externa", "entidade": EXTERNO, "atributo": "temperature", "unidade": "°C",
		"casas": 1, "min": 0.0, "max": 50.0, "passo": 0.5},
	{"rotulo": "Umidade externa", "entidade": EXTERNO, "atributo": "humidity", "unidade": "%",
		"casas": 0, "min": 0.0, "max": 100.0, "passo": 1.0},
	{"rotulo": "Radiação solar externa", "entidade": EXTERNO, "atributo": "solarRadiation", "unidade": "W/m²",
		"casas": 0, "min": 0.0, "max": 1200.0, "passo": 25.0},
]

## O que uma regra pode comandar
const ATUADORES := [
	{"rotulo": "Ventilador", "entidade": VENTILADOR, "on": "ligado", "off": "desligado",
		"verbo_on": "Ligar", "verbo_off": "Desligar"},
	{"rotulo": "Tela de sombra", "entidade": TELA, "on": "estendida", "off": "recolhida",
		"verbo_on": "Estender", "verbo_off": "Recolher"},
	{"rotulo": "Válvula A", "entidade": VALVULA_A, "on": "aberta", "off": "fechada",
		"verbo_on": "Abrir", "verbo_off": "Fechar"},
	{"rotulo": "Válvula B", "entidade": VALVULA_B, "on": "aberta", "off": "fechada",
		"verbo_on": "Abrir", "verbo_off": "Fechar"},
	{"rotulo": "Válvula C", "entidade": VALVULA_C, "on": "aberta", "off": "fechada",
		"verbo_on": "Abrir", "verbo_off": "Fechar"},
]

## Rótulos dos dispositivos (cartões, plataforma, 3D)
const NOMES := {
	AR: "Ar (DHT22)", LUZ: "Luz (LDR)", SOLO_A: "Solo A", SOLO_B: "Solo B", SOLO_C: "Solo C",
	VENTILADOR: "Ventilador", TELA: "Tela de sombra", VALVULA_A: "Válvula A",
	VALVULA_B: "Válvula B", VALVULA_C: "Válvula C", EXTERNO: "Estação externa",
	RELOGIO: "Gateway (relógio)",
}

# Parâmetros do substrato (fisica.py): é com eles que o gêmeo estima o estresse hídrico
const THETA_PMP := 0.10        # ponto de murcha permanente [m³/m³]
const THETA_CC := 0.35         # capacidade de campo
const THETA_CRITICO := 0.225   # θcc − 0,5·(θcc − θpmp): abaixo disto a planta fecha os estômatos

# O Orion recusa estes caracteres nos valores de texto
const PROIBIDOS := ["<", ">", "\"", "'", "=", ";", "(", ")"]


## Ks do FAO-56: 1 = sem estresse hídrico, 0 = murcha
static func estresse(theta: float) -> float:
	return clampf((theta - THETA_PMP) / (THETA_CRITICO - THETA_PMP), 0.0, 1.0)


## Déficit de pressão de vapor [kPa]: a "sede" do ar
static func dpv(t: float, ur: float) -> float:
	var es := 0.6108 * exp(17.27 * t / (t + 237.3))
	return maxf(0.0, es * (1.0 - ur / 100.0))


## urn:ngsi-ld:Fan:001 -> Fan
static func tipo_de(id: String) -> String:
	var partes := id.split(":")
	return partes[2] if partes.size() > 2 else ""


static func nome(id: String) -> String:
	return str(NOMES.get(id, id))


static func atuador(id: String) -> Dictionary:
	for a in ATUADORES:
		if a["entidade"] == id:
			return a
	return {}


static func sensor(entidade: String, atributo: String) -> Dictionary:
	for s in SENSORES:
		if s["entidade"] == entidade and s["atributo"] == atributo:
			return s
	return {}


## 27.35 -> "27,4" (vírgula decimal)
static func fmt(v: float, casas: int) -> String:
	var texto := ("%." + str(casas) + "f") % v
	return texto.replace(".", ",")


## 35672 -> "35.672"
static func milhar(v: float) -> String:
	var n := int(round(absf(v)))
	var s := str(n)
	var saida := ""
	while s.length() > 3:
		saida = "." + s.right(3) + saida
		s = s.left(s.length() - 3)
	return ("-" if v < 0 else "") + s + saida


## 13.5 -> "13:30"
static func hora_texto(h: float) -> String:
	var m := int(floor(fposmod(h, 24.0) * 60.0 + 0.0001))
	return "%02d:%02d" % [m / 60, m % 60]


## "13:30" (ou 13.5) -> 13.5
static func hora_de(v) -> float:
	if v is float or v is int:
		return float(v)
	var s := str(v)
	if s.contains(":"):
		return float(s.get_slice(":", 0)) + float(s.get_slice(":", 1)) / 60.0
	return float(s)


## "2026-11-26T16:55:12.652Z" -> segundos desde 1970 (UTC)
static func iso_para_unix(texto: String) -> float:
	if texto.length() < 19:
		return 0.0
	var base := texto.substr(0, 19)
	var frac := 0.0
	if texto.length() > 20 and texto[19] == ".":
		var fim := 20
		while fim < texto.length() and texto[fim] >= "0" and texto[fim] <= "9":
			fim += 1
		frac = float("0." + texto.substr(20, fim - 20))
	return float(Time.get_unix_time_from_datetime_string(base)) + frac


## agora, em ISO 8601 UTC, para atributos DateTime
static func iso_agora() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


## hora local (do computador) de um instante unix
static func hora_local(t: float) -> String:
	var bias := float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	var d := Time.get_datetime_dict_from_unix_time(int(t + bias))
	return "%02d:%02d" % [d["hour"], d["minute"]]


static func hora_local_seg(t: float) -> String:
	var bias := float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	var d := Time.get_datetime_dict_from_unix_time(int(t + bias))
	return "%02d:%02d:%02d" % [d["hour"], d["minute"], d["second"]]


## Tira o que o Orion recusa (< > " ' = ; ( )) de um texto
static func limpar(texto: String) -> String:
	var s := texto
	for c in PROIBIDOS:
		s = s.replace(c, " ")
	return s.strip_edges()


## "Solo do canteiro B" -> "solo do canteiro B" (só a primeira letra)
static func minuscula(texto: String) -> String:
	return texto.left(1).to_lower() + texto.substr(1) if texto != "" else texto


static func numero(v) -> bool:
	return v is float or v is int


## O número, ou o padrão se não for número (o Orion aceita qualquer coisa que o Postman mandar)
static func num(v, padrao := 0.0) -> float:
	return float(v) if numero(v) else padrao


## Formata, ou devolve um travessão: sem medida, o gêmeo não inventa valor
static func fmt_ou(v, casas: int) -> String:
	return fmt(float(v), casas) if numero(v) else "—"


static func milhar_ou(v) -> String:
	return milhar(float(v)) if numero(v) else "—"


## "13:30" ou um número de 0 a 24
static func hora_valida(v) -> bool:
	if numero(v):
		return float(v) >= 0.0 and float(v) <= 24.0
	if not v is String or not v.contains(":"):
		return false
	var h: String = v.get_slice(":", 0)
	var m: String = v.get_slice(":", 1)
	return h.is_valid_int() and m.is_valid_int() and int(h) >= 0 and int(h) <= 24 and int(m) >= 0 and int(m) < 60


static func ligado(v) -> bool:
	if v is bool:
		return v
	var s := str(v).to_upper()
	return s == "ON" or s == "TRUE" or s == "1"
