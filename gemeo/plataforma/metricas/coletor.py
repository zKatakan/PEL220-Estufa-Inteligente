import time,json,urllib.request,pymysql
while True:
 try:
  with urllib.request.urlopen('http://estufa-simulada:8080/api/estado',timeout=5) as r: d=json.load(r)
  with pymysql.connect(host='mysql-db',user='root',password='123',autocommit=True) as db:
   with db.cursor() as c:
    c.execute('CREATE DATABASE IF NOT EXISTS irrigacao')
    c.execute('CREATE TABLE IF NOT EXISTS irrigacao.medidas (ts DOUBLE, canteiro CHAR(1), litros DOUBLE, solo DOUBLE, estresse DOUBLE, temperatura DOUBLE, umidade DOUBLE, radiacao DOUBLE, valvula DOUBLE)')
    f=d['fisica']
    c.executemany('INSERT INTO irrigacao.medidas VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)',[(d['agora'],b['nome'],b['litros'],b['umidade_solo'],b['estresse'],f['temperatura'],f['umidade'],f['radiacao_interna'],f['efeito']['valvulas'][i]) for i,b in enumerate(f['canteiros'])])
 except Exception as e: print(e,flush=True)
 time.sleep(5)
