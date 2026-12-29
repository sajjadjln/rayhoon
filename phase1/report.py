"""Shared descriptive statistics. Missing data never counts as a pass."""
from pathlib import Path
import math,csv,sys,statistics
root=Path(sys.argv[1] if len(sys.argv)>1 else 'followup')
def rows(name):
 with (root/(name+'.csv')).open(encoding='utf-8-sig',newline='') as stream:
  return list(csv.DictReader(stream))
def pct(a,q):
 return sorted(a)[math.ceil(len(a)*q)-1]
def show(label,a):
 if not a: print(label,'NO VALID SAMPLES');return
 print(label,len(a),*(f'{pct(a,q):.4f}' if q!=.99 or len(a)>=100 else '-' for q in [.5,.95,.99,1]))
def accuracy(label,a):
 ranks=[int(x['rank']) for x in a]
 keys=[int(x['keys']) for x in a if int(x.get('keys',0))]
 print(label,'n',len(a),'top1',ranks.count(1),'top3',sum(0<v<=3 for v in ranks),'MRR',round(statistics.mean(1/v if v else 0 for v in ranks),4),'first top1 chars',round(statistics.mean(keys),2) if keys else '-')
def groups(a,key):
 for label in sorted({x[key] for x in a}):
  yield label,[x for x in a if x[key]==label]
def require_count(a,n):
 if len(a)!=n: raise ValueError(f'Incomplete sample {len(a)} of {n}')
print('Times in ms. Columns after label: count p50 p95 p99 max')
for name in ['clean','stress','validate']:
 data=rows(name)
 require_count(data,1000 if name=='validate' else 21744)
 for method,group in groups(data,'method'):
  for size,subset in groups(group,'n'):
   show(f'{name} method {method} n={size}',[float(x['us'])/1000 for x in subset])
   if size=='10000':
    unique={x['q']:x for x in subset if name=='validate' or x['q'] not in ['21','22']}
    accuracy('unique tasks',list(unique.values()))
    if name=='validate':accuracy('extra x',[x for x in subset if int(x['q'])%5==4])
data=rows('holdout')
require_count(data,1000)
for method,g in groups(data,'method'):
 accuracy('additional fixture '+method,g)
 for key in ['language','kind']:
  for label,a in groups(g,key):accuracy(label,a)
print('Replay',rows('replay'))
for f in root.glob('*.csv'):
 name=f.stem
 if name in ['frames','frames-final','cycles-final','long','settle','probe','wake','restore','targeted','launch','stable','startup']:
  a=rows(name)
  field='ms' if name=='launch' else 'present_ms'
  times=[float(r[field]) for r in a if float(r[field])>0]
  show(name,times)
  print('timeouts',len(a)-len(times),'unfocused',sum(r.get('focused',r.get('focus'))!='true' for r in a),'incorrect',sum(r['correct']!='true' for r in a))
  if 'frames' in name:print('over 33ms',sum(t>33 for t in times))
 elif name in ['native','gpui','workers']:
  for mode,a in groups(rows(name),'mode'):
   for engine,b in groups(a,'engine') if name=='workers' else [('',a)]:
    show(name+' '+mode+' '+engine,[float(x['ms']) for x in b])
    if name!='workers':print('missed focus',sum(r['focus']!='true' for r in b))
 elif name=='input':
  a=rows(name);require_count(a,10000)
  print('Win32 WM_CHAR failures',sum(x['correct']!='1' for x in a),'unfocused',sum(x['focus']!='1' for x in a))
 elif name in ['idle-win','cycles-win']:
  g=rows(name)
  for r in g:print(name,r['phase'],'private resident MiB',round(int(r['privateResidentBytes'])/2**20,3))
  if name=='idle-win':
   a,b=g[1:3]
   print('Mean core %',100000*(float(b['cpuSeconds'])-float(a['cpuSeconds']))/(int(b['tickMs'])-int(a['tickMs'])))
for path in [root/'idle.csv',*root.glob('*-final.mem')]:
 if not path.exists():continue
 with path.open() as stream:
  samples={int(r[0]):list(map(float,r[1:])) for r in csv.reader(stream) if len(r)==7 and r[0].isdigit()}
 for k,v in samples.items():print(path.name,k,'footprint MiB',round(v[4]/2**20,3))
 if 660 in samples:
  a,b=samples[60],samples[660];dt=b[0]-a[0]
  print('elapsed, core %, interrupt wake/s, package wake/s',dt,100*(b[1]-a[1])/dt,(b[2]-a[2])/dt,(b[3]-a[3])/dt)
