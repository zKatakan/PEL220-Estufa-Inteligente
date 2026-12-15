"""
============================================================================
 PEL 220 - Internet das Coisas e Gêmeos Digitais | Gêmeo digital da estufa
 Centro Universitário FEI - Prof. Rafael Gomes Alves
----------------------------------------------------------------------------
 PREPARADOR: faz uma vez, sozinho, o que nas Aulas 7 e 8 era feito à mão
 pelo Postman, e termina.

   1. espera o Orion, o IoT Agent e a estufa simulada responderem;
   2. provisiona a estufa e os doze dispositivos (o mesmo que o botão
      "Provisionar" da página e a pasta E2 da coleção);
   3. cria a subscrição do Cygnus (a pasta E5), agora também com a estação
      externa, o relógio e as regras de controle;
   4. grava no Orion as quatro REGRAS DE EXEMPLO que ainda não existirem,
      todas desligadas (enabled = false): o gêmeo as mostra e quem liga é
      você. Apagou um exemplo e quer de volta? Rode o preparador de novo.

 Pode rodar quantas vezes quiser: o que já existe fica como está.
   docker compose run --rm preparador        (de novo, à mão; sem --build, que
                                             recria a estufa e zera o relógio)
   docker logs preparador                    (o que ele fez na partida)

 Só a biblioteca padrão do Python.

 Variáveis de ambiente (padrão entre parênteses):
   ORION (http://orion:1026)  IOTA (http://iot-agent-json:4041)
   ESTUFA (http://estufa-simulada:8080)  CYGNUS (http://cygnus:5050/notify)
   SERVICE (fei)  SERVICEPATH (/pel220)  EXEMPLOS (sim)
============================================================================
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

ORION = os.getenv("ORION", "http://orion:1026").rstrip("/")
IOTA = os.getenv("IOTA", "http://iot-agent-json:4041").rstrip("/")
ESTUFA = os.getenv("ESTUFA", "http://estufa-simulada:8080").rstrip("/")
CYGNUS = os.getenv("CYGNUS", "http://cygnus:5050/notify")
SERVICE = os.getenv("SERVICE", "fei")
SERVICEPATH = os.getenv("SERVICEPATH", "/pel220")
EXEMPLOS = os.getenv("EXEMPLOS", "sim").strip().lower() not in ("nao", "não", "0", "false")

TENANT = {"fiware-service": SERVICE, "fiware-servicepath": SERVICEPATH}
ESTUFA_ID = "urn:ngsi-ld:Greenhouse:001"
DESCRICAO_SUB = "PEL220 gemeo - historico da estufa para o Cygnus"

# Tipos e atributos que vão para o histórico (a pasta E5 da Aula 8, mais os novos)
TIPOS = ["AirSensor", "LightSensor", "SoilSensor", "Fan", "ShadeScreen", "IrrigationValve",
         "WeatherStation", "Gateway", "ControlRule"]
HIST = ["temperature", "humidity", "illuminance", "soilMoisture", "state",
        "solarRadiation", "hour", "active"]


def log(*args):
    print("[preparador]", *args, flush=True)


def pedir(metodo, url, corpo=None, tenant=True):
    """Uma requisição HTTP; devolve (status, corpo decodificado ou texto)."""
    cab = dict(TENANT) if tenant else {}
    dados = None
    if corpo is not None:
        dados = json.dumps(corpo).encode("utf-8")
        cab["Content-Type"] = "application/json"       # só quando há corpo (GET com ele dá 400)
    req = urllib.request.Request(url, data=dados, method=metodo, headers=cab)
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            texto = r.read().decode("utf-8")
            status = r.status
    except urllib.error.HTTPError as e:
        texto, status = e.read().decode("utf-8", errors="replace"), e.code
    try:
        return status, json.loads(texto) if texto else None
    except ValueError:
        return status, texto


def esperar(nome, url, limite=180):
    inicio = time.time()
    while time.time() - inicio < limite:
        try:
            status, _ = pedir("GET", url, tenant=False)
            if status < 500:
                log(f"{nome} respondeu ({status})")
                return True
        except (urllib.error.URLError, OSError):
            pass
        time.sleep(2)
    log(f"{nome} não respondeu em {limite} s: {url}")
    return False


# ---------------------------------------------------------------------------
# As regras de exemplo: o mesmo formato que o gêmeo grava (ver LEIA-ME)
# ---------------------------------------------------------------------------
def regra(n, nome, atuador, acao, condicao=None, janela=None, max_min=0, prioridade=1, descricao=""):
    return {
        "id": f"urn:ngsi-ld:ControlRule:{n:03d}",
        "type": "ControlRule",
        "name": {"type": "Text", "value": nome},
        "description": {"type": "Text", "value": descricao},
        "enabled": {"type": "Boolean", "value": False},
        "priority": {"type": "Number", "value": prioridade},
        "refGreenhouse": {"type": "Relationship", "value": ESTUFA_ID},
        "refActuator": {"type": "Relationship", "value": atuador},
        "action": {"type": "Text", "value": acao},
        "condition": {"type": "StructuredValue", "value": condicao or {}},
        "window": {"type": "StructuredValue", "value": janela or {}},
        "maxMinutes": {"type": "Number", "value": max_min},
        "active": {"type": "Boolean", "value": False},
        "lastReason": {"type": "Text", "value": "criada pelo preparador"},
    }


EXEMPLOS_REGRAS = [
    regra(1, "Ventilar no calor", "urn:ngsi-ld:Fan:001", "on",
          condicao={"sensor": "urn:ngsi-ld:AirSensor:001", "attribute": "temperature",
                    "operator": "above", "trigger": 30, "release": 27, "holdMinutes": 0},
          descricao="Histerese: liga em 30 graus, desliga em 27"),
    regra(2, "Sombra no pico do sol", "urn:ngsi-ld:ShadeScreen:001", "on",
          janela={"from": "11:00", "to": "15:00"},
          descricao="Horario: tela estendida das 11h as 15h da estufa"),
    regra(3, "Irrigar o canteiro B quando secar", "urn:ngsi-ld:IrrigationValve:002", "on",
          condicao={"sensor": "urn:ngsi-ld:SoilSensor:002", "attribute": "soilMoisture",
                    "operator": "below", "trigger": 0.22, "release": 0.30, "holdMinutes": 10},
          max_min=60,
          descricao="Abre abaixo de 0,22 mantido por 10 min e fecha em 0,30, no maximo 60 min aberta"),
    regra(4, "Sem irrigar a noite", "urn:ngsi-ld:IrrigationValve:002", "off",
          janela={"from": "20:00", "to": "05:00"}, prioridade=5,
          descricao="Prioridade maior: de noite a valvula B fica fechada mesmo com o solo seco"),
]


def main():
    ok = (esperar("Orion", f"{ORION}/version") and esperar("IoT Agent", f"{IOTA}/iot/about")
          and esperar("Estufa simulada", f"{ESTUFA}/api/estado"))
    if not ok:
        sys.exit(1)

    # 2. provisionamento (as mesmas requisições do botão da página)
    status, resultado = pedir("POST", f"{ESTUFA}/api/provisionar", tenant=False)
    for item in resultado if isinstance(resultado, list) else []:
        log(f"  {item['nome']}: {item['status']} {item['nota']}")

    # 3. a subscrição do Cygnus
    _, subs = pedir("GET", f"{ORION}/v2/subscriptions?limit=100")
    existente = [s for s in subs or [] if s.get("description") == DESCRICAO_SUB]
    if existente:
        log(f"Subscrição do Cygnus já existe: {existente[0]['id']}")
    else:
        corpo = {
            "description": DESCRICAO_SUB,
            "subject": {"entities": [{"idPattern": ".*", "type": t} for t in TIPOS],
                        "condition": {"attrs": HIST}},
            "notification": {"http": {"url": CYGNUS}, "attrs": HIST, "attrsFormat": "normalized"},
        }
        status, resposta = pedir("POST", f"{ORION}/v2/subscriptions", corpo)
        log(f"Subscrição do Cygnus criada: {status} {resposta or ''}")

    # 4. as regras de exemplo
    _, regras = pedir("GET", f"{ORION}/v2/entities?type=ControlRule&options=keyValues&attrs=name&limit=100")
    existentes = {r["id"] for r in regras or []}
    if not EXEMPLOS:
        log("EXEMPLOS=nao: nenhuma regra de exemplo")
    for r in EXEMPLOS_REGRAS if EXEMPLOS else []:
        if r["id"] in existentes:            # a que já existe fica como está (você pode tê-la mudado)
            log(f"  regra {r['id']} já existe")
            continue
        status, resposta = pedir("POST", f"{ORION}/v2/entities", r)
        log(f"  regra {r['id']} ({r['name']['value']}): {status} {resposta or ''}")

    log("Pronto. Abra o gêmeo no Godot; a página da estufa continua em http://localhost:8080")


if __name__ == "__main__":
    main()
