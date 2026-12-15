@echo off
cd /d "%~dp0"
if exist gemeo_godot\irrigacao_ativa.txt del gemeo_godot\irrigacao_ativa.txt
cd plataforma
docker compose -f docker-compose.yml -f docker-compose.projeto.yml down
docker compose up -d --build
pause
