"""Check exported SolidWorks meshes and write an oriented prototype print packet."""
import json, struct, shutil, sys
from pathlib import Path
import numpy as np

root=Path('E:/FPGA_CAD/Piano25_Acompact_v007')
calibration='--calibration' in sys.argv
output=root/'calibration' if calibration else root
packet=output/'print_packet';packet.mkdir(parents=True,exist_ok=True)
counts={'white_L0_R0':1,'white_L0_R1':4,'white_L1_R0':4,'white_L1_R1':6,
        'black_offset0':7,'black_offset3':3,'base_left':1,'base_middle':3,
        'base_right':1,'rear_cassette':5,'rear_cover':5,'join_strap':8}
if calibration:counts={'fit_tail_sample':1,'fit_cassette_sample':1,'shim_strip_0p4':1,'shim_strip_1p0':1}
records=[]
for stem,qty in counts.items():
    path=root/f'{stem}.STL'; b=path.read_bytes();n=struct.unpack('<I',b[80:84])[0]
    dt=np.dtype([('normal','<f4',3),('v','<f4',(3,3)),('attr','<u2')])
    data=np.frombuffer(b,offset=84,dtype=dt,count=n).copy()
    assert len(b)==84+50*n
    a=data['v'].astype(float)
    vertices,idx=np.unique(np.round(a.reshape(-1,3),5),axis=0,return_inverse=True)
    tri=idx.reshape(-1,3)
    edge=np.sort(np.concatenate([tri[:,[0,1]],tri[:,[1,2]],tri[:,[2,0]]]),axis=1)
    _,occurrences=np.unique(edge,axis=0,return_counts=True)
    volume=float(np.einsum('ij,ij->i',a[:,0],np.cross(a[:,1],a[:,2])).sum()/6)
    assert np.all(occurrences==2) and volume>0,(stem,volume,np.unique(occurrences,return_counts=True))
    # Preserve winding with proper rotations, never reflect a mesh.
    if stem.startswith(('white','black')) or stem in ('rear_cover','fit_tail_sample'):
        rot=np.diag([1,-1,-1]); orientation='top_face_down'
    elif stem in ('rear_cassette','fit_cassette_sample'):
        rot=np.array([[0,0,1],[0,1,0],[-1,0,0]]) # +X end on bed
        orientation='x_end_down; local support for far bearing and guide starts'
    else:rot=np.eye(3);orientation='base_down'
    av=a@rot.T;av-=av.min((0,1))
    data['v']=av.astype('float32');data['normal']=(data['normal']@rot.T).astype('float32')
    target=packet/f'{stem}.stl'
    target.write_bytes(b[:80]+struct.pack('<I',n)+data.tobytes())
    record={'part':stem,'file':target.name,'quantity':qty,'facets':n,
            'boundary_edges':int(sum(occurrences==1)),
            'nonmanifold_edges':int(sum(occurrences>2)),
            'volume_mm3':volume,'bounds_mm':av.max((0,1)).tolist(),
            'orientation':orientation,'support_candidate':stem.startswith('black') or stem in ('rear_cassette','fit_cassette_sample')}
    records.append(record)
(packet/'print_manifest.json').write_text(json.dumps(records,indent=2),encoding='utf-8')
(output/'mesh_audit.json').write_text(json.dumps({'status':'PASS','types':len(records),
 'pieces':sum(r['quantity'] for r in records),'parts':records,
 'solid_equivalent_g_at_PLA_1p24':sum(r['volume_mm3']*r['quantity']*.00124 for r in records),
 'note':'Solid equivalent is not sliced weight, price or physical fit approval.'},indent=2),encoding='utf-8')
print('PASS',len(records),'types',sum(r['quantity'] for r in records),'pieces')
