// Deliberately structured passive matrix routing; offline checks are not native DRC.
import fs from 'node:fs';
import {createRequire} from 'node:module';
const input=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const out=process.argv[3],pads=structuredClone(input.pads),paths=[],vias=[];
const left='2c495a173cf6df54',right='e5e102f785584b6c';
const get=(prefix,num)=>pads.find(p=>p.id.startsWith(prefix)&&p.number===String(num));
const add=(net,layer,points,width=.2)=>paths.push({net,layer,width,points:points.map(([x,y])=>({x,y}))});
const via=(net,x,y)=>{if(!vias.some(v=>v.net===net&&Math.hypot(v.x-x,v.y-y)<.001))vias.push({net,x,y,outer:.6096,hole:.3048});};
const bus={};
// One short top-layer escape at the outer left pin or inner right pin.
// All long bus trunks use the bottom layer, with 1.27 mm lane pitch.
for(let n=1;n<=18;n++){
  const a=get(left,n),b=get(right,n),net=a.net,y=a.y;
  if(n%2){const lane=y-1.27;add(net,1,[[a.x,y],[a.x+1.27,lane],[6.6,lane]]);via(net,6.6,lane);add(net,2,[[6.6,lane],[b.x-1.27,lane],[b.x,y]]);bus[net]={y:lane};}
  else {add(net,2,[[a.x,y],[44.25,y]]);via(net,44.25,y);add(net,1,[[44.25,y],[44.25,y+.8],[44.72,y+1.27],[47,y+1.27],[b.x,y]]);bus[net]={y};}
}
// Align each resistor's column pad with its diode's column pad; rotate 180 deg.
const resistorTransforms=[];
for(let i=0;i<5;i++){
 const da=pads.find(p=>p.net===`A${i}`&&p.id.endsWith('e13'));
 const db=pads.find(p=>p.net===`B${i}`&&p.id.endsWith('e13'));
 for(const [letter,dy] of [['A',25],['B',29]]){
  const r=pads.find(p=>p.net===letter+i&&p.id.endsWith('e10'));
  const power=pads.find(p=>p.id===r.id.slice(0,-3)+'e11');
  r.x=da.x;power.x=da.x+2;r.rotation=power.rotation=Math.PI;
  resistorTransforms.push({id:r.id.slice(0,-3),x:da.x+1,y:dy,rotation:180});
 }
 const ka=pads.find(p=>p.net===`K${i}_A`&&p.id.endsWith('e14'));
 const kb=pads.find(p=>p.net===`K${i}_B`&&p.id.endsWith('e14'));
 const ja=pads.find(p=>p.net===`K${i}_A`&&p.layer===12);
 const jb=pads.find(p=>p.net===`K${i}_B`&&p.layer===12);
 // Ordered connector fanout: diagonal then vertical, no unnecessary layer swap.
 add(ka.net,1,[[ja.x,ja.y],[ka.x,ja.y+Math.abs(ka.x-ja.x)],[ka.x,ka.y]]);
 const bx=kb.x+.9;
 add(kb.net,1,[[jb.x,jb.y],[bx,jb.y+Math.abs(bx-jb.x)],[bx,kb.y-.9],[kb.x,kb.y]]);
 const ax=da.x-1.2,by=db.x+1;
 add(da.net,1,[[da.x,17],[da.x-.8,17.8],[da.x-.8,22],[ax,22.4],[ax,25],[da.x,25]]);
 // The same outside lane extends to its own bus tap, only if needed.
 add(da.net,1,[[ax,22.4],[ax,bus[da.net].y]]);via(da.net,ax,bus[da.net].y);
 add(db.net,1,[[by,bus[db.net].y],[by,28],[db.x,29]]);
 add(db.net,1,[[db.x,21],[by,21]]);via(db.net,by,bus[db.net].y);
 add('3V3',1,[[da.x+2,25],[da.x+2,32.5]]);
 add('3V3',1,[[da.x+2,29],[da.x+2,32.5]]);
}
const powerPads=pads.filter(p=>p.net==='3V3'&&p.layer===1);
add('3V3',1,[[Math.min(...powerPads.map(p=>p.x)),32.5],[42.5,32.5],[42.5,bus['3V3'].y]]);via('3V3',42.5,bus['3V3'].y);
// Five individually named address lanes enter the rear central tongue in order.
for(let i=0;i<5;i++){
 const sj=pads.find(p=>p.net==='R'+i&&p.layer===1),x=14-i,cy=34.6+.45*i,cx=28.1-.65*i;
 add(sj.net,1,[[x,bus[sj.net].y],[x,cy],[cx,cy],[cx,sj.y],[sj.x,sj.y]]);via(sj.net,x,bus[sj.net].y);
}
// COM spine below the key headers, then an isolated left-edge rise.
const com=pads.filter(p=>p.net==='ROW_LOCAL'&&p.layer===12).sort((a,b)=>a.x-b.x);
add('ROW_LOCAL',2,[[8.5,2.8],[com.at(-1).x,2.8]],.25);
for(const p of com)add(p.net,2,[[p.x,p.y],[p.x,2.8]],.25);
add('ROW_LOCAL',2,[[8.5,2.8],[8.5,7]],.25);via('ROW_LOCAL',8.5,7);
add('ROW_LOCAL',1,[[8.5,7],[8.5,37.15]],.25);via('ROW_LOCAL',8.5,37.15);
add('ROW_LOCAL',2,[[8.5,37.15],[33,37.15]],.25);via('ROW_LOCAL',33,37.15);
add('ROW_LOCAL',1,[[33,37.15],[33,48]],.25);
for(const p of pads.filter(p=>p.net==='ROW_LOCAL'&&p.layer===1))add(p.net,1,[[p.x,p.y],[33,p.y]],.25);
// Join the two GND groups around the outside of the right connector.
const g1=get(right,1),g18=get(right,18);
add('GND',2,[[g18.x,g18.y],[51.1,g18.y],[51.1,38],[g1.x,38],[g1.x,g1.y]],.25);

