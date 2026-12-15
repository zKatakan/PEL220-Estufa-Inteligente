extends Node
## PEL 220 | Gêmeo digital da estufa - TESTE DE PONTA A PONTA
##
##   godot --headless --path gemeo_godot -- --roteiro=teste [--orion=...] [--historico=...]
##
## Percorre os dois sentidos da comunicação com a plataforma no ar (o preparador já rodou):
## leitura do contexto e do relógio, comando manual, regra criada pelo gêmeo no Orion,
## modo sombra, histerese, regra de horário, apagar regra e histórico. Termina com o
## código de saída 0 se tudo passou.

const Catalogo = preload("res://scripts/catalogo.gd")

var falhas := 0
var passos := 0


func _ready() -> void:
	_rodar()


func _checar(ok: bool, descricao: String) -> void:
	passos += 1
	if ok:
		print("[teste] OK    ", descricao)
	else:
		falhas += 1
		print("[teste] FALHA ", descricao)


func _esperar(condicao: Callable, segundos: float, descricao: String) -> bool:
	var limite := Time.get_ticks_msec() + int(segundos * 1000.0)
	while Time.get_ticks_msec() < limite:
		if condicao.call():
			_checar(true, descricao)
			return true
		await get_tree().create_timer(0.25).timeout
	_checar(false, descricao + " (esperou %d s)" % int(segundos))
	return false


