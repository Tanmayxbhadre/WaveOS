const fs=require('fs'),assert=require('assert')
const os=new WebAssembly.Instance(new WebAssembly.Module(fs.readFileSync('build/core.wasm'))).exports
let s=new Uint32Array(os.memory.buffer,os.state(),18),n=0
function eq(a,b){assert.strictEqual(a,b);n++}
let t=0,ev=(k=0,x=0,y=0,dt=0)=>os.event(t+=dt,k,x,y)
os.boot(t,44);eq(ev(),0);eq(ev(0,0,0,900),1);ev(3);eq(s[1],1)
eq(ev(1),2);eq(ev(1,90,80),3);ev(1,190,311);eq(s[10],1)
eq(ev(0,0,0,60000),9);eq(ev(1),3);eq(s[9],60000)
ev(4);eq(ev(1,88,160),4);ev(1,200,313);ev(1,50,305,1234);eq(s[13],1234)
ev(1,205,311,10);ev(0,0,0,100);eq(s[11],1244);ev(1,40,299);eq(s[11],0)
ev(2);ev(6);eq(ev(1,200,118),7);eq(ev(1),1);ev(7);eq(s[1],1)
ev(0,0,0,61000);eq(s[0],8);eq(ev(1),1);ev(2);ev(1,40,232);eq(s[0],5)
ev(1,100,145);eq(s[4],1);ev(1,100,280);eq(s[3],0)
ev(2);ev(2);ev(1,88,80);ev(1,200,305);eq(ev(0,0,0,16000),8);eq(ev(0,0,0,44000),9)
os.boot(4294967100,44);eq(os.event(800,0,0,0),1)
os.boot(0,47); os.event(950,0,0,0)
eq(s[1],3);eq(os.settings(),47)
eq(os.scanline(282),0)
const frame=()=>{let a=[];for(let y=0;y<282;y++)a.push(...new Uint16Array(os.memory.buffer,os.scanline(y),240));return a}
os.clock_set(0,1,1,0)
const f=frame()
eq(f.length,67680);eq(new Set(f).size,4)
os.clock_set(1,1,1,0);eq(frame().filter((v,i)=>v!==f[i]).length>0,true)
eq(os.touch(1000,240,10),1);eq(os.touch(1010,100,120),2)
eq(os.touch(1100,100,180),5)
os.touch(1200,78,70);eq(s[1],4)
os.event(1300,7,0,0);eq(s[1],4)
os.boot(0,44);os.event(1000,0,0,0)
for(let i=1;i<=10;i++){
 os.event(1000*i,3,0,0);eq(s[1],i%10)
 os.boot(1000*i,os.settings());eq(s[1],i%10);eq(s[2],3);eq(s[3],2);eq(s[4],0)
}
console.log(n+' checks passed')
