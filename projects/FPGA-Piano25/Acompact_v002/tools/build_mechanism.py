"""Piano25 A v002, mm. Engineering prototype, NOT a manufacturing release.
External switch geometry is a dimensioned envelope from CPG151101D01 p8.
No copied MX snap fit or unverified cross-socket. Keys bear on the stem.
"""
import FreeCAD as A, Part, MeshPart, Mesh, math, json
from pathlib import Path
V=A.Vector
ROOT=Path('E:/FPGA_CAD/Piano25_Acompact_v002'); OUT=ROOT/'cad';OUT.mkdir(exist_ok=True)
doc=A.newDocument('Piano25_A_mechanism_v002')
parts=[]; shapes={}; records=[]; keys=[]; drills=[]
BLACK=[1,2,4,5,6,8,9,11,12,13]
WM=[48,50,52,53,55,57,59,60,62,64,65,67,69,71,72]
BM=[49,51,54,56,58,61,63,66,68,70]
def box(x,y,z,w,d,h):return Part.makeBox(w,d,h,V(x,y,z))
def cyl(x,y,z,r,h):return Part.makeCylinder(r,h,V(x,y,z))
def hexagon(x,y,z,af,h):
 r=af/math.sqrt(3);p=[V(x+r*math.cos(i*math.pi/3),y+r*math.sin(i*math.pi/3),z) for i in range(6)]
 return Part.Face(Part.makePolygon(p+[p[0]])).extrude(V(0,0,h))
class FrameCSG:
 def __init__(self,s):self.pieces=[s];self.cuts=[]
 def fuse(self,s):self.pieces.append(s);return self
 def cut(self,s):self.cuts.append(s);return self
 def removeSplitter(self):return self
 def finish(self,clip):
  print("UNION_FRAME",len(self.pieces),flush=True)
  s=self.pieces[0].multiFuse(self.pieces[1:],.001).removeSplitter()
  print("UNION_DONE",s.isValid(),len(s.Solids),flush=True)
  s=s.common(clip)
  for c in self.cuts:s=s.cut(c)
  return s.removeSplitter()

def add(name,s,color,kind,printable=False):
 s=s.removeSplitter()
 if len(s.Solids)!=1:print('DISCONNECTED',name,[(q.Volume,str(q.BoundBox)) for q in s.Solids],flush=True)
 assert s.isValid() and s.isClosed() and len(s.Solids)==1,(name,len(s.Solids))
 ob=doc.addObject('PartDesign::Feature',name);ob.Shape=s
 ob.addProperty('App::PropertyString','Role');ob.Role=kind
 ob.addProperty('App::PropertyString','Status');ob.Status='ENGINEERING_PROTOTYPE_PHYSICAL_VALIDATION_REQUIRED'
 mesh=MeshPart.meshFromShape(Shape=s,LinearDeflection=.04,AngularDeflection=.16,Relative=False)
 if not mesh.isSolid():
  print('REMESH',name,flush=True)
  mesh=Mesh.Mesh(s.tessellate(.05))
  mesh.removeDuplicatedPoints();mesh.removeDuplicatedFacets();mesh.fixDegenerations();mesh.harmonizeNormals()
 if not mesh.isSolid():mesh.write(str(OUT/(name+"_badmesh.stl")))
 assert mesh.isSolid(),name
 mesh.write(str(OUT/(name+'.stl')))
 parts.append(dict(name=name,color=color,kind=kind,file=name+'.stl',printable=printable))
 shapes[name]=s
 b=s.BoundBox;records.append(dict(name=name,valid=True,volume_mm3=s.Volume,bounds_mm=[b.XMin,b.YMin,b.ZMin,b.XMax,b.YMax,b.ZMax]))
 return s
def screw(name,x,y,under,L,down=True):
 # ISO-style M3 nominal envelope; no threads. Heads socket recess modeled.
 shaft=cyl(x,y,under-L if down else under,1.425,L)
 head=cyl(x,y,under if down else under-3,2.75,3)
 s=shaft.fuse(head)
 recess_z=under+1 if down else under-3
 s=s.cut(hexagon(x,y,recess_z,2.5,2))
 add(name,s,'#979c9e','screw')
def nut(name,x,y,z):add(name,hexagon(x,y,z,5.5,2.4).cut(cyl(x,y,z-.1,1.5,2.6)),'#888d92','nut')
def rot(s,angle):
 t=s.copy();t.rotate(V(0,77,26.4),V(1,0,0),angle);return t
