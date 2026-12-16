# Gêmeo digital de uma estufa inteligente — PEL220

Lucas Antunes Sampaio | Centro Universitário FEI | Prof. Rafael Gomes Alves

Extensão V2.2 do projeto didático do professor. Preserva simulador, FIWARE e gêmeo 3D; acrescenta MPC individual, proteção e recuperação de sensores, Isolation Forest observacional e indicadores.

## Executar no Windows
Pré-requisitos: Docker Desktop com WSL2, Godot 4.7.2, PowerShell. Internet para baixar imagens na primeira execução. Extraia o ZIP em disco local. Feche outros projetos Godot e pare a plataforma anterior (sem excluir volumes). Na raiz deste pacote:

```powershell
cd gemeo/plataforma
docker compose up -d --build
docker compose ps -a
docker logs preparador
```

O preparador deve terminar com código 0. Abra http://localhost:8080 e importe `gemeo/gemeo_godot/project.godot` no Godot; pressione F5. Confirme Orion, histórico e 12 dispositivos. Na aba Regras habilite as quatro regras originais e o controle automático; MPC substitui as decisões das válvulas. Não rode dois Godot simultaneamente. O Compose principal é o usado nos ensaios; o overlay Grafana é opcional e não faz parte do protocolo final.

## Arquitetura e portas
Simulador Python → MQTT (1883) → IoT Agent (4041) → Orion (1026) ↔ Godot; Orion → Cygnus → MySQL → histórico (8090). MongoDB guarda contexto. Simulador web (8080). Tenant fei, service path /pel220.

## Evidências e reprodução
`dados/` contém os CSVs finais e o coletor PowerShell original (caminho C:\pel220\experimentos; ajuste se necessário). `artigo/latex/` contém fontes e script de análise. Semente 42, aceleração 60, hora inicial 9; 24h por ensaio, sem falhas. Original: 58,33 L e 910,2 min de estresse B; V2.2: 29,33 L e zero min amostrado. Redução observada 49,71%. Uma execução por versão, início não idêntico. Para repetir, use o projeto original do professor separado e reinicie o simulador antes de cada coleta. `gemeo/ia/avaliar_v22.py` reproduz avaliação sintética (Python + numpy); não representa validação física.

## Validação de falhas
12 cenários (3 sensores × 4 falhas): travamento, pico, deriva e perda de comunicação. Todos apresentaram detecção, bloqueio e liberação automática nos ensaios simulados. A IA é complementar; a deriva pode demorar a ser detectada. Consulte [matriz e limitações](docs/validacao-falhas.md) e `dados/validacao_falhas.csv`. Não representa uma taxa estatística de confiabilidade.

## Segurança e encerramento
Somente ambiente local de laboratório; portas publicadas e credenciais didáticas não são adequadas à produção. Feche Godot e execute `docker compose stop` em `gemeo/plataforma`. Não use `down -v` se desejar preservar histórico.

## Entrega
Artigo em `artigo/`, apresentação em `slides/`, documentação em `docs/`. Vídeo: [Demonstração em vídeo](https://youtu.be/RZ3kVfTEh4k). Repositório: https://github.com/zKatakan/PEL220-Estufa-Inteligente. Tag prevista: `entrega-final`.
