"""Headless native BRep finalization. Does not launch SolidWorks or alter v2.
Run with FreeCAD 1.1 freecadcmd.exe. mm throughout. Physical fit is untested.
"""
import FreeCAD as App, Part, Mesh, MeshPart
import json,math,itertools,os
from pathlib import Path

ROOT=Path(os.environ.get('PIANO25_SEED_DIR','E:/FPGA_CAD/Piano25_system_v3'))
OUT=Path(os.environ.get('PIANO25_OUTPUT_DIR',str(ROOT/'final_cli')));OUT.mkdir(parents=True,exist_ok=True)
PRINT=OUT/'print_packet';PRINT.mkdir(exist_ok=True)
V=App.Vector
CENTERS=[(11,22),(33,22),(55,22),(11,48),(33,48)]
MOUNTS=[(3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5)]
BLACKS=[[22,44],[22,44],[0,44],[0,44],[0,22]]
PRINT_QTY={'white_short':15,'black_left':4,'black_right':6,'module_frame_r2':5,'white_keeper':5,'black_keeper':5,'lower_spacer':20}
audit={'software':'FreeCAD 1.1 native OpenCascade BRep CLI','units':'mm','physical_tested':False,'parts':{}}
shapes={}
def box(x,y,z,dx,dy,dz):return Part.makeBox(dx,dy,dz,V(x,y,z))
def read(name):
 s=Part.Shape();s.read(str(ROOT/(name+'.step')));assert s.isValid() and s.isClosed(),name
 return s
def bounds(s):
 b=s.BoundBox;return {'min':[b.XMin,b.YMin,b.ZMin],'max':[b.XMax,b.YMax,b.ZMax],'size':[b.XLength,b.YLength,b.ZLength]}
def export(name,s):
 assert s.isValid() and s.isClosed() and len(s.Solids)==1,(name,len(s.Solids))
 doc=App.newDocument(name);o=doc.addObject('PartDesign::Feature','FinalBRep');o.Label=name;o.Shape=s
 doc.recompute();doc.saveAs(str(OUT/(name+'.FCStd')));s.exportStep(str(OUT/(name+'.step')))
 mesh=MeshPart.meshFromShape(Shape=s,LinearDeflection=.02,AngularDeflection=.15,Relative=False)
 assert mesh.isSolid(),('not_closed_mesh',name)
 mesh.write(str(OUT/(name+'.stl')))
 again=Part.Shape();again.read(str(OUT/(name+'.step')))
 assert again.isValid() and again.isClosed() and abs(again.Volume-s.Volume)<.005
 for x,y in zip(bounds(s)['size'],bounds(again)['size']):assert abs(x-y)<.005
 report={'valid':True,'closed_solid':True,'solid_count':len(s.Solids),'volume_mm3':s.Volume,'bbox_mm':bounds(s),'step_reopen_passed':True,'mesh_closed':True,'facets':mesh.CountFacets}
 if name in PRINT_QTY:
  # White top down; black cap top down; frame and keepers as native, shifted to bed.
  pm=Mesh.Mesh(mesh)
  if name in ('white_short','black_left','black_right','white_keeper','black_keeper'):
   t=App.Matrix();t.rotateX(math.pi);pm.transform(t)
  b=pm.BoundBox;pm.translate(-b.XMin,-b.YMin,-b.ZMin)
  filename=name+'_print.stl';pm.write(str(PRINT/filename))
  report.update(quantity=PRINT_QTY[name],print_file=filename,print_orientation='cap-or-rail-top-down' if name in ('white_short','black_left','black_right','white_keeper','black_keeper') else 'base-down')
 audit['parts'][name]=report;shapes[name]=s;App.closeDocument(doc.Name)
 print('PART_VALID_REOPEN_CLOSED',name,flush=True)

