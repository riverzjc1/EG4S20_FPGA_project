import FreeCAD as A,Part,json,math
from pathlib import Path
P=Path('E:/FPGA_CAD/Piano25_Acompact_v002/cad');V=A.Vector
d=A.openDocument(str(P/'Piano25_A_mechanism_v002.FCStd'));by={o.Name:o for o in d.Objects}
keys=json.loads((P/'key_mechanism.json').read_text());records=[]
shaft=by['shaft_3x300'].Shape
for k in keys:
 s=by[k['name']].Shape.copy();s.translate(V(0,0,1));lift=s.common(shaft).Volume
 sides=[]
 for direction in [-1,1]:
  s=by[k['name']].Shape.copy();s.translate(V(direction,0,0))
  sides.append(sum(s.common(by['tray_'+str(m)].Shape).Volume for m in range(3) if s.BoundBox.intersect(by['tray_'+str(m)].Shape.BoundBox)))
 assert lift>.001 and min(sides)>.001,(k,lift,sides)
 records.append(dict(key=k['name'],vertical_extraction_1mm_collision_mm3=lift,lateral_1mm_collision_mm3=sides))
b=by['base_sheet'].Shape.BoundBox
assert abs(b.XLength-303)<1e-6 and abs(b.YLength-96)<1e-6
body=[o.Shape.BoundBox for o in d.Objects if o.Role!='wire_envelope']
envelope=[min(b.XMin for b in body),min(b.YMin for b in body),min(b.ZMin for b in body),max(b.XMax for b in body),max(b.YMax for b in body),max(b.ZMax for b in body)]
assert all(abs(a-b)<1e-5 for a,b in zip(envelope,[0,0,-4,303,96,37.8])),envelope
(P/'retention_audit.json').write_text(json.dumps(dict(status='PASS',body_bounds_mm=envelope,shaft_nominal_axial_clearance_mm=1,keys=records),indent=2))
print('PASS_RETENTION_AND_BOUNDS',len(records),envelope,flush=True)
