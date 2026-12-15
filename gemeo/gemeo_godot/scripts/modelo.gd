extends Node
## PEL 220 | Gêmeo digital da estufa - O MODELO DE COMPORTAMENTO (autoload "Modelo")
##
## O que a estufa DEVERIA fazer. Sem isto o gêmeo só espelha; com isto ele compara, desconfia e prevê.
## As equações são as da estufa (balanços de calor, vapor e água no solo), mas os parâmetros são os
## DE PROJETO, diferentes de propósito dos da planta simulada: planta real nunca é igual ao projeto.
##
##   sincronizar  a cada medida do DHT22 o modelo avança até ela, com o clima da estação e os atuadores
##                RELATADOS, e é corrigido por parte da diferença. A diferença é o RESÍDUO.
##   desconfiar   para cada atuador ligado, duas hipóteses correm em paralelo, "age" e "não age"; a medida
##                diz qual explica melhor. O resultado é o EFEITO estimado (1 = age, 0 = não age).
##                Quando as duas hipóteses preveem quase o mesmo (à noite, por exemplo), o gêmeo diz que
##                não dá para saber, em vez de chutar.
##   prever       os próximos minutos com os atuadores mantidos, ou um cenário "e se". A previsão de 60 min
##                é conferida quando a hora chega, contra a persistência ("vai continuar como está").
##
## O modelo NÃO comanda nada: quem comanda são as regras. Ele alerta quem decide.

const Catalogo = preload("res://scripts/catalogo.gd")

signal sincronizado
signal alerta_mudou

# Parâmetros de projeto (comum/estufa/gemeo.py, PROJETO): os da planta simulada são outros
const AREA := 20.0
const VOLUME := 50.0
const CAPACIDADE := 1.3e6     # J/K      (planta: 1,0e6)
const UA := 480.0             # W/K      (planta: 400)
const Q_INF := 0.03           # m³/s     (planta: 0,02)
const Q_VENT := 0.48          # m³/s     (planta: 0,60)
const K_E := 1.6e-4           # g/J      (planta: 2,0e-4)
const TAU_VIDRO := 0.70
const F_ABS := 0.90
const SOMBRA := 0.60
const E_BASE := 0.02
const K_COND := 1.0 / 60.0
const ZR := 0.10
const IRRIGACAO := 12.0       # mm/h
const K_DREN := 2.0
const THETA_SAT := 0.45
const RHO_CP := 1.2 * 1005.0
const LAMBDA := 2450.0
const LUX_POR_W := 120.0
const PASSO := 20.0           # s, passo da integração (Runge-Kutta de 4ª ordem)

# Quanto uma diferença precisa valer para ser levada a sério (ruído do sensor + erro de modelo)
const SIGMA_T := 0.4
const SIGMA_UR := 3.0
const SIGMA_SOLO := 0.004
const SEPARACAO := 4.0        # desvios entre as duas hipóteses para o teste valer
const PORTAO_T := 4.0         # °C: resíduo maior que isto, isolado, é medida descartada (pico)
const JANELA_VENT := 8.0      # min da estufa de cada teste do ventilador
const JANELA_VALV := 20.0     # min da estufa de cada teste de válvula

var pronto := false
var x := PackedFloat64Array([0, 0, 0, 0, 0])   # T, vapor (g/m³), solo A, B, C
var t_min := 0.0                               # relógio da estufa na última sincronização
var residuo_t := 0.0
var residuo_ur := 0.0
var previsto_t := 0.0
var medido_t := 0.0
var descartadas := 0
var efeito := {}            # id do atuador -> {"valor": 0..1 ou null, "separacao", "texto"}
var alertas := {}           # chave -> texto
var residuos: Array = []    # os últimos resíduos de temperatura (30 medidas)
var prev_erros: Array = []  # erro da previsão de 60 min: [modelo, persistência]
var u := PackedFloat64Array([0, 0, 0, 0, 0])   # ventilador, tela, válvulas A, B, C (relatados)
var clima := PackedFloat64Array([22, 0.7, 0])  # T externa, UR (0 a 1), radiação

