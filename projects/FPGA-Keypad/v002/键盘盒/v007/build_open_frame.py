"""Versioned mechanical candidate. Run with FreeCAD's bundled python.exe.
Source references are read only. All dimensions are millimetres.
"""
from pathlib import Path
import json, math, hashlib, zipfile, xml.etree.ElementTree as ET
from collections import Counter
import FreeCAD as App
import Part, Mesh, MeshPart

OUT = Path(__file__).resolve().parent / 'mechanical'
OUT.mkdir(parents=True, exist_ok=True)
ROOT = Path(__file__).resolve().parents[4]
HOLES = [(x,y) for x in (-43.,43.) for y in (-10.,10.)]
SWITCH_X = [-28.575,-9.525,9.525,28.575]
P = {'units':'mm','pcb_xy':[94.,28.], 'pcb_thickness':1.6,
     'pcb_bottom_z':11.5,'base_xy':[100.,36.], 'frame_thickness':4.,
     'pcb_hole_diameter':2.8,'base_hole_diameter':3.2,
     'mount_holes_xy':HOLES,'switch_pitch':19.05,
     'screw_length':8.,'screw_head_diameter':3.8,'screw_head_height':2.,
     'nut_af':4.,'nut_thickness':1.6}

def box(x0,x1,y0,y1,z0,z1):
    return Part.makeBox(x1-x0,y1-y0,z1-z0,App.Vector(x0,y0,z0))
def cylinder(x,y,r,z0,z1):
    return Part.makeCylinder(r,z1-z0,App.Vector(x,y,z0))
def hexagon(x,y,af,z0,z1):
    r=af/math.sqrt(3)
    pts=[App.Vector(x+r*math.cos(i*math.pi/3),y+r*math.sin(i*math.pi/3),z0) for i in range(6)]
    return Part.Face(Part.makePolygon(pts+[pts[0]])).extrude(App.Vector(0,0,z1-z0))
def volume_common(a,b):
    return a.common(b).Volume

# Open frame: PCB bears on a flat frame, ordinary nuts sit beneath it.
frame = box(-50,50,-18,18,7.5,11.5).cut(box(-37,37,-11,11,7,12))
# A 20 mm wide connector access gap leaves the JST and wire exit exposed.
frame = frame.cut(box(-10,10,-19,-10.5,7,12))
# Two end feet and three intermediate feet support the long rails.
feet = [box(-50,-47,-18,18,0,8),box(47,50,-18,18,0,8),
        box(-3,3,14,18,0,8),box(-22,-16,-18,-14,0,8),box(16,22,-18,-14,0,8)]
for foot in feet: frame=frame.fuse(foot)
for x,y in HOLES: frame=frame.cut(cylinder(x,y,1.6,7,12))
frame=frame.removeSplitter()
assert frame.isValid() and len(frame.Solids)==1 and frame.Volume>0

pcb=box(-47,47,-14,14,11.5,13.1)
for x,y in HOLES: pcb=pcb.cut(cylinder(x,y,1.4,11,14))
assert pcb.isValid() and volume_common(frame,pcb)<1e-7

old_path=ROOT/'Projects/FPGA-Keypad/working/v003/glue_open_base/verification.json'
old=json.loads(old_path.read_text(encoding='utf-8'))
component_checks=[]
for env in old['envelopes']:
    e=box(*env['aabb_mm'])
    v=volume_common(frame,e)
    component_checks.append({'name':env['name'],'intersection_mm3':v,'source':'v003 project design envelope, not measured hardware'})
    assert v<1e-7,(env['name'],v)

