"""Avaliação sintética independente da floresta exportada, com lógica temporal."""
import json, math
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parents[1]
m=json.loads((root/'gemeo_godot/ia_floresta.json').read_text())
def c(n):
    return 0 if n<=1 else 1 if n==2 else 2*(math.log(n-1)+.5772156649)-2*(n-1)/n
def score(f):
    total=0
    for t in m['trees']:
        i=d=0
        while t['left'][i]!=-1:
            i=t['left'][i] if f[t['feature'][i]]<=t['threshold'][i] else t['right'][i]; d+=1
        total+=d+c(t['n'][i])
    return 2**(-total/len(m['trees'])/c(m['max_samples']))
def run(r, gate):
    active=False; sus=good=0; out=[]
    for i in range(5,len(r)):
        f=[r[i],np.mean(r[i-5:i+1]),r[i]-r[i-1]]
        a=score(f)>m['threshold'] and (not gate or abs(f[0])>=.020 or abs(f[1])>=.015 or abs(f[2])>=.025)
        sus=sus+1 if a else 0; good=good+1 if not a else 0
        if a and (sus>=2 or abs(r[i])>=.07): active=True
        elif good>=3: active=False
        out.append(active)
    return np.array(out)
rng=np.random.default_rng(20261214); report={}
for version,gate in [('V2.1',False),('V2.2',True)]:
    # Same random sequences for both versions.
    rng=np.random.default_rng(20261214); counts=np.zeros(4,dtype=int); episodes={k:0 for k in ['normal','pico','deriva']}
    for kind in episodes:
        for _ in range(60):
            r=rng.normal(0,.006,90)+rng.normal(0,.004); y=np.zeros(90,dtype=bool)
            if kind=='pico': r[30]+=rng.choice([-1,1])*rng.uniform(.08,.16); y[30]=True
            if kind=='deriva': r[30:60]+=rng.choice([-1,1])*np.linspace(.025,.065,30); y[30:60]=True
            p=run(r,gate); y=y[5:]; counts += [sum(p&y),sum(p&~y),sum(~p&y),sum(~p&~y)]
            episodes[kind]+=int(any(p[y]) if kind!='normal' else any(p))
    tp,fp,fn,tn=map(int,counts); report[version]=dict(TP=tp,FP=fp,FN=fn,TN=tn,precision=tp/(tp+fp),recall=tp/(tp+fn),F1=2*tp/(2*tp+fp+fn),false_positive_rate=fp/(fp+tn),episodes_alerted=episodes,episodes_per_type=60)
(root/'ia/avaliacao_v22.json').write_text(json.dumps(report,indent=2)); print(json.dumps(report,indent=2))
