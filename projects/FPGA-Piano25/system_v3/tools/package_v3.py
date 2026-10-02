"""Versioned local handoff ZIP; only current candidate artifacts, never an order."""
import hashlib,json,zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]; repo=root.parents[2]
out=root/'delivery';out.mkdir(exist_ok=True)
files={}
def add(p,name=None):
    if p.is_file() and '__pycache__' not in p.parts:files[name or p.relative_to(root).as_posix()]=p
for name in ('README.md','contract_candidate.json','cost_estimate.json','check_candidate.py'):add(root/name)
for folder in ('cad-final','src','scripts','tests','references'):
    for p in (root/folder).rglob('*'):add(p)
for name in ('finalize_freecad.py','reopen_and_motion.py','render_final.py','slice_reference.py','audit_native_backup.py','audit_reproduction.py','audit_gerbers.mjs','package_v3.py'):add(root/'tools'/name)
for name in ('Piano25_v3_native_BAT43_47k_20260929.epro2','Piano25_v3_BAT43_47k_20260929.zip',
 'README_制板与焊接.md','gerber_release_audit.json','native_drc.json','native_erc.json','final_native_readback.json',
 'electrical_component_revision.json','production_review.json'):
    add(root/'pcb'/name)
for p in (root/'pcb').glob('gerber_release_audit_*'):add(p)
for p in (root/'pcb/gerbers_release_candidate').rglob('*'):add(p)
for name in ('25键钢琴_v3完整设计与首件验收_2026-09-29.md','25键钢琴_v3接口与扫描规格_2026-09-29.md'):
    add(repo/'docs'/name,'docs/'+name)
manifest={'status':'DIGITAL_PROTOTYPE_NOT_PRODUCTION_RELEASE','files':[]}
for name,p in sorted(files.items()):
    data=p.read_bytes();manifest['files'].append({'path':name,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()})
payload=(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode()
archive=out/'Piano25_v3_digital_prototype_20260929.zip'
assert not archive.exists(), 'Keep versioned delivery; select another name rather than overwrite'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
    for name,p in sorted(files.items()):z.write(p,name)
    z.writestr('manifest_sha256.json',payload)
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    for f in manifest['files']:assert hashlib.sha256(z.read(f['path'])).hexdigest()==f['sha256']
(out/'manifest_sha256.json').write_bytes(payload)
result={'archive':archive.name,'files':len(files),'bytes':archive.stat().st_size,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'zip_crc_and_all_hashes_verified':True,'production_release':False}
(out/'package_audit.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
print(json.dumps(result,indent=2))
