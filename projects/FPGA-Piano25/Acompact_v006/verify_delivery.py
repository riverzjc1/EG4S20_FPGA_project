"""Read-only final artifact checks; no CAD or PCB mutations."""
import ast,json,hashlib,re
from pathlib import Path
root=Path(__file__).resolve().parent
repo=root.parents[2]
contract=json.loads((root/'interface_contract.json').read_text(encoding='utf-8'))
assert contract['pcb_mm'][:2]==[57,96] and contract['pcb_count']==5
gerber=Path(contract['gerber_path'])
if not gerber.exists():gerber=root/'pcb_reference/piano25_v005_beautified_57x96_gerber.zip'
assert hashlib.sha256(gerber.read_bytes()).hexdigest()==contract['gerber_sha256']
assert len([p for p in (root/'cad-native').glob('*.SLDPRT') if not p.name.startswith('~$')])==23
assert len([p for p in (root/'cad-native').glob('*.SLDASM') if not p.name.startswith('~$')])==2
native=json.loads((root/'evidence/delivery_native_audit.json').read_text(encoding='utf-8'))
assert native['piano25_functional_v006']['components']['count']==231
assert native['piano25_functional_v006']['rest']['count']==0
motion=json.loads((root/'evidence/motion_audit.json').read_text(encoding='utf-8'))
assert motion['status']=='PASS_NOMINAL_ONLY'
for pose in ('rest','half_all','down_all','white_only','black_only'):assert not motion[pose]['unexpected']
mesh=json.loads((root/'evidence/mesh_audit.json').read_text(encoding='utf-8'))
assert mesh['status']=='PASS' and mesh['types']==12 and mesh['pieces']==48
slices=json.loads((root/'evidence/slice_summary.json').read_text(encoding='utf-8'))
assert len(slices['parts'])==12 and abs(slices['total_g']-529.5)<.01
for record in slices['parts']:
    assert record['exit_code']==0 and record['result_parameters_confirmed'] and not record['slice_warnings']
manifest=json.loads((root/'print_packet/print_manifest.json').read_text())
assert sum(p['quantity'] for p in manifest)==48
for p in manifest:assert (root/'print_packet'/p['file']).is_file()
for p in (root/'tools').rglob('*.py'):ast.parse(p.read_text(encoding='utf-8-sig'),filename=str(p))
guide=repo/'docs/25键钢琴_v006_SolidWorks机构修正与装配_2026-09-30.md'
if not guide.exists():guide=root/'ASSEMBLY_zh.md'
for link in re.findall(r'\]\(([^)]+)\)',guide.read_text(encoding='utf-8-sig')):
    if not link.startswith(('http:','https:')):assert (guide.parent/link).exists(),link
print('PASS: 2 native assemblies, 23 local parts, 231 components; 5 poses; 12 closed/sliced types, 48 pieces; PCB hash unchanged.')
