from pathlib import Path
import math,zipfile,xml.etree.ElementTree as ET
from collections import Counter
import FreeCAD as A,Part,Mesh,MeshPart
OUT=Path(__file__).resolve().parent/"mechanical"
OUT.mkdir(parents=True,exist_ok=True)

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
