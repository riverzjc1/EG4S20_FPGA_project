"""Check saved MCP evidence and watertight SolidWorks binary STL exports."""
import argparse, collections, csv, json, math, struct
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument('--cad', default='E:/FPGA_CAD/Piano25_v001')
args=parser.parse_args()
cad=Path(args.cad)
events=json.loads((cad/'mcp-build-log.json').read_text(encoding='utf-8'))
assert all(e['result'].get('ok') is not False for e in events)
inserts=[e for e in events if e['tool']=='insert_component']
assert len(inserts)==35, len(inserts)
interference=next(e['result'] for e in events if e['tool']=='check_interference')
assert interference['count']==0, interference
box=next(e['result']['bounding_box_mm'] for e in events if e['tool']=='get_assembly_bounding_box')
assert box['size_mm']==[330.0,204.0,55.0],box
reports=[]
for part, expected in [('white_L',(21.5,185,8)),('white_R',(21.5,185,8)),
                       ('white_LR',(21.5,185,8)),('white_end',(21.5,185,8)),
                       ('black',(11.5,100,20)),('pcb_envelope',(60,80,1.6)),
                       ('bed_envelope',(66,204,4))]:
    raw=(cad/f'{part}.stl').read_bytes()
    count=struct.unpack_from('<I',raw,80)[0]
    assert len(raw)==84+count*50
    edges=collections.Counter(); vertices=[]; volume=0
    for i in range(count):
        data=struct.unpack_from('<12fH',raw,84+i*50)
        tri=[tuple(round(v,5) for v in data[j:j+3]) for j in (3,6,9)]
        vertices+=tri
        for a,b in zip(tri,tri[1:]+tri[:1]): edges[tuple(sorted((a,b)))]+=1
        a,b,c=tri
        volume+=sum(a[j]*(b[(j+1)%3]*c[(j+2)%3]-b[(j+2)%3]*c[(j+1)%3]) for j in range(3))/6
    assert all(v==2 for v in edges.values()),f'{part}: open/nonmanifold mesh'
    extent=[max(v[j] for v in vertices)-min(v[j] for v in vertices) for j in range(3)]
    # SW STL exports on this workstation are millimetres, verified here.
    assert all(math.isclose(a,b,abs_tol=.001) for a,b in zip(extent,expected)),(part,extent)
    assert abs(volume)>0
    reports.append({'part':part,'triangles':count,'size_mm':extent,'closed_mesh':True,'volume_mm3':round(abs(volume),3)})
with (cad/'key_sensor_map.csv').open(encoding='utf-8-sig') as f:
    keys=list(csv.DictReader(f))
assert len(keys)==25 and sum(int(k['black']) for k in keys)==10
assert collections.Counter(k['row'] for k in keys)=={str(i):5 for i in range(5)}
assert len({(k['row'],k['column']) for k in keys})==25
report={'status':'PASS_LAYOUT_ONLY','native_components':len(inserts),'rest_interference_pairs':0,
        'assembly_size_mm':box['size_mm'],'meshes':reports,
        'not_verified':['motion sweep','spring/guide/sensor mounts','touch force','electrical netlist/DRC','board pin assignment']}
(cad/'layout-verification.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
