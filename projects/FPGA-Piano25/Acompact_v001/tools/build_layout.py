"""A compact v001: millimetre BRep layout, NOT printable manufacturing release.
Run with FreeCADCmd in an English path. All dimensions below are design inputs;
switch travel, guides/retainers/stops and fasteners remain open design items.
"""
import FreeCAD as A, Part, MeshPart
import json, os, math
from pathlib import Path
O=Path(os.environ.get('PIANO_A_OUT','E:/FPGA_CAD/Piano25_Acompact_v001/cad'))
O.mkdir(parents=True,exist_ok=True)
V=A.Vector
doc=A.newDocument('Piano25_Acompact_layout_v001')
components=[]; audit=[]
def box(x,y,z,w,d,h): return Part.makeBox(w,d,h,V(x,y,z))
def cyl(x,y,z,r,h): return Part.makeCylinder(r,h,V(x,y,z))
def add(name,s,color,kind):
 s=s.removeSplitter()
 assert s.isValid() and s.isClosed() and len(s.Solids)==1,name
 obj=doc.addObject('PartDesign::Feature',name);obj.Shape=s
 obj.addProperty('App::PropertyString','DesignStatus');obj.DesignStatus='LAYOUT_ONLY_NOT_FOR_MANUFACTURE'
 obj.addProperty('App::PropertyString','Role');obj.Role=kind
 mesh=MeshPart.meshFromShape(Shape=s,LinearDeflection=.05,AngularDeflection=.2,Relative=False)
 assert mesh.isSolid(),name
 mesh.write(str(O/(name+'.stl')))
 s.exportStep(str(O/(name+'.step')))
 back=Part.Shape();back.read(str(O/(name+'.step')))
 assert back.isValid() and back.isClosed() and abs(back.Volume-s.Volume)<.01,name
 b=s.BoundBox
 components.append({'name':name,'color':color,'kind':kind,'file':name+'.stl'})
 audit.append({'name':name,'valid':True,'solids':len(s.Solids),'mesh_closed':True,'step_reopen':True,
               'bounds_mm':[b.XMin,b.YMin,b.ZMin,b.XMax,b.YMax,b.ZMax],'volume_mm3':s.Volume})
 return s
# Small panel divisions are explicit. The front seam is not airbrushed away.
add('flat_base_reference',box(0,0,0,301,90,3),'#303337','sheet_base')
for j,(x,w) in enumerate([(0,150.3),(150.7,150.3)]):
 front=box(x,0,3,w,2.4,16).fuse(box(x,0,16.6,w,6.8,2.4))
 add('front_'+str(j),front,'#303337','case')
 add('rear_cover_'+str(j),box(x,70,25.6,w,20,2.4),'#363a3e','cover')
 add('rear_wall_'+str(j),box(x,87.6,3,w,2.4,22.6),'#303337','case')
for j,x in enumerate([0,293.6]):
 side=box(x,6.8,25.6,7.4,63.2,2.4).fuse(box(x if j==0 else x+5,6.8,3,2.4,63.2,25))
 side=side.fuse(box(2.4 if j==0 else 292.5,6.8,17,5 if j==0 else 6.1,63.2,1.8))
 add('side_'+str(j),side,'#303337','case')
for j,(x,y) in enumerate([(12,10),(277,10),(12,73),(277,73)]):
 add('foot_'+str(j),box(x,y,-2,12,7,2),'#17191a','foot')
BLACK=[1,2,4,5,6,8,9,11,12,13]
WHITE_MIDI=[48,50,52,53,55,57,59,60,62,64,65,67,69,71,72]
BLACK_MIDI=[49,51,54,56,58,61,63,66,68,70]
keys=[]; frames=[]; placements=[]
for m in range(3):
 x=12.75+95*m
 pcb=box(x,8,6.9,94.5,72,1.6)
 # Switch pads/holes intentionally not manufactured: no Gerber produced.
 add('pcb_envelope_'+str(m),pcb,'#28664e','pcb')
 frames.append(box(8+95*m,8,16.8,94.4,61,2))
 for k in range(2):
  add('hc165_envelope_'+str(m)+'_'+str(k),box(x+22+18*k,73,8.5,10,6,1.75),'#23272b','ic')
 for k in range(5):
  placements.append({'module':m,'slot':k,'type':'white','x_local':4.75+19*k,'y_local':23,
                     'populated':True,'midi':WHITE_MIDI[5*m+k]})
  boundary=5*m+k+1
  placements.append({'module':m,'slot':k+5,'type':'black','x_local':14.25+19*k,'y_local':44,
                     'populated':boundary in BLACK,'midi':BLACK_MIDI[BLACK.index(boundary)] if boundary in BLACK else None})
