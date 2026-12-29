"""Validate the automated subset. Return nonzero on missing evidence or a missed target."""
import csv,math,sys
from pathlib import Path
out=Path(sys.argv[1])
def read(name,n):
 with (out/(name+'.csv')).open(encoding='utf-8-sig',newline='') as f: rows=list(csv.DictReader(f))
 if len(rows)!=n:raise ValueError((name,len(rows),n))
 return rows
issues=[]
for name in ['native','gpui']:
 rows=read(name,120)
 if any(r['focus']!='true' for r in rows): issues.append(name+' focus')
 if sum(r['mode']=='retain' for r in rows)!=60:issues.append(name+' modes')
if any(r['correct']!='1' or r['focus']!='1' for r in read('input',10000)):issues.append('WM_CHAR')
for name in ['clean','stress']:
 rows=read(name,21744)
 for n,count,limit in [('10000',10008,2000),('100000',432,10000)]:
  a=sorted(float(r['us']) for r in rows if r['n']==n and r['method']=='2')
  if len(a)!=count or a[math.ceil(.95*count)-1]>limit or (n=='10000' and a[math.ceil(.99*count)-1]>5000):issues.append(name+' '+n)
v=read('validate',1000)
if sum(r['method']=='2' and r['rank']=='1' and int(r['q'])%5==0 for r in v)!=100:issues.append('aliases')
if sum(r['method']=='2' and 0<int(r['rank'])<=3 for r in read('holdout',1000))<475:issues.append('generated relevance')
if read('replay',1)[0]!={'sequences':'10000','dispatches':'6000','cancellations':'4000'}:issues.append('replay')
w=read('workers',324)
for e in ('js','wasm'):
 for m,limit in [('cold',150),('warm',50)]:
  a=sorted(float(r['ms']) for r in w if r['engine']==e and r['mode']==m)
  if len(a)!=36 or a[34]>limit:issues.append(e+' '+m)
if '--long' in sys.argv:
 a,b=read('idle-win',4)[1:3]
 if int(b['tickMs'])-int(a['tickMs'])<600000: issues.append('short idle')
 if int(b['privateResidentBytes'])>45*2**20:issues.append('idle footprint')
 if 100000*(float(b['cpuSeconds'])-float(a['cpuSeconds']))/(int(b['tickMs'])-int(a['tickMs']))>.1:issues.append('idle CPU')
 a,b=read('cycles-win',3)[1:]
 if int(b['privateResidentBytes'])-int(a['privateResidentBytes'])>5*2**20:issues.append('growth')
if issues:raise SystemExit('Investigate '+', '.join(issues))
print('Automated subset passed. Presentation, real input and assistive technology still require separate evidence.')
