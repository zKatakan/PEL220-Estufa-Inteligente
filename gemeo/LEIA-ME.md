# Gêmeo digital da estufa — material complementar

**PEL 220 — Internet das Coisas e Gêmeos Digitais** · Centro Universitário FEI · Prof. Rafael Gomes Alves

A estufa da Aula 8 ganha um **gêmeo digital em 3D** (Godot) que lê e comanda a plataforma FIWARE, executa regras de
controle guardadas no Orion e compara o que a estufa faz com o que ela **deveria** fazer.

| No pacote | O quê |
|---|---|
| `ATIVIDADES.md` | o roteiro das oito atividades: comece por ele |
| `plataforma/` | Orion, IoT Agent, Mosquitto, Cygnus, MySQL, a estufa simulada, o histórico e o preparador |
| `gemeo_godot/` | o gêmeo (projeto Godot) |
| `PEL220 - Gemeo digital.postman_collection.json` | requisições das atividades (pastas G1 a G7) |

## O que instalar

- **Docker Desktop** e **Postman**: os mesmos das aulas anteriores.
- **Godot 4.7** para Windows, versão padrão (não a .NET): <https://godotengine.org/download>. É um executável sem
  instalador, de cerca de 80 MB; descompacte, por exemplo, em `C:\pel220\godot`. Use **4.7**: foi nela que tudo foi testado.

## Subir

1. Descompacte este pacote em `C:\pel220\gemeo`.
2. Pare a plataforma das Aulas 7 e 8, se estiver no ar (os contêineres têm os mesmos nomes):

   ```
   cd C:\pel220\fiware
   docker compose down
   ```

   Sem o `-v`: o histórico e os painéis das Aulas 7 e 8 ficam guardados.
3. Suba a do gêmeo. O primeiro `--build` precisa de internet:

   ```
   cd C:\pel220\gemeo\plataforma
   docker compose up -d --build
   docker logs preparador
   ```

4. Abra o Godot → **Importar** → `C:\pel220\gemeo\gemeo_godot\project.godot` → **F5**.

| Endereço | O quê |
|---|---|
| a janela do Godot | o **gêmeo**: só sabe o que a plataforma sabe |
| `http://localhost:8080` | a **estufa simulada**, o "mundo físico": por ela se provocam falhas, céu e hora |
| `http://localhost:1026` | o **Orion**: tudo o que o gêmeo lê e escreve passa por aqui |
| `http://localhost:8090/v1/series?minutos=15` | o histórico em JSON |

## O gêmeo em um minuto

- **Arrastar** gira, **roda** aproxima, **Shift + arrastar** desloca; **1**, **2** e **3** dão vistas prontas. **Clique**
  num dispositivo para ver a entidade dele como o Orion a devolve.
- **Esquerda:** o que a plataforma sabe agora, com a idade de cada medida, e os botões dos atuadores. Um botão põe o
  atuador em **MANUAL** até *Voltar ao automático*.
- **Direita:** Histórico, Regras, Eventos, Plataforma e Modelo.
- **Controle automático** (no topo) desligado: as regras são avaliadas, mas nenhum comando sai.
- **Laranja** ou `?`: dado parado há mais de 20 s. **Vermelho:** o modelo desconfia.
- **Feche pela janela:** o gêmeo devolve ao repouso o que as regras ligaram.

## Uma regra, no Orion

```json
{
  "id": "urn:ngsi-ld:ControlRule:100", "type": "ControlRule",
  "name": {"type": "Text", "value": "Ventilar no calor"},
  "enabled": {"type": "Boolean", "value": true},
  "priority": {"type": "Number", "value": 1},
  "refGreenhouse": {"type": "Relationship", "value": "urn:ngsi-ld:Greenhouse:001"},
  "refActuator": {"type": "Relationship", "value": "urn:ngsi-ld:Fan:001"},
  "action": {"type": "Text", "value": "on"},
  "condition": {"type": "StructuredValue", "value": {"sensor": "urn:ngsi-ld:AirSensor:001",
    "attribute": "temperature", "operator": "above", "trigger": 30, "release": 27, "holdMinutes": 0}},
  "window": {"type": "StructuredValue", "value": {}},
  "maxMinutes": {"type": "Number", "value": 0}
}
```

- `operator`: `above` ou `below`. Com `above`, `release` fica abaixo de `trigger` (histerese); com `below`, acima.
- `window`: `{"from": "11:00", "to": "15:00"}` no relógio da estufa; vazia = o dia todo.
- `holdMinutes` e `maxMinutes`: minutos **da estufa**. `priority`: a maior vence.
- O gêmeo escreve de volta `active`, `activeSince`, `locked`, `lastReason` e `lastChange`.
- Sem `refGreenhouse` a regra não chega ao gêmeo. O Orion recusa `< > " ' = ; ( )` nos textos.

## Problemas comuns

| Sintoma | Causa e solução |
|---|---|
| `Container name already in use` | a plataforma das Aulas 7 e 8 ainda existe: `docker compose down` na pasta dela |
| `port is already allocated` | outro programa usa 1026, 1883, 3306, 4041, 5050, 8080, 8090 ou 27017: feche-o |
| o `--build` falha no `pip` | sem internet no primeiro build: conecte-se e repita |
| "Orion ○ sem resposta" | a plataforma não subiu: `docker ps`; o endereço fica em `gemeo_godot/config.json` |
| o contêiner do Orion fica em `Exited (1)` | `docker compose up -d --force-recreate orion`; os dados ficam no MongoDB |
| "0 dispositivos" | o preparador falhou: `docker logs preparador` e `docker compose run --rm preparador` |
| a regra aparece como **inválida** | o motivo está escrito nela; corrija no editor ou no Postman |
| a regra não age | automático desligado, atuador em MANUAL, sensor sem dado recente ou relógio parado: leia a linha de situação |
| o relógio voltou para 09:00 | a estufa foi recriada (`--build`); normal: use `run --rm preparador` sem `--build` |
| a janela abre escura | é noite na estufa: na página `localhost:8080`, **Ir para** 11 h |
