# PEL 220 - Internet das Coisas e Gêmeos Digitais | Estufa simulada (12 dispositivos + página web)
#   docker compose up -d --build estufa-simulada   ·   http://localhost:8080
FROM python:3.12-slim

WORKDIR /app
RUN pip install --no-cache-dir paho-mqtt==2.1.0 fastapi==0.115.6 "uvicorn[standard]==0.34.0" httpx==0.28.1

COPY *.py ./
COPY web ./web

EXPOSE 8080
# -u: sem buffer de saída, para o "docker logs -f" mostrar cada mensagem na hora
CMD ["python", "-u", "simulador.py"]