# Limiares experimentais de qualidade da umidade (m³/m³).
const PICO_SOLO := 0.065
const DERIVA_SOLO := 0.025
const AJUSTE_REF_SOLO := 0.02 # ajuste lento, apenas em condição coerente
var _solo_ref := PackedFloat64Array()
var _solo_ts := {}
var _solo_media := {}
var _solo_suspeitas := {}
var _solo_bons := {}
var _solo_pico_bons := {}
var _solo_aceito := {}
var descartadas_solo := 0
var _solo_recuperacao := {}
var _solo_recalibrar := {}
var _solo_recal_amostras := {}

var _ts_ar := 0.0
var _seguidas := 0
var _teste := {}            # id -> janela aberta: {"t0", "h0", "h1"}
var _suspeitas := {}
var _iguais := {}
var _ult_payload := {}
var _pendentes: Array = []  # previsões de 60 min à espera da hora
var _ult_prev := -INF


func _ready() -> void:
	Gemeo.contexto_atualizado.connect(_ao_contexto)


# ---------------------------------------------------------------------------
# Equações
# ---------------------------------------------------------------------------
static func chi_sat(t: float) -> float:
	return 2.1674 * 610.78 * exp(17.27 * t / (t + 237.3)) / (t + 273.15)


static func umidade(t: float, chi: float) -> float:
	return clampf(chi / chi_sat(t), 0.0, 1.0)


func _derivadas(e: PackedFloat64Array, a: PackedFloat64Array, c: PackedFloat64Array) -> PackedFloat64Array:
	var fs := 1.0 - SOMBRA * a[1]
	var q := Q_INF + Q_VENT * a[0]
	var area := AREA / 3.0
	var total := 0.0
	var d := PackedFloat64Array([0, 0, 0, 0, 0])
	for i in 3:
		var ev := K_E * c[2] * fs * area * Catalogo.estresse(e[2 + i]) + E_BASE / 3.0
		total += ev
		var dren := K_DREN * maxf(0.0, e[2 + i] - Catalogo.THETA_CC) * ZR * 1000.0
		d[2 + i] = (IRRIGACAO * a[2 + i] - ev / area * 3.6 - dren) / (ZR * 1000.0) / 3600.0
	var sensivel := maxf(0.0, F_ABS * TAU_VIDRO * fs * c[2] * AREA - LAMBDA * total)
	d[0] = ((UA + RHO_CP * q) * (c[0] - e[0]) + sensivel) / CAPACIDADE
	var cond := K_COND * VOLUME * maxf(0.0, e[1] - chi_sat(e[0]))
	d[1] = (total - q * (e[1] - c[1] * chi_sat(c[0])) - cond) / VOLUME
	return d


func _mais(a: PackedFloat64Array, b: PackedFloat64Array, k: float) -> PackedFloat64Array:
	var r := a.duplicate()
	for i in 5:
		r[i] += k * b[i]
	return r


## Avança o estado `minutos` da estufa com atuadores e clima constantes
func avancar(e: PackedFloat64Array, a: PackedFloat64Array, c: PackedFloat64Array, minutos: float) -> PackedFloat64Array:
	var resta := minutos * 60.0
	var s := e.duplicate()
	while resta > 1e-6:
		var h := minf(PASSO, resta)
		var k1 := _derivadas(s, a, c)
		var k2 := _derivadas(_mais(s, k1, h / 2.0), a, c)
		var k3 := _derivadas(_mais(s, k2, h / 2.0), a, c)
		var k4 := _derivadas(_mais(s, k3, h), a, c)
		for i in 5:
			s[i] += h / 6.0 * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i])
		s[1] = maxf(0.0, s[1])
		for i in range(2, 5):
			s[i] = clampf(s[i], 0.5 * Catalogo.THETA_PMP, THETA_SAT)
		resta -= h
	return s