// Continuous-geometry distance checks against foreign pads, traces, and vias.
const clamp=(t,a,b)=>Math.min(b,Math.max(a,t));
function pointSeg(p,a,b){const dx=b.x-a.x,dy=b.y-a.y,t=clamp(((p.x-a.x)*dx+(p.y-a.y)*dy)/(dx*dx+dy*dy||1),0,1);return Math.hypot(p.x-a.x-t*dx,p.y-a.y-t*dy);}
const cross=(a,b,c)=>(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
function segDist(a,b,c,d){if(cross(a,b,c)*cross(a,b,d)<=0&&cross(c,d,a)*cross(c,d,b)<=0&&Math.max(Math.min(a.x,b.x),Math.min(c.x,d.x))<=Math.min(Math.max(a.x,b.x),Math.max(c.x,d.x))+1e-9&&Math.max(Math.min(a.y,b.y),Math.min(c.y,d.y))<=Math.min(Math.max(a.y,b.y),Math.max(c.y,d.y))+1e-9)return 0;return Math.min(pointSeg(a,c,d),pointSeg(b,c,d),pointSeg(c,a,b),pointSeg(d,a,b));}
function padDistance(a,b,p){const co=Math.cos(p.rotation),si=Math.sin(p.rotation),tr=v=>({x:(v.x-p.x)*co+(v.y-p.y)*si,y:-(v.x-p.x)*si+(v.y-p.y)*co}),u=tr(a),v=tr(b),rx=p.pad[1]*.0254/2,ry=p.pad[2]*.0254/2;
 if(p.pad[0]==='ELLIPSE'&&Math.abs(rx-ry)<.001)return pointSeg({x:0,y:0},u,v)-rx;
 const corners=[{x:-rx,y:-ry},{x:rx,y:-ry},{x:rx,y:ry},{x:-rx,y:ry}];
 if([u,v].some(q=>Math.abs(q.x)<=rx&&Math.abs(q.y)<=ry))return 0;
 return Math.min(...corners.map((q,i)=>segDist(u,v,q,corners[(i+1)%4])));
}
const segments=paths.flatMap((p,j)=>p.points.slice(1).map((b,i)=>({net:p.net,layer:p.layer,width:p.width,a:p.points[i],b,path:j})));
const violations=[],clear=.16;
const holes=[[4,4],[56,4],[4,46],[56,46]];
for(const s of segments)for(const [x,y]of holes){const gap=pointSeg({x,y},s.a,s.b)-4.02-s.width/2;if(gap<0)violations.push({type:'hole-keepout',net:s.net,gap,path:s.path});}
for(const v of vias)for(const [x,y]of holes){const gap=Math.hypot(v.x-x,v.y-y)-4.02-v.outer/2;if(gap<0)violations.push({type:'via-hole-keepout',net:v.net,gap});}
for(const s of segments){for(const p of pads){if(p.net===s.net||(p.layer!==12&&p.layer!==s.layer))continue;const gap=padDistance(s.a,s.b,p)-s.width/2;if(gap<clear-.001)violations.push({type:'trace-pad',net:s.net,other:p.net||p.id,gap,path:s.path});}
 for(const v of vias){if(v.net===s.net)continue;const gap=pointSeg(v,s.a,s.b)-v.outer/2-s.width/2;if(gap<clear-.001)violations.push({type:'trace-via',net:s.net,other:v.net,gap,path:s.path});}}
for(let i=0;i<segments.length;i++)for(let j=i+1;j<segments.length;j++){const s=segments[i],t=segments[j];if(s.layer!==t.layer||s.net===t.net)continue;const gap=segDist(s.a,s.b,t.a,t.b)-(s.width+t.width)/2;if(gap<clear-.001)violations.push({type:'trace-trace',net:s.net,other:t.net,gap,path:s.path,otherPath:t.path});}
for(const v of vias)for(const p of pads){if(p.net===v.net)continue;const gap=padDistance(v,v,p)-v.outer/2;if(gap<clear-.001)violations.push({type:'via-pad',net:v.net,other:p.net||p.id,gap,x:v.x,y:v.y});}
for(let i=0;i<vias.length;i++)for(let j=i+1;j<vias.length;j++){const a=vias[i],b=vias[j];if(a.net===b.net)continue;const gap=Math.hypot(a.x-b.x,a.y-b.y)-(a.outer+b.outer)/2;if(gap<clear-.001)violations.push({type:'via-via',net:a.net,other:b.net,gap});}
const plan={status:'OFFLINE_STRUCTURED_CANDIDATE_NOT_NATIVE_DRC',pads,resistorTransforms,paths,vias,metrics:{paths:paths.length,segments:segments.length,vias:vias.length,lengthMm:segments.reduce((a,s)=>a+Math.hypot(s.b.x-s.a.x,s.b.y-s.a.y),0)},violations};
fs.writeFileSync(out,JSON.stringify(plan,null,2)+'\n');
console.log(JSON.stringify({metrics:plan.metrics,violations},null,2));
// Design-native SVG preview, kept separate from native manufacturing Gerbers.
const scale=20,outline='M0 0H60V50H44.4V37.6H37.6V50H22.4V37.6H15.6V50H0Z';
for(const layer of [0,1,2]){
 let svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="1100" viewBox="-2 -3 64 55"><rect x="-2" y="-3" width="64" height="55" fill="#111827"/><g transform="translate(0,50) scale(1,-1)"><path d="${outline}" stroke="#ddd" stroke-width=".12" fill="#172f29"/>`;
 for(const [x,y]of[[4,4],[56,4],[4,46],[56,46]])svg+=`<circle cx="${x}" cy="${y}" r="4.02" fill="none" stroke="#6b7280" stroke-width=".08"/><circle cx="${x}" cy="${y}" r="1.6" fill="#111827"/>`;
 for(const s of segments.filter(s=>!layer||s.layer===layer))svg+=`<path d="M${s.a.x} ${s.a.y}L${s.b.x} ${s.b.y}" stroke="${s.layer===1?'#ef4444':'#38bdf8'}" stroke-width="${s.width}" fill="none"/>`;
 for(const p of pads.filter(p=>p.net&&(p.layer===12||!layer||p.layer===layer))){const w=p.pad[1]*.0254,h=p.pad[2]*.0254;svg+=p.pad[0]==='ELLIPSE'?`<ellipse cx="${p.x}" cy="${p.y}" rx="${w/2}" ry="${h/2}" fill="#d4a253"/>`:`<rect x="${p.x-w/2}" y="${p.y-h/2}" width="${w}" height="${h}" fill="#d4a253" transform="rotate(${p.rotation*180/Math.PI} ${p.x} ${p.y})"/>`;if(p.layer===12)svg+=`<circle cx="${p.x}" cy="${p.y}" r=".5" fill="#111827"/>`;}
 for(const v of vias)svg+=`<circle cx="${v.x}" cy="${v.y}" r="${v.outer/2}" fill="#c7cdd6"/><circle cx="${v.x}" cy="${v.y}" r="${v.hole/2}" fill="#111827"/>`;
 svg+='</g></svg>';fs.writeFileSync(out.replace(/\.json$/,`_layer${layer}.svg`),svg);
 const require=createRequire('C:/Users/sanduo/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/package.json');await require('sharp')(Buffer.from(svg)).png().toFile(out.replace(/\.json$/,`_layer${layer}.png`));
}
