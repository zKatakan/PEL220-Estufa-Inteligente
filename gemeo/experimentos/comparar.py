"""Comparação reproduzível, offline, usando a física original do professor."""
import sys,csv, pathlib, statistics
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]/'plataforma/estufa_simulada'))
from fisica import Estufa, Entradas, CANTEIROS
from fisica import passo, clima_sintetico
LIMITES=[(.245,.30),(.255,.32),(.235,.29)]
def rodar(modo,semente):
 e=Estufa(semente=semente); litros=[0.]*3; estresse=[0]*3; ativos=[False]*3; dur=[0]*3; pausas=[0]*3
 for minuto in range(3*1440):
  hora=e.hora; previsao=e.x[:]
  if modo=='preditiva':
   for k in range(12):
    previsao=passo(previsao,Entradas(tela=float(11<=hora<15),ventilador=float(e.temperatura>30)),clima_sintetico(e.t_s+k*150,e.nebulosidade),e.p,150)
  for i,(baixo,alto) in enumerate(LIMITES):
   th=e.umidade_solo(i); estresse[i]+=th<e.p.theta_critico
   if modo=='convencional': pedido=(6<=hora<7 or 17<=hora<18)
   else: pedido=th<alto if ativos[i] else (th<=baixo or (modo=='preditiva' and previsao[2+i]<=baixo))
   if dur[i]>=60: pausas[i]=15
   ativos[i]=bool(pedido and pausas[i]==0 and 5<=hora<20)
   dur[i]=dur[i]+1 if ativos[i] else 0
   pausas[i]=max(0,pausas[i]-1)
   litros[i]+=e.p.irrigacao*e.p.area/3/60*ativos[i]
  e.avancar(60,Entradas(ventilador=float(e.temperatura>30),tela=float(11<=hora<15),valvulas=list(map(float,ativos))))
 return litros,estresse
if __name__=='__main__':
 out=pathlib.Path(__file__).with_name('resultados.csv')
 with out.open('w',newline='',encoding='utf-8') as f:
  w=csv.writer(f);w.writerow(['estrategia','semente','canteiro','litros','minutos_estresse','duracao_min'])
  for modo in ['convencional','regras','preditiva']:
   for s in [11,22,33]:
    l,t=rodar(modo,s)
    for i,c in enumerate(CANTEIROS):w.writerow([modo,s,c.nome,round(l[i],3),t[i],4320])
 print(out)