# ---------------------------------------------------------------------------
# Sincronização: a cada medida nova do DHT22
# ---------------------------------------------------------------------------
func _ao_contexto() -> void:
	var e = Gemeo.entidades.get(Catalogo.AR)
	if e == null or float(e.get("_ts", 0.0)) <= _ts_ar or not Gemeo.relogio()["fresco"] \
			or Gemeo.relogio()["fonte"] != "gateway":
		return
	var zt = Gemeo.valor_fresco(Catalogo.AR, "temperature")
	var zu = Gemeo.valor_fresco(Catalogo.AR, "humidity")
	var ct = Gemeo.valor_fresco(Catalogo.EXTERNO, "temperature")
	var cu = Gemeo.valor_fresco(Catalogo.EXTERNO, "humidity")
	var cr = Gemeo.valor_fresco(Catalogo.EXTERNO, "solarRadiation")
	if zt == null or zu == null or ct == null or cu == null or cr == null:
		return
	_ts_ar = float(e["_ts"])
	var agora_min: float = Gemeo.minutos_em(_ts_ar)
	var solos: Array = []
	for id in Catalogo.SOLOS:
		solos.append(Gemeo.valor_fresco(id, "soilMoisture"))
	var c_novo := PackedFloat64Array([ct, cu / 100.0, cr])
	var u_novo := PackedFloat64Array([0, 0, 0, 0, 0])
	var ids: Array = [Catalogo.VENTILADOR, Catalogo.TELA] + Catalogo.VALVULAS
	for i in 5:
		u_novo[i] = 1.0 if Gemeo.estado_conhecido(ids[i]) == "ON" else 0.0
	_verificar_travados()
	var dt := agora_min - t_min
	if not pronto or dt <= 0.0 or dt > 120.0:
		for i in 3:
			var id: String = Catalogo.SOLOS[i]
			if not Catalogo.numero(solos[i]) or float(solos[i]) < 0.05 or float(solos[i]) > 0.45 or alertas.has("travado:" + id) or alertas.has("pico:" + id) or alertas.has("deriva:" + id):
				solos[i] = _solo_aceito.get(id, null)
		_reiniciar(zt, zu, solos, c_novo, u_novo, agora_min)
		return
	# 1. prediz, com o clima médio do intervalo e os atuadores que valiam nele
	var c_med := PackedFloat64Array([(clima[0] + c_novo[0]) / 2.0, (clima[1] + c_novo[1]) / 2.0, (clima[2] + c_novo[2]) / 2.0])
	var mudou := u_novo != u
	if mudou:
		x = avancar(avancar(x, u, c_med, dt / 2.0), u_novo, c_med, dt / 2.0)
	else:
		x = avancar(x, u, c_med, dt)
	# Referência de balanço hídrico sem assimilação contínua do sensor.
	if mudou:
		_solo_ref = avancar(avancar(_solo_ref, u, c_med, dt / 2.0), u_novo, c_med, dt / 2.0)
	else:
		_solo_ref = avancar(_solo_ref, u, c_med, dt)
	_filtrar_solos(solos)
	previsto_t = x[0]
	medido_t = zt
	residuo_t = zt - x[0]
	residuo_ur = zu - 100.0 * umidade(x[0], x[1])
	Gemeo.anotar("modelo|temperature", _ts_ar, snappedf(x[0], 0.01))
	# 2. um valor absurdo e isolado não arrasta o modelo
	if absf(residuo_t) > PORTAO_T and _seguidas < 2:
		_seguidas += 1
		descartadas += 1
		Gemeo.registrar("Modelo: medida de temperatura descartada (%s °C; o modelo esperava %s)" % [
			Catalogo.fmt(zt, 1), Catalogo.fmt(x[0], 1)], "modelo")
	else:
		_seguidas = 0
		residuos.append(residuo_t)
		if residuos.size() > 30:
			residuos.pop_front()
		# 3. testa as hipóteses com a medida ANTES de corrigir o estado
		_testar(zt, zu, solos, c_med, u_novo, agora_min, dt, mudou)
		# 4. corrige parte da diferença
		x[0] += 0.5 * residuo_t
		x[1] += 0.5 * (zu / 100.0 * chi_sat(zt) - x[1])
		for i in 3:
			if solos[i] != null:
				x[2 + i] += 0.3 * (float(solos[i]) - x[2 + i])
	t_min = agora_min
	clima = c_novo
	u = u_novo
	_conferir_previsoes(zt, mudou)
	sincronizado.emit()


