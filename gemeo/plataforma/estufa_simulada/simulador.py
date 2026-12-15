"""
============================================================================
 PEL 220 - Internet das Coisas e Gêmeos Digitais | Estufa simulada
 Centro Universitário FEI - Prof. Rafael Gomes Alves
----------------------------------------------------------------------------
 SIMULADOR VISUAL DA ESTUFA: doze dispositivos (sete sensores e cinco
 atuadores) que conversam com a plataforma FIWARE só por MQTT, como a
 ESP32 simulada da Aula 7, e uma página web que mostra a estufa.

 Versão do gêmeo digital (Godot): a da Aula 8 mais dois dispositivos, a
 estação meteorológica externa (met001) e o gateway com o relógio da
 estufa (gw001). O resto é igual.

   http://localhost:8080        a estufa desenhada, ao vivo
   GET  /api/estado             o mesmo estado, em JSON (para outro cliente,
                                por exemplo o Godot)
   WS   /ws                     o estado a cada 0,5 s
   POST /api/acao               relógio, clima, energia, falhas, botão local
   POST /api/provisionar        cria a estufa no Orion e os doze dispositivos
                                no IoT Agent
   POST /api/remover            desfaz o provisionamento

 Regra de ouro: um dispositivo só publica depois de PROVISIONADO no IoT
 Agent (o simulador pergunta ao agente a cada 2 s). Assim não nasce
 nenhuma entidade Thing:<device_id>.

 A página também lê o Orion: mostra, ao lado do que o dispositivo sabe, o
 que a plataforma sabe dele. Ela não decide nada; quem decide é a
 aplicação de controle (ou você, pelo Postman).

 Variáveis de ambiente (padrão entre parênteses):
   MQTT_HOST (mosquitto)  MQTT_PORT (1883)  APIKEY (pel220)
   ORION (http://orion:1026)  IOTA (http://iot-agent-json:4041)
   SERVICE (fei)  SERVICEPATH (/pel220)
   INTERVALO (5) s entre medidas   ACELERACAO (60) s simulados por s real
   HORA_INICIAL (9)   SEMENTE ()   PORTA (8080)
   EXIGIR_PROVISIONAMENTO (sim): "nao" publica mesmo sem o IoT Agent
============================================================================
"""
from __future__ import annotations

import asyncio
import json
import os
import random
import threading
import time
from collections import deque
from contextlib import asynccontextmanager
from datetime import datetime
from pathlib import Path

import httpx
import paho.mqtt.client as mqtt
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.staticfiles import StaticFiles

import dispositivos as dsp
from fisica import CANTEIROS, Estufa

# ---------------------------------------------------------------------------
# 1. Configuração
# ---------------------------------------------------------------------------
MQTT_HOST = os.getenv("MQTT_HOST", "mosquitto")
MQTT_PORT = int(os.getenv("MQTT_PORT", "1883"))
CHAVE = os.getenv("APIKEY", "pel220")
ORION = os.getenv("ORION", "http://orion:1026").rstrip("/")
IOTA = os.getenv("IOTA", "http://iot-agent-json:4041").rstrip("/")
SERVICE = os.getenv("SERVICE", "fei")
SERVICEPATH = os.getenv("SERVICEPATH", "/pel220")
INTERVALO = float(os.getenv("INTERVALO", "5"))
ACELERACAO = float(os.getenv("ACELERACAO", "60"))
HORA_INICIAL = float(os.getenv("HORA_INICIAL", "9"))
SEMENTE = int(os.getenv("SEMENTE")) if os.getenv("SEMENTE") else None
PORTA = int(os.getenv("PORTA", "8080"))
EXIGIR = os.getenv("EXIGIR_PROVISIONAMENTO", "sim").strip().lower() not in ("nao", "não", "0", "false")

FIWARE = {"fiware-service": SERVICE, "fiware-servicepath": SERVICEPATH}
VELOCIDADES = (1, 10, 60, 300)
TICK = 0.25                       # s reais entre passos da física


def compacto(carga: dict) -> str:
    """JSON sem espaços, como um dispositivo restrito enviaria."""
    return json.dumps(carga, separators=(",", ":"), ensure_ascii=False)


