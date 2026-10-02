import json,struct,collections
from pathlib import Path
import numpy as np
P=Path('E:/FPGA_CAD/Piano25_Acompact_v002/cad')
records=[]
for item in json.loads((P/'components.json').read_text()):
 b=(P/item['file']).read_bytes();n=struct.unpack('<I',b[80:84])[0]
 dt=np.dtype([('normal','<f4',3),('v','<f4',(3,3)),('attr','<u2')])
 a=np.frombuffer(b,offset=84,dtype=dt,count=n)['v'].astype(float)
 v,idx=np.unique(np.round(a.reshape(-1,3),5),axis=0,return_inverse=True);t=idx.reshape(-1,3)
 e=np.sort(np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),axis=1);ee,cc=np.unique(e,axis=0,return_counts=True)
 volume=float(np.einsum('ij,ij->i',a[:,0],np.cross(a[:,1],a[:,2])).sum()/6)
 r=dict(name=item['name'],facets=n,boundary_edges=int(sum(cc==1)),nonmanifold_edges=int(sum(cc>2)),signed_mesh_volume_mm3=volume)
 records.append(r)
 assert r['boundary_edges']==r['nonmanifold_edges']==0 and volume>0,r
(P/'mesh_audit.json').write_text(json.dumps(dict(status='PASS',precision_mm=.00001,parts=records),indent=2))
geo=json.loads((P/'geometry.json').read_text());by={x['name']:x for x in geo};parts=json.loads((P/'components.json').read_text())
volume=sum(by[p['name']]['volume_mm3'] for p in parts if p['printable'])
printed=[p['name'] for p in parts if p['printable']]
(P/'material_estimate.json').write_text(json.dumps(dict(printed_pieces=len(printed),solid_volume_mm3=volume,solid_equivalent_g_at_assumed_PLA_1_24=volume*.00124,note='Solid BRep volume, not sliced support/infill mass or quote.'),indent=2))
print('PASS_MESH_EDGES',len(records),'PRINTED',len(printed),'SOLID_G',round(volume*.00124,2))