func _reiniciar(zt: float, zu: float, solos: Array, c: PackedFloat64Array, a: PackedFloat64Array, t: float) -> void:
	x[0] = zt
	x[1] = zu / 100.0 * chi_sat(zt)
	for i in 3:
		x[2 + i] = float(solos[i]) if solos[i] != null else 0.30
	_solo_ref = x.duplicate()
	_solo_media.clear()
	_solo_suspeitas.clear()
	_solo_bons.clear()
	_solo_recuperacao.clear()
	_solo_recalibrar.clear()
	_solo_recal_amostras.clear()
	clima = c
	u = a
	t_min = t
	previsto_t = zt
	medido_t = zt
	residuo_t = 0.0
	residuo_ur = 0.0
	_teste.clear()
	_suspeitas.clear()
	_pendentes.clear()
	_ult_prev = -INF
	pronto = true
	sincronizado.emit()


# ---------------------------------------------------------------------------
# Desconfiar: "age" contra "não age"
# ---------------------------------------------------------------------------
func _testar(zt: float, zu: float, solos: Array, c: PackedFloat64Array, a: PackedFloat64Array, t: float, dt: float, mudou: bool) -> void:
	if mudou:
		for id in _teste.keys():
			_teste.erase(id)          # o teste só vale com os atuadores parados na mesma posição
	_testar_tela(a[1])
	for k in [0, 2, 3, 4]:
		var id: String = Catalogo.VENTILADOR if k == 0 else Catalogo.VALVULAS[k - 2]
		if a[k] < 0.5:
			_teste.erase(id)
			efeito.erase(id)
			_resultado(id, true)
			continue
		var solo = solos[k - 2] if k >= 2 else null
		if k >= 2 and solo == null:
			continue
		if not _teste.has(id):
			var ini := x.duplicate()
			ini[0] = zt
			ini[1] = zu / 100.0 * chi_sat(zt)
			for i in 3:
				if solos[i] != null:
					ini[2 + i] = float(solos[i])
			_teste[id] = {"t0": t, "h0": ini, "h1": ini.duplicate()}
			continue
		var w: Dictionary = _teste[id]
		var a0 := a.duplicate()
		a0[k] = 0.0
		w["h0"] = avancar(w["h0"], a0, c, dt)
		w["h1"] = avancar(w["h1"], a, c, dt)
		if t - float(w["t0"]) < (JANELA_VENT if k == 0 else JANELA_VALV) - 0.01:
			continue
		var h0: PackedFloat64Array = w["h0"]
		var h1: PackedFloat64Array = w["h1"]
		var d: Array
		var m: Array
		if k == 0:
			var ur0 := 100.0 * umidade(h0[0], h0[1])
			d = [(h1[0] - h0[0]) / SIGMA_T, (100.0 * umidade(h1[0], h1[1]) - ur0) / SIGMA_UR]
			m = [(zt - h0[0]) / SIGMA_T, (zu - ur0) / SIGMA_UR]
		else:
			d = [(h1[k] - h0[k]) / SIGMA_SOLO]
			m = [(float(solo) - h0[k]) / SIGMA_SOLO]
		var dd := 0.0
		var md := 0.0
		for i in d.size():
			dd += d[i] * d[i]
			md += m[i] * d[i]
		_teste.erase(id)
		var sep := sqrt(dd)
		if sep < SEPARACAO:
			efeito[id] = {"valor": null, "separacao": sep, "texto": "sem como saber agora: agir ou não daria quase o mesmo"}
			continue
		var s := md / dd
		efeito[id] = {"valor": clampf(s, 0.0, 1.5), "separacao": sep, "texto": ""}
		_resultado(id, s >= 0.45)


