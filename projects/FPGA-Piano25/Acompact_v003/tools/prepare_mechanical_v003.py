"""Derive a versioned CAD generator from immutable v002; run in English work path."""
from pathlib import Path
import shutil
src=Path('E:/FPGA_CAD/Piano25_Acompact_v002')
dst=Path('E:/FPGA_CAD/Piano25_Acompact_v003');dst.mkdir(exist_ok=True)
s=(src/'build_mechanism.py').read_text(encoding='utf8').replace('Piano25_Acompact_v002','Piano25_Acompact_v003').replace('mechanism_v002','mechanism_v003').replace('PASS_BUILD_V002','PASS_BUILD_V003')
s=s.replace('Piano25 A v002','Piano25 A v003')
s=s.replace('box(x-2,81,3,4,5,23.5)','box(x-2,82.5,3,4,3.5,23.5)')
s=s.replace('p=box(x-2,74,3,4,6,28.5).fuse(box(x-2,79,3,4,6,4))','p=box(x-2,82.5,3,4,2.5,28.5).fuse(box(x-2,74,21,4,11,10.5)).fuse(box(x-2,79,3,4,6,4))')
s=s.replace("frame=frame.cut(box(41,92.9,17,12,3.2,4)).cut(box(41,81.9,17,12,2.2,4))","frame=frame.cut(Part.makeCylinder(2,15,V(43.75,81.8,18),V(0,1,0)))")
s=s.replace("offsets=[(0,0,2.05)] + ([(0,-3.8,.85),(-5.08,2.54,.85)] if black else [(-2.54,-5.08,.85),(3.8,0,.85)])","offsets=[(0,0,2.1)] + ([(-3.81,-2.54,.8),(2.54,-5.08,.8)] if black else [(2.54,-3.81,.8),(5.08,2.54,.8)])")
s=s.replace("if k['black']:body.rotate(V(x,y,0),V(0,0,1),-90)","if not k['black']:body.rotate(V(x,y,0),V(0,0,1),90)")
s=s.replace("if k['black']:stem.rotate(V(x,y,0),V(0,0,1),-90)","if not k['black']:stem.rotate(V(x,y,0),V(0,0,1),90)")
s=s.replace("offsets=[(0,-3.8),(-5.08,2.54)] if k['black'] else [(-2.54,-5.08),(3.8,0)]","offsets=[(-3.81,-2.54),(2.54,-5.08)] if k['black'] else [(2.54,-3.81),(5.08,2.54)]")
s=s.replace("for j in range(2):add('hc165_%s_%s'%(m,j),box(43+95*m+18*j,65,10.6,10,6,1.75),'#202529','ic')",'''for j,cx in enumerate([48.5,61]):add('hc165_%s_%s'%(m,j),box(12.75+95*m+cx-4.95,8+59.5-1.95,10.6,9.9,3.9,1.75),'#202529','ic')
 for j,cx in enumerate([31,84]):
  xx=12.75+95*m+cx
  add('xh_header_%s_%s'%(m,j),box(xx-8.7,65,10.6,17.4,11.5,6.1),'#dfdfd7','connector_header')
  add('xh_mated_%s_%s'%(m,j),box(xx-8.65,76.5,10.6,17.3,2.8,6.1),'#deded5','connector_housing')
  for pin in range(6):
   px=xx+6.25-2.5*pin
   pcbs[m]=pcbs[m].cut(cyl(px,69.5,8.8,.5,2))
   add('xh_pin_%s_%s_%s'%(m,j,pin+1),box(px-.32,69.18,7.2,.64,.64,3.4),'#acaaa2','pin')
 # SMT body envelopes use native placement, not library origins for drill geometry.
 rpos=[(14.25+19*j,20,90,False) for j in range(5)]+[(4.75+19*j,48,90,False) for j in range(5)]
 rpos += [(49,60,0,True),(54.5,59,90,True),(67,64,0,False),(41,61.5,0,False),(41,64,0,False),(68,57,0,False)]
 for j,(cx,cy,angle,bottomside) in enumerate(rpos):
  xx=12.75+95*m+cx;yy=8+cy
  sh=box(xx-1,yy-.625,8.4 if bottomside else 10.6,2,1.25,.6)
  sh.rotate(V(xx,yy,0),V(0,0,1),-angle)
  add('resistor_%s_%s'%(m,j+1),sh,'#423f39','smt')
 for j,(cx,cy,bottomside) in enumerate([(44,59,True),(59,58.5,True),(19.5,62.5,False)]):
  add('capacitor_%s_%s'%(m,j+1),box(12.75+95*m+cx-1,8+cy-.625,7.95 if bottomside else 10.6,2,1.25,.9),'#a28b6e','smt')''')
# Boards were formerly added before connector drilling: postpone these two objects.
s=s.replace(" add('tray_'+str(m),trays[m],'#30363b','frame',True)\n add('pcb_'+str(m),pcbs[m],'#2d684e','pcb')\n",'')
start=s.index('# Shared electrical route envelopes, not connector STEP models or wiring release.')
end=s.index('doc.recompute();doc.saveAs',start)
s=s[:start]+'''# Continuous cable routing envelopes, not exact terminals/strand bend simulation.
def cable_fan(cx):
 a=Part.makePolygon([V(cx-8.5,79.3,12.75),V(cx+8.5,79.3,12.75),V(cx+8.5,79.3,14.55),V(cx-8.5,79.3,14.55),V(cx-8.5,79.3,12.75)])
 b=Part.makePolygon([V(cx-1.4,80.2,16.6),V(cx+1.4,80.2,16.6),V(cx+1.4,80.2,19.4),V(cx-1.4,80.2,19.4),V(cx-1.4,80.2,16.6)])
 return Part.makeLoft([a,b],True).fuse(Part.makeSphere(1.4,V(cx,80.2,18)))
for m in range(2):
 x1=12.75+95*m+84;x2=12.75+95*(m+1)+31
 s=cable_fan(x1).fuse(cable_fan(x2)).fuse(Part.makeCylinder(1.4,x2-x1,V(x1,80.2,18),V(1,0,0)))
 add('interboard_cable_'+str(m),s,'#a79a83','wire_envelope')
host=cable_fan(43.75).fuse(Part.makeCylinder(1.35,20.2,V(43.75,79.8,18),V(0,1,0)))
add('host_cable_exit',host,'#a79a83','wire_envelope')
for m in range(3):
 add('tray_'+str(m),trays[m],'#30363b','frame',True)
 add('pcb_'+str(m),pcbs[m],'#2d684e','pcb')

'''+s[end:]
(dst/'build_mechanism.py').write_text(s,encoding='utf8')
(dst/'run_build.py').write_text("import traceback\ntry:exec(compile(open('E:/FPGA_CAD/Piano25_Acompact_v003/build_mechanism.py').read(),'build_mechanism.py','exec'))\nexcept:traceback.print_exc()\n")
for n in ['audit_mechanism.py','audit_retention.py','prepare_print.py','check_meshes.py','render_mechanism.py']:
 t=(src/n).read_text(encoding='utf8').replace('Piano25_Acompact_v002','Piano25_Acompact_v003').replace('mechanism_v002','mechanism_v003').replace('v002','v003')
 (dst/n).write_text(t,encoding='utf8')
print('PASS_PREPARE_MECHANICAL_V003')
