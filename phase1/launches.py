"""Spawn-to-first tagged result frame via the same Core Animation clock as Metal."""
import csv, ctypes,os,subprocess,sys,time
clock=ctypes.CDLL('/System/Library/Frameworks/QuartzCore.framework/QuartzCore').CACurrentMediaTime
clock.restype=ctypes.c_double
writer=csv.writer(sys.stdout)
writer.writerow(['id','ms','focus','correct','returncode'])
for i in range(int(sys.argv[1]) if len(sys.argv)>1 else 100):
 env=os.environ.copy()
 env["RAY_START"]=str(clock())
 try:
  r=subprocess.run([".tools/trace.bin","startup"],capture_output=True,env=env,text=True,timeout=5)
  row=next(csv.DictReader(r.stdout.splitlines()))
  writer.writerow([i,float(row['elapsed_ms']) if float(row['present_ms'])>0 else -1,row['focused'],row['correct'],r.returncode])
 except (StopIteration,KeyError,ValueError,subprocess.TimeoutExpired):
  writer.writerow([i,-1,'false','false',1])
 sys.stdout.flush()
 time.sleep(.15)