func _testar_tela(relatado: float) -> void:
	var lux = Gemeo.valor_fresco(Catalogo.LUZ, "illuminance")
	var rs = Gemeo.valor_fresco(Catalogo.EXTERNO, "solarRadiation")
	if lux == null or rs == null or rs < 150.0:
		efeito[Catalogo.TELA] = {"valor": null, "separacao": 0.0, "texto": "sem sol suficiente para saber"}
		return
	var v := clampf((1.0 - float(lux) / (LUX_POR_W * TAU_VIDRO * float(rs))) / SOMBRA, 0.0, 1.5)
	efeito[Catalogo.TELA] = {"valor": v, "separacao": 9.9, "texto": ""}
	_resultado(Catalogo.TELA, (v >= 0.5) == (relatado >= 0.5), 3)


## Só vira alerta depois de testes seguidos: um resultado isolado pode ser ruído
func _resultado(id: String, coerente: bool, seguidos := 2) -> void:
	if coerente:
		_suspeitas[id] = 0
		_alertar(id, "")
		return
	_suspeitas[id] = int(_suspeitas.get(id, 0)) + 1
	if _suspeitas[id] < seguidos:
		return
	var texto := "%s diz %s, mas a estufa se comporta como se não agisse" % [Catalogo.nome(id),
		str(Catalogo.atuador(id).get("on", "ON")).to_upper()]
	if id == Catalogo.TELA:
		texto = "%s diz %s, mas a luz medida não combina (tela ou LDR com defeito)" % [Catalogo.nome(id),
			(str(Catalogo.atuador(id)["on"]) if Gemeo.estado_atuador(id) == "ON" else str(Catalogo.atuador(id)["off"])).to_upper()]
	_alertar(id, texto)


func _alertar(chave: String, texto: String) -> void:
	if str(alertas.get(chave, "")) == texto:
		return
	if texto == "":
		alertas.erase(chave)
		Gemeo.registrar("Modelo: voltou ao normal · %s" % Catalogo.nome(chave.trim_prefix("travado:").trim_prefix("pico:").trim_prefix("deriva:")), "modelo")
	else:
		alertas[chave] = texto
		Gemeo.registrar("Modelo: " + texto, "modelo")
	alerta_mudou.emit()


## Um sensor analógico com ruído não repete o mesmo valor dez vezes: se repete, travou
func _verificar_travados() -> void:
	for id in [Catalogo.AR] + Catalogo.SOLOS:
		var e = Gemeo.entidades.get(id)
		if e == null:
			continue
		var carga := "%s|%s" % [str(e.get("temperature", e.get("soilMoisture"))), str(e.get("humidity", e.get("adc")))]
		var novo: bool = float(e.get("_ts", 0.0)) > float(_ult_payload.get(id + "ts", 0.0))
		if not novo:
			continue
		_ult_payload[id + "ts"] = e["_ts"]
		_iguais[id] = int(_iguais.get(id, 0)) + 1 if _ult_payload.get(id) == carga else 0
		_ult_payload[id] = carga
		_alertar("travado:" + id, "%s repetiu a mesma leitura %s vezes: sensor travado?" % [Catalogo.nome(id), "10 ou mais"]
			if _iguais[id] >= 10 else "")


## Recalibração supervisionada: somente após conferência externa pelo operador.
## Ctrl+Shift+1/2/3 seleciona A/B/C; não libera por simples passagem de tempo.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if not event.pressed or event.echo or not event.ctrl_pressed or not event.shift_pressed:
		return
	var i: int = -1
	match event.physical_keycode:
		KEY_1: i = 0
		KEY_2: i = 1
		KEY_3: i = 2
	if i < 0 or not pronto:
		return
	var id: String = Catalogo.SOLOS[i]
	if not alertas.has("deriva:" + id):
		return
	_solo_recalibrar[id] = true
	_solo_recal_amostras[id] = []
	Gemeo.registrar("Modelo: recalibração supervisionada solicitada · " + Catalogo.nome(id), "modelo")


