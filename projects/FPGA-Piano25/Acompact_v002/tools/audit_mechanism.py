"""Independently reopen final BRep and STEP; static and sampled-motion checks."""
import FreeCAD as A,Part,json,math
from pathlib import Path
P=Path('E:/FPGA_CAD/Piano25_Acompact_v002/cad');V=A.Vector
d=A.openDocument(str(P/'Piano25_A_mechanism_v002.FCStd'))
obs=list(d.Objects);by={x.Name:x for x in obs}
keys=json.loads((P/'key_mechanism.json').read_text())
def overlap(a,b):
 if not a.BoundBox.intersect(b.BoundBox):return 0
 return a.common(b).Volume
def rotate(s,angle):
 t=s.copy();t.rotate(V(0,77,26.4),V(1,0,0),angle);return t
hits=[];count=0
for i,a in enumerate(obs):
 for b in obs[i+1:]:
  if not a.Shape.BoundBox.intersect(b.Shape.BoundBox):continue
  count+=1;v=overlap(a.Shape,b.Shape)
  if v>1e-5:hits.append([a.Name,b.Name,round(v,6)])
(P/'static_audit.json').write_text(json.dumps(dict(hits=hits,checked_bbox_pairs=count),indent=2))
print('STATIC',len(hits),hits[:30],flush=True)
motions=[];stops=[];upstops=[];mc=0;kc=0
fixed=[o for o in obs if o.Role not in ['key','actuator','wire_envelope']]
for k in keys:
 s=by[k['name']].Shape;theta=k['angle_deg']
 for f in [0,.125,.25,.375,.5,.625,.75,.875,1]:
  moved=rotate(s,theta*f)
  for o in fixed:
   if not moved.BoundBox.intersect(o.Shape.BoundBox):continue
   mc+=1;v=overlap(moved,o.Shape)
   if v>1e-5:motions.append([k['name'],f,o.Name,round(v,6)])
 end=rotate(s,theta+.25)
 stop=by['stop_screw_'+str(k['midi'])].Shape
 stops.append(dict(key=k['name'],at_stop_distance_mm=rotate(s,theta).distToShape(stop)[0],overtravel_collision_mm3=overlap(end,stop)))
 lifted=rotate(s,-.25)
 upstops.append(dict(key=k['name'],rest_stop_collision_mm3=sum(overlap(lifted,by['tray_'+str(i)].Shape) for i in range(3))))
for i,ka in enumerate(keys):
 for kb in keys[i+1:]:
  if abs(ka['x']-kb['x'])>20:continue
  for fa in [0,.5,1]:
   for fb in [0,.5,1]:
    kc+=1;v=overlap(rotate(by[ka['name']].Shape,ka['angle_deg']*fa),rotate(by[kb['name']].Shape,kb['angle_deg']*fb))
    if v>1e-5:motions.append([ka['name'],fa,kb['name'],fb,round(v,6)])
step=Part.Shape();step.read(str(P/'Piano25_A_mechanism_v002.step'))
valid=all(x.Shape.isValid() and x.Shape.isClosed() and len(x.Shape.Solids)==1 for x in obs)
volume_difference=abs(sum(x.Shape.Volume for x in obs)-step.Volume)
support=[]
for m in range(3):support.append(dict(module=m,pcb_frame_distance=by['pcb_'+str(m)].Shape.distToShape(by['tray_'+str(m)].Shape)[0],frame_base_distance=by['tray_'+str(m)].Shape.distToShape(by['base_sheet'].Shape)[0]))
report=dict(units='mm',components=len(obs),valid_closed_native=valid,step_valid=step.isValid(),step_solids=len(step.Solids),native_step_volume_difference_mm3=volume_difference,static_hits=hits,motion_hits=motions,motion_bbox_pairs=mc,neighbour_key_states=kc,down_stops=stops,up_stops=upstops,board_support_contacts=support,limits='Nominal BRep, discrete rotational samples; no friction, force, tolerance or physical prototype certification.')
(P/'mechanism_audit.json').write_text(json.dumps(report,indent=2))
assert valid and step.isValid() and len(step.Solids)==len(obs) and volume_difference<.02
assert not hits and not motions,(len(hits),len(motions))
assert all(s['at_stop_distance_mm']<.001 and s['overtravel_collision_mm3']>.001 for s in stops)
assert all(s['rest_stop_collision_mm3']>.001 for s in upstops)
assert all(s['pcb_frame_distance']<1e-6 and s['frame_base_distance']<1e-6 for s in support)
print('PASS_INDEPENDENT_MECHANISM_AUDIT',len(obs),mc,kc,flush=True)
