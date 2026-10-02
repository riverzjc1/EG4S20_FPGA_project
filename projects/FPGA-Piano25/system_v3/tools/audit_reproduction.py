"""Check clean-English-directory native rebuild against delivered baseline."""
import hashlib,json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
repro=Path('E:/FPGA_CAD/Piano25_system_v3/repro_output_20260929')
baseline=json.loads((root/'cad-final/native_audit.json').read_text())
again=json.loads((repro/'native_audit.json').read_text())
motion=json.loads((repro/'motion_reopen_audit.json').read_text())
assert baseline['component_count']==again['component_count']==200
assert baseline['assembly_bbox_mm']==again['assembly_bbox_mm']
for name,p in baseline['parts'].items():
    q=again['parts'][name]
    assert q['valid'] and q['closed_solid'] and q['mesh_closed'] and q['step_reopen_passed']
    assert abs(q['volume_mm3']-p['volume_mm3'])<.005
    assert all(abs(a-b)<.005 for a,b in zip(p['bbox_mm']['size'],q['bbox_mm']['size']))
assert again['nominal_interference_passed'] and motion['passed']
report={'status':'CLEAN_ENGLISH_DIRECTORY_NATIVE_REBUILD_AND_REOPEN_PASS',
 'seed_files':[{ 'file':p.name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted((root/'references/native_seed').glob('*.step'))],
 'component_count':200,'parts':19,'nominal_poses':5,'intermediate_samples':9,
 'rebuild_directory':str(repro),'source_geometry_matches':True,'physical_tested':False}
assert len(report['seed_files'])==9
(root/'tests/native_reproduction_audit.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,indent=2))