func _recalibrar_solo(i: int, id: String, z: float) -> bool:
	if not _solo_recalibrar.has(id):
		return false
	if z < 0.05 or z > 0.45 or alertas.has("travado:" + id):
		_solo_recal_amostras[id] = []
		return false
	var amostras: Array = _solo_recal_amostras.get(id, [])
	if not amostras.is_empty() and absf(z - float(amostras[-1])) > 0.015:
		amostras.clear()
	amostras.append(z)
	_solo_recal_amostras[id] = amostras
	if amostras.size() < 3:
		return false
	x[2 + i] = z
	_solo_ref[2 + i] = z
	_solo_media[id] = 0.0
	_solo_suspeitas[id] = 0
	_solo_bons[id] = 0
	_solo_pico_bons[id] = 0
	_solo_aceito[id] = z
	_solo_recuperacao.erase(id)
	_solo_recalibrar.erase(id)
	_solo_recal_amostras.erase(id)
	_alertar("deriva:" + id, "")
	_alertar("pico:" + id, "")
	Gemeo.registrar("Modelo: referência recalibrada pelo operador · " + Catalogo.nome(id), "modelo")
	return true


## Qualidade por canteiro: resíduo antes da assimilação, apenas amostras novas.
func _filtrar_solos(solos: Array) -> void:
	for i in 3:
		var id: String = Catalogo.SOLOS[i]
		var e = Gemeo.entidades.get(id)
		if e == null or not Catalogo.numero(solos[i]) or alertas.has("travado:" + id):
			_solo_recal_amostras.erase(id)
			_solo_recuperacao.erase(id)
			solos[i] = null
			continue
		var ts: float = float(e.get("_ts", 0.0))
		if ts <= float(_solo_ts.get(id, 0.0)):
			solos[i] = null
			continue
		_solo_ts[id] = ts
		var z: float = float(solos[i])
		IASolo.observar(id, z - x[2 + i])
		if _solo_recalibrar.has(id):
			if not _recalibrar_solo(i, id, z):
				solos[i] = null
			continue
		var erro: float = z - x[2 + i]
		# Recuperação conservadora: referência independente, não o estado congelado.
		if alertas.has("deriva:" + id):
			var r: float = z - _solo_ref[2 + i]
			var janela: Array = _solo_recuperacao.get(id, [])
			if z >= 0.05 and z <= 0.45 and absf(r) <= 0.015 and Gemeo.estado_conhecido(Catalogo.VALVULAS[i]) == "OFF":
				janela.append(r)
			else:
				janela.clear()
			_solo_recuperacao[id] = janela
			if janela.size() >= 6:
				x[2 + i] = z
				_solo_ref[2 + i] = z
				_solo_media[id] = 0.0
				_solo_suspeitas[id] = 0
				_solo_bons[id] = 0
				_solo_pico_bons[id] = 0
				_solo_aceito[id] = z
				_solo_recuperacao.erase(id)
				_alertar("deriva:" + id, "")
				_alertar("pico:" + id, "")
				Gemeo.registrar("Modelo: recuperação automática por referência · " + Catalogo.nome(id), "modelo")
				continue
			# Mantém o bloqueio enquanto a referência não confirma a recuperação.
			descartadas_solo += 1
			solos[i] = null
			continue
		var pico: bool = z < 0.05 or z > 0.45 or absf(erro) > PICO_SOLO
		if pico:
			_solo_bons[id] = 0
			_solo_pico_bons[id] = 0
			_alertar("pico:" + id, "%s: pico ou leitura incompatível com o modelo" % Catalogo.nome(id))
			descartadas_solo += 1
			solos[i] = null
			continue
		var erro_ref: float = z - _solo_ref[2 + i]
		var media: float = 0.8 * float(_solo_media.get(id, 0.0)) + 0.2 * erro_ref
		_solo_media[id] = media
		_solo_suspeitas[id] = int(_solo_suspeitas.get(id, 0)) + 1 if absf(media) > DERIVA_SOLO else 0
		if int(_solo_suspeitas[id]) >= 5:
			_alertar("deriva:" + id, "%s: possível deriva (desvio persistente do modelo)" % Catalogo.nome(id))
		var coerente: bool = absf(erro) < DERIVA_SOLO and absf(erro_ref) < DERIVA_SOLO and absf(media) < DERIVA_SOLO
		_solo_bons[id] = int(_solo_bons.get(id, 0)) + 1 if coerente else 0
		if int(_solo_bons[id]) >= 3:
			_alertar("deriva:" + id, "")
		if absf(erro) < DERIVA_SOLO and not alertas.has("deriva:" + id):
			_solo_pico_bons[id] = int(_solo_pico_bons.get(id, 0)) + 1
		else:
			_solo_pico_bons[id] = 0
		if int(_solo_pico_bons[id]) >= 3:
			_alertar("pico:" + id, "")
		if alertas.has("pico:" + id) or alertas.has("deriva:" + id):
			descartadas_solo += 1
			solos[i] = null
		else:
			_solo_aceito[id] = z
			# Compensa lentamente erros de projeto sem assimilar desvios suspeitos.
			if absf(media) < DERIVA_SOLO * 0.8 and absf(erro) < DERIVA_SOLO:
				_solo_ref[2 + i] += AJUSTE_REF_SOLO * erro_ref


