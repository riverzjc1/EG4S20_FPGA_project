"""Native assembly STEP re-import and finite intermediate motion sampling."""
import FreeCAD as App,Part,json,math,itertools,os
from pathlib import Path
root=Path(os.environ.get('PIANO25_OUTPUT_DIR','E:/FPGA_CAD/Piano25_system_v3/final_cli'));V=App.Vector
audit=json.loads((root/'native_audit.json').read_text())
instances=json.loads((root/'instances.json').read_text())
assembly=Part.Shape();assembly.read(str(root/'piano25_rest.step'))
assert assembly.isValid() and len(assembly.Solids)==200
for got,expected in zip([assembly.BoundBox.XLength,assembly.BoundBox.YLength,assembly.BoundBox.ZLength],audit['assembly_bbox_mm']['size']):assert abs(got-expected)<.005
native=App.openDocument(str(root/'piano25_rest.FCStd'))
assert len([x for x in native.Objects if hasattr(x,'Shape') and len(x.Shape.Solids)==1])==200
App.closeDocument(native.Name)
shapes={}
for name in {p['part'] for p in instances}:
    s=Part.Shape();s.read(str(root/(name+'.step')));shapes[name]=s
def compression(kind,q):
    b,d=(20,6.5) if kind=='white' else (22,12.5)
    return b*math.sin(q)-d*(1-math.cos(q))+(b*(1-math.cos(q))+d*math.sin(q)+2)*math.tan(q)
report={'assembly_step_reopened':True,'assembly_fcstd_reopened':True,'components':200,'finite_samples':[],'physical_tested':False}
for sample in range(1,10):
    fraction=sample/10;ss=[]
    for p in instances:
        s=shapes[p['part']].copy();kind=p['kind'];z=p['z']
        if kind:
            k=kind.removeprefix('stem_');q=math.radians(audit['travel'][k]['angle_deg'])*fraction
            if kind.startswith('stem_'):z-=compression(k,q)
            else:s.rotate(V(0,42 if k=='white' else 70,1.5),V(1,0,0),math.degrees(q))
        s.translate(V(p['x'],p['y'],z));ss.append(s)
    hits=[]
    for a,b in itertools.combinations(range(200),2):
        if (instances[a]['kind'] is None and instances[b]['kind'] is None) or not ss[a].BoundBox.intersect(ss[b].BoundBox):continue
        volume=ss[a].common(ss[b]).Volume
        if volume>1e-5:hits.append({'a':instances[a]['name'],'b':instances[b]['name'],'volume_mm3':volume})
    report['finite_samples'].append({'fraction':fraction,'interferences':hits})
    print('MOTION_SAMPLE',fraction,'HITS',len(hits),flush=True)
report['passed']=all(not s['interferences'] for s in report['finite_samples'])
report['not_proven']=['continuous swept volume','asynchronous neighboring key trajectories','manufacturing tolerances','elastic deflection','physical fit and return force']
(root/'motion_reopen_audit.json').write_text(json.dumps(report,indent=2))
assert report['passed']
print('MOTION_REOPEN_PASS',flush=True)
