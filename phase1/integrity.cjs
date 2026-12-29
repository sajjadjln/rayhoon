// Fixed local test anchor. No package trust or publisher identity implied.
const {createHash}=require('node:crypto'), assert=require('node:assert/strict')
const bytes=require('fs').readFileSync(__dirname+'/filter.wasm')
const digest=b=>createHash('sha256').update(b).digest('hex')
const pinned=digest(bytes)
function activate(b){
 if(digest(b)!==pinned)throw Error('integrity')
 const m=new WebAssembly.Module(b)
 assert.deepEqual(WebAssembly.Module.imports(m),[])
 return new WebAssembly.Instance(m).exports.matches
}
const broken=Buffer.from(bytes)
broken[broken.length-1]^=1
assert.throws(()=>activate(broken),/integrity/)
assert.equal(activate(bytes)(3,3),1)
console.log('Mutation rejected, local recovery succeeded, no Wasm imports',pinned)
