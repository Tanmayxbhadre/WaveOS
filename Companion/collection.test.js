const fs = require('node:fs')
const vm = require('node:vm')
const assert = require('node:assert/strict')
const read = file => fs.readFileSync(__dirname+'/'+file,'utf8')
const scripts = html => [...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1])
const gallery = scripts(read('Collection.html'))
const simulator = scripts(read('../Core/WaveOS.html'))
new Function(gallery.join('\n'))
new Function(simulator.join('\n'))
assert(simulator.join('').includes(gallery[0].trim()))
const {paint,faceNames}=vm.runInNewContext(gallery[0]+';({paint,faceNames})')
assert.equal(new Set(faceNames).size,6)
function trace(id,h,m,half){
  let depth=0
  const ops=[], labels=[]
  const context=new Proxy({}, {get(_,key){return (...args)=>{
    if(key==='save') depth++
    if(key==='restore') assert(--depth>=0)
    if(key==='fillText') labels.push(args[0])
    for(const arg of args) if(typeof arg==='number') assert(Number.isFinite(arg))
    ops.push([key,...args])
    return {addColorStop(){}}
  }}})
  paint(context,id,new Date(2026,11,17,h,m,30),half)
  assert.equal(depth,0)
  assert(labels.length)
  if(half && id!==1) assert(labels.some(label=>String(label).includes(h<12?'AM':'PM')))
  return JSON.stringify(ops)
}
for(const half of [true,false]){
  const results=faceNames.map((_,id)=>[[0,0],[11,59],[12,0],[23,59]].map(([h,m])=>trace(id,h,m,half)))
  assert.equal(new Set(results.map(r=>r[0])).size,6)
  for(const r of results) assert.notEqual(r[0],r[1])
}
console.log('48 drawing traces passed')
