# Roteiro de defesa — 14 minutos

## Slide 1 · 0:00–0:40
Apresente o problema e a proposta: antecipar a irrigação e detectar falhas. O ambiente é simulado.

## Slide 2 · 0:40–1:30
Explique que o limiar reativo de B é 0,220, abaixo do início do estresse em 0,225. A pergunta é se antecipar reduz água e estresse.

## Slide 3 · 1:30–2:30
Percorra MQTT, IoT Agent, Orion, Godot e histórico. A infraestrutura é do professor; as extensões são MPC, proteção, IA e indicadores.

## Slide 4 · 2:30–3:20
Mostre o gêmeo bidirecional, os 12 dispositivos e os três canteiros. Diferencie modelo de referência e sensor.

## Slide 5 · 3:20–4:50
Explique candidatos de pulsos, horizonte e custo. Escolhe menor custo admissível e reavalia; restrições têm precedência.

## Slide 6 · 4:50–6:00
Explique pico, repetição e deriva. IA é observacional; bloqueio convencional e recuperação por seis leituras coerentes com referência simulada.

## Slide 7 · 6:00–7:00
Compare F1 e falsos positivos. Dados sintéticos, não desempenho de campo; persistência do alerta após pico conta como FP.

## Slide 8 · 7:00–8:00
Dois ensaios, 24h, semente 42, 60x. Horários iniciais diferem cinco minutos. Uma execução por versão.

## Slide 9 · 8:00–9:15
Mostre 58,33 versus 29,33 L, redução de 49,71%. Uma irrigação longa versus quatro pulsos; não extrapole.

## Slide 10 · 9:15–10:30
Mostre 910,2 minutos versus zero amostrado. Explique Ks e umidade mínima. A ausência de estresse não implica clima ideal.

## Slide 11 · 10:30–11:20
89 previsões térmicas, erro 0,39 versus 1,20 °C. Modelo original do professor; não valida previsão de solo.

## Slide 12 · 11:20–13:00
Exiba vídeo de 75 segundos e indique plano MPC, falha e recuperação. Painel de sessão posterior não é o CSV de 24h.

## Slide 13 · 13:00–14:00
Conclua com resultados e limitações: simulação, uma execução, TRL estimado 4. Próximos passos: múltiplas sementes e validação física.

## Perguntas prováveis
- Por que MPC? Compara consequências futuras de pulsos em vez de esperar o limiar.
- A IA abre válvulas? Não. Registra alertas; proteção convencional decide bloqueios.
- A economia é garantida? Não; uma execução por versão, condições próximas e ambiente simulado.
- Por que a recuperação é possível? A referência física independente do simulador permite conferir seis leituras; em campo seria necessário validar uma referência independente.
- Segurança? Ambiente local didático, sem garantia de autenticação/criptografia; não expor portas.
- Por que 100% de umidade do ar? Limitação ambiental observada; Ks mede estresse hídrico do solo, não saúde global da cultura.