for black,indices,midis in [(False,range(15),WM),(True,BLACK,BM)]:
 for i,midi in zip(indices,midis):
  cx=8+19*i if black else 17.5+19*i
  sy=56 if black else 28;top=35.4 if black else 29.4;bottom=top-2.4
  s=box(cx-(5.25 if black else 9.1),36.6 if black else 8,bottom,10.5 if black else 18.2,32.4 if black else 61,2.4)
  if not black:
   for j in BLACK:s=s.cut(box(8+19*j-5.75,34.8,26,11.5,35,5))
  # Thin skirts conceal the mechanism while staying behind the low front rail.
  if black:
   s=s.fuse(box(cx-5.25,36.6,27.5,10.5,1.2,5.5))
   for sx in [cx-5.25,cx+4.05]:s=s.fuse(box(sx,37.8,27.5,1.2,31.2,5.5))
  else:s=s.fuse(box(cx-9.1,8,22.5,18.2,1.2,4.5))
  # rear arm fits between the neighbouring keys; hinge carries all retention.
  s=s.fuse(box(cx-3,65,26.5,6,18,2.9))
  if black:s=s.fuse(box(cx-3,65,29,6,4,4.4))
  sleeve=Part.makeCylinder(3,6,V(cx-3,77,26.4),V(1,0,0))
  s=s.fuse(sleeve).cut(Part.makeCylinder(1.7,8,V(cx-4,77,26.4),V(1,0,0)))
  # Domed pressure foot: no interference fit on proprietary cross stem.
  s=s.fuse(Part.makeSphere(2,V(cx,sy,27.45))).fuse(cyl(cx,sy,27.45,2,bottom-27.45+.1) if black else cyl(cx,sy,26.8,2,.7))
  # Longitudinal rib stiffens the white front without narrowing touch area.
  if not black:s=s.fuse(box(cx-1.5,11,25.8,3,53,1.3))
  # Clear the front stop head from the reinforcement rib; stop contacts top skin.
  stopy=42 if black else 16
  if not black:s=s.cut(box(cx-3.2,12.5,25.5,6.4,7,1.5))
  s=s.removeSplitter()
  front_edges=[e for e in s.Edges if abs(e.BoundBox.ZMin-top)<1e-6 and abs(e.BoundBox.ZMax-top)<1e-6 and abs(e.BoundBox.YMin-(36.6 if black else 8))<1e-6 and abs(e.BoundBox.YMax-(36.6 if black else 8))<1e-6]
  if front_edges:s=s.makeChamfer(.3,front_edges)
  name=('black_' if black else 'white_')+str(midi)
  add(name,s,'#222529' if black else '#eeeade','key',True)
  lo,hi=0,15
  for _ in range(60):
   mid=(lo+hi)/2;t=math.radians(mid)
   stroke=.15+(77-sy)*math.sin(t)+1.05*(1-math.cos(t))
   if stroke<3.1:lo=mid
   else:hi=mid
  theta=(lo+hi)/2;t=math.radians(theta)
  stopz=26.4+(bottom-26.4)/math.cos(t)+(stopy-2.75-77)*math.tan(t)
  keys.append(dict(name=name,midi=midi,x=cx,sy=sy,black=black,stop_y=stopy,stop_z=stopz,angle_deg=theta,module=min(2,int((cx-8)/95))))

