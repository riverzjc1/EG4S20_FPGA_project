// Read actual exported Gerber/Excellon files, not route-planner geometry.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {createRequire} from 'node:module';
const dir=process.argv[2],output=process.argv[3],read=n=>fs.readFileSync(path.join(dir,n),'utf8');
const require=createRequire('C:/Users/sanduo/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/package.json');
function drill(name){const tools={},hits=[];let current;for(const line of read(name).split(/\r?\n/)){let m;if(m=line.match(/^T(\d+)C([\d.]+)/))tools[m[1]]=+m[2];else if(m=line.match(/^T(\d+)$/))current=m[1];else if(m=line.match(/^X([\d.-]+)Y([\d.-]+)/))hits.push({x:+m[1],y:+m[2],diameter:tools[current]});}return {tools,hits};}
const pth=drill('Drill_PTH_Through.DRL'),npth=drill('Drill_NPTH_Through.DRL'),viaSubset=drill('Drill_PTH_Through_Via.DRL');
const expected=[[0,0],[60,0],[60,50],[44.4,50],[44.4,37.6],[37.6,37.6],[37.6,50],[22.4,50],[22.4,37.6],[15.6,37.6],[15.6,50],[0,50],[0,0]];
const outline=read('Gerber_BoardOutlineLayer.GKO'),points=[...outline.matchAll(/G01X(-?\d+)Y(-?\d+)D0[12]/g)].map(m=>[+m[1]/1e6,+m[2]/1e6]);
const geometryChecks={unitsMm:outline.includes('%MOMM*%'),format26:outline.includes('%FSLAX26Y26*%'),outlineMatches:JSON.stringify(points)===JSON.stringify(expected),npthMatches:npth.hits.length===4&&npth.hits.every(h=>Math.abs(h.diameter-3.2)<1e-6&&[[4,4],[56,4],[4,46],[56,46]].some(([x,y])=>h.x===x&&h.y===y)),vias37:viaSubset.hits.length===37&&viaSubset.hits.every(h=>h.diameter===.3048),pth92:pth.hits.length===92,headers55:pth.hits.filter(h=>h.diameter>1).length===55};
const apertureCounts={};pth.hits.forEach(h=>apertureCounts[h.diameter]=(apertureCounts[h.diameter]||0)+1);
const maskText=read('Gerber_TopSolderMaskLayer.GTS');
const sjMaskAperture=maskText.match(/%ADD\d+RoundRect,0\.299999X-0\.6X0\.75X0\.6X0\.75\*%/);geometryChecks.sjMaskOpening1p5x1p8=Boolean(sjMaskAperture);
function parse(name){const src=read(name);if(!src.includes('%MOMM*%')||!src.includes('%FSLAX26Y26*%'))throw Error('Unsupported units/coordinate format');const aps={},shapes=[];let ap,x=0,y=0,region=false,rd='',polarity='white';
 for(const raw of src.split(/\r?\n/)){const s=raw.trim();let m;if(m=s.match(/^%ADD(\d+)(C|R),([\d.]+)(?:X([\d.]+))?/)){aps[m[1]]={type:m[2],w:+m[3],h:+(m[4]||m[3])};continue;}if(s==='%LPC*%'){polarity='black';continue;}if(s==='%LPD*%'){polarity='white';continue;}if(m=s.match(/^G54D(\d+)\*/)){ap=aps[m[1]];if(!ap)throw Error('Unsupported aperture '+m[1]);continue;}if(s==='G36*'){region=true;rd='';continue;}if(s==='G37*'){shapes.push(`<path d="${rd}Z" fill="${polarity}" fill-rule="evenodd"/>`);region=false;continue;}
  if(/^G0[23]/.test(s))throw Error('Arcs require a full Gerber parser');
  if(!(m=s.match(/^(?:G01)?X(-?\d+)Y(-?\d+)D0([123])\*/)))continue;
  const nx=+m[1]/1e6,ny=+m[2]/1e6,mode=+m[3];if(region){rd+=(mode===2?'M':'L')+nx+' '+ny+' ';}else if(mode===1){if(!ap)throw Error('Missing aperture');shapes.push(`<path d="M${x} ${y}L${nx} ${ny}" fill="none" stroke="${polarity}" stroke-width="${ap.w}" stroke-linecap="round"/>`);}else if(mode===3){if(ap.type==='C')shapes.push(`<circle cx="${nx}" cy="${ny}" r="${ap.w/2}" fill="${polarity}"/>`);else shapes.push(`<rect x="${nx-ap.w/2}" y="${ny-ap.h/2}" width="${ap.w}" height="${ap.h}" fill="${polarity}"/>`);}x=nx;y=ny;
 }return {shapes,aps};}
const copperTop=parse('Gerber_TopLayer.GTL'),copperBottom=parse('Gerber_BottomLayer.GBL'),silk=parse('Gerber_TopSilkscreenLayer.GTO');
const outlinePath='M'+points.map(([x,y])=>x+' '+y).join('L')+'Z';
for(const side of ['top','bottom','both']){let masks='',paint='',index=0;for(const [parsed,color]of side==='both'?[[copperBottom,'#399ddd'],[copperTop,'#ef6556'],[silk,'#f7efbc']]:side==='top'?[[copperTop,'#b7c8be'],[silk,'#f7efbc']]:[[copperBottom,'#b7c8be']]){const id='layer'+index++;masks+=`<mask id="${id}" maskUnits="userSpaceOnUse" x="-2" y="-3" width="64" height="56"><rect x="-2" y="-3" width="64" height="56" fill="black"/>${parsed.shapes.join('')}</mask>`;paint+=`<rect x="-2" y="-3" width="64" height="56" fill="${color}" mask="url(#${id})"/>`;}
 const holes=[...pth.hits,...npth.hits].map(h=>`<circle cx="${h.x}" cy="${h.y}" r="${h.diameter/2}" fill="#101827"/>`).join('');
 const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="1375" viewBox="-2 -3 64 55"><rect x="-2" y="-3" width="64" height="55" fill="#101827"/><g transform="translate(0,50) scale(1,-1)"><defs>${masks}</defs><path d="${outlinePath}" fill="#1c4737" stroke="#879a8f" stroke-width=".08"/>${paint}${holes}</g></svg>`;
 fs.writeFileSync(output.replace(/\.json$/,`_${side}.svg`),svg);await require('sharp')(Buffer.from(svg)).png().toFile(output.replace(/\.json$/,`_${side}.png`));}
const result={status:Object.values(geometryChecks).every(Boolean)?'EXPORTED_GEOMETRY_AND_DRILL_CHECK_PASS_NOT_FAB_RELEASE':'FAIL',geometryChecks,outline:points,drillCountsByDiameter:apertureCounts,viaSubsetIsNotAdditionalHoles:true,files:fs.readdirSync(dir).map(name=>({name,bytes:fs.statSync(path.join(dir,name)).size,sha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(dir,name))).digest('hex')})),limitations:['Only these EasyEDA linear C/R-aperture copper and silkscreen files are rendered; no general Gerber parser claim.','Soldermask/paste macros are not generally rendered or fully accepted.','Do not release stencil or assembly order.','Connector mating/height, dry contacts, board stackup selection and physical bring-up remain open.']};
fs.writeFileSync(output,JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify({status:result.status,geometryChecks,drillCountsByDiameter:apertureCounts},null,2));
