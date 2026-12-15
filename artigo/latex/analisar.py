from pathlib import Path
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
p=Path(__file__).parent
D=[pd.read_csv(p/f,sep=';',decimal=',') for f in ['original_final.csv','preditivo_v2_2_final.csv']]
labels=['Original','V2.2']
for d,l in zip(D,labels):
 print(l,len(d),d.Minutos.iloc[-1],d[['LitrosA','LitrosB','LitrosC']].iloc[-1].sum(),np.sum(np.diff(d.Minutos)*(d.KsB.iloc[:-1]<.999)))
for name,cols,y in [('solo',['SoloB'],'Umidade do solo B (m³/m³)'),('agua',['LitrosA','LitrosB','LitrosC'],'Água acumulada (L)'),('estresse',['KsB'],'Coeficiente Ks — solo B')]:
 fig,ax=plt.subplots(figsize=(7,3.2))
 for d,l in zip(D,labels): ax.plot(d.Minutos/60,d[cols].sum(axis=1),label=l,linewidth=1.6)
 if name=='solo': ax.axhline(.225,linestyle='--',label='Limite de estresse (0,225)')
 ax.set(xlabel='Tempo desde início da coleta (h)',ylabel=y,xlim=(0,24));ax.legend();ax.grid(alpha=.2);fig.tight_layout();fig.savefig(p/(name+'.pdf'));fig.savefig(p/(name+'.png'),dpi=200);plt.close(fig)
