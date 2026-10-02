import FreeCAD as A,Part,MeshPart,json
from pathlib import Path
V=A.Vector;P=Path('E:/FPGA_CAD/Piano25_Acompact_v002/cad');O=P/'print_packet';O.mkdir(exist_ok=True)
d=A.openDocument(str(P/'Piano25_A_mechanism_v002.FCStd'));by={o.Name:o for o in d.Objects}
keys=json.loads((P/'key_mechanism.json').read_text());groups={}
black_boundaries=[1,2,4,5,6,8,9,11,12,13]
for k in keys:
 if k['black']:g='black_key'
 else:
  i=round((k['x']-17.5)/19)
  g='white_'+('L' if i in black_boundaries else '')+('R' if i+1 in black_boundaries else '')
  if g=='white_':g='white_full'
 groups.setdefault(g,[]).append(k['name'])
manifest=[]
for part,names in list(groups.items())+[(f'tray_{i}',[f'tray_{i}']) for i in range(3)]+[(f'rear_lid_{i}',[f'rear_lid_{i}']) for i in range(3)]:
 s=by[names[0]].Shape.copy()
 if part.startswith(('white','black','rear_lid')):s.rotate(V(0,0,0),V(1,0,0),180)
 b=s.BoundBox;s.translate(V(-b.XMin,-b.YMin,-b.ZMin))
 assert s.isValid() and len(s.Solids)==1
 mesh=MeshPart.meshFromShape(Shape=s,LinearDeflection=.04,AngularDeflection=.16,Relative=False)
 assert mesh.isSolid(),part
 mesh.write(str(O/(part+'.stl')));s.exportStep(str(O/(part+'.step')))
 back=Part.Shape();back.read(str(O/(part+'.step')));assert back.isValid() and abs(back.Volume-s.Volume)<.01
 manifest.append(dict(part=part,file=part+'.stl',quantity=len(names),members=names,support_candidate=part=='black_key',bounds_mm=[s.BoundBox.XLength,s.BoundBox.YLength,s.BoundBox.ZLength],orientation='top_face_down' if part.startswith(('white','black','rear_lid')) else 'base_down'))
# A separate small coupon tests the actual printer/rod fit, not a substituted standard.
s=Part.makeBox(36,12,1)
for i,diam in enumerate([3.3,3.4,3.5]):
 s=s.fuse(Part.makeBox(8,12,6,V(2+12*i,0,1)))
 s=s.cut(Part.makeCylinder(diam/2,14,V(6+12*i,-1,4),V(0,1,0)))
s=s.removeSplitter();assert s.isValid() and len(s.Solids)==1
mesh=MeshPart.meshFromShape(Shape=s,LinearDeflection=.04,AngularDeflection=.16,Relative=False);assert mesh.isSolid()
mesh.write(str(O/'shaft_fit_coupon_optional.stl'))
(O/'print_manifest.json').write_text(json.dumps(manifest,indent=2))
print('PASS_PRINT_PACKET',len(manifest),sum(x['quantity'] for x in manifest),flush=True)
