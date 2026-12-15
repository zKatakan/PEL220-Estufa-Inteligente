# Atividades — o gêmeo digital da estufa

**PEL 220 — Internet das Coisas e Gêmeos Digitais** · Centro Universitário FEI · Prof. Rafael Gomes Alves

Em dupla. Em cada atividade, **escreva a previsão antes de testar**: o que vale é comparar o que você esperava com o
que viu, e explicar a diferença. Copie as tabelas para o seu relatório.

| Atividade | Pergunta | Tempo |
|---|---|---|
| 0 Subir e conferir | está tudo no ar? | 20 min |
| 1 Os dois sentidos | por onde passa cada informação? | 15 min |
| 2 Uma regra de controle | por que dois limites em vez de um? | 20 min |
| 3 Regras ao longo do tempo | horário, espera, duração e prioridade | 20 min |
| 4 Sombra ou gêmeo? | o que muda quando o controle automático é desligado? | 10 min |
| 5 Desconfiar | o gêmeo percebe que a estufa não faz o que deveria? | 30 min |
| 6 Prever | a previsão serve para decidir? | 20 min |
| 7 É um gêmeo digital? | classificação com evidência | 25 min |

**A estufa anda 60 vezes mais rápido:** 1 minuto dela passa em 1 segundo. Os tempos das regras são os **da estufa**.

---

## Atividade 0 — Subir e conferir

1. Pare a plataforma das Aulas 7 e 8 (`docker compose down` em `C:\pel220\fiware`): os contêineres têm os mesmos nomes.
2. Em `C:\pel220\gemeo\plataforma`:

   ```
   docker compose up -d --build
   docker logs preparador
   ```

   O preparador deve terminar com 12 dispositivos, a subscrição do Cygnus e 4 regras de exemplo.
3. Abra o Godot → **Importar** → `C:\pel220\gemeo\gemeo_godot\project.godot` → **F5**.
4. No Postman, importe `PEL220 - Gemeo digital.postman_collection.json` e rode a pasta **G1**.
5. Feche o gêmeo e rode o teste de ponta a ponta (troque o caminho pelo do seu Godot):

   ```
   Godot_v4.7.2-stable_win64_console.exe --headless --path C:\pel220\gemeo\gemeo_godot -- --roteiro=teste
   ```

**Registre:** quantos passos e quantas falhas o teste mostrou? Qual versão do Godot e do Docker?

---

## Atividade 1 — Os dois sentidos

Com o gêmeo aberto (e a página `http://localhost:8080` ao lado), faça cada ação e observe a aba **Eventos** do gêmeo.

| Ação | Previsão: por onde passa? | O que aconteceu | Sentido (físico → digital ou digital → físico) |
|---|---|---|---|
| Botão **Ligar** do ventilador, no gêmeo | | | |
| **Botão local** da válvula C, na página da estufa | | | |
| Pasta **G2** do Postman | | | |
| Energia do ventilador desligada (página) e **Ligar** no gêmeo | | | |

Antes de seguir: religue a energia do ventilador e clique em **Voltar ao automático** nos atuadores que comandou.

1. O gêmeo fala com a estufa em algum momento? Como você provaria isso?
2. O `204` do Orion significa que o ventilador ligou? Que atributo responde a essa pergunta?

---

## Atividade 2 — Uma regra de controle

1. Na página da estufa: **Ir para** 9 h, céu **sol**. Espere 1 minuto (1 h da estufa) para ela esquentar.
2. No gêmeo, aba **Regras**: edite a **001 · Ventilar no calor** para gatilho **28** e liberação **26**, ligada. Observe
   por 3 minutos (3 horas da estufa) e conte quantas vezes o ventilador **ligou** na linha do tempo **Atuadores**.
3. Desligue a 001, vá de novo para as 9 h e espere 1 minuto. Crie uma regra igual, **sem histerese**: gatilho 27 e
   liberação 27. Observe por 3 minutos.

| | Gatilho | Liberação | Previsão: quantas vezes liga | Medido |
|---|---|---|---|---|
| Com histerese | 28 | 26 | | |
| Sem histerese | 27 | 27 | | |

Desligue a regra que criou antes de seguir.

1. O que limita a frequência dos acionamentos sem histerese? (dica: há duas respostas, uma no gêmeo e uma na estufa)
2. Rode a pasta **G3**. Quem escreveu `active` e `lastReason` na regra: você, o Orion ou o gêmeo?
3. Rode a pasta **G4**. O Orion aceitou a regra quebrada? Quem a recusou, e o que aconteceu com as outras regras?

---

## Atividade 3 — Regras ao longo do tempo

Crie as quatro regras pelo editor do gêmeo, uma de cada vez, e apague cada uma ao terminar.

| Regra | Como configurar | Previsão | O que aconteceu |
|---|---|---|---|
| **Horário** | tela: estender, das (hora atual − 1 h) às (hora atual + 2 h), sem condição | | |
| **Mantida por** | válvula A: abrir, umidade do solo A abaixo de 0,45, mantida por 20 min | | |
| **Tempo máximo** | a mesma, sem espera, tempo máximo 30 min | | |
| **Prioridade** | válvula B: duas regras de horário valendo agora, *abrir* (prioridade 1) e *fechar* (prioridade 5) | | |

