import sys
base=sys.argv[1] if len(sys.argv)>1 else "results"
import csv,math,random,collections,pathlib
rng=random.Random(47)
def quant(a,q):return a[math.ceil(q*len(a))-1]
for path in sorted(pathlib.Path(base).glob("*.csv")):
 groups=collections.defaultdict(list)
 for r in csv.DictReader(path.open()):
  if "us" in r:
   key=(r["n"],r["method"])
   r["ms"]=float(r["us"])/1000
  else:key=(r.get("engine",""),r["mode"])
  groups[key].append(r)
 print(path)
 for key,rows in groups.items():
  a=sorted(float(x["ms"]) for x in rows)
  b=sorted(quant(sorted(rng.choices(a,k=len(a))),.95) for _ in range(300))
  print(*key,len(a),*(round(quant(a,q),4) if q!=.99 or len(a)>=100 else '-' for q in [.5,.95,.99,1]),'CI',round(quant(b,.025),4),round(quant(b,.975),4),end=' ')
  if 'rank' in rows[0]:
   ranks={r['q']:int(r['rank']) for r in rows if int(r['q']) not in [21,22]}
   print('hits',sum(v==1 for v in ranks.values()),sum(0<v<=3 for v in ranks.values()),'mrr',round(sum(1/v for v in ranks.values() if v)/len(ranks),3),'alloc',max(int(x['allocs']) for x in rows),'heap',rows[0]['heap'])
  elif 'focus' in rows[0]:print('focus',sum(r['focus']=='true' for r in rows))
  else:print('rss MiB median',quant(sorted(int(r['worker_rss_bytes'] or 0) for r in rows),.5)/1048576)
print("Validation: method, type, count, top1, top3, MRR")
for m in "01":
 data=list(csv.DictReader(open(pathlib.Path(base)/"validation.log")))
 for k,label in enumerate(["alias","title","first+id","word+id","extra-x","all"]):
  ranks=[int(r['rank']) for r in data if r['method']==m and (k==5 or int(r['q'])%5==k)]
  print(m,label,len(ranks),ranks.count(1),sum(0<v<=3 for v in ranks),round(sum(1/v for v in ranks if v)/len(ranks),4))