hardware_checks=[]
for x,y in HOLES:
    # 8 mm measured from under the head. Four mm of plastic, 1.6 mm PCB.
    shaft=cylinder(x,y,1.,5.1,13.1)
    head=cylinder(x,y,1.9,13.1,15.1)
    nut=hexagon(x,y,4.,5.9,7.5)
    path=hexagon(x,y,4.,-5,7.5)
    tool=cylinder(x,y,3.5,-5,7.499) # stated 7 mm diameter access envelope
    gaps=[]
    for sx in SWITCH_X:
        # 15.6 mm complete housing width, deliberately rectangular envelope.
        body=box(sx-7.8,sx+7.8,-7.8,7.8,13.1,30)
        gaps.append(head.distToShape(body)[0])
    hc={'xy_mm':[x,y], 'shaft_vs_frame_mm3':volume_common(frame,shaft),
        'nut_vs_frame_mm3':volume_common(frame,nut),
        'nut_insertion_path_vs_frame_mm3':volume_common(frame,path),
        'under_nut_7mm_tool_envelope_vs_frame_mm3':volume_common(frame,tool),
        'head_to_housing_envelope_min_gap_mm':min(gaps),
        'pcb_hole_to_edge_mm':2.6, 'nut_engagement_nominal_mm':1.6,
        'screw_tip_beyond_nut_mm':0.8}
    assert all(hc[k]<1e-7 for k in ['shaft_vs_frame_mm3','nut_vs_frame_mm3','nut_insertion_path_vs_frame_mm3','under_nut_7mm_tool_envelope_vs_frame_mm3'])
    hardware_checks.append(hc)

doc=App.newDocument('FPGA_Keypad_v007')
ob=doc.addObject('PartDesign::Feature','OpenFrame')
ob.Label='v007 open frame / mm / PCB 94 x 28 only'; ob.Shape=frame
board=doc.addObject('PartDesign::Feature','PCB_REFERENCE')
board.Label='REFERENCE: 94 x 28 x 1.6 PCB mechanical envelope'; board.Shape=pcb
doc.recompute()
doc.saveAs(str(OUT/'Open_Frame_v007.FCStd'))
frame.exportStep(str(OUT/'Open_Frame_v007.step'))
# Actual STEP reopening in OCCT, rather than checking only file existence.
step_reopened=Part.Shape(); step_reopened.read(str(OUT/'Open_Frame_v007.step'))
assert step_reopened.isValid() and len(step_reopened.Solids)==1
assert abs(step_reopened.Volume-frame.Volume)<1e-5

# Turn frame over for support-free printing: the continuous PCB bearing face
# goes on the print bed and all five feet point upwards.
print_shape=frame.copy()
print_shape.rotate(App.Vector(0,0,0),App.Vector(1,0,0),180)
print_shape.translate(App.Vector(50,18,11.5))
mesh=MeshPart.meshFromShape(Shape=print_shape,LinearDeflection=0.035,AngularDeflection=0.12,Relative=False)
verts,faces=mesh.Topology
verts=[tuple(v) for v in verts];faces=[tuple(f) for f in faces]
def validate_mesh(vs,fs):
    assert vs and fs
    edges=Counter(tuple(sorted((f[i],f[(i+1)%3]))) for f in fs for i in range(3))
    directed=Counter((f[i],f[(i+1)%3]) for f in fs for i in range(3))
    bad=sum(n!=2 for n in edges.values())
    assert bad==0
    assert all(directed[(a,b)]==1 and directed[(b,a)]==1 for a,b in edges)
    assert len(set(tuple(sorted(f)) for f in fs))==len(fs)
    adjacency={i:set() for i in range(len(vs))}
    for a,b in edges: adjacency[a].add(b);adjacency[b].add(a)
    seen={0};todo=[0]
    while todo:
        for j in adjacency[todo.pop()]:
            if j not in seen:seen.add(j);todo.append(j)
    assert len(seen)==len(vs)
    vtot=0
    for a,b,c in fs:
        aa,bb,cc=App.Vector(*vs[a]),App.Vector(*vs[b]),App.Vector(*vs[c])
        assert (bb-aa).cross(cc-aa).Length>1e-9
        vtot+=aa.dot(bb.cross(cc))/6
    assert vtot>0
    bounds=[[min(v[i] for v in vs),max(v[i] for v in vs)] for i in range(3)]
    return {'vertices':len(vs),'triangles':len(fs),'nonmanifold_edges':bad,
            'connected_bodies':1,'positive_volume_mm3':vtot,'bbox_mm':[b-a for a,b in bounds],
            'bounds_mm':bounds,'oriented_edges_pass':True,'degenerate_triangles':0}