1. Depois do tempo máximo, a regra volta a agir sozinha? O que precisa acontecer antes?
2. Por que o relógio das regras é o do gateway `gw001`, e não o do computador?
3. Com uma regra de tempo máximo ativa, **feche e abra** o gêmeo. O que aconteceu com a válvula? E se, em vez de
   fechar a janela, você encerrar o processo pelo Gerenciador de Tarefas?

---

## Atividade 4 — Sombra ou gêmeo?

1. Ligue a regra 001 com a temperatura acima de 30 °C e desligue o **Controle automático** (no topo).
2. Observe por 1 minuto: a regra ativa? O ventilador liga? O que o Orion mostra em `active` da regra?

| | Físico → digital | Digital → físico | Classificação (Kritzinger et al.) |
|---|---|---|---|
| Automático ligado | | | |
| Automático desligado | | | |
| Grafana da Aula 8 | | | |

**Discuta:** com o automático desligado, o gêmeo ainda escreve `active` no Orion. Isso é um fluxo digital → físico?

---

## Atividade 5 — Desconfiar

Aba **Modelo**. Use a pasta **G5** (ou a página da estufa) e **conserte tudo entre um teste e outro**. Preencha a
coluna "previsão" da tabela inteira antes de começar.

| Provocação | Previsão: o gêmeo percebe? | Percebeu? Em quantos min da estufa? | Que evidência ele usou? |
|---|---|---|---|
| Às 11 h, sol: defeito no ventilador e **Ligar** | | | |
| De madrugada (vá para as 22 h e **espere 3 minutos**, 3 h da estufa, para ela esfriar): o mesmo defeito | | | |
| Às 11 h: defeito na tela e **Estender** | | | |
| Às 11 h: defeito na válvula B e **Abrir** (espere 60 min da estufa) | | | |
| DHT22 **travado** | | | |
| DHT22 com **picos** | | | |
| DHT22 com **deriva** (espere 4 h da estufa) | | | |
| DHT22 sem **energia** | | | |
| **Gateway** sem energia, com uma regra de horário ligada | | | |

1. Por que o mesmo defeito do ventilador aparece de dia e não aparece à noite? O que o gêmeo diz nesse caso?
2. Que falha ele não percebeu? Que medida a mais (ou que conta a mais) a revelaria?
3. O alerta da tela diz "tela **ou** LDR com defeito". Por que ele não consegue dizer qual dos dois?

---

## Atividade 6 — Prever

Às 11 h, com sol, ventilador desligado e a estufa quente. Na aba **Modelo**, em **E se**:

| Cenário | T prevista em 1 h | UR prevista em 1 h |
|---|---|---|
| como está | | |
| ventilador ligado | | |
| tela estendida | | |
| ventilador e tela | | |

Escolha **um** cenário, aplique-o de verdade (botões do gêmeo) e espere 1 minuto (1 h da estufa).

| | Prevista | Medida | Erro |
|---|---|---|---|
| Temperatura | | | |
| Umidade do ar | | | |

Deixe a estufa rodar **sem mexer nos atuadores** por 5 minutos e anote a linha *Previsão de 60 min conferida*: erro
médio do modelo e da persistência ("vai continuar como está").

1. O modelo ganha da persistência? Em que hora do dia ele deveria perder?
2. Os parâmetros do modelo são os de projeto, diferentes dos da estufa simulada. Que erro isso produz, e como você o
   corrigiria com os dados?
3. Planta e modelo têm aqui as mesmas equações. O que isso esconde em relação a uma estufa de verdade?

---

## Atividade 7 — É um gêmeo digital?

Classifique **este sistema** com evidência das atividades anteriores. Nível sem evidência não conta.

**A. Definição (ISO/IEC 30173:2023, 3.1.1).** Para cada elemento, a evidência que você tem:

| Elemento | Evidência (atividade e número) |
|---|---|
| representação digital de uma entidade-alvo | |
| conexões de dados | |
| convergência entre o estado físico e o digital | |
| taxa de sincronização **apropriada** (para que decisão?) | |

**B. Fluxo de dados (Kritzinger et al., 2018):** modelo, sombra ou gêmeo? Em que condição muda?

**C. Maturidade (Ristvej et al., 2026, níveis 0 a 6):**

| Nível | Atendido? | Evidência medida por você | O que falta |
|---|---|---|---|
| 2 Descritivo | | | |
| 3 Integrativo-diagnóstico | | | |
| 4 Preditivo | | | |
| 5 Otimização | | | |
| 6 Autônomo | | | |

**D. As perguntas que costumam derrubar um projeto** (canvas da disciplina). Responda duas: *Como você saberá que o
gêmeo errou?* · *O que acontece se o gêmeo sair do ar?* · *Quem pode mandar comandos pelo gêmeo?*

**E. Proposta:** escolha a lacuna mais grave que você encontrou e descreva, em meia página, como a fecharia neste
sistema e **como mediria** que fechou.

---

## Ao terminar

Rode a pasta **G7** (limpeza) e feche o gêmeo pela janela. Depois, em `plataforma`:

```
docker compose stop          # para e guarda tudo
docker compose down -v       # só se quiser apagar o histórico e as regras
```