# Three lower trays, each with its own PCB holes; screwed to a flat sheet base.
spans=[(0,98.2),(98.6,198.0),(198.4,303)]
base=box(0,0,0,303,96,3)
trays=[]; pcbs=[];cover_points=[]
for m,(left,right) in enumerate(spans):
 width=right-left;org=8+95*m
 frame=FrameCSG(box(left,0,3,width,3,19)).fuse(box(left,3,3,width,5,4))
 frame=frame.fuse(box(left,5,6.8,width,1.5,17.4))
 frame=frame.fuse(box(left,84,3,width,12,4)).fuse(box(left,93,7,width,3,28.4))
 for x in [org,org+89]:frame=frame.fuse(box(x,7,3,4.4,78,3))
 for y in [12,16,42,69,77]:frame=frame.fuse(box(org,y-2,3,94.4,4,3))
 # Rest-stop shelf. Fork cheeks prevent lateral drift while allowing rotation.
 frame=frame.fuse(box(left,81,24.5,width,3,2)).fuse(box(left,82,3,width,2,23.5))
 for x in [left+5,right-5]:frame=frame.fuse(box(x-2,81,3,4,5,23.5))
 for k in keys:
  if k['module']!=m:continue
  x=k['x'];yy=k['stop_y'];zz=k['stop_z'];posttop=zz-4.2;nutz=posttop-3
  post=box(x-3.5,yy-3.5,3,7,7,posttop-3)
  post=post.cut(cyl(x,yy,3,1.7,posttop))
  pocket=hexagon(x,yy,nutz,5.9,2.7).fuse(box(x-3,yy-3.6,nutz,6,3.6,2.7))
  frame=frame.fuse(post.cut(pocket)).removeSplitter()
  nut('stop_nut_'+str(k['midi']),x,yy,nutz+.1)
  screw('stop_screw_'+str(k['midi']),x,yy,zz-3,8)
  k['stop_nut_z']=nutz+.1
  for sx in [x-4.1,x+3.3]:frame=frame.fuse(box(sx,81,26.5,.8,3,4.7))
 # Steel shaft supports are at missing-black-key gaps, never through a key.
 for x in [[10,65],[141],[200.5,274,290]][m]:
  p=box(x-2,74,3,4,6,28.5).fuse(box(x-2,79,3,4,6,4))
  p=p.cut(Part.makeCylinder(1.7,6,V(x-3,77,26.4),V(1,0,0)))
  frame=frame.fuse(p).removeSplitter()
 # One standard 300mm shaft is axially captured by blind holes in end walls.
 if m in [0,2]:
  x=0 if m==0 else 300
  side=box(x,3,3,3,90,34.8)
  side=side.cut(Part.makeCylinder(1.7,301,V(1,77,26.4),V(1,0,0)))
  frame=frame.fuse(side)
 pcb=box(12.75+95*m,8,9,94.5,65,1.6)
 # All ten stop clearance windows are repeated on all three identical boards.
 for j in range(5):
  for x,y in [(17.5+95*m+19*j,16),(27+95*m+19*j,42)]:
   pcb=pcb.cut(box(x-3.9,y-3.9,8.8,8.3 if (j==4 and y==42) else 7.8,7.8,2))
 # Four supported mounting holes per PCB with side-loaded captive nuts.
 for j,(x,y) in enumerate([(27+95*m,12),(84+95*m,12),(27+95*m,69),(84+95*m,69)]):
  post=box(x-4,y-4,3,8,8,6).cut(cyl(x,y,3,1.7,7))
  pocket=hexagon(x,y,4.5,5.9,2.7).fuse(box(x-3,y-4.1,4.5,6,4.1,2.7))
  frame=frame.fuse(post).cut(pocket).cut(cyl(x,y,3,1.7,7));pcb=pcb.cut(cyl(x,y,8.8,1.7,2))
  nut('pcb_nut_%s_%s'%(m,j),x,y,4.6);screw('pcb_screw_%s_%s'%(m,j),x,y,10.6,6)
 # Four lower bolts are accessible before applying the removable rubber feet.
 for j,(x,y) in enumerate([(org+5,3.5),(org+84,3.5),(org+5,88),(org+84,88)]):
  boss=box(x-4,y-4,3,8,8,7);frame=frame.fuse(boss).removeSplitter()

  frame=frame.cut(cyl(x,y,2.9,1.7,8)).cut(hexagon(x,y,7,5.9,4))
  base=base.cut(cyl(x,y,-.1,1.7,3.2));nut('base_nut_%s_%s'%(m,j),x,y,7)
  screw('base_screw_%s_%s'%(m,j),x,y,0,10,False)
 # Two rear-lid screws, with nuts accessible through side slots.
 points=[(org+23,88),(org+71,88)];cover_points.append(points)
 for j,(x,y) in enumerate(points):
  boss=box(x-4,y-4,7,8,8,28.4)
  boss=boss.cut(cyl(x,y,28,1.7,10)).cut(hexagon(x,y,30,5.9,2.7).fuse(box(x-3,y-4.1,30,6,4.1,2.7)))
  frame=frame.fuse(boss);nut('lid_nut_%s_%s'%(m,j),x,y,30.1)
  sh=cyl(x,y,29.8,1.425,6.3).fuse(Part.makeCone(1.5,3,1.7,V(x,y,36.1)))
  sh=sh.cut(hexagon(x,y,36.6,2,1.3))
  add('lid_screw_%s_%s'%(m,j),sh,'#555b5e','screw')
 # Cable exit and cable-tie holes on the left module, with no plug guessed.
 if m==0:
  frame=frame.cut(box(41,92.9,17,12,3.2,4)).cut(box(41,81.9,17,12,2.2,4))
  for x in [42,51]:frame=frame.cut(box(x,84,6.5,2,5,1))
 frame=frame.finish(box(left,0,3,width,96,40))
 trays.append(frame);pcbs.append(pcb)
 lid=box(left if m==1 else (3 if m==0 else left),71,35.4,(right-left) if m==1 else ((right-3) if m==0 else (300-left)),25,2.4)
 lid=lid.fuse(box(left if m==1 else (3 if m==0 else left),70.8,31.8,(right-left) if m==1 else ((right-3) if m==0 else (300-left)),1.2,3.7))
 for x,y in points:lid=lid.cut(cyl(x,y,35.3,1.7,2.6)).cut(Part.makeCone(1.7,3.4,1.7,V(x,y,36.1)))
 add('rear_lid_'+str(m),lid,'#30363b','cover',True)

