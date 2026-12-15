@echo off
cd /d "%~dp0"
echo ativo>gemeo_godot\irrigacao_ativa.txt
cd plataforma
docker compose -f docker-compose.yml -f docker-compose.projeto.yml up -d --build
if errorlevel 1 (
 pause
 exit /b 1
)
start "" http://localhost:3000
start "" http://localhost:8080
cd ..
start "" "C:\pel220\godot\Godot_v4.7.2-stable_win64.exe" --path "%CD%\gemeo_godot"