func _rodar() -> void:
	var vent := Catalogo.VENTILADOR
	var tela := Catalogo.TELA
	# 1. plataforma -> gêmeo
	var no_ar := func() -> bool: return Orion.ok["orion"] and Gemeo.entidades.size() >= 12
	await _esperar(no_ar, 30, "o Orion responde com as 12 entidades da estufa")
	_checar(Gemeo.relogio()["fonte"] == "gateway" and Gemeo.relogio()["fresco"], "o relógio vem do gateway da estufa")
	_checar(Gemeo.valor_fresco(Catalogo.AR, "temperature") != null, "temperatura do ar recente")
	var modelo_ok := func() -> bool: return Modelo.pronto
	await _esperar(modelo_ok, 20, "o modelo sincronizou com a primeira medida")
	if not Regras.automatico:
		Regras.mudar_automatico(true)
	var com_regras := func() -> bool: return Regras.ordem.size() >= 1
	await _esperar(com_regras, 10, "as regras de exemplo vieram do Orion")
	for id in Regras.ordem:                                 # os exemplos ficam desligados no teste
		if Regras.habilitada(Regras.definicoes[id]):
			Regras.alternar(id, false)
	await get_tree().create_timer(2.0).timeout

	# 2. comando manual
	var alvo := "OFF" if Gemeo.estado_atuador(tela) == "ON" else "ON"
	Gemeo.comando_manual(tela, alvo.to_lower())
	var tela_alvo := func() -> bool: return Gemeo.estado_atuador(tela) == alvo
	await _esperar(tela_alvo, 20, "comando manual pelo Orion: a tela ficou %s" % alvo)
	_checar(Gemeo.manual.has(tela), "a tela saiu do automático")
	Gemeo.voltar_automatico(tela)

	# 3. modo sombra: a regra ativa, mas nenhum comando sai
	var t: float = Gemeo.valor_fresco(Catalogo.AR, "temperature")
	var vent_off := func() -> bool: return Gemeo.estado_atuador(vent) == "OFF"
	var vent_on := func() -> bool: return Gemeo.estado_atuador(vent) == "ON"
	if Gemeo.estado_atuador(vent) == "ON":
		Gemeo.comandar(vent, "off", "teste")
		await _esperar(vent_off, 20, "ventilador desligado para começar")
	Regras.mudar_automatico(false)
	var id := Regras.proximo_id()
	var regra := {"id": "", "name": "Teste do roteiro", "description": "criada pelo teste", "enabled": true,
		"priority": 9, "refActuator": vent, "action": "on", "window": {}, "maxMinutes": 0,
		"condition": {"sensor": Catalogo.AR, "attribute": "temperature", "operator": "above",
			"trigger": snappedf(t - 5.0, 0.1), "release": snappedf(t - 8.0, 0.1), "holdMinutes": 0}}
	Regras.salvar(regra)
	var existe := func() -> bool: return Regras.definicoes.has(id)
	await _esperar(existe, 10, "regra nova gravada no Orion (%s)" % id)
	var ativa := func() -> bool: return Regras.ativa(id)
	await _esperar(ativa, 10, "a regra ativou (temperatura acima do gatilho)")
	await get_tree().create_timer(12.0).timeout
	_checar(Gemeo.estado_atuador(vent) == "OFF", "modo sombra: com o automático desligado, o ventilador não ligou")

	# 4. automático: o comando sai pelo Orion
	Regras.mudar_automatico(true)
	await _esperar(vent_on, 25, "automático: a regra ligou o ventilador")
	var orion_sabe := func() -> bool: return Regras.definicoes.get(id, {}).get("active") == true
	await _esperar(orion_sabe, 10, "o Orion sabe que a regra está ativa (active)")

	# 5. histerese: gatilho acima da temperatura -> a regra libera e o ventilador volta ao repouso
	regra["id"] = id
	regra["condition"]["trigger"] = snappedf(t + 20.0, 0.1)
	regra["condition"]["release"] = snappedf(t + 15.0, 0.1)
	Regras.salvar(regra)
	var liberou := func() -> bool: return not Regras.ativa(id)
	await _esperar(liberou, 15, "a regra liberou (temperatura abaixo da liberação)")
	await _esperar(vent_off, 25, "sem regra ativa, o ventilador voltou ao repouso")

	# 6. regra de horário no relógio da estufa: a janela contém a hora atual
	var h: float = Gemeo.relogio()["hora"]
	var janela := {"id": "", "name": "Teste de horário", "description": "", "enabled": true, "priority": 9,
		"refActuator": tela, "action": "on", "condition": {}, "maxMinutes": 0,
		"window": {"from": Catalogo.hora_texto(h - 1.0), "to": Catalogo.hora_texto(h + 4.0)}}
	var id2 := "urn:ngsi-ld:ControlRule:%03d" % (int(id.get_slice(":", 3)) + 1)
	var tela_off := func() -> bool: return Gemeo.estado_atuador(tela) == "OFF"
	var tela_on := func() -> bool: return Gemeo.estado_atuador(tela) == "ON"
	if Gemeo.estado_atuador(tela) == "ON":
		Gemeo.comandar(tela, "off", "teste")
		await _esperar(tela_off, 20, "tela recolhida para começar")
	Regras.salvar(janela)
	var ativa2 := func() -> bool: return Regras.ativa(id2)
	await _esperar(ativa2, 15, "regra de horário ativa dentro da janela " + Regras.texto_janela(janela["window"]))
	await _esperar(tela_on, 25, "a regra de horário estendeu a tela")

	# 6b. tempo máximo: 15 min da estufa (15 s reais a 60x) e a regra se solta até o próximo horário
	janela["id"] = id2
	janela["maxMinutes"] = 15
	Regras.salvar(janela)
	var soltou := func() -> bool: return not Regras.ativa(id2) and str(Regras.estado[id2]["situacao"]).contains("tempo máximo")
	await _esperar(soltou, 40, "a regra de horário se soltou no tempo máximo (15 min da estufa)")
	await _esperar(tela_off, 25, "cumprido o tempo máximo, a tela voltou ao repouso")

	# 7. limpeza: apagar as regras do teste
	Regras.excluir(id)
	Regras.excluir(id2)
	var sumiram := func() -> bool: return not Regras.definicoes.has(id) and not Regras.definicoes.has(id2)
	await _esperar(sumiram, 10, "regras do teste apagadas do Orion")
	Gemeo.comandar(tela, "off", "teste")                   # devolve a tela ao repouso

	# 8. o passado e o próprio gêmeo
	var hist := func() -> bool: return Orion.ok["historico"]
	await _esperar(hist, 20, "a API de histórico responde")
	_checar(Gemeo.series.get(Catalogo.AR + "|temperature", []).size() >= 5, "há série de temperatura para o gráfico")
	_checar(Gemeo.series.has(Catalogo.RELOGIO + "|hour"), "há série do relógio da estufa (eixo dos gráficos)")
	await get_tree().create_timer(11.0).timeout
	Orion.pedir(HTTPClient.METHOD_GET, "%s/v2/entities/%s?options=keyValues" % [Config.orion, Catalogo.GEMEO], null,
		"orion", _ao_ler_gemeo)


func _ao_ler_gemeo(codigo: int, dados) -> void:
	_checar(codigo == 200 and dados is Dictionary and dados.has("waterStress") and dados.has("modelResidual"),
		"o gêmeo publicou a própria entidade (DigitalTwin:001)")
	print("[teste] RESULTADO: %d passo(s), %d falha(s)" % [passos, falhas])
	get_tree().quit(1 if falhas > 0 else 0)
