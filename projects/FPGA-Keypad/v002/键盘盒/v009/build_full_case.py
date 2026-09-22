"""v009 fully covered PCB / three-piece serviceable case.
User confirmed standard DSA MX 1U caps, approximately 18 mm square, and Kailh CPG1511F01S04.
"""
from pathlib import Path
import json,math,hashlib
import FreeCAD as A,Part
from cad_utils import box,cyl,hexagon,assert_clear,topo,export_part,OUT
HERE=Path(__file__).resolve().parent
PCB_HOLES=[(x,y) for x in (-43.,43.) for y in (-10.,10.)]
CASE_HOLES=[(-43.,19.),(43.,-19.)]
KEY_X=[-28.575,-9.525,9.525,28.575]
def rounded(w,h,r,z0,z1):
    q=box(-w/2+r,w/2-r,-h/2,h/2,z0,z1).fuse(box(-w/2,w/2,-h/2+r,h/2-r,z0,z1))
    for x in (-w/2+r,w/2-r):
        for y in (-h/2+r,h/2-r):q=q.fuse(cyl(x,y,r,z0,z1))
    return q.removeSplitter()

# Carrier is assembled on the bench with the PCB before it enters the case.
carrier=box(-46,46,-13,13,7.5,11.5).cut(box(-37,37,-11,11,7,12))
carrier=carrier.cut(box(-10,10,-14,-10.5,7,12))
tab_boxes=[]
for x,y in CASE_HOLES:
    lo=(10,22.5) if y>0 else (-22.5,-10)
    hi=(14.8,22.5) if y>0 else (-22.5,-14.8)
    carrier=carrier.fuse(box(x-4,x+4,*lo,7.5,11.5))
    carrier=carrier.fuse(box(x-4,x+4,*hi,11.5,14.5))
    tab_boxes.append((x-4,x+4,*lo))
for x,y in PCB_HOLES:carrier=carrier.cut(cyl(x,y,1.6,7,12))
for x,y in CASE_HOLES:carrier=carrier.cut(cyl(x,y,1.6,7,15))
carrier=carrier.removeSplitter()

# Rounded tray. Its two internal bosses carry the case screws and clamp the carrier.
tray=rounded(100,48,4,-4,14.5).cut(rounded(95.6,43.6,1.8,0,15))
for x,y in CASE_HOLES:tray=tray.fuse(cyl(x,y,4.5,-.5,7.5))
for x in (-19.05,19.05):
    for y in (-12,12):tray=tray.fuse(box(x-1.25,x+1.25,y-1,y+1,0,7.5))
for x0,x1,y0,y1 in tab_boxes:tray=tray.cut(box(x0-.6,x1+.6,y0-.6,y1+.6,7.5,15))
for x,y in CASE_HOLES:
    tray=tray.cut(cyl(x,y,1.6,-5,8))
    tray=tray.cut(cyl(x,y,3.5,-5,-.5))
# The front port leaves the connector plug accessible; board edges are behind walls.
tray=tray.cut(box(-10,10,-25,-20,3,12.4)).removeSplitter()

# Top cover: no structural MX snap fit. Clearance follows the documented housing envelope.
cover=rounded(100,48,4,14.5,17.5)
top_edges=[e for e in cover.Edges if abs(e.BoundBox.ZMin-17.5)<1e-6 and abs(e.BoundBox.ZMax-17.5)<1e-6]
cover=cover.makeFillet(.8,top_edges)
for x in KEY_X:cover=cover.cut(box(x-8.3,x+8.3,-8.3,8.3,14,18))
for x,y in CASE_HOLES:cover=cover.cut(cyl(x,y,1.6,13,19))
# Hidden screw-head clearance; ordinary M2x8 PCB screws remain independently accessible.
for x,y in PCB_HOLES:cover=cover.cut(cyl(x,y,2.6,14,15.8))
# Four generous locating stops: no continuous tight skirt, no snap retention.
for x in (-46.3,46.3):cover=cover.fuse(box(x-.7,x+.7,-2,2,13.7,14.6))
for y in (-20.2,20.2):cover=cover.fuse(box(-2,2,y-.8,y+.8,13,14.6))
cover=cover.removeSplitter()

pcb=box(-47,47,-14,14,11.5,13.1)
for x,y in PCB_HOLES:pcb=pcb.cut(cyl(x,y,1.4,11,14))
parts={'tray':tray,'carrier':carrier,'cover':cover}
for name,q in parts.items():assert q.isValid() and len(q.Solids)==1,(name,len(q.Solids))
contacts=[]
for a,b in [('tray','carrier'),('tray','cover'),('carrier','cover')]:
    contacts.append({'pair':[a,b],'intersection_mm3':assert_clear(parts[a],parts[b])})
for name,q in parts.items():assert_clear(q,pcb)

envs=json.loads((HERE.parent/'v003/glue_open_base/verification.json').read_text())['envelopes']
component_checks=[]
for e in envs:
    q=box(*e['aabb_mm'])
    component_checks.append({'name':e['name'],'intersections_mm3':{name:assert_clear(sh,q) for name,sh in parts.items()}})
for x in KEY_X:
    # Complete known 15.6 mm housing envelope, not a presumed keycap envelope.
    q=box(x-7.8,x+7.8,-7.8,7.8,13.1,30)
    for sh in parts.values():assert_clear(sh,q)
plug_path=box(-7,7,-40,1.1,4.5,11.49)
for sh in parts.values():assert_clear(sh,plug_path)

