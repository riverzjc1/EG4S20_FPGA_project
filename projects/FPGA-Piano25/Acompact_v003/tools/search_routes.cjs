const fs=require('fs'),cp=require('child_process');
const root='projects/FPGA-Piano25/Acompact_v003/';
const input=root+'pcb/route_input.json',output=root+'pcb/route_plan.json';
const nets=[...new Set(JSON.parse(fs.readFileSync(input)).pads.map(p=>p.net).filter(Boolean))];
let order=['KEY4','LOAD_N',...nets.filter(n=>!['KEY4','LOAD_N'].includes(n))],best=999;
const seen=new Set();
for(let i=0;i<40;i++){
 const r=cp.spawnSync(process.execPath,[root+'tools/plan_routes.mjs',input,output],{env:{...process.env,PIANO_ROUTE_ORDER:JSON.stringify(order)},encoding:'utf8'});
 if(r.status!==0)throw Error(r.stderr);
 const p=JSON.parse(fs.readFileSync(output)),score=p.failures.reduce((s,f)=>s+f.groups.length-1,0),bad=p.failures.map(f=>f.net);
 console.log(JSON.stringify({iteration:i,score,bad,order}));
 if(score<best){best=score;fs.copyFileSync(output,root+'pcb/route_best.json');}
 if(!score){console.log('PASS_OFFLINE_CONNECTIVITY_PLAN');break;}
 order=[...bad,...order.filter(n=>!bad.includes(n))];
 if(seen.has(order.join(','))||i%6===5){let rest=nets.filter(n=>!bad.includes(n));for(let k=rest.length-1;k>0;k--){let j=Math.floor(Math.random()*(k+1));[rest[k],rest[j]]=[rest[j],rest[k]];}order=[...bad,...rest];}
 seen.add(order.join(','));
}
fs.copyFileSync(root+'pcb/route_best.json',output);