def instante(texto: str | None) -> float | None:
    """Um TimeInstant do Orion (ISO 8601, UTC) em segundos desde 1970."""
    if not texto:
        return None
    try:
        quando = datetime.fromisoformat(texto.replace("Z", "+00:00"))
    except ValueError:
        return None
    return quando.timestamp()


# ---------------------------------------------------------------------------
# 2. O simulador
# ---------------------------------------------------------------------------
class Simulador:
    def __init__(self) -> None:
        self.trava = threading.Lock()          # MQTT roda em outra thread
        self.estufa = Estufa(hora_inicial=HORA_INICIAL, semente=SEMENTE)
        self.rng = random.Random(None if SEMENTE is None else SEMENTE + 1)
        self.disp = dsp.catalogo()
        self.aceleracao = ACELERACAO
        self.log: deque[dict] = deque(maxlen=80)
        self.seq = 0
        self.status = {"mqtt": False, "iota": None, "orion": None}
        self.orion: dict[str, dict] = {}
        self.publicacoes = 0
        self.removendo = False                 # durante a remoção ninguém publica

        self.cliente = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2,
                                   client_id=f"estufa-simulada-{os.getpid()}")
        self.cliente.on_connect = self.ao_conectar
        self.cliente.on_disconnect = self.ao_desconectar
        self.cliente.on_message = self.ao_receber
        self.cliente.reconnect_delay_set(min_delay=1, max_delay=5)

    # -- registro das mensagens (aparece na página) -------------------------------
    def registrar(self, direcao: str, topico: str, carga: str) -> None:
        self.seq += 1
        self.log.append({"seq": self.seq, "ts": time.time(), "dir": direcao,
                         "topico": topico, "carga": carga})

    # -- MQTT ---------------------------------------------------------------------
    def ao_conectar(self, cliente, _dados, _flags, codigo, _props) -> None:
        if codigo.is_failure:
            print(f"Broker recusou a conexão: {codigo}", flush=True)
            return
        self.status["mqtt"] = True
        cliente.subscribe(f"/{CHAVE}/+/cmd")
        print(f"Conectada a {MQTT_HOST}:{MQTT_PORT}; escutando /{CHAVE}/+/cmd", flush=True)

    def ao_desconectar(self, _cliente, _dados, _flags, codigo, _props) -> None:
        self.status["mqtt"] = False
        print(f"Desconectada do broker ({codigo})", flush=True)

    def ao_receber(self, cliente, _dados, msg) -> None:
        """Comando vindo do IoT Agent: /pel220/<device_id>/cmd  {"on": ""}"""
        texto = msg.payload.decode("utf-8", errors="replace")
        partes = msg.topic.split("/")
        d = self.disp.get(partes[2]) if len(partes) > 3 else None
        with self.trava:
            self.registrar("rec", msg.topic, texto)
            if d is None or d.papel != "atuador":
                return
            if not d.energia:                # sem energia, ninguém responde: fica PENDING
                print(f"{d.device_id} desligado: comando ignorado", flush=True)
                return
            try:
                comandos = json.loads(texto)
            except ValueError:
                print("Comando ignorado (não é JSON):", texto, flush=True)
                return
            for comando in comandos:
                resultado = {comando: d.executar(comando)}
                self.publicar(d.topicos(CHAVE)["cmdexe"], resultado)
            self.publicar_medida(d)          # o novo estado é uma medida comum

    def publicar(self, topico: str, carga: dict) -> None:
        texto = compacto(carga)
        self.cliente.publish(topico, texto)
        self.registrar("pub", topico, texto)

    def publicar_medida(self, d: dsp.Dispositivo, carga: dict | None = None) -> None:
        if not d.energia or self.removendo or (EXIGIR and not d.provisionado):
            return
        carga = carga or d.ler(self.estufa, self.rng, escala=self.aceleracao)
        self.publicar(d.topicos(CHAVE)["attrs"], carga)
        d.ultima_carga, d.ultima_pub = carga, time.time()
        self.publicacoes += 1

    # -- laços ----------------------------------------------------------------------
    async def laco_fisica(self) -> None:
        """Avança a física a cada 0,25 s."""
        while True:
            with self.trava:
                if os.getenv("PROTECAO_IRRIGACAO", "0") == "1":
                    for i in range(3):
                        d = self.disp[f"valv00{i+1}"]
                        if not hasattr(d, "inicio_abertura"):
                            d.inicio_abertura = None
                        if d.ligado:
                            if d.inicio_abertura is None:
                                d.inicio_abertura = self.estufa.t_s
                            if self.estufa.t_s - d.inicio_abertura >= 3600:
                                d.executar("off")
                                d.inicio_abertura = None
                                self.publicar_medida(d)
                        else:
                            d.inicio_abertura = None
                self.estufa.avancar(TICK * self.aceleracao, dsp.entradas(self.disp))
            await asyncio.sleep(TICK)

    async def laco_publicacao(self) -> None:
        """A cada INTERVALO: pergunta ao IoT Agent quem existe e logo em seguida publica.

        Perguntar imediatamente antes de publicar reduz a quase zero a chance de um
        dispositivo recém-removido publicar e ser auto-provisionado como Thing.
        """
        async with httpx.AsyncClient(timeout=3.0, headers=FIWARE) as http:
            await asyncio.sleep(1.0)
            while True:
                inicio = time.monotonic()
                if EXIGIR:
                    await self.consultar_iota(http)
                with self.trava:
                    if self.status["mqtt"]:
                        for d in self.disp.values():
                            self.publicar_medida(d)
                await asyncio.sleep(max(0.1, INTERVALO - (time.monotonic() - inicio)))

    async def laco_plataforma(self) -> None:
        """Pergunta ao IoT Agent quem está provisionado e ao Orion o que ele sabe."""
        async with httpx.AsyncClient(timeout=3.0, headers=FIWARE) as http:
            while True:
                await self.consultar_iota(http)
                await self.consultar_orion(http)
                await asyncio.sleep(2.0)

    async def consultar_iota(self, http: httpx.AsyncClient) -> None:
        try:
            r = await http.get(f"{IOTA}/iot/devices", params={"limit": 500})
            r.raise_for_status()
            conhecidos = {d["device_id"]: d.get("entity_name")
                          for d in r.json().get("devices", [])}
            self.status["iota"] = True
        except (httpx.HTTPError, ValueError) as erro:
            self.status["iota"] = f"{type(erro).__name__}"
            return                            # sem resposta, nada muda
        if self.removendo:                    # a resposta pode ser de antes da remoção
            return
        with self.trava:
            for d in self.disp.values():
                d.provisionado = d.device_id in conhecidos
                d.entidade_iota = conhecidos.get(d.device_id)

    async def consultar_orion(self, http: httpx.AsyncClient) -> None:
        try:
            r = await http.get(f"{ORION}/v2/entities",
                               params={"type": ",".join(dsp.TIPOS), "options": "keyValues",
                                       "limit": 100})
            r.raise_for_status()
            entidades = r.json()
            self.status["orion"] = True
        except (httpx.HTTPError, ValueError) as erro:
            self.status["orion"] = f"{type(erro).__name__}"
            self.orion = {}
            return
        for e in entidades:
            e["_ts"] = instante(e.get("TimeInstant"))      # a idade é calculada na hora da tela
        self.orion = {e["id"]: e for e in entidades}

    # -- ações da página ------------------------------------------------------------
    def acao(self, pedido: dict) -> str:
        tipo = pedido.get("acao")
        with self.trava:
            if tipo == "velocidade":
                valor = float(pedido.get("valor", 60))
                if valor not in VELOCIDADES:
                    return f"velocidades válidas: {VELOCIDADES}"
                self.aceleracao = valor
                gw = self.disp.get("gw001")      # o relógio avisa a mudança na hora
                if gw is not None and self.status["mqtt"]:
                    self.publicar_medida(gw)
                return "OK"
            if tipo == "clima":
                modo = pedido.get("valor")
                if modo not in ("auto", "sol", "nublado"):
                    return "clima: auto, sol ou nublado"
                self.estufa.modo_clima = modo
                return "OK"
            if tipo == "hora":
                self.estufa.ir_para_hora(float(pedido.get("valor", 12)))
                gw = self.disp.get("gw001")
                if gw is not None and self.status["mqtt"]:
                    self.publicar_medida(gw)
                return "OK"

            d = self.disp.get(pedido.get("dispositivo", ""))
            if d is None:
                return "dispositivo desconhecido"
            if tipo == "energia":
                d.energia = bool(pedido.get("valor"))
                return "OK"
            if tipo == "falha":
                return d.definir_falha(str(pedido.get("valor")), self.estufa.t_s)
            if tipo == "botao" and d.papel == "atuador":
                # Botão físico na estufa: muda o relé sem passar pela plataforma.
                # A plataforma só fica sabendo pela próxima medida ({"s": ...}).
                if not d.energia:
                    return "dispositivo sem energia"
                d.executar("off" if d.ligado else "on")
                self.publicar_medida(d)
                return "OK"
        return "ação desconhecida"

    async def comandar_pelo_orion(self, device_id: str, comando: str) -> dict:
        """O que uma aplicação faz: PATCH no Orion, nunca no dispositivo."""
        d = self.disp.get(device_id)
        if d is None or d.papel != "atuador" or comando not in ("on", "off"):
            return {"erro": "comando inválido"}
        url = f"{ORION}/v2/entities/{d.entidade}/attrs?type={d.tipo}"
        corpo = {comando: {"type": "command", "value": ""}}
        async with httpx.AsyncClient(timeout=5.0, headers=FIWARE) as http:
            try:
                r = await http.patch(url, json=corpo)
            except httpx.HTTPError as erro:
                return {"erro": str(erro)}
        return {"pedido": f"PATCH {url}", "corpo": corpo, "status": r.status_code,
                "resposta": r.text[:300]}

    # -- provisionamento ------------------------------------------------------------
    def requisicoes(self) -> list[dict]:
        """As requisições de provisionamento, na ordem (as mesmas do Postman)."""
        servico = {"apikey": CHAVE, "cbroker": "http://orion:1026", "entity_type": "Thing",
                   "resource": "/iot/json"}
        lista = [
            {"metodo": "POST", "url": f"{ORION}/v2/entities", "corpo": dsp.entidade_estufa(),
             "nome": "Cria a estufa no Orion"},
            {"metodo": "POST", "url": f"{IOTA}/iot/services", "corpo": {"services": [servico]},
             "nome": "Grupo de serviço (o mesmo da Etapa 2)"},
        ]
        for d in self.disp.values():
            lista.append({"metodo": "POST", "url": f"{IOTA}/iot/devices",
                          "corpo": {"devices": [d.corpo_provisionamento(CHAVE)]},
                          "nome": f"Provisiona {d.device_id}"})
        return lista

    async def provisionar(self) -> list[dict]:
        resultado = []
        async with httpx.AsyncClient(timeout=5.0, headers=FIWARE) as http:
            for req in self.requisicoes():
                try:
                    r = await http.request(req["metodo"], req["url"], json=req["corpo"])
                    codigo = r.status_code
                    nota = {201: "criado", 204: "criado", 409: "já existia",
                            422: "já existia"}.get(codigo, r.text[:200])
                except httpx.HTTPError as erro:
                    codigo, nota = None, str(erro)
                resultado.append({"nome": req["nome"], "status": codigo, "nota": nota})
        return resultado

    async def remover(self) -> list[dict]:
        with self.trava:                       # para de publicar ANTES de apagar
            self.removendo = True
            for d in self.disp.values():
                d.provisionado = False
        pedidos = [("DELETE", f"{IOTA}/iot/devices/{d.device_id}") for d in self.disp.values()]
        pedidos += [("DELETE", f"{ORION}/v2/entities/{d.entidade}?type={d.tipo}")
                    for d in self.disp.values()]
        pedidos += [("DELETE", f"{ORION}/v2/entities/Thing:{d.device_id}")
                    for d in self.disp.values()]
        pedidos.append(("DELETE", f"{ORION}/v2/entities/{dsp.ESTUFA_ID}?type={dsp.ESTUFA_TIPO}"))
        resultado = []
        async with httpx.AsyncClient(timeout=5.0, headers=FIWARE) as http:
            for metodo, url in pedidos:
                try:
                    r = await http.request(metodo, url)
                    codigo = r.status_code
                except httpx.HTTPError as erro:
                    codigo = str(erro)
                if codigo != 404:              # Thing:<id> quase sempre não existe
                    resultado.append({"nome": f"{metodo} {url}", "status": codigo})
        self.removendo = False
        return resultado

    # -- o estado completo (vai para a página e para /api/estado) -------------------
    def estado(self) -> dict:
        with self.trava:
            e = self.estufa
            return {
                "agora": time.time(),
                "relogio": {"dia": e.dia, "hora": round(e.hora, 3)},
                "aceleracao": self.aceleracao,
                "intervalo": INTERVALO,
                "exigir_provisionamento": EXIGIR,
                "clima": {"modo": e.modo_clima, "t_ext": round(e.clima.t_ext, 1),
                          "ur_ext": round(100 * e.clima.ur_ext, 1), "rs": round(e.clima.rs),
                          "nebulosidade": round(e.nebulosidade, 2)},
                "fisica": {
                    "temperatura": round(e.temperatura, 2),
                    "umidade": round(100 * e.umidade_relativa, 1),
                    "radiacao_interna": round(e.radiacao_interna),
                    "canteiros": [{"nome": c.nome, "cultura": c.cultura,
                                   "umidade_solo": round(e.umidade_solo(i), 4),
                                   "litros": round(e.litros[i], 4),
                                   "estresse": round(e.estresse(i), 3)}
                                  for i, c in enumerate(CANTEIROS)],
                    "efeito": {"ventilador": e.u.ventilador, "tela": e.u.tela,
                               "valvulas": e.u.valvulas},
                },
                "dispositivos": [{
                    "id": d.device_id, "nome": d.nome, "papel": d.papel, "modelo": d.modelo,
                    "entidade": d.entidade, "tipo": d.tipo, "canteiro": d.canteiro,
                    "provisionado": d.provisionado, "entidade_iota": d.entidade_iota,
                    "energia": d.energia, "falha": d.falha, "ligado": d.ligado,
                    "efeito": d.efeito() if d.papel == "atuador" else None,
                    "ultima_carga": d.ultima_carga, "ultima_pub": d.ultima_pub,
                    "topicos": d.topicos(CHAVE),
                    "atributos": [{"object_id": o, "nome": n} for o, n, _ in d.atributos],
                } for d in self.disp.values()],
                "plataforma": {**self.status, "orion_url": ORION, "iota_url": IOTA,
                               "service": SERVICE, "servicepath": SERVICEPATH,
                               "apikey": CHAVE, "entidades": {
                                   k: {**v, "_idade": round(time.time() - v["_ts"], 1) if v.get("_ts") else None}
                                   for k, v in self.orion.items()}},
                "log": list(self.log)[-40:],
                "publicacoes": self.publicacoes,
            }


