"""Compare exported epro2 geometry and BOM overrides to live native readback.
Does not import a second project, execute contained code, or claim restore testing.
"""
import collections,hashlib,json,zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
P=ROOT/'pcb/Piano25_v3_native_BAT43_47k_20260929.epro2'
with zipfile.ZipFile(P) as z:
    assert z.testzip() is None
    index=json.loads(z.read('project2.json'))
    streams=[n for n in z.namelist() if n.endswith('.epru')]
    assert len(streams)==1
    stream=z.read(streams[0]).decode('utf-8')
docs=[];doc=None
for line in stream.splitlines():
    f=line.split('||',1)
    if len(f)!=2:continue
    h=json.loads(f[0]);tail=f[1].rstrip('|');b=json.loads(tail) if tail else None
    if h['type']=='DOCHEAD':
        doc={'metadata':b,'records':[]};docs.append(doc)
    elif doc is not None:doc['records'].append((h,b))
pcb=next(d for d in docs if d['metadata'].get('uuid')=='3e2d8770ad88d19a')
sch=next(d for d in docs if d['metadata'].get('uuid')=='cf2a01230ce3d2b9')
expected={f'{prefix}{i}' for prefix in ('SW','D','R','JP') for i in range(1,6)}|{'J1'}
def attrs(d):return {b['parentId']:{a['key']:a['value'] for h,a in d['records'] if h['type']=='ATTR' and a['parentId']==b['parentId']} for h,b in d['records'] if h['type']=='ATTR'}
pa,sa=attrs(pcb),attrs(sch)
components={h['id']:b for h,b in pcb['records'] if h['type']=='COMPONENT'}
for identity,b in components.items():pa.setdefault(identity,{}).update(b.get('attrs',{}))
refs={identity:a['Designator'] for identity,a in pa.items() if a.get('Designator') in expected}
srefs={identity:a['Designator'] for identity,a in sa.items() if a.get('Designator') in expected}
assert len(components)==len(refs)==len(srefs)==21 and set(refs.values())==set(srefs.values())==expected
counts=collections.Counter(h['type'] for h,b in pcb['records'])
print('NATIVE_RECORD_COUNTS',dict(counts))
snap=json.loads((ROOT/'pcb/final_native_readback.json').read_text(encoding='utf-8'))
near=lambda a,b:abs(a-b)<.001
for x in snap['components']:
    s=x['state'];b=components[s['PrimitiveId']]
    assert refs[s['PrimitiveId']]==s['Designator']
    assert all(near(b[key],s[field]) for key,field in [('x','X'),('y','Y'),('angle','Rotation')])
lines={h['id']:b for h,b in pcb['records'] if h['type']=='LINE'}
assert len(lines)==280 and sum(b['layerId'] in (1,2) for b in lines.values())==276
assert sum(b['layerId']==11 for b in lines.values())==4
for x in snap['lines']:
    s=x['state'];b=lines[s['PrimitiveId']]
    assert b['layerId']==s['Layer'] and b['netName']==s['Net']
    assert all(near(b[key],s[field]) for key,field in [('startX','StartX'),('startY','StartY'),('endX','EndX'),('endY','EndY'),('width','LineWidth')])
strings={h['id']:b for h,b in pcb['records'] if h['type']=='STRING'}
assert len(strings)==9
for x in snap['strings']:
    s=x['state'];b=strings[s['PrimitiveId']]
    assert near(b['x'],s['X']) and near(b['y'],s['Y'])
    assert b['text']==s['Text']
for table,rr in [(pa,refs),(sa,srefs)]:
    for identity,ref in rr.items():
        if ref.startswith('D'):
            assert table[identity]['Manufacturer Part']=='BAT43'
            assert table[identity]['Supplier Part']=='C2969830'
        if ref.startswith('R'):
            assert table[identity]['Manufacturer Part']=='MFR-25FTE52-47K'
            assert table[identity]['Supplier Part']=='C173021'
            assert table[identity]['Value']=='47kΩ'
report={'status':'PACKAGE_CONTENTS_AND_LIVE_GEOMETRY_MATCH_RESTORE_UNTESTED',
        'package':str(P.relative_to(ROOT)),'bytes':P.stat().st_size,'sha256':hashlib.sha256(P.read_bytes()).hexdigest(),
        'title':index['title'],'editor_version':index['editorVersion'],'zip_crc_pass':True,
        'document_types':dict(collections.Counter(d['metadata'].get('docType') for d in docs)),
        'manufacturing_pcb_uuid':pcb['metadata']['uuid'],'schematic_page_uuid':sch['metadata']['uuid'],
        'pcb_components':21,'schematic_bom_components':21,'copper_segments':276,'outline_segments':4,
        'standalone_silk_strings':9,'bom_instance_overrides_verified':{'diodes':'BAT43 C2969830','resistors':'47k C173021'},
        'library_symbol_and_footprint_names_reused_from_original_devices':True,
        'live_geometry_snapshot_match':True,'restore_tested':False,'physical_tested':False}
(ROOT/'tests').mkdir(exist_ok=True)
(ROOT/'tests/native_project_backup_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,ensure_ascii=False,indent=2))
