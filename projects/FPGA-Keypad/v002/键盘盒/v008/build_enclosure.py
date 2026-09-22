"""Two-piece semi-enclosed v008; all dimensions mm; sources read only."""
from pathlib import Path
import json, math, hashlib, zipfile, xml.etree.ElementTree as ET
from collections import Counter
import FreeCAD as A, Part, Mesh, MeshPart

HERE=Path(__file__).resolve().parent
OUT=HERE/'mechanical'; OUT.mkdir(parents=True,exist_ok=True)
ROOT=HERE.parents[3]
PCB_HOLES=[(x,y) for x in (-43.,43.) for y in (-10.,10.)]
LID_HOLES=[(-34.,22.),(34.,-22.)]
def box(x0,x1,y0,y1,z0,z1):return Part.makeBox(x1-x0,y1-y0,z1-z0,A.Vector(x0,y0,z0))
def cyl(x,y,r,z0,z1):return Part.makeCylinder(r,z1-z0,A.Vector(x,y,z0))
def hexagon(x,y,af,z0,z1):
    r=af/math.sqrt(3);p=[A.Vector(x+r*math.cos(i*math.pi/3),y+r*math.sin(i*math.pi/3),z0) for i in range(6)]
    return Part.Face(Part.makePolygon(p+[p[0]])).extrude(A.Vector(0,0,z1-z0))
def common(a,b):return a.common(b).Volume
def assert_clear(a,b):
    v=common(a,b);assert v<1e-6,v;return v
def topo(shape):
    m=MeshPart.meshFromShape(Shape=shape,LinearDeflection=0.035,AngularDeflection=0.12,Relative=False)
    v,f=m.Topology;return m,[tuple(q) for q in v],[tuple(q) for q in f]
def mesh_check(v,f):
    edges=Counter(tuple(sorted((q[i],q[(i+1)%3]))) for q in f for i in range(3))
    directed=Counter((q[i],q[(i+1)%3]) for q in f for i in range(3))
    assert all(n==2 for n in edges.values())
    assert all(directed[(a,b)]==directed[(b,a)]==1 for a,b in edges)
    assert len({tuple(sorted(q)) for q in f})==len(f)
    adj={i:set() for i in range(len(v))}
    for a,b in edges:adj[a].add(b);adj[b].add(a)
    seen={0};stack=[0]
    while stack:
        for j in adj[stack.pop()]:
            if j not in seen:seen.add(j);stack.append(j)
    assert len(seen)==len(v)
    volume=0
    for aa,bb,cc in f:
        a,b,c=[A.Vector(*v[i]) for i in (aa,bb,cc)]
        assert (b-a).cross(c-a).Length>1e-9
        volume+=a.dot(b.cross(c))/6
    assert volume>0
    return {'vertices':len(v),'triangles':len(f),'nonmanifold_edges':0,'connected_bodies':1,
            'positive_volume_mm3':volume,'bbox_mm':[max(q[k] for q in v)-min(q[k] for q in v) for k in range(3)]}
def export_part(name,shape,printshape):
    assert shape.isValid() and len(shape.Solids)==1
    step=OUT/(name+'.step');shape.exportStep(str(step));re=Part.Shape();re.read(str(step))
    assert re.isValid() and len(re.Solids)==1 and abs(re.Volume-shape.Volume)<1e-5
    mesh,v,f=topo(printshape);report=mesh_check(v,f)
    stl=OUT/(name+'_mm.stl');mesh.write(str(stl));re=Mesh.Mesh(str(stl));rv,rf=re.Topology
    mesh_check([tuple(q) for q in rv],[tuple(q) for q in rf])
    ns='http://schemas.microsoft.com/3dmanufacturing/core/2015/02'
    root=ET.Element('model',{'unit':'millimeter','xmlns':ns});res=ET.SubElement(root,'resources')
    obj=ET.SubElement(res,'object',{'id':'1','type':'model','name':name});m=ET.SubElement(obj,'mesh')
    vv=ET.SubElement(m,'vertices');ff=ET.SubElement(m,'triangles')
    for q in v:ET.SubElement(vv,'vertex',{k:format(t,'.9f') for k,t in zip(('x','y','z'),q)})
    for q in f:ET.SubElement(ff,'triangle',{k:str(t) for k,t in zip(('v1','v2','v3'),q)})
    ET.SubElement(ET.SubElement(root,'build'),'item',{'objectid':'1'})
    mf=OUT/(name+'.3mf')
    with zipfile.ZipFile(mf,'w',zipfile.ZIP_DEFLATED) as z:
        z.writestr('[Content_Types].xml','<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/></Types>')
        z.writestr('_rels/.rels','<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/></Relationships>')
        z.writestr('3D/3dmodel.model',ET.tostring(root,encoding='utf-8',xml_declaration=True))
    with zipfile.ZipFile(mf) as z:r=ET.fromstring(z.read('3D/3dmodel.model'))
    assert r.attrib['unit']=='millimeter';n={'m':ns}
    rv=[tuple(float(q.attrib[k]) for k in ('x','y','z')) for q in r.findall('.//m:vertex',n)]
    rf=[tuple(int(q.attrib[k]) for k in ('v1','v2','v3')) for q in r.findall('.//m:triangle',n)]
    rr=mesh_check(rv,rf);assert abs(rr['positive_volume_mm3']-report['positive_volume_mm3'])<.001
    report.update({'solid_valid':True,'step_reopened':True,'stl_reopened':True,'three_mf_reopened':True,'units':'mm'})
    return report