# Switch body, central locating pin, two contacts and moving cross stem.
# Bottom projection in drawing is mirrored for top/PCB coordinates.
for m in range(3):
 for j in range(5):
  for black in [False,True]:
   x=17.5+95*m+19*j+(9.5 if black else 0);y=56 if black else 28
   offsets=[(0,0,2.05)] + ([(0,-3.8,.85),(-5.08,2.54,.85)] if black else [(-2.54,-5.08,.85),(3.8,0,.85)])
   for dx,dy,r in offsets:pcbs[m]=pcbs[m].cut(cyl(x+dx,y+dy,8.8,r,2))
   drills.append(dict(module=m,black=black,slot=j+(5 if black else 0),x=x,y=y,holes=[(dx,dy,2*r) for dx,dy,r in offsets]))
for k in keys:
 x,y,midi=k['x'],k['sy'],k['midi']
 body=box(x-6.975,y-6.975,10.6,13.95,13.95,5)
 body=body.fuse(box(x-7.35,y-7.8,15.6,14.7,15.6,1))
 # Upper taper matches the overall envelope, not internal mould details.
 a=Part.makePolygon([V(x-6.975,y-6.975,16.6),V(x+6.975,y-6.975,16.6),V(x+6.975,y+6.975,16.6),V(x-6.975,y+6.975,16.6),V(x-6.975,y-6.975,16.6)])
 b=Part.makePolygon([V(x-4.3,y-4.3,21.6),V(x+4.3,y-4.3,21.6),V(x+4.3,y+4.3,21.6),V(x-4.3,y+4.3,21.6),V(x-4.3,y-4.3,21.6)])
 body=body.fuse(Part.makeLoft([a,b],True)).fuse(cyl(x,y,7.75,1.9,2.85))
 body=body.cut(box(x-2.2,y-.8,17,4.4,1.6,5)).cut(box(x-.7,y-2.2,17,1.4,4.4,5))
 if k['black']:body.rotate(V(x,y,0),V(0,0,1),-90)
 add('switch_body_'+str(midi),body,'#4b5054','switch_body')
 stem=box(x-2,y-.65,21.45,4,1.3,4).fuse(box(x-.55,y-2,21.45,1.1,4,4))
 if k['black']:stem.rotate(V(x,y,0),V(0,0,1),-90)
 add('stem_'+str(midi),stem,'#41474a','actuator')
 offsets=[(0,-3.8),(-5.08,2.54)] if k['black'] else [(-2.54,-5.08),(3.8,0)]
 for j,(dx,dy) in enumerate(offsets):add('pin_%s_%s'%(midi,j),cyl(x+dx,y+dy,7.75,.35,2.85),'#a6a6a1','pin')
for m in range(3):
 add('tray_'+str(m),trays[m],'#30363b','frame',True)
 add('pcb_'+str(m),pcbs[m],'#2d684e','pcb')
 # Electronics envelopes and soldered ribbon pad positions on the rear strip.
 for j in range(2):add('hc165_%s_%s'%(m,j),box(43+95*m+18*j,65,10.6,10,6,1.75),'#202529','ic')
add('base_sheet',base,'#303438','sheet_base')
add('shaft_3x300',Part.makeCylinder(1.5,300,V(1.5,77,26.4),V(1,0,0)),'#949a9d','shaft')
for j,(x,y) in enumerate([(5,10),(284,10),(35,80),(254,80),(145,10),(145,80)]):add('foot_'+str(j),box(x,y,-4,12,12,4),'#191b1e','foot')
# Shared electrical route envelopes, not connector STEP models or wiring release.
for m in range(2):
 for w in range(6):
  add('ribbon_%s_%s'%(m,w),Part.makeCylinder(.45,24,V(94+95*m,66+w,13.5),V(1,0,0)),'#bb7169' if w==0 else '#a2a5a5','wire_envelope')
for w in range(6):add('exit_wire_'+str(w),Part.makeCylinder(.45,19,V(43+w,78,19),V(0,1,0)),'#bb7169' if w==0 else '#a2a5a5','wire_envelope')
doc.recompute();doc.saveAs(str(OUT/'Piano25_A_mechanism_v002.FCStd'))
Part.export(doc.Objects,str(OUT/'Piano25_A_mechanism_v002.step'))
(OUT/'components.json').write_text(json.dumps(parts,indent=2))
(OUT/'geometry.json').write_text(json.dumps(records,indent=2))
(OUT/'key_mechanism.json').write_text(json.dumps(keys,indent=2))
(OUT/'pcb_mechanical_drills.json').write_text(json.dumps(drills,indent=2))
print('PASS_BUILD_V002',len(parts),flush=True)