# ---------------------------------------------------------------------------
# 3. A API web
# ---------------------------------------------------------------------------
sim = Simulador()


@asynccontextmanager
async def ciclo_de_vida(_app: FastAPI):
    sim.cliente.connect_async(MQTT_HOST, MQTT_PORT, keepalive=30)
    sim.cliente.loop_start()                   # a rede roda numa thread à parte
    tarefas = [asyncio.create_task(sim.laco_fisica()),
               asyncio.create_task(sim.laco_publicacao()),
               asyncio.create_task(sim.laco_plataforma())]
    print(f"Estufa simulada em http://localhost:{PORTA} "
          f"(Orion {ORION}, IoT Agent {IOTA}, {SERVICE}{SERVICEPATH})", flush=True)
    yield
    for t in tarefas:
        t.cancel()
    sim.cliente.loop_stop()
    sim.cliente.disconnect()


app = FastAPI(title="PEL 220 - Estufa simulada", lifespan=ciclo_de_vida)


@app.get("/api/estado")
def api_estado() -> dict:
    return sim.estado()


@app.post("/api/acao")
async def api_acao(pedido: dict) -> dict:
    if pedido.get("acao") == "comando_orion":
        return await sim.comandar_pelo_orion(pedido.get("dispositivo", ""),
                                             pedido.get("valor", ""))
    return {"resultado": sim.acao(pedido)}


@app.get("/api/provisionamento")
def api_requisicoes() -> list[dict]:
    return sim.requisicoes()


@app.post("/api/provisionar")
async def api_provisionar() -> list[dict]:
    return await sim.provisionar()


@app.post("/api/remover")
async def api_remover() -> list[dict]:
    return await sim.remover()


@app.websocket("/ws")
async def ws(socket: WebSocket) -> None:
    await socket.accept()
    try:
        while True:
            await socket.send_json(sim.estado())
            await asyncio.sleep(0.5)
    except (WebSocketDisconnect, RuntimeError):
        pass


app.mount("/", StaticFiles(directory=Path(__file__).parent / "web", html=True), name="web")


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=PORTA, log_level="warning")
