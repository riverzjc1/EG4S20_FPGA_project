"""Independently audit saved native readbacks, including the lock-file guard error."""
import hashlib
import json
from pathlib import Path

folder = Path(__file__).resolve().parents[1]
cad = Path('E:/FPGA_CAD/Piano25_system_v2')
source = Path('E:/FPGA_CAD/Piano25_v003')
record = json.loads((cad/'board-baseline-preservation.json').read_text())['hashes']
expected = {n.lower(): h for n,h in record.items() if not n.startswith('~$')}
actual = {f.name.lower(): hashlib.sha256(f.read_bytes()).hexdigest()
          for f in source.glob('*.sldprt') if not f.name.startswith('~$')}
assert actual == expected and len(actual) == 21, 'Real baseline part changed'
events = json.loads((cad/'assembly-native-log.json').read_text())
components = json.loads((cad/'components.json').read_text())
assert len(components) == 193
assert len([c for c in components if c['role']=='key']) == 25
inserts = [e for e in events if e['tool']=='insert_component']
assert len(inserts) == len(components)
for event, c in zip(inserts, components):
    native = event['result']['component']
    assert native['fixed']
    assert native['name'] == c['name']
    assert Path(native['path']).resolve().is_relative_to(cad.resolve())
    assert all(abs(p-q)<.0001 for p,q in zip(native['position_mm'], [c['x'],c['y'],c['z']]))
rest = json.loads((cad/'rest-native-check.json').read_text())
assert rest['count']==0
for ext in ('sldasm','step'):
    assert (cad/f'piano25_system_v2.{ext}').stat().st_size > 100000
result = {'status':'STATIC_ENVELOPE_ASSEMBLY_SCREENING_ONLY',
          'native_components':193, 'native_rest_interferences':0,
          'verified_component_transforms':193, 'isolated_component_paths':193,
          'real_baseline_parts_hash_unchanged':21,
          'prior_builder_exit_error':'Guard included transient ~$ lock files; independent real-part hashes match.',
          'motion_tested':False, 'switch_terminals_connector_diodes_harness_included':False,
          'native_pcb_erc_drc_tested':False, 'physical_assembly_tested':False}
(folder/'tests/static_assembly_audit.json').write_text(json.dumps(result, indent=2)+'\n', encoding='utf-8')
(cad/'assembly-baseline-preservation.json').write_text(json.dumps({'pass':True,'hashes':actual,
    'basis':'independent post-run real-part comparison with board-stage snapshot; lock files excluded'}, indent=2), encoding='utf-8')
print(json.dumps(result, indent=2))
