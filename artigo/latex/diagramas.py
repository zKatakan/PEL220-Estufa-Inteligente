import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch
from pathlib import Path
import pandas as pd
p=Path(__file__).parent
plt.rcParams.update({'font.size':9,'pdf.fonttype':42})
def diagram(name,nodes,edges,wh=(6,4)):
 fig,ax=plt.subplots(figsize=wh);ax.set(xlim=(0,1),ylim=(0,1));ax.axis('off')
 for key,(x,y,w,h,t) in nodes.items():
  ax.add_patch(FancyBboxPatch((x,y),w,h,boxstyle='round,pad=.008',facecolor='#edf4f8',edgecolor='#356789',linewidth=1));ax.text(x+w/2,y+h/2,t,ha='center',va='center',fontsize=9)
 for a,b,style in edges:
  x,y,w,h,_=nodes[a];X,Y,W,H,_=nodes[b];dx=X+W/2-x-w/2;dy=Y+H/2-y-h/2
  if abs(dx)>abs(dy): s=(x+w if dx>0 else x,y+h/2);e=(X if dx>0 else X+W,Y+H/2)
  else:s=(x+w/2,y+h if dy>0 else y);e=(X+W/2,Y if dy>0 else Y+H)
  ax.annotate('',xy=e,xytext=s,arrowprops={'arrowstyle':style,'color':'#415466','lw':1.1})
 fig.savefig(p/(name+'.pdf'),bbox_inches='tight',pad_inches=.04);plt.close(fig)
diagram('arquitetura',{'s':(.03,.82,.94,.13,'Simulador Python • sensores e atuadores'),'m':(.03,.62,.94,.13,'Mosquitto • MQTT'),'i':(.03,.42,.94,.13,'FIWARE IoT Agent JSON'),'o':(.03,.22,.55,.13,'Orion Context Broker'),'db':(.69,.22,.28,.13,'MongoDB'),'g':(.03,.02,.55,.13,'Godot • modelo e controle'),'h':(.69,.02,.28,.13,'Cygnus → MySQL\nAPI histórico')},[('s','m','<->'),('m','i','<->'),('i','o','<->'),('o','db','<->'),('o','g','<->'),('o','h','->')],(5,3.6))
# Modelo resumido: tipos NGSI e representação dos valores.
fig,ax=plt.subplots(figsize=(6.4,4.0));ax.set(xlim=(0,1),ylim=(0,1));ax.axis('off')
nodes={
'g':(.28,.72,.44,.26,'Greenhouse (1)', ['id: String','name: Text','area: Number (int/float)','beds: StructuredValue (array)','location: geo:json (object)']),
's':(.035,.39,.44,.25,'Sensores e gateway (7)', ['id: String','refGreenhouse: Relationship','deviceModel, bed*: Text','medidas: Number (int/float)','localTime*: Text','TimeInstant: DateTime']),
'a':(.525,.39,.44,.25,'Atuadores (5)', ['id: String','refGreenhouse: Relationship','deviceModel, bed*: Text','state: Text (ON/OFF)','TimeInstant: DateTime']),
 't':(.035,.025,.44,.29,'DigitalTwin (1)', ['id: String','refGreenhouse: Relationship','automaticControl: Boolean','activeRules: Number (int)','predictedTemperature60*: Number','modelAlerts: StructuredValue','lastSeen: DateTime']),
 'r':(.525,.025,.44,.29,'ControlRule (N)', ['id: String','refGreenhouse, refActuator: Relationship','condition, window: StructuredValue','action: Text','priority, maxMinutes: Number','enabled, active: Boolean'])}
for x,y,w,h,t,attrs in nodes.values():
 ax.add_patch(FancyBboxPatch((x,y),w,h,boxstyle='round,pad=.004',facecolor='#edf4f8',edgecolor='#356789',linewidth=.9));ax.text(x+w/2,y+h-.025,t,ha='center',va='center',fontsize=9,fontweight='bold');ax.plot([x,x+w],[y+h-.049]*2,color='#356789',lw=.65)
 for i,v in enumerate(attrs):ax.text(x+.012,y+h-.068-i*.032,v,ha='left',va='center',fontsize=7.5)
def route(points):
 xs,ys=zip(*points[:-1]);ax.plot(xs,ys,color='#415466',lw=.9,clip_on=False);ax.annotate('',xy=points[-1],xytext=points[-2],arrowprops={'arrowstyle':'->','color':'#415466','lw':.9,'shrinkA':0,'shrinkB':0},annotation_clip=False)
route([(.255,.644),(.255,.68),(.40,.68),(.40,.716)])
route([(.745,.644),(.745,.68),(.60,.68),(.60,.716)])
route([(.745,.319),(.745,.386)])
route([(.031,.17),(.008,.17),(.008,.85),(.276,.85)])
route([(.969,.17),(.992,.17),(.992,.85),(.724,.85)])
fig.savefig(p/'dados_modelo.pdf',bbox_inches='tight',pad_inches=.03);plt.close(fig)
diagram('mpc_fluxo',{'a':(.05,.79,.9,.15,'Medida válida + estado estimado'),'b':(.05,.55,.9,.15,'Simular pulsos de 0 a 30 min\nHorizonte de 60 min'),'c':(.05,.31,.9,.15,'Calcular custo e escolher menor valor'),'d':(.05,.07,.9,.15,'Aplicar pulso se permitido\nMonitorar e atualizar decisão')},[('a','b','->'),('b','c','->'),('c','d','->')],(5,2.4))
diagram('ia_fluxo',{'a':(.1,.78,.8,.16,'Medida e referência do modelo'),'b':(.02,.46,.46,.20,'Isolation Forest\nresíduos e escore'),'c':(.52,.46,.46,.20,'Critérios convencionais\nvalidade, pico, deriva, repetição'),'d':(.02,.10,.46,.20,'Alerta e registro\nsem comando direto'),'e':(.52,.10,.46,.20,'Bloqueio individual\nrecuperação por referência')},[('a','b','->'),('a','c','->'),('b','d','->'),('c','e','->')],(5,2.5))
fig,ax=plt.subplots(figsize=(5,2.6)); vals=[58.3333,38.3334,29.3333]; bars=ax.bar(['Original\n(final)','Preditivo\n(inicial)','MPC\n(final)'],vals,color=['#7891a5','#b5a17d','#387e78']);ax.bar_label(bars,labels=['58,33','38,33','29,33'],padding=3);ax.set(ylabel='Água aplicada (L)',ylim=(0,68));ax.spines[['top','right']].set_visible(False);fig.tight_layout();fig.savefig(p/'comparacao.pdf');plt.close(fig)
