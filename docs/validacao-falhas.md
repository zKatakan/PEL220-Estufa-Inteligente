# Validação funcional dos sensores — V2.2

Simulação 60x, falhas individuais, observação dos eventos do Godot. 12/12 cenários com detecção convencional, bloqueio e liberação. Horários simulados; não são latências desde a injeção.

| Sensor | Falha | Detecção convencional | Bloqueio | Recuperação | Liberação | IA (escores observados) |
|---|---|---|---|---|---|---|
| A | Travamento | 10:26 | 10:27 | 14:40 | 14:41 | — |
| A | Pico | 09:22 | 09:22 | 09:17* | 09:18* | 0,747 → 0,605 |
| A | Deriva | 16:22 | 16:23 | 21:26 | 05:00* | 0,679 → 0,569 |
| A | Comunicação | 14:10 | 14:10 | 15:55 | 15:55 | — |
| B | Travamento | 14:37 | 14:38 | 16:11 | 16:12 | — |
| B | Pico | 09:27 | 09:27 | 10:37 | 10:38 | 0,714 → 0,604 |
| B | Deriva | 12:55 | 12:56 | 14:50 | 14:51 | 0,684 → 0,564 |
| B | Comunicação | 09:21 | 09:21 | 09:42 | 09:42 | — |
| C | Travamento | 09:59 | 10:00 | 14:04 | 14:05 | — |
| C | Pico | 09:14 | 09:14 | 09:49 | 09:50 | 0,743 → 0,424 |
| C | Deriva | 00:08 | 00:09 | 12:16 | 12:17 | 0,671 → 0,588 |
| C | Comunicação | 17:16 | 17:16 | 17:26 | 17:26 | — |

* Pico A: houve ajuste manual do relógio antes da recuperação final; deriva A: liberação no dia seguinte, após restrição noturna. Pico A/B: episódios múltiplos; os escores não representam necessariamente um único episódio. Traço: IA não exigida para travamento ou ausência de dados.

No pico B, abertura 10:13 e fechamento por proteção 10:17; C irrigou durante outro episódio. Na deriva C, alerta inicial da IA às 15:28, normalização 15:53, detecção persistente às 00:08 do dia seguinte; A e B irrigaram durante o bloqueio. A demora é uma limitação. A liberação não implica abertura efetiva em todos os ensaios. Não houve repetição controlada, medição do instante de injeção ou estimativa estatística de confiabilidade.

Evidências: capturas e registros disponíveis em `evidencias/`; a matriz é uma transcrição consolidada dos eventos observados durante os ensaios, não um export integral do histórico.