for name in ('white_short','black_left','black_right','module_frame_r2','white_keeper','black_keeper','pcb_proxy','switch_housing_proxy','stem_proxy'):
 s=read(name)
 if name=='white_short':
  for x in (-10.5,8.5):s=s.cut(box(x,44,-6,2,14.01,12)).removeSplitter()
 if name in ('black_left','black_right'):
  # The 3 mm lever is thinner than the 3.4 mm open pivot bore: a real
  # upper arch is needed to join both sides, not a disconnected rear sliver.
  s=s.fuse(box(-3,68,3,6,4,1.5)).removeSplitter()
  s=s.cut(Part.makeCylinder(1.7,6,V(-3,70,1.5),V(1,0,0))).removeSplitter()
 if name=='pcb_proxy':
  for x,y in CENTERS:s=s.cut(Part.makeCylinder(2.1,2,V(x,y,-.2))).removeSplitter()
 if name=='module_frame_r2':
  for x,y in MOUNTS:s=s.cut(Part.makeCylinder(1.6,40,V(x,y,-5))).removeSplitter()
  # Old side stops clash with screw heads. Put stops below the solid front lip;
  # create screwdriver/head clearance without changing PCB mounting locations.
  for x in (11,33,55):s=s.cut(box(x+9,2,1.5,1.2,2,10)).removeSplitter()
  for x in (11,33,55):s=s.fuse(box(x-1.5,.2,1.5,3,1.2,10)).removeSplitter()
  for x,y in MOUNTS:s=s.cut(Part.makeCylinder(3,2.2,V(x,y,1.5))).removeSplitter()
 export(name,s)
for name,dims in {'header_proxy':(15.24,5.08,8.5),'plug_proxy':(15.5,5.5,8.5),'resistor_proxy':(6.3,2.5,2.5),'diode_proxy':(4.5,2,2)}.items():
 x,y,z=dims;export(name,box(-x/2,-y/2,0,x,y,z))
spacer=box(-2.75,-2.75,0,5.5,5.5,5).cut(Part.makeCylinder(1.6,5,V(0,0,0))).removeSplitter();export('lower_spacer',spacer)
base=box(0,0,0,330,78,3)
for m in range(5):
 for x,y in MOUNTS:base=base.cut(Part.makeCylinder(1.6,3,V(x+66*m,y,0)))
export('base_reference',base.removeSplitter())
export('bolt_m3x20_proxy',Part.makeCylinder(1.5,20,V(0,0,-20)).fuse(Part.makeCylinder(2.75,2,V(0,0,0))).removeSplitter())
export('nut_m3_proxy',Part.makeCylinder(2.75,2.4,V(0,0,0)).cut(Part.makeCylinder(1.6,2.4,V(0,0,0))).removeSplitter())
export('rubber_foot_proxy',box(0,0,0,10,10,6))
# Fit coupons cover plate openings, saddle and clip fit before a full print.
coupon=box(0,0,0,62,20,1.5)
for i,size in enumerate((14.0,14.1,14.2)):
 coupon=coupon.cut(box(2+20*i,3,-.1,size,size,2))
export('plate_fit_coupon',coupon.removeSplitter())

