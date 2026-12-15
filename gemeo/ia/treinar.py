"""Treino offline reproduzível. Dados sintéticos de resíduos, não medições reais."""
import json, math
from pathlib import Path
import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.metrics import classification_report
ROOT=Path(__file__).resolve().parents[1]
def dados(seed, n, tipo='normal'):
    rng=np.random.default_rng(seed)
    # Ruído nominal ADC 12/3778; incerteza adicional do modelo assumida.
    r=rng.normal(0,0.006,(n,6))+rng.normal(0,0.004,(n,1))
    if tipo=='pico': r[:,-1]+=rng.choice([-1,1],n)*rng.uniform(.08,.16,n)
    if tipo=='deriva': r+=rng.choice([-1,1],(n,1))*rng.uniform(.025,.065,(n,1))*np.linspace(.5,1,6)
    return np.column_stack([r[:,-1],r.mean(axis=1),r[:,-1]-r[:,-2]])
x=dados(42,12000)
f=IsolationForest(n_estimators=64,max_samples=256,contamination=.015,random_state=42,n_jobs=1).fit(x)
# Exportação das árvores para inferência nativa Godot, sem Python em execução.
trees=[]
for est in f.estimators_:
    t=est.tree_
    trees.append(dict(left=t.children_left.tolist(),right=t.children_right.tolist(),feature=t.feature.tolist(),threshold=t.threshold.tolist(),n=t.n_node_samples.tolist()))
model=dict(trees=trees,max_samples=int(f.max_samples_),threshold=float(-f.offset_))
(ROOT/'gemeo_godot'/'ia_floresta.json').write_text(json.dumps(model,separators=(',',':')),encoding='utf8')
report={}
for i,tipo in enumerate(['normal','pico','deriva']):
    z=dados(100+i,3000,tipo); rate=float(np.mean(f.predict(z)==-1)); report[tipo]={'amostras':len(z),'taxa_alerta':rate}
(ROOT/'ia'/'avaliacao_sintetica.json').write_text(json.dumps(report,indent=2),encoding='utf8')
print(report)
