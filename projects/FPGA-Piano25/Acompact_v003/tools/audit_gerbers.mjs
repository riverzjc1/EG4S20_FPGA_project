// Read actual exported Gerber/Excellon files, not route-planner geometry.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {createRequire} from 'node:module';
const dir=process.argv[2],output=process.argv[3],read=n=>fs.readFileSync(path.join(dir,n),'utf8');
const require=createRequire('C:/Users/sanduo/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/package.json');
function drill(name){const tools={},hits=[];let current;for(const line of read(name).split(/\r?\n/)){let m;if(m=line.match(/^T(\d+)C([\d.]+)/))tools[m[1]]=+m[2];else if(m=line.match(/^T(\d+)$/))current=m[1];else if(m=line.match(/^X([\d.-]+)Y([\d.-]+)/))hits.push({x:+m[1],y:+m[2],diameter:tools[current]});}return {tools,hits};}
const pth=drill('Drill_PTH_Through.DRL'),npth=drill('Drill_NPTH_Through.DRL'),viaSubset=drill('Drill_PTH_Through_Via.DRL');
const outline=read('Gerber_BoardOutlineLayer.GKO');
const contours=[];let contour;
for(const m of outline.matchAll(/G01X(-?\d+)Y(-?\d+)D0([12])/g)){
 const p=[+m[1]/1e6,+m[2]/1e6];
 if(m[3]==='2'){contour=[];contours.push(contour);}contour.push(p);
}
const points=contours.flat(),near=(a,b)=>Math.abs(a-b)<.001;
const mounts=[[14.25,-4],[71.25,-4],[14.25,-61],[71.25,-61]];
const centers=[...Array.from({length:5},(_,j)=>[4.75+19*j,-20]),...Array.from({length:5},(_,j)=>[14.25+19*j,-48])];
const contacts=centers.flatMap(([x,y],j)=>j<5?[[x+2.54,y+3.81],[x+5.08,y-2.54]]:[[x-3.81,y+2.54],[x+2.54,y+5.08]]);
const headers=[31,84].flatMap(cx=>Array.from({length:6},(_,j)=>[cx+6.25-2.5*j,-61.5]));
const has=(hits,x,y,d)=>hits.some(h=>near(h.x,x)&&near(h.y,y)&&near(h.diameter,d));
const windows=contours.slice(1);
const geometryChecks={
 unitsMm:outline.includes('%MOMM*%'),format26:outline.includes('%FSLAX26Y26*%'),
 board94_5x65:near(Math.max(...points.map(p=>p[0])),94.5)&&near(Math.min(...points.map(p=>p[0])),0)&&near(Math.min(...points.map(p=>p[1])),-65)&&near(Math.max(...points.map(p=>p[1])),0),
 closedContours:contours.length===10&&contours.every(c=>near(c[0][0],c.at(-1)[0])&&near(c[0][1],c.at(-1)[1])),
 nineWindows7_8:windows.length===9&&windows.every(c=>near(Math.max(...c.map(p=>p[0]))-Math.min(...c.map(p=>p[0])),7.8)&&near(Math.max(...c.map(p=>p[1]))-Math.min(...c.map(p=>p[1])),7.8)),
 rightEdgeNotch:contours[0].some(p=>near(p[0],86.35)&&near(p[1],-30.1))&&contours[0].some(p=>near(p[0],86.35)&&near(p[1],-37.9)),
 npthMounts:npth.hits.length===14&&mounts.every(([x,y])=>has(npth.hits,x,y,3.4)),
 npthSwitchCenters:centers.every(([x,y])=>has(npth.hits,x,y,4.2)),
 switchContacts20:contacts.every(([x,y])=>has(pth.hits,x,y,1.6))&&pth.hits.filter(h=>near(h.diameter,1.6)).length===20,
 connectorPins12:headers.every(([x,y])=>has(pth.hits,x,y,1))&&pth.hits.filter(h=>near(h.diameter,1)).length===12,
 viaCount90:viaSubset.hits.length===90,
 pthCount122:pth.hits.length===122,
 viaSubsetNotAdditional:viaSubset.hits.every(h=>has(pth.hits,h.x,h.y,h.diameter))
};
const apertureCounts={};pth.hits.forEach(h=>apertureCounts[h.diameter]=(apertureCounts[h.diameter]||0)+1);
const maskText=read('Gerber_TopSolderMaskLayer.GTS');
const sjMaskAperture=maskText.match(/%ADD\d+RoundRect,0\.299999X-0\.6X0\.75X0\.6X0\.75\*%/);// Custom JP solder-mask macro requires visual review.
function parse(name){const src=read(name);if(!src.includes('%MOMM*%')||!src.includes('%FSLAX26Y26*%'))throw Error('Unsupported units/coordinate format');const aps={},shapes=[];let ap,x=0,y=0,region=false,rd='',polarity='white';
 for(const raw of src.split(/\r?\n/)){const s=raw.trim();let m;if(m=s.match(/^%ADD(\d+)(C|R|O),([\d.]+)(?:X([\d.]+))?/)){aps[m[1]]={type:m[2],w:+m[3],h:+(m[4]||m[3])};continue;}if(s==='%LPC*%'){polarity='black';continue;}if(s==='%LPD*%'){polarity='white';continue;}if(m=s.match(/^G54D(\d+)\*/)){ap=aps[m[1]];if(!ap)throw Error('Unsupported aperture '+m[1]);continue;}if(s==='G36*'){region=true;rd='';continue;}if(s==='G37*'){shapes.push(`<path d="${rd}Z" fill="${polarity}" fill-rule="evenodd"/>`);region=false;continue;}
  if(m=s.match(/^G0([23])X(-?\\d+)Y(-?\\d+)I(-?\\d+)J(-?\\d+)D01\\*/)){
   if(region||!ap||ap.type!=='C')throw Error('Unsupported region/noncircular arc');
   const nx=+m[2]/1e6,ny=-m[3]/1e6,cx=x+(+m[4]/1e6),cy=y-(+m[5]/1e6);
   const r=Math.hypot(x-cx,y-cy),a=Math.atan2(y-cy,x-cx),b=Math.atan2(ny-cy,nx-cx);let delta=b-a;
   if(m[1]==='2'){while(delta<=0)delta+=Math.PI*2;}else{while(delta>=0)delta-=Math.PI*2;}
   if(Math.abs(Math.hypot(nx-cx,ny-cy)-r)>.0001)throw Error('Arc radius mismatch');
   const n=Math.max(4,Math.ceil(Math.abs(delta)*r/.015));let d='M'+x+' '+y;
   for(let j=1;j<=n;j++){const t=a+delta*j/n;d+='L'+(cx+r*Math.cos(t))+' '+(cy+r*Math.sin(t));}
   shapes.push(`<path d="${d}" fill="none" stroke="${polarity}" stroke-width="${ap.w}" stroke-linecap="round"/>`);x=nx;y=ny;continue;
  }
  if(!(m=s.match(/^(?:G01)?X(-?\d+)Y(-?\d+)D0([123])\*/)))continue;
  const nx=+m[1]/1e6,ny=-m[2]/1e6,mode=+m[3];if(region){rd+=(mode===2?'M':'L')+nx+' '+ny+' ';}else if(mode===1){if(!ap)throw Error('Missing aperture');shapes.push(`<path d="M${x} ${y}L${nx} ${ny}" fill="none" stroke="${polarity}" stroke-width="${ap.w}" stroke-linecap="round"/>`);}else if(mode===3){if(ap.type==='C')shapes.push(`<circle cx="${nx}" cy="${ny}" r="${ap.w/2}" fill="${polarity}"/>`);else shapes.push(`<rect rx="${ap.type==='O'?Math.min(ap.w,ap.h)/2:0}" x="${nx-ap.w/2}" y="${ny-ap.h/2}" width="${ap.w}" height="${ap.h}" fill="${polarity}"/>`);}x=nx;y=ny;
 }return {shapes,aps};}