hardware=[]
for x,y in PCB_HOLES:
    shaft=cyl(x,y,1,5.1,13.1);head=cyl(x,y,1.9,13.1,15.1);nut=hexagon(x,y,4,5.9,7.5)
    for sh in parts.values():
        for hw in (shaft,head,nut):assert_clear(sh,hw)
    assert_clear(carrier,cyl(x,y,3.5,-10,7.499))
    hardware.append({'role':'PCB','xy':[x,y],'size':'M2x8','nominal_engagement_mm':1.6,'tip_protrusion_mm':.8})
for x,y in CASE_HOLES:
    shaft=cyl(x,y,1,-2.5,17.5);head=cyl(x,y,1.9,17.5,19.5);nut=hexagon(x,y,4,-2.1,-.5)
    for sh in parts.values():
        for hw in (shaft,head,nut):assert_clear(sh,hw)
    assert_clear(tray,cyl(x,y,3.4,-15,-.501))
    hardware.append({'role':'case','xy':[x,y],'size':'M2x20','nominal_engagement_mm':1.6,
        'tip_protrusion_mm':.4,'nut_recess_below_contact_plane_mm':1.9})

# The PCB and its fixing hardware move as one module with the carrier.
module_parts=[carrier,pcb]+[box(x-7.8,x+7.8,-7.8,7.8,13.1,30) for x in KEY_X]
for e in envs:module_parts.append(box(*e['aabb_mm']))
for x,y in PCB_HOLES:
    module_parts += [cyl(x,y,1,5.1,13.1),cyl(x,y,1.9,13.1,15.1),hexagon(x,y,4,5.9,7.5)]
module=Part.makeCompound(module_parts)
for dz in (.1,1,3,6,12,25):
    q=module.copy();q.translate(A.Vector(0,0,dz));assert_clear(tray,q)
# Top cover removal is checked with keycaps removed.
for dz in (.1,1,3,6,12,25):
    q=cover.copy();q.translate(A.Vector(0,0,dz));assert_clear(module,q);assert_clear(tray,q)

# Conditional standard-cap envelope: the skirt stays at/above the normal plate
# plane at full travel. This is a documented inference, not a measured cap fit.
cap_checks=[]
for x in KEY_X:
    motion=box(x-9.25,x+9.25,-9.25,9.25,18.1,29.0)
    cap_checks.append({name:assert_clear(sh,motion) for name,sh in parts.items()})

doc=A.newDocument('FullCover_v009')
for name,q in list(parts.items())+[('PCB_REFERENCE',pcb)]:
    ob=doc.addObject('PartDesign::Feature',name);ob.Shape=q
doc.recompute();doc.saveAs(str(OUT/'FullCover_v009.FCStd'));A.closeDocument(doc.Name)
re=A.openDocument(str(OUT/'FullCover_v009.FCStd'))
assert all(re.getObject(n).Shape.isValid() for n in parts);A.closeDocument(re.Name)
print_shapes={}
for name,q in parts.items():
    p=q.copy()
    if name=='cover':p.rotate(A.Vector(),A.Vector(1,0,0),180)
    bb=p.BoundBox;p.translate(A.Vector(-bb.XMin,-bb.YMin,-bb.ZMin));print_shapes[name]=p
exports={name:export_part(name.title()+'_v009',parts[name],p) for name,p in print_shapes.items()}
render={}
for name,q in list(parts.items())+[('pcb',pcb)]:
    _,v,f=topo(q);render[name]={'vertices':v,'triangles':f}
(OUT/'render_geometry.json').write_text(json.dumps(render),encoding='utf-8')
report={'version':'v009','units':'mm','pcb_mm':[94,28,1.6],'pcb_holes_xy':PCB_HOLES,'key_pitch_mm':19.05,
    'case_outline_mm':[100,48],'case_shell_z_mm':[-4,17.5],'outside_corner_radius_mm':4,
    'window_mm':[16.6,16.6],'window_basis':'CONFIRMED 15.6mm housing + design clearance .5mm per side; cover is not an MX clip plate',
    'top_above_pcb_mm':4.4,'keycap_type':'CONFIRMED by user: DSA MX 1U; seller approximate base 18mm square',
    'switch':'CONFIRMED CPG1511F01S04; local manufacturer PDF pages 1,10,11',
    'switch_max_travel_mm':3.9,'standard_plate_top_above_pcb_mm':5.0,
    'keycap_travel_clearance':{'status':'INFERRED conditional PASS','assumption':'standard compatible cap skirt at or above PCB+5mm at full travel; exact skirt bottom unmeasured',
        'nominal_base_mm':18,'checked_base_mm':18.5,'checked_adjacent_gap_mm':.55,'cover_vertical_clearance_mm':.6,'checks':cap_checks},
    'keycap_removal':'Remove keycaps before lifting top cover; do not pull soldered switches.',
    'parts':exports,'assembly_collisions':contacts,'component_checks':component_checks,'hardware':hardware,
    'pcb_insertion_path':'PASS sampled 0.1..25mm vertical lift; known components and PCB hardware included',
    'top_removal_path':'PASS with keycaps removed; not validated with keycaps fitted',
    'tool_access':'7mm nut access counterbores; checked 6.8mm cylindrical tool envelope; actual tool UNKNOWN',
    'manufacturing_release':False,'physical_test':'UNKNOWN','strength_test':'UNKNOWN',
    'pcb_release':'v007 native EDA/DRC/Gerber still pending; mechanical PCB contract unchanged',
    'source_hashes':{str(HERE.parent/'v008/build_enclosure.py'):hashlib.sha256((HERE.parent/'v008/build_enclosure.py').read_bytes()).hexdigest()}}
(OUT/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'exports':exports,'assembly_collisions':0,'keycap_fit':'standard DSA envelope conditional PASS','manufacturing_release':False},ensure_ascii=False))
