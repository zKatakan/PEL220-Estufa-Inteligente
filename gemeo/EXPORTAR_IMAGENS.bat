@echo off
cd /d "%~dp0plataforma"
for /f "delims=" %%i in ('docker compose -f docker-compose.yml -f docker-compose.projeto.yml config --images') do call set "IMAGENS=%%IMAGENS%% %%i"
docker save -o "..\imagens-docker.tar" %IMAGENS%
pause