for black,indices,midis in [(False,range(15),WHITE_MIDI),(True,BLACK,BLACK_MIDI)]:
 for idx,midi in zip(indices,midis):
  cx=8+19*idx if black else 17.5+19*idx
  top=28 if black else 22
  ys=[42,62] if black else [17,58]
  sy=52 if black else 31
  s=(box(cx-5.25,36,20,10.5,32,8).cut(box(cx-4.05,37.2,19.9,8.1,29.6,5.9))
     if black else box(cx-9.1,8,top-2.2,18.2,60,2.2))
  if not black:
   for boundary in BLACK:
    s=s.cut(box(8+19*boundary-5.75,35.2,19,11.5,34,4))
  # Integral central plunger and two pins are envelope-only design proposals.
  s=s.fuse(cyl(cx,sy,13.5,1.5,top-13.5))
  for yy in ys:s=s.fuse(cyl(cx,yy,12.8,1.8,top-12.8))
  s=s.removeSplitter()
  top_edges=[ed for ed in s.Edges if abs(ed.BoundBox.ZMin-top)<1e-6 and abs(ed.BoundBox.ZMax-top)<1e-6]
  s=s.makeChamfer(.25,top_edges)
  name=('black_' if black else 'white_')+str(midi)
  key=add(name,s,'#23262a' if black else '#eeeade','key')
  keys.append((name,key))
  for m in range(3):
   for yy in ys:
    boss=cyl(cx,yy,14,3.1,4.8).common(box(8+95*m,8,13.9,94.4,61,5))
    if boss.Volume>1e-6:frames[m]=frames[m].fuse(boss)
   for yy in ys:frames[m]=frames[m].cut(cyl(cx,yy,13,2.1,8))
   frames[m]=frames[m].cut(cyl(cx,sy,13,2.2,8))
  # Manufacturer confirmed 6 x 6, H5.0. Actuator diameter is UNKNOWN;
  # this 3mm placeholder is explicitly not a fit specification.
  add('switch_body_'+str(midi),box(cx-3,sy-3,8.5,6,6,3.6),'#6a7073','switch_body')
  add('actuator_envelope_'+str(midi),cyl(cx,sy,12.1,1.5,1.4),'#7e8285','actuator')
for m,f in enumerate(frames):add('guide_envelope_'+str(m),f,'#495159','guide')
doc.recompute();doc.saveAs(str(O/'Piano25_Acompact_layout_v001.FCStd'))
Part.export(doc.Objects,str(O/'Piano25_Acompact_layout_v001.step'))
whole=Part.Shape();whole.read(str(O/'Piano25_Acompact_layout_v001.step'))
assert whole.isValid() and len(whole.Solids)==len(components)
b=whole.BoundBox
assert abs(b.XLength-301)<.01 and abs(b.YLength-90)<.01 and abs(b.ZLength-30)<.01
# Check actual key-to-key clearance at independent sampled translations.
# 0.45 is a clearance envelope only; it is NOT an approved switch stroke.
collisions=[]; comparisons=0
for i,(na,sa) in enumerate(keys):
 for nb,sb in keys[i+1:]:
  if abs(sa.BoundBox.Center.x-sb.BoundBox.Center.x)>25:continue
  for da in [0,-.225,-.45]:
   for db in [0,-.225,-.45]:
    aa=sa.copy();bb=sb.copy();aa.translate(V(0,0,da));bb.translate(V(0,0,db))
    comparisons+=1
    v=aa.common(bb).Volume
    if v>1e-6:collisions.append([na,nb,da,db,v])
assert not collisions,collisions
static_overlaps=[];static_pairs=0
for i,ob in enumerate(doc.Objects):
 for other in doc.Objects[i+1:]:
  if not ob.Shape.BoundBox.intersect(other.Shape.BoundBox):continue
  static_pairs+=1
  overlap=ob.Shape.common(other.Shape).Volume
  if overlap>1e-5:static_overlaps.append([ob.Name,other.Name,overlap])
assert not static_overlaps,static_overlaps
report={'status':'PASS_LAYOUT_GEOMETRY_ONLY','units':'mm','manufacturing_release':False,
 'component_count':len(components),'bbox_mm':[b.XLength,b.YLength,b.ZLength],
 'white_keys':15,'black_keys':10,'pcb_size_mm':[94.5,72,1.6],
 'key_key_sample_pairs':comparisons,'key_key_intersections':collisions,
 'static_bbox_candidate_pairs':static_pairs,'static_overlaps':static_overlaps,
 'sample_travel_mm':[0,.225,.45], 'travel_is_clearance_scenario_not_switch_spec':True,
 'open_items':['switch_travel_and_height_tolerance','actuator_diameter','guide_fit_and_friction',
 'positive_retention','overtravel_stop_and_compliance','fasteners_and_mounts','connector_and_cable_geometry',
 'pcb_routing','physical_ergonomics','quotation'], 'parts':audit}
(O/'audit.json').write_text(json.dumps(report,indent=2),encoding='utf8')
(O/'components.json').write_text(json.dumps(components,indent=2),encoding='utf8')
(O/'switch_placement.json').write_text(json.dumps(placements,indent=2),encoding='utf8')
A.closeDocument(doc.Name)
reopened=A.openDocument(str(O/'Piano25_Acompact_layout_v001.FCStd'))
assert len(reopened.Objects)==len(components)
assert all(o.Shape.isValid() for o in reopened.Objects)
A.closeDocument(reopened.Name)
print('PASS_A_COMPACT_LAYOUT_NATIVE_STEP_REOPEN',len(components),comparisons,flush=True)