# Reuse validated v007 frame geometry and add side walls. PCB interface unchanged.
source=HERE.parent/'v007/mechanical/Open_Frame_v007.step'
body=Part.Shape();body.read(str(source))
# Keep the existing bearing frame; continuous walls replace the old discrete feet.
body=body.common(box(-51,51,-19,19,7.5,12))
walls=box(-50,50,-18,18,0,7.5).cut(box(-47,47,-15,15,-1,8))
walls=walls.cut(box(-10,10,-19,-14,3,8))
body=body.fuse(walls)
# Two diagonal, externally accessible flange joints use the remaining two M2x8 sets.
for x,y in LID_HOLES:
    yr=(15,27) if y>0 else (-27,-15)
    body=body.fuse(box(x-6,x+6,*yr,0,3))
    body=body.cut(cyl(x,y,1.6,-1,4))
body=body.removeSplitter()
print('BODY_BUILT',flush=True)

lid=box(-50,50,-18,18,-4.8,0)
for x,y in LID_HOLES:
    yr=(15,27) if y>0 else (-27,-15)
    lid=lid.fuse(box(x-6,x+6,*yr,-4.8,0))
    lid=lid.cut(cyl(x,y,1.6,-5,1))
    lid=lid.cut(cyl(x,y,2.6,-5,-2.3))
# Loose locating rim. It only aligns the cover; screw preload is carried by flat lands.
rim=box(-46.2,46.2,-14.2,14.2,0,1.5).cut(box(-44.2,44.2,-12.2,12.2,-1,2))
lid=lid.fuse(rim).removeSplitter()
assert body.isValid() and lid.isValid()
assert_clear(body,lid)
print('LID_CLEAR',flush=True)

pcb=box(-47,47,-14,14,11.5,13.1)
for x,y in PCB_HOLES:pcb=pcb.cut(cyl(x,y,1.4,11,14))
assert_clear(body,pcb);assert_clear(lid,pcb)
envs=json.loads((HERE.parent/'v003/glue_open_base/verification.json').read_text())['envelopes']
checks=[]
for e in envs:
    sh=box(*e['aabb_mm'])
    checks.append({'component':e['name'],'body_intersection_mm3':assert_clear(body,sh),'lid_intersection_mm3':assert_clear(lid,sh),
                   'source':'v003 project envelope, not measured purchased hardware'})
print('COMPONENTS_CLEAR',flush=True)
# Explicit clearance for plug insertion along -Y, using the known 14mm-wide envelope.
plug_path=box(-7,7,-40,1.1,4.5,11.49)
assert_clear(body,plug_path);assert_clear(lid,plug_path)

hw=[]
for x,y in PCB_HOLES:
    shaft=cyl(x,y,1,5.1,13.1);nut=hexagon(x,y,4,5.9,7.5)
    assert_clear(body,shaft);assert_clear(lid,shaft);assert_clear(body,nut);assert_clear(lid,nut)
    assert_clear(body,hexagon(x,y,4,-6,7.5)) # cover removed for PCB assembly
    assert_clear(body,cyl(x,y,3.5,-6,7.499))
    hw.append({'joint':'PCB','xy_mm':[x,y],'engagement_mm':1.6,'protrusion_mm':.8,'screw_to_lid_vertical_gap_mm':3.6})
