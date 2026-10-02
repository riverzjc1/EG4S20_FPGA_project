"""Independent read-only review of the SAVED native layout; never rebuilds it.
Output is a review record, not a fabrication approval. Run FreeCADCmd in English path.
"""
import FreeCAD as A, Part, json, os
from pathlib import Path
root=Path(os.environ['PIANO_REVIEW_SOURCE'])
out=Path(os.environ['PIANO_REVIEW_OUTPUT']);out.mkdir(parents=True,exist_ok=True)
d=A.openDocument(str(root/'cad/Piano25_Acompact_layout_v001.FCStd'))
objs=list(d.Objects);by={o.Name:o for o in objs};V=A.Vector
valid=all(o.Shape.isValid() and o.Shape.isClosed() and len(o.Shape.Solids)==1 for o in objs)
step=Part.Shape();step.read(str(root/'cad/Piano25_Acompact_layout_v001.step'))
assert valid and step.isValid() and len(step.Solids)==len(objs)==100
native_volume=sum(o.Shape.Volume for o in objs)
assert abs(native_volume-step.Volume)<.01
keys=[o for o in objs if o.Role=='key']
fixed=[o for o in objs if o.Role in ['guide','case','cover','sheet_base','pcb','ic']]
statics=[];contacts=[]
for i,a in enumerate(objs):
 for b in objs[i+1:]:
  if a.Shape.BoundBox.intersect(b.Shape.BoundBox):
   vol=a.Shape.common(b.Shape).Volume
   if vol>1e-5:statics.append([a.Name,b.Name,vol])
  # All pairs for contact graph: detect nominal touching, not fastening.
  if a.Shape.distToShape(b.Shape)[0]<1e-5:contacts.append([a.Name,b.Name])
clearance=[]
for disp in [-.225,-.45,-1.1,-1.3,1,3,6,10]:
 hits=[]
 for k in keys:
  s=k.Shape.copy();s.translate(V(0,0,disp))
  for ob in fixed:
   if not s.BoundBox.intersect(ob.Shape.BoundBox):continue
   vol=s.common(ob.Shape).Volume
   if vol>1e-5:hits.append([k.Name,ob.Name,round(vol,6)])
 clearance.append({'key_displacement_z_mm':disp,'hits':hits})
floating=[]
for ob in objs:
 if ob.Role not in ['guide','pcb']:continue
 touching=[p[1] if p[0]==ob.Name else p[0] for p in contacts if ob.Name in p]
 supports=[x for x in objs if x.Role in ['case','cover','sheet_base']]
 near=sorted([(round(ob.Shape.distToShape(x.Shape)[0],6),x.Name) for x in supports])
 floating.append({'part':ob.Name,'nominal_touching_parts':touching,'nearest_case_or_base':near[0],
                  'has_modeled_fastener':False})
report={'conclusion':'INCOMPLETE_MECHANICAL_DESIGN_NOT_BUILDABLE_AS_MODELED',
 'source':'saved FCStd and STEP, no regeneration','units':'mm','component_count':len(objs),
 'valid_closed_native_solids':valid,'native_step_volume_difference_mm3':native_volume-step.Volume,
 'bbox_mm':[step.BoundBox.XLength,step.BoundBox.YLength,step.BoundBox.ZLength],
 'static_all_pairs_tested':len(objs)*(len(objs)-1)//2,'static_overlaps':statics,
 'guide_and_pcb_supports':floating,'key_vs_fixed_scenarios':clearance,
 'scenario_limitations':['all 25 keys moved separately against fixed geometry; switch internals excluded',
 'upward samples do not prove full continuous removal path; no modeled positive retention exists',
 'downward overtravel scenarios are diagnostic geometry, not permitted switch travel',
 'friction, force, tolerances, fasteners and cables are not modeled'],
 'missing_design':['positive key retention','validated guide fit','switch travel and overtravel specification',
 'switch protection stop','PCB and guide mounts','case fasteners','connector and wiring','PCB copper/holes'],
 'pcb_edge_example_assumptions':{'right_black_slot_center_x_mm':90.25,'board_width_mm':94.5,
 'pin_half_pitch_x_mm':3.25,'assumed_pad_diameter_mm':1.7,'calculated_copper_edge_mm':.15,
 'status':'conditional estimate only; rotate footprint or revise layout before DRC'},
 'budget_status':'conditional allowances, not confirmed complete quote'}
(out/'saved_model_review.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
A.closeDocument(d.Name)
print('PASS_READ_ONLY_REVIEW_EXECUTED; DESIGN_INCOMPLETE',flush=True)
print(json.dumps({'components':len(objs),'static_overlaps':len(statics),
 'key_fixed_hits_by_displacement':{x['key_displacement_z_mm']:len(x['hits']) for x in clearance},
 'supports':floating},ensure_ascii=False),flush=True)