manifest=[{'part':name,'quantity':PRINT_QTY[name],'file':audit['parts'][name]['print_file'],'material':'PLA','support_candidate':name in ('black_left','black_right','module_frame_r2'),'physical_fit_verified':False} for name in PRINT_QTY]
(PRINT/'print_manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
instances=[]
def add(part,x,y,z,kind=None,m=None):instances.append({'part':part,'x':x,'y':y,'z':z,'kind':kind,'module':m,'name':part+'_'+str(len(instances)+1)})
add('base_reference',0,0,-3)
for m in range(5):
 dx=66*m
 for name,z in [('module_frame_r2',10.1),('pcb_proxy',5),('white_keeper',31.4),('black_keeper',37.4)]:add(name,dx,0,z,m=m)
 add('header_proxy',dx+55.00116,61.00064,6.6,m=m);add('plug_proxy',dx+55.00116,61.00064,15.1,m=m)
 # Only one PCB fits global pullups.
 if m==0:
  for x in (8,20,32,44,56):add('resistor_proxy',dx+x,8,6.8,m=m)
 for x,y in ((11,35),(33,35),(55,35),(11,59),(33,59)):add('diode_proxy',dx+x,y,7.1,m=m)
 for x,y in MOUNTS:
  add('lower_spacer',dx+x,y,0,m=m);add('bolt_m3x20_proxy',dx+x,y,11.6,m=m);add('nut_m3_proxy',dx+x,y,-5.4,m=m)
 for k,(x,y) in enumerate(CENTERS):
  add('switch_housing_proxy',dx+x,y,6.6,m=m);add('stem_proxy',dx+x,y,17.8,'stem_white' if k<3 else 'stem_black',m)
  add('white_short' if k<3 else ('black_right' if BLACKS[m][k-3]-x>0 else 'black_left'),dx+x,0,26.6 if k<3 else 32.6,'white' if k<3 else 'black',m)
for x,y in ((8,8),(312,8),(8,60),(312,60)):add('rubber_foot_proxy',x,y,-9)

def key_angle(kind):
 arm,gap=(41.8,4.99) if kind=='white' else (13.5,1.49);lo,hi=0,.3
 for _ in range(60):
  q=(lo+hi)/2
  if arm*math.tan(q)+1.5*(1/math.cos(q)-1)<gap:lo=q
  else:hi=q
 return (lo+hi)/2
def compress(kind,q):
 b,d=(20,6.5) if kind=='white' else (22,12.5)
 return b*math.sin(q)-d*(1-math.cos(q))+(b*(1-math.cos(q))+d*math.sin(q)+2)*math.tan(q)
def placed(p,pose):
 s=shapes[p['part']].copy();kind=p['kind'];z=p['z'];y=p['y'];q=0
 if kind in ('white','black','stem_white','stem_black'):
  k=kind.removeprefix('stem_')
  parity=int(round((p['x']-11)/22))%2==0
  pressed=pose=='all_pressed' or pose=='white_only' and k=='white' or pose=='black_only' and k=='black' or pose=='alternating' and parity
  if pressed:q=key_angle(k)
  if kind.startswith('stem_'):z-=compress(k,q)
  else:
   pivot=42 if k=='white' else 70
   s.rotate(V(0,pivot,1.5),V(1,0,0),math.degrees(q))
 s.translate(V(p['x'],y,z));return s
audit['travel']={k:{'angle_deg':math.degrees(key_angle(k)),'compression_at_stem_edge_mm':compress(k,key_angle(k)),'pretravel_max_mm':2.2,'total_travel_min_mm':3.3} for k in ('white','black')}
for v in audit['travel'].values():assert 2.2<v['compression_at_stem_edge_mm']<3.3
audit['poses']={}
for pose in ('rest','all_pressed','white_only','black_only','alternating'):
 solids=[placed(p,pose) for p in instances];hits=[];tested=0
 for a,b in itertools.combinations(range(len(solids)),2):
  if not solids[a].BoundBox.intersect(solids[b].BoundBox):continue
  tested+=1;common=solids[a].common(solids[b]);vol=common.Volume
  if vol>1e-5:hits.append({'a':instances[a]['name'],'b':instances[b]['name'],'volume_mm3':vol})
 audit['poses'][pose]={'interference_count':len(hits),'hits':hits,'broadphase_candidates':tested,'components':len(instances)}
 print('POSE',pose,json.dumps(audit['poses'][pose]),flush=True)
 (OUT/'native_audit.json').write_text(json.dumps(audit,indent=2),encoding='utf-8')
 if pose=='rest':
  doc=App.newDocument('Piano25_v3_final')
  for p,s in zip(instances,solids):
   obj=doc.addObject('PartDesign::Feature',p['name']);obj.Label=p['name'];obj.Shape=s
  doc.recompute();doc.saveAs(str(OUT/'piano25_rest.FCStd'))
  assembly=Part.makeCompound(solids);assembly.exportStep(str(OUT/'piano25_rest.step'))
  audit['assembly_bbox_mm']=bounds(assembly);audit['component_count']=len(instances)
  App.closeDocument(doc.Name)
  (OUT/'instances.json').write_text(json.dumps(instances,indent=2),encoding='utf-8')
audit['nominal_interference_passed']=all(v['interference_count']==0 for v in audit['poses'].values())
(OUT/'native_audit.json').write_text(json.dumps(audit,indent=2),encoding='utf-8')
print('FINAL_NATIVE_AUDIT',audit['nominal_interference_passed'],flush=True)
