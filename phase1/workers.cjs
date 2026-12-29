const {fork}=require('node:child_process'),fs=require('node:fs'),assert=require('node:assert/strict')
const wasm=()=>new WebAssembly.Instance(new WebAssembly.Module(fs.readFileSync(__dirname+'/filter.wasm')),{}).exports.matches
function list(match,n){
 const out=[]
 for(let i=0;i<n;i++) if(match(i%7,3)) out.push({id:i,title:'Bookmark '+i})
 return out
}
if(process.send){
 const match=process.argv[2]==='wasm'?wasm():(a,b)=>a===b
 process.on('message',n=>{
  if(n==='spin'){process.send('started');while(true){}}
  if(n==='exit') process.exit(2)
  if(n==='request')return process.send({request:'mock'})
  process.send({rows:list(match,n),rss:process.memoryUsage().rss})
 })
}else main().catch(e=>{console.error(e);process.exit(1)})
async function main(){
 const {once}=require('events')
 console.log('session,engine,mode,size,ms,worker_rss_bytes')
 const recipe=(a,b)=>a===b
 for(let s=1;s<=3;s++)for(let i=0;i<12;i++)for(const engine of (i+s)%2?['js','recipe','wasm']:['wasm','recipe','js']){
 let p
 try{
 for(const [mode,n] of [['cold',100],['warm',100],['large',100000]]){
 const start=performance.now()
 if(engine!=='recipe'&&!p)p=fork(__filename,[engine])
 const {rows:result,rss}=p?await exchange(p,n):{rows:list(recipe,n)}
 const view=result.slice(0,7).map(x=>x.title)
 const ms=performance.now()-start
 assert.deepEqual(result,list(recipe,n))
 assert.equal(view[0],'Bookmark 3')
 console.log([s,engine,mode,n,ms,rss].join(','))
 }
 }finally{if(p){p.kill();await once(p,'exit')}}
 }
 for(const engine of ['js','wasm']){
 for(const op of ['spin','exit','request']){
 const p=fork(__filename,[engine])
 const end=once(p,'exit')
 try{
 if(op==='exit'){p.send(op);assert.equal((await end)[0],2);continue}
 const reply=await exchange(p,op)
 if(op==='spin'){assert.equal(reply,'started');await new Promise(r=>setTimeout(r,25))}
 else{
 let grant=false,epoch=0,effects=0
 async function broker(msg,signal){
 if(msg?.request!=='mock'||Object.keys(msg).length!==1||!grant)return
 const version=epoch
 await new Promise(r=>setTimeout(r,10))
 if(!signal.aborted&&grant&&epoch===version)effects++
 }
 const c=new AbortController()
 await broker(reply,c.signal)
 grant=true
 await broker({},c.signal)
 const pending=broker(reply,c.signal);grant=false;epoch++;grant=true;await pending
 const cancel=broker(reply,c.signal);c.abort();await cancel
 assert.equal(effects,0)
 await broker(reply,new AbortController().signal);assert.equal(effects,1)
 }
 }finally{if(p.exitCode===null){p.kill('SIGKILL');await end}}
 }
 console.error(engine,'mock, denial, malformed, cancel, revoke, spin termination, exit passed')
 }
 async function exchange(p,n){
 const message=once(p,'message');p.send(n)
 const timer=setTimeout(()=>p.kill('SIGKILL'),3000)
 try{return (await Promise.race([message,once(p,'exit').then(()=>{throw Error('worker exited')})]))[0]}finally{clearTimeout(timer)}
 }
}