## Proteção adicional entre sincronizações do modelo.
func solo_seguro(i: int, valor: float) -> bool:
	var id: String = Catalogo.SOLOS[i]
	return pronto and valor >= 0.05 and valor <= 0.45 and absf(valor - x[2 + i]) <= PICO_SOLO \
		and not alertas.has("travado:" + id) and not alertas.has("pico:" + id) and not alertas.has("deriva:" + id)


# ---------------------------------------------------------------------------
# Prever
# ---------------------------------------------------------------------------
static func _tipico(t: float, nuvem: float) -> PackedFloat64Array:
	var h := fposmod(t / 60.0, 24.0)
	var fase := sin(TAU * (h - 9.0) / 24.0)
	return PackedFloat64Array([22.0 + 6.0 * fase, clampf(0.75 - 0.20 * fase, 0.35, 0.98),
		850.0 * maxf(0.0, sin(PI * (h - 6.0) / 12.0)) * nuvem])


## Clima daqui a pouco: o dia típico, com a anomalia de agora se desfazendo aos poucos
func _clima_previsto(t: float) -> PackedFloat64Array:
	var adiante := maxf(0.0, t - t_min)
	var ref := _tipico(t_min, 1.0)
	var nuvem := clampf(clima[2] / ref[2], 0.25, 1.0) if ref[2] > 50.0 else 0.85
	var c := _tipico(t, 0.85 + (nuvem - 0.85) * exp(-adiante / 30.0))
	var peso := exp(-adiante / 180.0)
	c[0] += peso * (clima[0] - ref[0])
	c[1] = clampf(c[1] + peso * (clima[1] - ref[1]), 0.2, 0.98)
	return c


## cenario: {"ventilador": true/false, "tela": ..., "valvulas": ...}; o que faltar fica como está agora.
## Devolve a trajetória, um ponto a cada 5 min: [minuto da estufa, T, UR, solo A, B, C]
func prever(minutos: float, cenario: Dictionary = {}) -> Array:
	var a := u.duplicate()
	if cenario.has("ventilador"):
		a[0] = 1.0 if cenario["ventilador"] else 0.0
	if cenario.has("tela"):
		a[1] = 1.0 if cenario["tela"] else 0.0
	if cenario.has("valvulas"):
		for i in 3:
			a[2 + i] = 1.0 if cenario["valvulas"] else 0.0
	# um atuador sob alerta entra na conta com o efeito ESTIMADO, não com o que ele diz de si mesmo
	var ids: Array = [Catalogo.VENTILADOR, Catalogo.TELA] + Catalogo.VALVULAS
	for i in 5:
		if alertas.has(ids[i]) and efeito.has(ids[i]) and efeito[ids[i]]["valor"] != null:
			if i == 1:
				a[1] = clampf(efeito[ids[i]]["valor"], 0.0, 1.0)
			else:
				a[i] *= clampf(efeito[ids[i]]["valor"], 0.0, 1.0)
	var s := x.duplicate()
	var t := t_min
	var saida := [[t, s[0], 100.0 * umidade(s[0], s[1]), s[2], s[3], s[4]]]
	while t < t_min + minutos - 0.01:
		s = avancar(s, a, _clima_previsto(t + 2.5), 5.0)
		t += 5.0
		saida.append([t, s[0], 100.0 * umidade(s[0], s[1]), s[2], s[3], s[4]])
	return saida


