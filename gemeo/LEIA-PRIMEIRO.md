# Estufa inteligente — extensão PEL220
Base: projeto do Prof. Rafael Gomes Alves (FEI). A extensão mantém os arquivos e o roteiro originais.

## Instalação no Windows
1. Feche Godot. Na pasta original `C:\pel220\gemeo\plataforma`, execute `docker compose down` (sem -v).
2. Extraia este ZIP em `C:\pel220\projeto_final` (a pasta gemeo ficará dentro dela). Não sobrescreva o original.
3. Com Docker Desktop aberto, execute INICIAR.bat. Na primeira vez precisa de internet para Grafana e eventual build. O caminho do Godot no BAT é o já utilizado no computador; ajuste se necessário.
4. Abra Grafana em http://localhost:3000 (admin/admin; altere a senha se solicitado), Dashboards > Estufa inteligente. Simulador: http://localhost:8080. Godot: controle automático ligado, válvulas em automático. O modo próprio substitui as decisões das regras de válvulas; as demais regras continuam funcionando. As regras originais de válvulas podem aparecer ativas mas não comandam nesse modo.
5. Para executar o roteiro original, feche Godot e use MODO_ORIGINAL.bat. Depois execute o teste headless original com o caminho da nova pasta. Para voltar ao modo próprio, use INICIAR.bat.
6. Feche Godot normalmente antes de ENCERRAR.bat. Os volumes do Compose têm o mesmo nome do original, portanto são compartilhados; não rode as duas versões simultaneamente.

## Contribuição
Previsão de 30 min pelo modelo Godot, com válvulas fechadas no cenário previsto; limites A 0,245/0,30, B 0,255/0,32, C 0,235/0,29. Valores de projeto experimentais, não recomendações agronômicas. Histerese, janela 05–20h, máximo 60 min e pausa 15 min. Sensor inválido/antigo ou alerta conhecido impede abertura automática. Proteção local limita abertura contínua a 60 min mesmo se Godot parar; não impede reabertura por novos comandos. Controle manual e modo sombra continuam disponíveis. Não é sistema de segurança certificado.
Consumo estimado = 12 mm/h × (20/3 m²) × abertura efetiva × horas simuladas. Contador reinicia com simulador; saltos de relógio não somam água. Grafana coleta a verdade física simulada via API, separada do histórico FIWARE; não é medidor físico. Acesso local de laboratório, não exponha portas à internet.

## Experimentos
`python experimentos/comparar.py` (Python 3.10+) reproduz resultados.csv, três sementes, três dias por estratégia. Hipótese: controle por demanda reduz água em relação a dois horários fixos de 1h/dia; previsão pode reduzir estresse, sem garantia de menor consumo que histerese. Experimento offline usa estado ideal e física original, não testa ruído, MQTT ou Godot; não equivale ao controlador integrado. Os resultados não provam economia real.

## Pendrive
Depois de validar, execute EXPORTAR_IMAGENS.bat e copie toda a pasta e o executável Godot. No destino, Docker Desktop com WSL2 precisa estar instalado e funcionando; execute INSTALAR_IMAGENS.bat e suba com `docker compose -f docker-compose.yml -f docker-compose.projeto.yml up -d --no-build --pull never` dentro de plataforma. Abra project.godot e F5 (ou ajuste o BAT para --no-build --pull never). O TAR não inclui volumes/histórico. Não incluído neste ZIP.