const copperTop=parse('Gerber_TopLayer.GTL'),copperBottom=parse('Gerber_BottomLayer.GBL'),silk=parse('Gerber_TopSilkscreenLayer.GTO');
const outlinePath=contours.map(c=>'M'+c.map(([x,y])=>x+' '+(-y)).join('L')+'Z').join(' ');
for(const side of ['top','bottom','both']){let masks='',paint='',index=0;for(const [parsed,color]of side==='both'?[[copperBottom,'#399ddd'],[copperTop,'#ef6556'],[silk,'#f7efbc']]:side==='top'?[[copperTop,'#b7c8be'],[silk,'#f7efbc']]:[[copperBottom,'#b7c8be']]){const id='layer'+index++;masks+=`<mask id="${id}" maskUnits="userSpaceOnUse" x="-2" y="-3" width="98.5" height="71"><rect x="-2" y="-3" width="98.5" height="71" fill="black"/>${parsed.shapes.join('')}</mask>`;paint+=`<rect x="-2" y="-3" width="98.5" height="71" fill="${color}" mask="url(#${id})"/>`;}
 const holes=[...pth.hits,...npth.hits].map(h=>`<circle cx="${h.x}" cy="${-h.y}" r="${h.diameter/2}" fill="#101827"/>`).join('');
 const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1773" height="1278" viewBox="-2 -3 98.5 71"><rect x="-2" y="-3" width="98.5" height="71" fill="#101827"/><g><defs>${masks}</defs><path d="${outlinePath}" fill="#1c4737" fill-rule="evenodd" stroke="#879a8f" stroke-width=".08"/>${paint}${holes}</g></svg>`;
 fs.writeFileSync(output.replace(/\.json$/,`_${side}.svg`),svg);await require('sharp')(Buffer.from(svg)).png().toFile(output.replace(/\.json$/,`_${side}.png`));}
const result={status:Object.values(geometryChecks).every(Boolean)?'PASS_CAM_GEOMETRY_NOT_FAB_RELEASE':'FAIL',geometryChecks,outline:contours,drillCountsByDiameter:apertureCounts,viaSubsetIsNotAdditionalHoles:true,files:fs.readdirSync(dir).map(name=>({name,bytes:fs.statSync(path.join(dir,name)).size,sha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(dir,name))).digest('hex')})),limitations:['Only these EasyEDA C/R/O apertures and explicit G02/G03 circular silkscreen arcs (0.015 mm polyline sampling) are rendered; no general Gerber parser claim.','Soldermask/paste macros are not generally rendered or fully accepted.','Do not release stencil or assembly order.','Connector mating/height, dry contacts, board stackup selection and physical bring-up remain open.']};
fs.writeFileSync(output,JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify({status:result.status,geometryChecks,drillCountsByDiameter:apertureCounts},null,2));
