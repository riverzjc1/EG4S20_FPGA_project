// Strict parser for this EasyEDA straight-line/circular-rectangular export only.
// This is dimensional/export QA, NOT a replacement for native DRC or fab CAM.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {fileURLToPath} from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const dir=path.join(root,'pcb','gerber_artwork_draft_20260929');
const plan=JSON.parse(fs.readFileSync(path.join(root,'scan_board_plan.json'),'utf8'));
function assert(v,msg){if(!v)throw new Error(msg);}
const near=(a,b)=>Math.abs(a-b)<.0002;
function gerber(name,artwork=false){
  const src=fs.readFileSync(path.join(dir,name),'utf8');
  assert(src.includes('%MOMM*%')&&src.includes('%FSLAX26Y26*%'),'Unsupported units/format');
  assert(!/G0[23]|%LP/.test(src),'Unsupported Gerber arc/polarity');
  if(!artwork)assert(!/G36|G37|%AM/.test(src),'Unsupported dimensional Gerber geometry');
  if(artwork)assert([...src.matchAll(/%AM([^*]+)/g)].every(m=>m[1]==='RoundRect'),'Unsupported aperture macro');
  const apertures={};
  for(const m of src.matchAll(/%ADD(\d+)([CR]),([\d.]+)(?:X([\d.]+))?\*%/g))
    apertures[m[1]]={shape:m[2],w:+m[3],h:+(m[4]??m[3])};
  if(artwork)for(const m of src.matchAll(/%ADD(\d+)RoundRect,([\d.X-]+)\*%/g)){
    const p=m[2].split('X').map(Number);assert(p.length===5,'RoundRect parameter count');
    apertures[m[1]]={shape:'R',w:2*Math.max(Math.abs(p[1]),Math.abs(p[3]))+p[0],h:2*Math.max(Math.abs(p[2]),Math.abs(p[4]))+p[0],radius:p[0]/2};
  }
  let ap=null,previous=null,inside=false,region=[];const lines=[],flashes=[],contours=[],regions=[];let contour=[];
  for(const s of src.split(/\r?\n/)){
    if(s==='G36*'){assert(artwork,'Region in dimensional data');inside=true;region=[];continue;}
    if(s==='G37*'){assert(inside,'Region end without start');regions.push(region);inside=false;continue;}
    const d=s.match(/^G54D(\d+)\*$/);if(d){ap=apertures[d[1]];continue;}
    const p=s.match(/^G01X(-?\d+)Y(-?\d+)D0([123])\*$/);if(!p)continue;
    const pt=[+p[1]/1e6,-p[2]/1e6];
    if(inside){region.push({p:pt,move:p[3]==='2'});previous=pt;continue;}
    if(p[3]==='2') {if(contour.length)contours.push(contour);contour=[pt];}
    if(p[3]==='1'){assert(previous&&ap,'Line without start/aperture');lines.push({a:previous,b:pt,w:ap.w});contour.push(pt);}
    if(p[3]==='3'){assert(ap,'Flash without aperture');flashes.push({p:pt,...ap});}
    previous=pt;
  }
  if(contour.length)contours.push(contour);
  assert(!inside,'Unclosed region');
  return {lines,flashes,contours,regions};
}
function drill(name){
  const src=fs.readFileSync(path.join(dir,name),'utf8');
  assert(src.includes('METRIC,LZ,00.000000'),'Unsupported drill format');
  const tools={};for(const m of src.matchAll(/^T(\d+)C([\d.]+)$/gm))tools[m[1]]=+m[2];
  let tool;const holes=[];
  for(const s of src.split(/\r?\n/)){
    const t=s.match(/^T(\d+)$/);if(t){tool=t[1];continue;}
    const p=s.match(/^X(-?[\d.]+)Y(-?[\d.]+)$/);if(p){assert(tool in tools,'Unknown drill');holes.push({x:+p[1],y:-p[2],d:tools[tool]});}
  }
  return holes;
}
const outline=gerber('Gerber_BoardOutlineLayer.GKO');
const top=gerber('Gerber_TopLayer.GTL'),bottom=gerber('Gerber_BottomLayer.GBL');
const npth=drill('Drill_NPTH_Through.DRL'),pth=drill('Drill_PTH_Through.DRL');
assert(outline.contours.length===31&&outline.lines.length===124,'Outer/cutout count');
for(const c of outline.contours)assert(c.length===5&&c[0].every((n,i)=>near(n,c[4][i])),'Not a closed rectangle');
const bounds=c=>[Math.min(...c.map(p=>p[0])),Math.max(...c.map(p=>p[0])),Math.min(...c.map(p=>p[1])),Math.max(...c.map(p=>p[1]))];
const expected=[[0,330,15,115],...plan.board.cutouts.map(c=>c.bounds_world_mm)];
const actual=outline.contours.map(bounds);
for(const b of expected)assert(actual.some(a=>a.every((n,i)=>near(n,b[i]))),'Outline rectangle mismatch '+b);
const expectedNpth=[];
for(const s of plan.switches){const [x,y]=s.center_world_mm;expectedNpth.push({x,y,d:3.900018},{x,y:y-5.08,d:1.900022},{x,y:y+5.08,d:1.900022});}
for(let m=0;m<5;m++)for(const x of [66*m+8,66*m+58])expectedNpth.push({x,y:78,d:3.2});
assert(npth.length===85,'NPTH count');
for(const e of expectedNpth)assert(npth.some(h=>near(h.x,e.x)&&near(h.y,e.y)&&near(h.d,e.d)),'NPTH mismatch '+JSON.stringify(e));
const counts={};for(const h of pth){const d=h.d.toFixed(6);counts[d]=(counts[d]??0)+1;}
const expectedCounts={'0.304800':46,'0.729996':50,'0.799998':10,'0.999998':12,'1.500022':50};
assert(JSON.stringify(counts)===JSON.stringify(expectedCounts),'PTH diameters/counts '+JSON.stringify(counts));
assert(pth.length===168,'PTH count');
const routeLines=[...top.lines,...bottom.lines];
// Three pre-repair native segments were split at interlayer PTH centers;
// current native readback is 646 copper lines (not the earlier 643 checkpoint).
assert(routeLines.length===646&&routeLines.every(l=>near(l.w,.25)),'Copper track width/count '+JSON.stringify({count:routeLines.length,widths:[...new Set(routeLines.map(l=>l.w))]}));
const native=JSON.parse(fs.readFileSync(path.join(root,'pcb/native_readback_20260929.json'),'utf8'));
const nativeCopper=native.lines.filter(l=>l.Layer===1||l.Layer===2);
assert(nativeCopper.length===646,'Native readback copper count');
for(const [data,layer] of [[top,1],[bottom,2]]){
  const candidates=nativeCopper.filter(l=>l.Layer===layer);
  assert(data.lines.length===candidates.length,'Native/export layer count');
  for(const l of data.lines)assert(candidates.some(n=>
    near(n.StartX*.0254,l.a[0])&&near(-n.StartY*.0254,l.a[1])&&
    near(n.EndX*.0254,l.b[0])&&near(-n.EndY*.0254,l.b[1])&&near(n.LineWidth*.0254,l.w)),
    'Copper segment not in native readback');
}
const flashCounts={top:top.flashes.length,bottom:bottom.flashes.length};
// NPTH mount copper primitives are zero-annulus and removed by NPTH drilling.
assert(top.flashes.filter(f=>near(f.w,.6096)).length===46,'Top interlayer pads');
assert(bottom.flashes.filter(f=>near(f.w,.6096)).length===46,'Bottom interlayer pads');
const files=fs.readdirSync(dir).sort().map(name=>{const b=fs.readFileSync(path.join(dir,name));return {name,bytes:b.length,sha256:crypto.createHash('sha256').update(b).digest('hex')};});
const report={status:'PASS_EXPORT_DIMENSIONS_NOT_RELEASED_FOR_ORDER',source_directory:path.relative(root,dir),world_mm:true,outer_bounds_mm:actual[0],closed_cutouts:30,mounting_holes:10,npth_total:npth.length,pth_total:pth.length,total_holes:npth.length+pth.length,pth_by_diameter_mm:counts,track_segments:routeLines.length,track_width_mm:.25,flash_counts:flashCounts,files,related_evidence:['tests/gerber_artwork_review.json','tests/native_project_backup_audit.json'],not_checked:['full copper clearance/connectivity independent of native DRC','visual QA is recorded separately, not automated here','manufacturer CAM and routed internal corner radii','native project restore','mechanical fit is recorded separately, not automated here','physical assembly and electronics']};
fs.writeFileSync(path.join(root,'tests','gerber_export_audit.json'),JSON.stringify(report,null,2)+'\n');
let svg='<svg xmlns="http://www.w3.org/2000/svg" width="1650" height="620" viewBox="-5 5 340 124"><rect x="0" y="15" width="330" height="100" fill="#172c25" stroke="#d5e7dc" stroke-width=".3"/>';
for(const c of outline.contours.slice(1)){const b=bounds(c);svg+=`<rect x="${b[0]}" y="${b[2]}" width="${b[1]-b[0]}" height="${b[3]-b[2]}" fill="#fff"/>`;}
for(const [data,color] of [[bottom,'#5aa4ef'],[top,'#ef9469']]){
  svg+=`<g opacity=".8" fill="${color}" stroke="${color}">`;
  for(const l of data.lines)svg+=`<path d="M${l.a}L${l.b}" fill="none" stroke-width="${l.w}" stroke-linecap="round"/>`;
  for(const f of data.flashes)svg+=f.shape==='C'?`<circle cx="${f.p[0]}" cy="${f.p[1]}" r="${f.w/2}" stroke="none"/>`:`<rect x="${f.p[0]-f.w/2}" y="${f.p[1]-f.h/2}" width="${f.w}" height="${f.h}" stroke="none"/>`;
  svg+='</g>';
}
for(const h of [...pth,...npth])svg+=`<circle cx="${h.x}" cy="${h.y}" r="${h.d/2}" fill="#fff"/>`;
for(const sw of plan.switches){const [x,y]=sw.center_world_mm;svg+=`<text x="${x}" y="${y===25?18:113}" font-family="sans-serif" font-size="1.6" text-anchor="middle" fill="#fff">${sw.ref}</text>`;}
svg+='<text x="0" y="9" font-size="2.5" font-family="sans-serif">V2 actual Gerber copper + drills | orange top, blue bottom | world mm</text><text x="0" y="122" font-size="2" font-family="sans-serif">330 x 100 mm / 30 cutouts / 253 drilled holes / preview only: no silkscreen or soldermask rendering</text></svg>';
fs.writeFileSync(path.join(root,'pcb','gerber_copper_drill_preview.svg'),svg);
// Separate actual artwork views: no synthetic component labels are inserted.
// Bottom is deliberately unmirrored world XY for comparison with mechanical CAD.
for(const [side,copper,maskFile,silkFile] of [
  ['top',top,'Gerber_TopSolderMaskLayer.GTS','Gerber_TopSilkscreenLayer.GTO'],
  ['bottom',bottom,'Gerber_BottomSolderMaskLayer.GBS','Gerber_BottomSilkscreenLayer.GBO']]){
  const mask=gerber(maskFile,true),silk=gerber(silkFile,true);
  let drawing='<svg xmlns="http://www.w3.org/2000/svg" width="3400" height="1240" viewBox="-5 5 340 124"><rect x="-5" y="5" width="340" height="124" fill="#202522"/><rect x="0" y="15" width="330" height="100" fill="#174a32" stroke="#ccc" stroke-width=".2"/>';
  function draw(data,color,opacity=1){
    drawing+=`<g fill="${color}" stroke="${color}" opacity="${opacity}">`;
    for(const l of data.lines)drawing+=`<path d="M${l.a}L${l.b}" fill="none" stroke-width="${l.w}" stroke-linecap="round"/>`;
    for(const f of data.flashes)drawing+=f.shape==='C'?`<circle cx="${f.p[0]}" cy="${f.p[1]}" r="${f.w/2}" stroke="none"/>`:`<rect x="${f.p[0]-f.w/2}" y="${f.p[1]-f.h/2}" width="${f.w}" height="${f.h}" rx="${f.radius??0}" stroke="none"/>`;
    for(const region of data.regions)drawing+=`<path d="${region.map((p,i)=>(p.move?(i?'ZM':'M'):'L')+p.p.join(',')).join('')}Z" stroke="none" fill-rule="evenodd"/>`;
    drawing+='</g>';
  }
  draw(copper,'#32934f',.65);draw(mask,'#bbb07a');draw(silk,'#fff');
  for(const h of [...pth,...npth])drawing+=`<circle cx="${h.x}" cy="${h.y}" r="${h.d/2}" fill="#202522"/>`;
  for(const c of outline.contours.slice(1)){const b=bounds(c);drawing+=`<rect x="${b[0]}" y="${b[2]}" width="${b[1]-b[0]}" height="${b[3]-b[2]}" fill="#202522"/>`;}
  drawing+=`<text x="0" y="10" font-size="2.5" fill="#fff" font-family="sans-serif">Actual Gerber ${side}: copper / mask openings / silk / drills; world XY, bottom NOT mirrored</text></svg>`;
  fs.writeFileSync(path.join(root,'pcb',`gerber_artwork_${side}.svg`),drawing);
}
console.log(JSON.stringify({...report,files:files.length},null,2));
