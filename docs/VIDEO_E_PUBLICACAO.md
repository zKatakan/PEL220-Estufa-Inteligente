# Vídeo, GitHub e pendrive

## Vídeo (75 segundos, com cortes)
0–12 s: estufa 3D, Orion conectado, 12 dispositivos.
12–27 s: aba Desempenho e plano MPC; mostre um pulso real registrado.
27–45 s: no simulador web, aplique deriva em solo002; mostre evento de bloqueio B.
45–60 s: retire a falha, aguarde recuperação e mostre evento de liberação. Corte a espera, sem fingir tempo real.
60–75 s: gráfico de consumo e estresse; informe que são ensaios simulados de 24h.
Grave com OBS ou ferramenta de captura do Windows. Use evidências reais; se não ocorrer recuperação durante a gravação, não simule o evento. Publique o MP4 e insira o link no README.

## GitHub
Crie repositório vazio, preferencialmente privado até confirmar autorização para publicar material didático. Na raiz extraída, com Git instalado:
```powershell
git init
git add .
git commit -m "Entrega PEL220 V2.2"
git branch -M main
git remote add origin https://github.com/SEU-USUARIO/SEU-REPOSITORIO.git
git push -u origin main
```
Substitua a URL, confirme links e revisão do artigo e faça commit final. Só então:
```powershell
git tag -a entrega-final -m "Entrega final PEL220"
git push origin entrega-final
```
Não publique imagens Docker TAR, credenciais pessoais ou caches.

## Pendrive
Copie o pacote, o executável Godot e, se precisar operar offline, exporte as imagens do Compose principal após build:
```powershell
cd gemeo/plataforma
$imagens = docker compose config --images | Sort-Object -Unique
docker save -o ..\imagens-docker.tar $imagens
```
No destino, Docker Desktop/WSL2 devem estar instalados. Copie para disco local, carregue `docker load -i imagens-docker.tar` na pasta gemeo e execute `docker compose up -d --no-build --pull never` na pasta plataforma. Importe Godot. Teste antes da apresentação. TAR não inclui volumes. Use pendrive exFAT/NTFS se arquivo superar 4 GB.

## Checklist
- Conferir e-mail, links, DOI e tabela de trabalhos relacionados no artigo.
- Adaptar slides ao template oficial FEI, se disponível.
- Ensaio de 14 minutos e PDF no pendrive/nuvem.
- Testar execução em outro computador.
- Assinar ficha CRediT e enviar Moodle conforme Aula 09.