func _conferir_previsoes(zt: float, mudou: bool) -> void:
	if mudou:
		_pendentes.clear()              # com outro atuador no meio, a comparação não seria justa
	var restam: Array = []
	for p in _pendentes:
		if t_min >= float(p["alvo"]):
			if t_min - float(p["alvo"]) <= 6.0:
				prev_erros.append([zt - float(p["t"]), zt - float(p["persistencia"])])
				if prev_erros.size() > 200:
					prev_erros.pop_front()
		else:
			restam.append(p)
	_pendentes = restam
	if t_min - _ult_prev >= 10.0:
		_ult_prev = t_min
		_pendentes.append({"alvo": t_min + 60.0, "t": prever(60.0)[-1][1], "persistencia": zt})


## Erro médio absoluto da previsão de 60 min e da persistência; n = quantas já foram conferidas
func erro_previsao() -> Dictionary:
	var m := 0.0
	var p := 0.0
	for e in prev_erros:
		m += absf(e[0])
		p += absf(e[1])
	var n := prev_erros.size()
	return {"n": n, "modelo": m / n if n > 0 else 0.0, "persistencia": p / n if n > 0 else 0.0}


func reqm() -> float:
	var s := 0.0
	for r in residuos:
		s += r * r
	return sqrt(s / residuos.size()) if residuos.size() > 0 else 0.0


func resumo() -> Dictionary:
	var ef := {}
	for id in efeito:
		ef[Catalogo.nome(id)] = efeito[id]["valor"]
	return {"pronto": pronto, "residuo_t": residuo_t, "reqm_t": reqm(), "previsto_t": previsto_t, "medido_t": medido_t,
		"alertas": alertas.values(), "efeito": ef, "previsao60": erro_previsao(), "descartadas": descartadas}


# MPC simplificado: enumera pulsos iniciais de 0 a 30 min, horizonte de 60 min.
# O balanço de solo é independente dos outros canteiros nas equações do modelo.
func plano_mpc(i: int, leitura: float, max_pulso: float) -> Dictionary:
	var melhor := INF
	var plano := {"pulso": 0.0, "custo": INF, "minimo": leitura, "final": leitura}
	for pulso in [0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 30.0]:
		if pulso > max_pulso:
			continue
		var solo := minf(leitura, x[2 + i])
		var minimo := solo
		var custo: float = pulso * 80.0 / 60.0
		for passo in range(12):
			var c := _clima_previsto(t_min + passo * 5.0 + 2.5)
			var hora := fposmod((t_min + passo * 5.0) / 60.0, 24.0)
			var ligado: bool = passo * 5.0 < pulso and hora >= 5.0 and hora < 20.0
			# Integração escalar de Euler a cada 20 s, mesma equação de solo.
			for sub in range(15):
				var area := AREA / 3.0
				var ev := K_E * c[2] * (1.0 - SOMBRA * u[1]) * area * Catalogo.estresse(solo) + E_BASE / 3.0
				var dren := K_DREN * maxf(0.0, solo - Catalogo.THETA_CC) * ZR * 1000.0
				solo = clampf(solo + ((IRRIGACAO if ligado else 0.0) - ev / area * 3.6 - dren) / (ZR * 1000.0) / 3600.0 * 20.0, 0.05, THETA_SAT)
			minimo = minf(minimo, solo)
			custo += 500000.0 * pow(maxf(0.0, 0.240 - solo), 2.0)
			custo += 50000.0 * pow(maxf(0.0, solo - 0.300), 2.0)
		if custo < melhor:
			melhor = custo
			plano = {"pulso": pulso, "custo": custo, "minimo": minimo, "final": solo}
	return plano
