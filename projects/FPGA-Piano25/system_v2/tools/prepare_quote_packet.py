"""Generate traceable v2 print exchange copies; quote only, never order release.

Uses the native archive, not old v003 print STLs. Deterministic rigid rotations
preserve each closed mesh/volume. No sliced weight or production G-code claimed.
"""
import collections
import hashlib
import json
import struct
import zipfile
from pathlib import Path
from audit_electrical_fit import mesh

ROOT=Path(__file__).resolve().parents[1]
CAD=ROOT/'cad-electrical-fit'
PACKET=ROOT/'quote_packet'

def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()

def rotation(part,v):
    x,y,z=v
    if part.startswith('white_') or part=='keeper': return x,-y,-z
    if part=='black_v2': return z,y,-x
    return x,y,z

def main():
    fit=json.loads((ROOT/'tests/electrical_fit_audit.json').read_text())
    assert fit['all_nominal_clear'] and fit['native_components']==357
    for item in json.loads((CAD/'manifest.json').read_text()):
        assert digest(CAD/item['file'])==item['sha256']
    components=json.loads((CAD/'components.json').read_text())
    counts=collections.Counter(c['part'] for c in components if c['role'] in ('print','key'))
    assert len(counts)==9 and sum(counts.values())==35
    PACKET.mkdir(exist_ok=True)
    manifest=[]
    for i,(part,quantity) in enumerate(sorted(counts.items()),1):
        source=CAD/f'{part}.stl'
        original=mesh(source)
        raw=source.read_bytes(); n=struct.unpack_from('<I',raw,80)[0]
        triangles=[]; vertices=[]
        for j in range(n):
            t=struct.unpack_from('<12fH',raw,84+50*j)
            normal=rotation(part,t[:3]); points=[rotation(part,t[k:k+3]) for k in (3,6,9)]
            triangles.append((normal,points)); vertices.extend(points)
        low=[min(v[k] for v in vertices) for k in range(3)]
        high=[max(v[k] for v in vertices) for k in range(3)]
        data=bytearray(b'V2 quote only; rigid print orientation copy; units mm'.ljust(80,b' '))
        data+=struct.pack('<I',n)
        for normal,points in triangles:
            coords=list(normal)
            for v in points: coords.extend(v[k]-low[k] for k in range(3))
            data+=struct.pack('<12fH',*coords,0)
        file=PACKET/f'{i:02d}_{part}_QTY{quantity}.stl'
        file.write_bytes(data)
        checked=mesh(file)
        assert checked['closed_shells']==1 and checked['raw_export_zero_area_separators']==0
        assert abs(checked['volume_mm3']-original['volume_mm3']) < max(.01,original['volume_mm3']*.0001)
        assert all(abs(v)<.0001 for v in checked['min_mm'])
        orientation=('top face on bed' if part.startswith('white_') or part=='keeper' else
            'cap side on bed; bed-only support beneath raised lever' if part=='black_v2' else 'frame feet down')
        manifest.append(dict(file=file.name,part=part,quantity=quantity,unit='mm',
            size_mm=[round(high[k]-low[k],3) for k in range(3)],material='PLA' if part.startswith(('white_','black_')) else 'PETG',
            orientation=orientation,wall_loops=4,top_bottom_layers=5,infill_percent=20 if part.startswith(('white_','black_')) else 25,
            closed_single_shell=True,volume_matches_native_STL=True,sha256=digest(file),source_sha256=digest(source)))
    (PACKET/'print_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    # Wood dimensions and mounting coordinates are unchanged from the native
    # baseline: world origin (-10,-8), module mounting x=33+66*m, y=0/194.
    wood=[dict(hole=f'H{i+1}',x_mm=43+66*m,y_mm=y,diameter_mm=3.4)
          for i,(m,y) in enumerate((m,y) for m in range(5) for y in (8,202))]
    for m in range(5):
        actual=[c for c in components if c['part']=='bolt_m3x12_envelope' and abs(c['x']-(33+66*m))<.001]
        assert len(actual)==2 and {c['y'] for c in actual}=={0,194}
    (PACKET/'wood_holes_mm.json').write_text(json.dumps(dict(board_mm=[350,212,6],origin='front-left wood corner',holes=wood),indent=2)+'\n')
    drawing=['<svg xmlns="http://www.w3.org/2000/svg" width="420mm" height="297mm" viewBox="0 0 420 297">',
        '<style>text{font-family:Arial,sans-serif;font-size:4px}.line{fill:none;stroke:#222;stroke-width:.25}</style>',
        '<text x="20" y="13">Piano25 SYSTEM V2 - QUOTE DRAFT - WOOD 350 x 212 x 6 mm - print 100%, no scaling</text>',
        '<g transform="translate(20,25)"><rect class="line" width="350" height="212"/>',
        '<text x="140" y="7">FRONT / white key noses</text><text x="145" y="208">REAR / keeper</text>']
    for h in wood:
        x,y=h['x_mm'],h['y_mm']
        drawing.extend([f'<circle class="line" cx="{x}" cy="{y}" r="1.7"/>',
            f'<path class="line" d="M{x-3},{y} h6 M{x},{y-3} v6"/>',
            f'<text x="{x+4}" y="{y+2 if y==8 else y-3}">{h["hole"]}: ({x}, {y})</text>'])
    drawing.extend(['</g><text x="20" y="249">Coordinates in mm from wood FRONT-LEFT corner; nominal drill D3.4.</text>',
        '<text x="20" y="256">Dry-align five frames on steel rod before tightening; washers on both sides of wood.</text>',
        '<path class="line" d="M20,270 h100 M20,267 v6 M120,267 v6"/>',
        '<text x="35" y="280">Measure this calibration bar: exactly 100 mm</text></svg>'])
    (PACKET/'wood_drilling_A3_1to1.svg').write_text('\n'.join(drawing),encoding='utf-8')
    hardware={p:n for p,n in collections.Counter(c['part'] for c in components).items()
              if p.startswith(('bolt_','nut_')) or p in ('washer','rod329p5','backing_350x212x6','tail_felt')}
    (PACKET/'nominal_assembly_hardware.json').write_text(json.dumps(hardware,indent=2)+'\n')
    assert hardware['washer']==40 and hardware['nut_m3_envelope']==30
    assert all(hardware[f'bolt_m3x{n}_envelope']==10 for n in (6,12,16))
    assert (PACKET/'README_给加工商家.md').is_file(), 'Keep reviewed instructions in the packet'
    files=[dict(file=p.name,bytes=p.stat().st_size,sha256=digest(p)) for p in sorted(PACKET.iterdir()) if p.is_file()]
    report=dict(status='QUOTE_EXCHANGE_ONLY_NOT_ORDER_RELEASE',unique_print_STLs=9,printed_pieces=35,
        all_print_copies_closed_and_volume_preserved=True,nominal_hardware=hardware,files=files,
        vendor_sliced_weight_obtained=False,vendor_quote_obtained=False,physical_tested=False)
    (ROOT/'tests/quote_packet_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    archive=ROOT/'Piano25_System_v2_询价草稿.zip'
    selected=[(p,'print/'+p.name) for p in sorted(PACKET.iterdir()) if p.is_file()]
    selected += [(CAD/'piano25_system_v2.step','cad/piano25_system_v2.step')]
    selected += [(ROOT/'pcb'/name,'pcb/'+name) for name in ('Piano25_System_v2_native_ERC1_20260929.epro2','Piano25_v2_DRC0_ARTWORK_DRAFT.zip','native_selected_bom.json')]
    selected += [(ROOT/'tests'/name,'evidence/'+name) for name in ('electrical_fit_audit.json','native_motion_screening.json','native_project_backup_audit.json','native_erc_cleanup.json','final_design_checkpoint_20260929.json','gerber_export_audit.json','gerber_artwork_review.json','quote_packet_audit.json')]
    repository=ROOT.parents[2]
    selected += [(repository/'docs'/name,'docs/'+name) for name in ('25键钢琴_v2器材与装配清单_2026-09-29.md','25键钢琴_v2数字装配与制板复核_2026-09-29.md')]
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
        for p,name in selected: z.write(p,name)
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None and len(z.namelist())==len(selected)
        for p,name in selected: assert hashlib.sha256(z.read(name)).hexdigest()==digest(p)
    (ROOT/'tests/quote_archive_audit.json').write_text(json.dumps(dict(status=report['status'],archive=archive.name,
        sha256=digest(archive),bytes=archive.stat().st_size,members=len(selected),verified_all_member_hashes=True),ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k!='files'},ensure_ascii=False,indent=2))

if __name__=='__main__': main()
