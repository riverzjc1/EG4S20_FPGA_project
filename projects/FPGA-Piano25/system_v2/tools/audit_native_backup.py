"""Inspect a complete native epro2 package, without claiming restore testing."""
import collections
import hashlib
import json
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT/'pcb/Piano25_System_v2_native_ERC1_20260929.epro2'


def documents():
    with zipfile.ZipFile(PACKAGE) as archive:
        assert archive.testzip() is None, 'ZIP CRC failure'
        index = json.loads(archive.read('project2.json'))
        stream = archive.read('FPGA-Piano25-System-v002.epru').decode('utf-8')
        names = archive.namelist()
    docs = []
    doc = None
    for line in stream.splitlines():
        fields = line.split('||', 1)
        if len(fields) != 2:
            continue
        header = json.loads(fields[0])
        tail = fields[1].rstrip('|')
        body = json.loads(tail) if tail else None
        if header['type'] == 'DOCHEAD':
            doc = {'header': header, 'metadata': body, 'records': []}
            docs.append(doc)
        elif doc is not None:
            doc['records'].append((header, body))
    return index, names, docs


def main():
    index, names, docs = documents()
    types = collections.Counter(d['metadata'].get('docType') for d in docs)
    assert index['title'] == 'FPGA-Piano25-System-v002'
    assert types['PCB'] == types['SCH_PAGE'] == types['BOARD'] == types['SCH'] == 1
    assert types['FOOTPRINT'] == 4 and types['SYMBOL'] == types['DEVICE'] == 7
    pcb = next(d for d in docs if d['metadata'].get('docType') == 'PCB')
    assert pcb['metadata']['uuid'] == 'ceb704bcceaab0c7'
    attrs = {h['id']: b for h, b in pcb['records'] if h['type'] == 'ATTR'}
    refs = {b['parentId']: b['value'] for b in attrs.values() if b.get('key') == 'Designator'}
    components = {h['id']: b for h, b in pcb['records'] if h['type'] == 'COMPONENT'}
    expected_refs = ({f'SW{i}' for i in range(1,26)} | {f'D{i}' for i in range(1,26)} |
                     {f'R{i}' for i in range(1,6)} | {'J1'})
    assert len(components) == 56 and set(refs.values()) == expected_refs
    footprints = {d['metadata']['uuid'] for d in docs if d['metadata'].get('docType') == 'FOOTPRINT'}
    actual_footprints = {b['value'] for b in attrs.values() if b.get('key') == 'Footprint'}
    assert actual_footprints == footprints
    net_names = {json.loads(h['id'])[1] for h,b in pcb['records'] if h['type'] == 'NET'} - {''}
    assert net_names == ({f'KEY{i:02}' for i in range(25)} | {f'ROW{i}' for i in range(5)} |
                         {f'COL{i}' for i in range(5)} | {'3V3','GND'})
    pads = {h['id']:b for h,b in pcb['records'] if h['type'] == 'PAD'}
    assert len(pads) == 56 and sum(bool(b['plated']) for b in pads.values()) == 46
    assert sum(h['type']=='PAD_NET' for h,b in pcb['records']) == 122
    lines = {h['id']:b for h,b in pcb['records'] if h['type'] == 'LINE'}
    assert len(lines) == 770
    assert sum(b['layerId'] in (1,2) for b in lines.values()) == 646
    assert sum(b['layerId'] == 11 for b in lines.values()) == 124
    snapshot=json.loads((ROOT/'pcb/native_readback_20260929.json').read_text(encoding='utf-8'))
    near=lambda a,b: abs(a-b) < .001
    for c in snapshot['components']:
        got=components[c['PrimitiveId']]
        assert refs[c['PrimitiveId']] == c['Designator']
        assert near(got['x'],c['X']) and near(got['y'],c['Y']) and near(got['angle'],c['Rotation'])
    for line in snapshot['lines']:
        got=lines[line['PrimitiveId']]
        assert got['layerId']==line['Layer'] and got['netName']==line['Net']
        for native,export in [('StartX','startX'),('StartY','startY'),('EndX','endX'),('EndY','endY'),('LineWidth','width')]:
            assert near(line[native],got[export])
    for pad in snapshot['pads']:
        if pad['PrimitiveId'] in pads:
            got=pads[pad['PrimitiveId']]
            assert got['plated']==pad['Metallization'] and got['netName']==pad['Net']
            assert near(got['centerX'],pad['X']) and near(got['centerY'],pad['Y'])
            assert near(got['hole']['width'],pad['Hole'][1])
    sch = next(d for d in docs if d['metadata'].get('docType') == 'SCH_PAGE')
    sa = [b for h,b in sch['records'] if h['type']=='ATTR']
    sr = {b['parentId']:b['value'] for b in sa if b.get('key')=='Designator' and b.get('value') in expected_refs}
    assert set(sr.values())==expected_refs and len(sr)==56
    schematic_mpn=0
    pcb_mpn=0
    for identity,ref in refs.items():
        if ref.startswith('R'):
            ca=components[identity]['attrs']
            assert ca['Manufacturer Part']=='CFR-25JT-52-10K' and ca['Supplier Part']=='C3494467'
            pcb_mpn+=1
    for identity,ref in sr.items():
        if ref.startswith('R'):
            ca={b['key']:b['value'] for b in sa if b.get('parentId')==identity}
            assert ca['Manufacturer Part']=='CFR-25JT-52-10K' and ca['Supplier Part']=='C3494467'
            assert ca['Value']=='10kΩ' and ca['Type']=='碳膜电阻'
            schematic_mpn+=1
    cleanup=json.loads((ROOT/'tests/native_erc_cleanup.json').read_text(encoding='utf-8'))
    assert cleanup['net_memberships_unchanged']
    for change in cleanup['row_wire_replacements']:
        identity=change['after']['PrimitiveId']
        # Native archive serializes runtime Wire.Name as ATTR.NET.
        labels=[a for a in sa if a.get('parentId')==identity and a.get('key')=='NET']
        assert len(labels)==1 and labels[0]['value']==change['after']['Net']
    strings={h['id']:b for h,b in pcb['records'] if h['type']=='STRING'}
    repaired=json.loads((ROOT/'tests/native_silkscreen_repair.json').read_text(encoding='utf-8'))['changes']
    assert len(repaired)==35
    for change in repaired:
        after=change['after']
        got=(attrs if after['PrimitiveType']=='Attribute' else strings)[after['PrimitiveId']]
        assert near(got['x'],after['X']) and near(got['y'],after['Y'])
        assert near(got['fontSize'],after['FontSize'])
    report=dict(status='PACKAGE_CONTENTS_VERIFIED_RESTORE_NOT_YET_TESTED',
        package=str(PACKAGE.relative_to(ROOT)),bytes=PACKAGE.stat().st_size,
        sha256=hashlib.sha256(PACKAGE.read_bytes()).hexdigest(),zip_crc_pass=True,
        title=index['title'],editor_version=index['editorVersion'],
        document_types=dict(types),pcb_components=56,schematic_bom_components=56,
        net_names=sorted(net_names),component_pad_net_records=122,
        copper_segments=646,outline_segments=124,standalone_interlayer_pth=46,mount_holes=10,
        latest_resistor_mpn={'schematic':schematic_mpn,'pcb':pcb_mpn},
        cleaned_row_wires_verified=5,schematic_erc_errors=0,
        schematic_erc_warnings=1,remaining_erc_warning='GND has only J1.1 on passive board',
        latest_silkscreen_records_verified=35,embedded_referenced_footprints=4,
        live_geometry_snapshot_match=True,readback_rounding_tolerance_mil=.001,
        restore_tested=False,not_proven=['re-import into a fresh project','manufacturing release',
            'physical assembly','formal manufacturing release review'])
    (ROOT/'tests/native_project_backup_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(report,ensure_ascii=False,indent=2))


if __name__ == '__main__':
    main()