mesh_report=validate_mesh(verts,faces)
assert all(abs(a-b)<1e-5 for a,b in zip(mesh_report['bbox_mm'],[100,36,11.5]))
mesh.write(str(OUT/'Open_Frame_v007_mm.stl'))
stl=Mesh.Mesh(str(OUT/'Open_Frame_v007_mm.stl'))
sv,sf=stl.Topology;validate_mesh([tuple(v) for v in sv],[tuple(f) for f in sf])

NS='http://schemas.microsoft.com/3dmanufacturing/core/2015/02'
r=ET.Element('model',{'unit':'millimeter','xmlns':NS})
res=ET.SubElement(r,'resources');obj=ET.SubElement(res,'object',{'id':'1','type':'model','name':'Open_Frame_v007'})
m=ET.SubElement(obj,'mesh');vv=ET.SubElement(m,'vertices');ff=ET.SubElement(m,'triangles')
for v in verts:ET.SubElement(vv,'vertex',{k:format(t,'.9f') for k,t in zip(('x','y','z'),v)})
for f in faces:ET.SubElement(ff,'triangle',{k:str(t) for k,t in zip(('v1','v2','v3'),f)})
ET.SubElement(ET.SubElement(r,'build'),'item',{'objectid':'1'})
mf=OUT/'Open_Frame_v007.3mf'
with zipfile.ZipFile(mf,'w',zipfile.ZIP_DEFLATED) as z:
    z.writestr('[Content_Types].xml','<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/></Types>')
    z.writestr('_rels/.rels','<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/></Relationships>')
    z.writestr('3D/3dmodel.model',ET.tostring(r,encoding='utf-8',xml_declaration=True))
with zipfile.ZipFile(mf) as z:rr=ET.fromstring(z.read('3D/3dmodel.model'))
ns={'m':NS}
assert rr.attrib['unit']=='millimeter'
rv=[tuple(float(v.attrib[k]) for k in ('x','y','z')) for v in rr.findall('.//m:vertex',ns)]
rf=[tuple(int(f.attrib[k]) for k in ('v1','v2','v3')) for f in rr.findall('.//m:triangle',ns)]
reopened_mesh=validate_mesh(rv,rf)
assert abs(reopened_mesh['positive_volume_mm3']-mesh_report['positive_volume_mm3'])<0.001
App.closeDocument(doc.Name)
reopened_doc=App.openDocument(str(OUT/'Open_Frame_v007.FCStd'))
assert reopened_doc.getObject('OpenFrame').Shape.isValid()
App.closeDocument(reopened_doc.Name)

# Nominal tolerance sensitivity, declared scenario rather than actual tolerances.
report={'version':'v007','parameters':P,'solid_valid':True,'solid_count':1,
        'solid_volume_mm3':frame.Volume,'mesh':mesh_report,
        'step_reopened':True,'stl_reopened':True,'three_mf_reopened':True,'fcstd_reopened':True,
        'component_checks':component_checks,'hardware_checks':hardware_checks,
        'support_free_orientation':'3MF already inverted; broad flat PCB support surface on build plate, feet upwards',
        'tolerance_scenario':{'pcb_thickness_mm':[1.4,1.8],'frame_thickness_mm':[3.8,4.2],
          'nut_thickness_mm':[1.4,1.8],'screw_length_mm':[7.8,8.2],
          'minimum_tip_beyond_nut_mm':0.0,'status':'INFERRED sensitivity only; not measured production bounds'},
        'pcb_design_status':'New board required. Mechanical contract only until native EDA DRC and fabrication export pass.',
        'physical_fit':'UNKNOWN - not physically built; bought parts inferred from prior shopping specification',
        'keycaps':'UNKNOWN exact SKU; nominal 19.05mm 1U lateral envelope clears screw heads by at least 3.0mm in X',
        'strength_test':'UNKNOWN - no load testing or FEA claimed',
        'final_assembly_release':False,
        'sha256':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.iterdir() if p.is_file()}}
(OUT/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
(OUT/'render_geometry.json').write_text(json.dumps({'parameters':P,'frame_vertices':verts,'frame_triangles':faces}),encoding='utf-8')
print(json.dumps({'out':str(OUT),'bbox':mesh_report['bbox_mm'],'manifold':True,'solid_valid':True,'exports_reopened':True,'holes':hardware_checks},ensure_ascii=False))
