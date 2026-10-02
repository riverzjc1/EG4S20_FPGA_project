from pathlib import Path
src=Path('projects/FPGA-Piano25/system_v3/tools/audit_gerbers.mjs').read_text(encoding='utf8')
start=src.index('const expected=')
end=src.index('const apertureCounts=')
src=src[:start]+'''const outline=read('Gerber_BoardOutlineLayer.GKO');
const contours=[];let contour;
for(const m of outline.matchAll(/G01X(-?\\d+)Y(-?\\d+)D0([12])/g)){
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
''' + src[end:]
src=src.replace('(C|R),','(C|R|O),')
src=src.replace('else shapes.push(`<rect x=', 'else shapes.push(`<rect rx="${ap.type===\'O\'?Math.min(ap.w,ap.h)/2:0}" x=')
src=src.replace("const outlinePath='M'+points.map(([x,y])=>x+' '+(-y)).join('L')+'Z';", "const outlinePath=contours.map(c=>'M'+c.map(([x,y])=>x+' '+(-y)).join('L')+'Z').join(' ');")
src=src.replace('width="70" height="76"','width="98.5" height="71"').replace('width="1400" height="1520" viewBox="-2 -3 70 76"','width="1773" height="1278" viewBox="-2 -3 98.5 71"')
src=src.replace('fill="#1c4737" stroke=', 'fill="#1c4737" fill-rule="evenodd" stroke=')
src=src.replace('outline:points','outline:contours')
src=src.replace('linear C/R-aperture','linear C/R/O-aperture')
src=src.replace("if(/^G0[23]/.test(s))throw Error('Arcs require a full Gerber parser');",'''if(m=s.match(/^G0([23])X(-?\\\\d+)Y(-?\\\\d+)I(-?\\\\d+)J(-?\\\\d+)D01\\\\*/)){
   if(region||!ap||ap.type!=='C')throw Error('Unsupported region/noncircular arc');
   const nx=+m[2]/1e6,ny=-m[3]/1e6,cx=x+(+m[4]/1e6),cy=y-(+m[5]/1e6);
   const r=Math.hypot(x-cx,y-cy),a=Math.atan2(y-cy,x-cx),b=Math.atan2(ny-cy,nx-cx);let delta=b-a;
   if(m[1]==='2'){while(delta<=0)delta+=Math.PI*2;}else{while(delta>=0)delta-=Math.PI*2;}
   if(Math.abs(Math.hypot(nx-cx,ny-cy)-r)>.0001)throw Error('Arc radius mismatch');
   const n=Math.max(4,Math.ceil(Math.abs(delta)*r/.015));let d='M'+x+' '+y;
   for(let j=1;j<=n;j++){const t=a+delta*j/n;d+='L'+(cx+r*Math.cos(t))+' '+(cy+r*Math.sin(t));}
   shapes.push(`<path d="${d}" fill="none" stroke="${polarity}" stroke-width="${ap.w}" stroke-linecap="round"/>`);x=nx;y=ny;continue;
  }''')
src=src.replace('linear C/R/O-aperture copper and silkscreen files','C/R/O apertures and explicit G02/G03 circular silkscreen arcs (0.015 mm polyline sampling)')
src=src.replace('EXPORTED_GEOMETRY_AND_DRILL_CHECK_PASS_NOT_FAB_RELEASE','PASS_CAM_GEOMETRY_NOT_FAB_RELEASE')
Path('projects/FPGA-Piano25/Acompact_v003/tools/audit_gerbers.mjs').write_text(src,encoding='utf8')
