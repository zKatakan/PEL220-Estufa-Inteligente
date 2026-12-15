@echo off
cd /d "%~dp0plataforma"
docker compose -f docker-compose.yml -f docker-compose.projeto.yml stop
pause