for x,y in LID_HOLES:
    shaft=cyl(x,y,1,-2.3,5.7);head=cyl(x,y,1.9,-4.3,-2.3);nut=hexagon(x,y,4,3,4.6)
    for sh in (body,lid,pcb):
        for h in (shaft,head,nut):assert_clear(sh,h)
    assert_clear(body,cyl(x,y,3.5,3.001,22));assert_clear(pcb,cyl(x,y,3.5,3.001,22))
    assert_clear(lid,cyl(x,y,1.3,-15,-2.301))
    hw.append({'joint':'lid','xy_mm':[x,y],'engagement_mm':1.6,'protrusion_mm':1.1,'head_above_bottom_mm':.5})
# Cover installation/removal is a straight Z motion; sampling supplements the known
# constant cross-section wall/rim geometry. Nuts/screws are removed for this check.
for z in (-20,-10,-5,-2,-1,-.1):
    q=lid.copy();q.translate(A.Vector(0,0,z));assert_clear(body,q)
for z in (.1,1,5,20):
    q=pcb.copy();q.translate(A.Vector(0,0,z));assert_clear(body,q)

doc=A.newDocument('Keypad_SemiClosed_v008')
for name,shape in [('Body',body),('BottomCover',lid),('PCB_REFERENCE',pcb)]:
    ob=doc.addObject('PartDesign::Feature',name);ob.Shape=shape
doc.recompute();fc=OUT/'SemiClosed_v008.FCStd';doc.saveAs(str(fc));A.closeDocument(doc.Name)
re=A.openDocument(str(fc));assert re.getObject('Body').Shape.isValid() and re.getObject('BottomCover').Shape.isValid();A.closeDocument(re.Name)
bp=body.copy();bp.rotate(A.Vector(),A.Vector(1,0,0),180);bp.translate(A.Vector(50,27,11.5))
lp=lid.copy();lp.translate(A.Vector(50,27,4.8))
parts={'body':export_part('Body_v008',body,bp),'lid':export_part('Bottom_Cover_v008',lid,lp)}
for name,bb in [('body',[100,54,11.5]),('lid',[100,54,6.3])]:
    assert all(abs(a-b)<1e-5 for a,b in zip(parts[name]['bbox_mm'],bb))
render={}
for name,shape in [('body',body),('lid',lid),('pcb',pcb)]:
    _,v,f=topo(shape);render[name]={'vertices':v,'triangles':f}
(OUT/'render_geometry.json').write_text(json.dumps(render),encoding='utf-8')
report={'version':'v008','units':'mm','pcb_mm':[94,28,1.6],'pcb_holes_mm':PCB_HOLES,'pcb_holes_diameter_mm':2.8,
    'shell_main_xy_mm':[100,36],'shell_with_ears_xy_mm':[100,54],'assembled_shell_z_mm':[-4.8,11.5],
    'printable_parts':parts,'hardware':hw,'component_checks':checks,'cover_to_body_intersection_mm3':0,
    'cover_rim_side_clearance_mm':.8,'cover_rim_height_mm':1.5,'plug_insertion_path_intersection_mm3':0,
    'front_port_mm':{'width':20,'z_min':3,'z_max':11.5},'fcstd_reopened':True,
    'mounting_hardware_total':'6 x M2x8 + 6 x ordinary M2 nuts (4 PCB joints, 2 cover joints)',
    'print_orientation':'Body inverted; local supports required only below the two external ears. Cover flat bottom on bed.',
    'physical_fit':'UNKNOWN; design dimensions verified, production and purchased parts not measured',
    'strength':'UNKNOWN; no FEA/load test/torque rating claimed',
    'pcb_release':'Unchanged v007 mechanical contract; native EDA revision/DRC/Gerber still pending',
    'final_manufacturing_release':False,
    'source_sha256':{str(source):hashlib.sha256(source.read_bytes()).hexdigest()}}
(OUT/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'parts':parts,'hardware':hw,'component_collisions':0,'fcstd_reopened':True},ensure_ascii=False))
