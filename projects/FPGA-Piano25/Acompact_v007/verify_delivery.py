import ast,json,hashlib,re,zipfile
from pathlib import Path
root=Path(__file__).resolve().parent
c=json.loads((root/'interface_contract.json').read_text(encoding='utf-8'));assert c['pcb_mm'][:2]==[57,96] and c['pcb_count']==5
assert hashlib.sha256((root/c['gerber_path']).read_bytes()).hexdigest()==c['gerber_sha256']
assert len([p for p in (root/'cad-native').glob('*.SLDPRT') if not p.name.startswith('~$')])==27
assert len([p for p in (root/'cad-native').glob('*.SLDASM') if not p.name.startswith('~$')])==2
m=json.loads((root/'evidence/motion_audit.json').read_text(encoding='utf-8'));poses=[v for v in m.values() if isinstance(v,dict) and 'unexpected' in v];assert len(poses)==9 and all(not v['unexpected'] for v in poses)
for fname,types,pieces in [('mesh_audit.json',12,48),('calibration_mesh_audit.json',4,4)]:
 d=json.loads((root/'evidence'/fname).read_text());assert d['status']=='PASS' and d['types']==types and d['pieces']==pieces
for fname in ['slice_summary.json','calibration_slice_summary.json']:
 d=json.loads((root/'evidence'/fname).read_text());assert all(x['exit_code']==0 and not x['slice_warnings'] and x['result_parameters_confirmed'] for x in d['parts'])
final=json.loads((root/'evidence/collar_clearance_audit.json').read_text(encoding='utf-8'));assert len(final)==4 and all(x.get('rest',{'count':0})['count']==0 for x in final)
for p in (root/'tools').glob('*.py'):ast.parse(p.read_text(encoding='utf-8-sig'))
for p in root.glob('*.md'):
 for link in re.findall(r'\]\(([^)]+)\)',p.read_text(encoding='utf-8')):
  if not link.startswith(('http:','https:')):assert (p.parent/link).exists(),(p,link)
with zipfile.ZipFile(root/c['gerber_path']) as z:
 gko=z.read('Gerber_BoardOutlineLayer.GKO').decode();assert 'Rect Start' not in gko and 'Track Start' in gko
print('PASS: portable native files; 9 conservative poses plus final rest checks; 16 closed/sliced types; 57x96 PCB and links.')
